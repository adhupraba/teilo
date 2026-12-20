// Package maintenance implements opportunistic, request-driven maintenance
// sweeps. It owns no timers and spawns no goroutines: when there are no
// requests or worker wakes, zero SQL is issued. Last-attempt timestamps live in
// memory, so after a restart (or when a sweep fails) the next opportunity may
// retry once the interval has elapsed.
package maintenance

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/jackc/pgx/v5/pgtype"
)

const (
	defaultRetentionDays = 90

	idCleanupInterval      = time.Hour
	changeLogPruneInterval = 24 * time.Hour
	inviteCleanupInterval  = 24 * time.Hour
)

// Sweeper runs at most one of each maintenance sweep per interval, triggered
// opportunistically by HTTP requests and worker activity.
type Sweeper struct {
	now           func() time.Time
	wakeWorker    func()
	retentionDays int

	mu                 sync.Mutex
	lastIDCleanup      time.Time
	lastChangeLogPrune time.Time
	lastInviteCleanup  time.Time
}

// New constructs a Sweeper. A nil clock defaults to time.Now, a nil wakeWorker
// is a no-op, and a non-positive retentionDays defaults to the server default
// of 90 days. No goroutines, timers or SQL are started here.
func New(now func() time.Time, retentionDays int, wakeWorker func()) *Sweeper {
	if now == nil {
		now = time.Now
	}
	if wakeWorker == nil {
		wakeWorker = func() {}
	}
	if retentionDays <= 0 {
		retentionDays = defaultRetentionDays
	}
	return &Sweeper{
		now:           now,
		wakeWorker:    wakeWorker,
		retentionDays: retentionDays,
	}
}

// OnRequest runs after an HTTP request handler completes, while the DB is
// already awake. Every call checks the cheap HasDueDeletionJobs query, backed
// by the partial account_deletion_jobs_due_idx index on uncompleted jobs, and
// wakes the worker when a deletion job is due, so retries honor available_at
// timing. Each interval sweep runs at most once per interval:
// hourly expired-idempotency cleanup and daily change_log pruning and invite
// cleanup. All due work is attempted even if one step fails; failures are
// joined and returned with safe operation context only.
func (s *Sweeper) OnRequest(ctx context.Context, q *store.Queries) error {
	if s == nil {
		return nil
	}
	if q == nil {
		return errors.New("maintenance: nil queries")
	}
	if ctx == nil {
		ctx = context.Background()
	}
	now := s.currentTime()

	var errs []error
	hasDue, err := q.HasDueDeletionJobs(ctx, timestamptz(now))
	if err != nil {
		errs = append(errs, fmt.Errorf("maintenance: check due deletion jobs: %w", err))
	} else if hasDue {
		s.wake()
	}

	due := s.claimDue(now)
	errs = append(errs, s.runSweeps(ctx, q, now, due)...)
	return errors.Join(errs...)
}

// OnActivity runs opportunistically after the notification worker drains
// (the DB is already awake). It only runs interval sweeps that are due; it
// intentionally does not check or wake for deletion jobs because it is called
// by the worker itself after draining, where a due job could only mean a
// failed drain that should not re-wake in a tight loop. Sweep errors are
// swallowed safely; the timestamps still advance so failed sweeps are not
// retried on every wake.
func (s *Sweeper) OnActivity(ctx context.Context, q *store.Queries) {
	if s == nil || q == nil {
		return
	}
	if ctx == nil {
		ctx = context.Background()
	}
	now := s.currentTime()
	due := s.claimDue(now)
	_ = s.runSweeps(ctx, q, now, due)
}

type dueSweeps struct {
	idCleanup      bool
	changeLogPrune bool
	inviteCleanup  bool
}

// claimDue atomically decides which sweeps are due and records the attempt
// timestamp before any SQL runs. Recording the attempt up front means
// concurrent callers never duplicate a sweep and a failing sweep waits for its
// next interval instead of retrying on every request.
func (s *Sweeper) claimDue(now time.Time) dueSweeps {
	s.mu.Lock()
	defer s.mu.Unlock()

	due := dueSweeps{
		idCleanup:      dueAt(now, s.lastIDCleanup, idCleanupInterval),
		changeLogPrune: dueAt(now, s.lastChangeLogPrune, changeLogPruneInterval),
		inviteCleanup:  dueAt(now, s.lastInviteCleanup, inviteCleanupInterval),
	}
	if due.idCleanup {
		s.lastIDCleanup = now
	}
	if due.changeLogPrune {
		s.lastChangeLogPrune = now
	}
	if due.inviteCleanup {
		s.lastInviteCleanup = now
	}
	return due
}

func dueAt(now, last time.Time, interval time.Duration) bool {
	if last.IsZero() {
		return true
	}
	return !now.Before(last.Add(interval))
}

func (s *Sweeper) runSweeps(ctx context.Context, q *store.Queries, now time.Time, due dueSweeps) []error {
	var errs []error
	if due.idCleanup {
		if _, err := q.DeleteExpiredIdempotencyKeys(ctx, timestamptz(now)); err != nil {
			errs = append(errs, fmt.Errorf("maintenance: delete expired idempotency keys: %w", err))
		}
	}
	if due.changeLogPrune {
		cutoff := now.Add(-time.Duration(s.retentionDays) * 24 * time.Hour)
		if _, err := q.PruneChangeLog(ctx, timestamptz(cutoff)); err != nil {
			errs = append(errs, fmt.Errorf("maintenance: prune change log: %w", err))
		}
	}
	if due.inviteCleanup {
		if _, err := q.DeleteExpiredInvites(ctx, timestamptz(now)); err != nil {
			errs = append(errs, fmt.Errorf("maintenance: delete expired invites: %w", err))
		}
	}
	return errs
}

func (s *Sweeper) currentTime() time.Time {
	if s.now == nil {
		return time.Now()
	}
	return s.now()
}

func (s *Sweeper) wake() {
	if s.wakeWorker != nil {
		s.wakeWorker()
	}
}

func timestamptz(t time.Time) pgtype.Timestamptz {
	return pgtype.Timestamptz{Time: t.UTC(), Valid: true}
}
