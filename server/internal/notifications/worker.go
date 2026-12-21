// Package notifications owns the notification outbox worker, recipient
// resolution, message templates, FCM push sender and account-deletion jobs.
//
// The worker is notification-driven: it performs no periodic polling and no
// SQL while idle. Wakes come from pg_notify on the dedicated teilo_jobs LISTEN
// channel, in-process Notify calls after committed mutations, and
// WakeFromRequest from HTTP middleware (which also lazily re-arms the listener
// after Neon drops a LISTEN session).
package notifications

import (
	"context"
	"errors"
	"log/slog"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

const (
	jobsChannel = "teilo_jobs"

	outboxBatchSize   = 50
	deletionBatchSize = 50
	maxOutboxAttempts = 5

	// defaultSendTimeout bounds each FCM send attempt, including any internal
	// SDK retries, by cancelling the request context. It keeps a stalled push
	// provider from blocking the worker and holding claimed outbox row locks.
	defaultSendTimeout = 10 * time.Second

	baseRetryDelay = 30 * time.Second
	maxRetryDelay  = time.Hour

	lastErrorPushDisabled      = "push_disabled"
	lastErrorPushFailed        = "push_failed"
	lastErrorInvalidPayload    = "invalid_payload"
	lastErrorAdminUnavailable  = "admin_unavailable"
	lastErrorAdminStatusPrefix = "admin_status_"

	workerJobOutbox   = "notification_outbox"
	workerJobDeletion = "deletion"
)

// Worker drains the notification outbox and due account-deletion jobs whenever
// it is woken. It never starts a timer, ticker or background reconnect loop.
type Worker struct {
	cfg         config.Config
	pool        *pgxpool.Pool
	sender      PushSender
	admin       *auth.AdminClient
	telemetry   *obs.Telemetry
	now         func() time.Time
	sendTimeout time.Duration

	wake         chan struct{}
	stop         chan struct{}
	stopOnce     sync.Once
	jobsListener *syncpkg.Listener

	mu         sync.Mutex
	stopped    bool
	runCancel  context.CancelFunc
	done       chan struct{}
	onActivity func(context.Context, *store.Queries)
}

// NewWorker constructs a notification worker. A nil sender means push is
// disabled (outbox rows are marked processed with last_error='push_disabled');
// a nil clock defaults to time.Now. The jobs LISTEN connection starts when Run
// is called and re-arms lazily via WakeFromRequest.
func NewWorker(cfg config.Config, pool *pgxpool.Pool, sender PushSender, admin *auth.AdminClient, telemetry *obs.Telemetry, clock func() time.Time) *Worker {
	if clock == nil {
		clock = time.Now
	}
	w := &Worker{
		cfg:         cfg,
		pool:        pool,
		sender:      sender,
		admin:       admin,
		telemetry:   telemetry,
		now:         clock,
		sendTimeout: defaultSendTimeout,
		wake:        make(chan struct{}, 1),
		stop:        make(chan struct{}),
	}
	w.jobsListener = syncpkg.NewListener(strings.TrimSpace(cfg.DatabaseURL), jobsChannel, w.handleJobsNotify, telemetry, nil)
	return w
}

// SetOnActivity registers a hook invoked with the DB queries after a drain
// completes (DB already awake). Task 20 wires this to the maintenance sweeper.
func (w *Worker) SetOnActivity(fn func(context.Context, *store.Queries)) {
	if w == nil {
		return
	}
	w.mu.Lock()
	w.onActivity = fn
	w.mu.Unlock()
}

// Notify wakes the worker without blocking. Multiple notifications while one
// is already queued coalesce into a single wake.
func (w *Worker) Notify() {
	if w == nil {
		return
	}
	select {
	case w.wake <- struct{}{}:
	default:
	}
}

func (w *Worker) handleJobsNotify(string) {
	w.Notify()
}

// WakeFromRequest lazily re-arms the jobs listener (at most one bounded
// connect attempt when disconnected) and notifies the worker. It is the
// middleware callback used after each HTTP request.
func (w *Worker) WakeFromRequest(ctx context.Context) {
	if w == nil {
		return
	}
	w.mu.Lock()
	listener := w.jobsListener
	stopped := w.stopped
	w.mu.Unlock()
	if stopped {
		return
	}
	if listener != nil {
		if ctx == nil {
			ctx = context.Background()
		}
		listener.Ensure(ctx)
	}
	w.Notify()
}

// Run starts the dedicated jobs LISTEN connection and serves wakes until ctx
// is cancelled or Stop is called. Drain errors are logged with safe codes and
// never terminate Run; the next wake retries. Run never polls while idle.
func (w *Worker) Run(ctx context.Context) {
	if w == nil {
		return
	}
	if ctx == nil {
		ctx = context.Background()
	}
	runCtx, cancel := context.WithCancel(ctx)

	w.mu.Lock()
	if w.stopped {
		w.mu.Unlock()
		cancel()
		return
	}
	done := make(chan struct{})
	w.done = done
	w.runCancel = cancel
	listener := w.jobsListener
	w.mu.Unlock()

	defer func() {
		if listener != nil {
			listener.Stop()
		}
		w.mu.Lock()
		if w.done == done {
			w.done = nil
		}
		w.runCancel = nil
		close(done)
		w.mu.Unlock()
	}()

	if listener != nil {
		listener.Start(runCtx)
	}

	for {
		select {
		case <-runCtx.Done():
			return
		case <-w.stop:
			return
		case <-w.wake:
			w.drain(runCtx)
		}
	}
}

// Stop stops the worker loop and its jobs listener, waiting for Run to return.
// It is safe to call multiple times and safe when Run was never started.
func (w *Worker) Stop() {
	if w == nil {
		return
	}
	w.stopOnce.Do(func() { close(w.stop) })
	w.mu.Lock()
	w.stopped = true
	done := w.done
	cancel := w.runCancel
	listener := w.jobsListener
	w.mu.Unlock()

	if cancel != nil {
		cancel()
	}
	if listener != nil {
		listener.Stop()
	}
	if done != nil {
		<-done
	}
}

// drain processes due work until both queues are empty (or an error/cancel
// stops the current pass). One transaction wraps each claimed batch.
func (w *Worker) drain(ctx context.Context) {
	if w == nil || w.pool == nil {
		return
	}
	if ctx == nil {
		ctx = context.Background()
	}
	if ctx.Err() != nil {
		return
	}

	for ctx.Err() == nil {
		count, err := w.drainOutboxBatch(ctx)
		if err != nil {
			if ctx.Err() == nil {
				w.recordOutboxDrainFailure(ctx)
			}
			break
		}
		if count == 0 {
			break
		}
	}
	for ctx.Err() == nil {
		count, err := w.drainDeletionBatch(ctx)
		if err != nil {
			if ctx.Err() == nil {
				w.recordDeletionDrainFailure(ctx)
			}
			break
		}
		if count == 0 {
			break
		}
	}

	if ctx.Err() != nil {
		return
	}
	w.mu.Lock()
	hook := w.onActivity
	w.mu.Unlock()
	if hook != nil {
		hook(ctx, store.New(w.pool))
	}
}

func (w *Worker) drainOutboxBatch(ctx context.Context) (claimed int, err error) {
	ctx, finish := startWorkerSpan(ctx, workerJobOutbox)
	defer func() { finish(err) }()
	now := w.nowTime()
	err = store.WithTx(ctx, w.pool, func(tx pgx.Tx, q *store.Queries) error {
		rows, err := q.ClaimNotificationOutbox(ctx, store.ClaimNotificationOutboxParams{
			Now:       timestamptz(now),
			BatchSize: outboxBatchSize,
		})
		if err != nil {
			return err
		}
		claimed = len(rows)
		w.observeOutboxAge(now, rows)
		for _, row := range rows {
			if err := ctx.Err(); err != nil {
				return err
			}
			if err := w.processOutboxRow(ctx, q, row, now); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return 0, err
	}
	return claimed, nil
}

func startWorkerSpan(ctx context.Context, job string) (context.Context, func(error)) {
	if ctx == nil {
		ctx = context.Background()
	}
	start := time.Now()
	tracer := otel.Tracer("github.com/adhupraba/teilo/server/internal/notifications")
	ctx, span := tracer.Start(ctx, "worker "+job, trace.WithSpanKind(trace.SpanKindConsumer))
	setWorkerSpanAttr(span, "worker_job", job)
	finish := func(err error) {
		if err != nil {
			span.SetStatus(codes.Error, "")
		}
		setWorkerSpanAttr(span, "duration_ms", strconv.FormatInt(time.Since(start).Milliseconds(), 10))
		span.End()
	}
	return ctx, finish
}

func setWorkerSpanAttr(span trace.Span, key, value string) {
	if attr, ok := obs.SpanAttr(key, value); ok {
		span.SetAttributes(attr)
	}
}

func sendTraced(ctx context.Context, sender PushSender, attempt int, token string, msg Message) (PushResult, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	tracer := otel.Tracer("github.com/adhupraba/teilo/server/internal/notifications")
	ctx, span := tracer.Start(ctx, "fcm.send", trace.WithSpanKind(trace.SpanKindClient))
	defer span.End()
	setWorkerSpanAttr(span, "provider", "fcm")
	setWorkerSpanAttr(span, "worker_job", workerJobOutbox)
	if attempt < 0 {
		attempt = 0
	}
	setWorkerSpanAttr(span, "attempt", strconv.Itoa(attempt))
	result, err := sender.Send(ctx, token, msg)
	if err != nil {
		span.SetStatus(codes.Error, "")
	}
	return result, err
}

func (w *Worker) sendMessage(ctx context.Context, attempt int, token string, msg Message) (PushResult, error) {
	timeout := w.sendTimeout
	if timeout <= 0 {
		timeout = defaultSendTimeout
	}
	sendCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	return sendTraced(sendCtx, w.sender, attempt, token, msg)
}

func (w *Worker) observeOutboxAge(now time.Time, rows []store.NotificationOutbox) {
	if w.telemetry == nil || w.telemetry.Metrics == nil {
		return
	}
	if len(rows) == 0 {
		w.telemetry.Metrics.SetOutboxAge(0)
		return
	}
	oldest := rows[0].CreatedAt
	for _, row := range rows[1:] {
		if !row.CreatedAt.Valid {
			continue
		}
		if !oldest.Valid || row.CreatedAt.Time.Before(oldest.Time) {
			oldest = row.CreatedAt
		}
	}
	if !oldest.Valid {
		w.telemetry.Metrics.SetOutboxAge(0)
		return
	}
	age := now.Sub(oldest.Time)
	if age < 0 {
		age = 0
	}
	w.telemetry.Metrics.SetOutboxAge(age)
}

type rowOutcome struct {
	success bool
	code    string
	err     error
}

func (w *Worker) processOutboxRow(ctx context.Context, q *store.Queries, row store.NotificationOutbox, now time.Time) error {
	if w.sender == nil {
		code := lastErrorPushDisabled
		return q.MarkOutboxProcessed(ctx, store.MarkOutboxProcessedParams{
			ProcessedAt: timestamptz(now),
			LastError:   &code,
			ID:          row.ID,
		})
	}

	outcome := w.deliverOutboxRow(ctx, q, row)
	if outcome.err != nil {
		return outcome.err
	}
	if outcome.success {
		return q.MarkOutboxProcessed(ctx, store.MarkOutboxProcessedParams{
			ProcessedAt: timestamptz(now),
			ID:          row.ID,
		})
	}

	newAttempts := row.Attempts + 1
	code := outcome.code
	if code == "" {
		code = lastErrorPushFailed
	}
	params := store.MarkOutboxFailedParams{
		LastError:   &code,
		AvailableAt: timestamptz(now.Add(retryBackoff(newAttempts))),
		ID:          row.ID,
	}
	if newAttempts >= maxOutboxAttempts {
		params.ProcessedAt = timestamptz(now)
	}
	if err := q.MarkOutboxFailed(ctx, params); err != nil {
		return err
	}
	w.recordOutboxRowFailure(ctx)
	return nil
}

func (w *Worker) deliverOutboxRow(ctx context.Context, q *store.Queries, row store.NotificationOutbox) rowOutcome {
	parsed, err := parseOutboxPayload(row.Payload)
	if err != nil {
		return rowOutcome{code: lastErrorInvalidPayload}
	}

	actorID := row.ActorID
	if row.Type == "member_joined" && parsed.UserID != uuid.Nil {
		actorID = parsed.UserID
	}

	actorName, err := q.GetNotificationActorName(ctx, actorID)
	if err != nil {
		return rowOutcome{err: err}
	}
	group, err := q.GetGroup(ctx, row.GroupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return rowOutcome{code: lastErrorInvalidPayload}
		}
		return rowOutcome{err: err}
	}

	// Validate the payload and type even when there are no recipients.
	if _, err := BuildMessage(row.Type, row.Payload, actorID, actorName, group.Name, "en"); err != nil {
		return rowOutcome{code: lastErrorInvalidPayload}
	}

	recipients, err := resolveRecipients(ctx, q, row.GroupID, row.Type, actorID)
	if err != nil {
		return rowOutcome{err: err}
	}
	if len(recipients) == 0 {
		return rowOutcome{success: true}
	}

	failures := false
	for _, rec := range recipients {
		if err := ctx.Err(); err != nil {
			return rowOutcome{err: err}
		}
		msg, err := BuildMessage(row.Type, row.Payload, actorID, actorName, group.Name, rec.Locale)
		if err != nil {
			return rowOutcome{code: lastErrorInvalidPayload}
		}
		result, sendErr := w.sendMessage(ctx, int(row.Attempts)+1, rec.PushToken, msg)
		if result.Unregistered {
			if err := q.DeleteDeviceByID(ctx, rec.DeviceID); err != nil {
				return rowOutcome{err: err}
			}
			continue
		}
		if sendErr != nil {
			failures = true
		}
	}
	if failures {
		return rowOutcome{code: lastErrorPushFailed}
	}
	return rowOutcome{success: true}
}

func (w *Worker) drainDeletionBatch(ctx context.Context) (claimed int, err error) {
	ctx, finish := startWorkerSpan(ctx, workerJobDeletion)
	defer func() { finish(err) }()
	now := w.nowTime()
	err = store.WithTx(ctx, w.pool, func(tx pgx.Tx, q *store.Queries) error {
		jobs, err := q.ClaimDeletionJobs(ctx, store.ClaimDeletionJobsParams{
			Now:       timestamptz(now),
			BatchSize: deletionBatchSize,
		})
		if err != nil {
			return err
		}
		claimed = len(jobs)
		for _, job := range jobs {
			if err := ctx.Err(); err != nil {
				return err
			}
			if err := w.processDeletionJob(ctx, q, job, now); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return 0, err
	}
	return claimed, nil
}

func (w *Worker) processDeletionJob(ctx context.Context, q *store.Queries, job store.AccountDeletionJob, now time.Time) error {
	var deleteErr error
	if w.admin == nil {
		deleteErr = errors.New("notifications: admin client unavailable")
	} else {
		deleteErr = w.admin.DeleteUser(ctx, job.UserID)
	}
	if deleteErr == nil {
		return q.CompleteDeletionJob(ctx, store.CompleteDeletionJobParams{
			CompletedAt: timestamptz(now),
			UserID:      job.UserID,
		})
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}

	code := lastErrorAdminUnavailable
	if w.admin != nil {
		code = classifyDeletionError(deleteErr)
	}
	newAttempts := job.Attempts + 1
	if err := q.FailDeletionJob(ctx, store.FailDeletionJobParams{
		LastError:   &code,
		AvailableAt: timestamptz(now.Add(retryBackoff(newAttempts))),
		UserID:      job.UserID,
	}); err != nil {
		return err
	}
	w.recordDeletionRowFailure(ctx)
	return nil
}

func classifyDeletionError(err error) string {
	var httpErr *auth.AdminHTTPError
	if errors.As(err, &httpErr) {
		if httpErr.Status >= 100 && httpErr.Status <= 599 {
			return lastErrorAdminStatusPrefix + strconv.Itoa(httpErr.Status)
		}
	}
	return lastErrorAdminUnavailable
}

func retryBackoff(attempts int32) time.Duration {
	if attempts < 1 {
		attempts = 1
	}
	if attempts >= 11 {
		return maxRetryDelay
	}
	delay := baseRetryDelay * time.Duration(1<<uint(attempts))
	if delay > maxRetryDelay {
		return maxRetryDelay
	}
	return delay
}

func (w *Worker) nowTime() time.Time {
	if w == nil || w.now == nil {
		return time.Now().UTC()
	}
	return w.now().UTC()
}

func timestamptz(t time.Time) pgtype.Timestamptz {
	return pgtype.Timestamptz{Time: t.UTC(), Valid: true}
}

func (w *Worker) recordOutboxRowFailure(ctx context.Context) {
	if w.telemetry != nil && w.telemetry.Metrics != nil {
		w.telemetry.Metrics.IncOutboxFailure()
	}
	w.logEvent(ctx, slog.LevelWarn, "notification_outbox_row_failed", workerJobOutbox, "internal_error")
}

func (w *Worker) recordOutboxDrainFailure(ctx context.Context) {
	if w.telemetry != nil && w.telemetry.Metrics != nil {
		w.telemetry.Metrics.IncOutboxFailure()
	}
	w.logEvent(ctx, slog.LevelError, "notification_outbox_drain_failed", workerJobOutbox, "internal_error")
}

func (w *Worker) recordDeletionRowFailure(ctx context.Context) {
	w.logEvent(ctx, slog.LevelWarn, "deletion_job_failed", workerJobDeletion, "internal_error")
}

func (w *Worker) recordDeletionDrainFailure(ctx context.Context) {
	w.logEvent(ctx, slog.LevelError, "deletion_jobs_drain_failed", workerJobDeletion, "internal_error")
}

func (w *Worker) logEvent(ctx context.Context, level slog.Level, msg, job, code string) {
	if w == nil || w.telemetry == nil || w.telemetry.Logger == nil {
		return
	}
	attrFn := w.telemetry.Attr
	if attrFn == nil {
		attrFn = obs.Attr
	}
	attrs := []slog.Attr{attrFn("worker_job", job)}
	if code != "" {
		attrs = append(attrs, attrFn("error_code", code))
	}
	if ctx == nil {
		ctx = context.Background()
	}
	w.telemetry.Logger.LogAttrs(ctx, level, msg, attrs...)
}
