package maintenance

import (
	"context"
	"errors"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

var baseTime = time.Date(2030, 1, 2, 3, 4, 5, 0, time.UTC)

type fakeClock struct {
	mu  sync.Mutex
	now time.Time
}

func newFakeClock(t time.Time) *fakeClock {
	return &fakeClock{now: t}
}

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *fakeClock) Set(t time.Time) {
	c.mu.Lock()
	c.now = t
	c.mu.Unlock()
}

func (c *fakeClock) Advance(d time.Duration) {
	c.mu.Lock()
	c.now = c.now.Add(d)
	c.mu.Unlock()
}

type queryCounter struct {
	n atomic.Int64
}

func (q *queryCounter) TraceQueryStart(ctx context.Context, _ *pgx.Conn, _ pgx.TraceQueryStartData) context.Context {
	q.n.Add(1)
	return ctx
}

func (q *queryCounter) TraceQueryEnd(context.Context, *pgx.Conn, pgx.TraceQueryEndData) {}

func (q *queryCounter) Count() int64 { return q.n.Load() }
func (q *queryCounter) Reset()       { q.n.Store(0) }

func newTracedPool(t *testing.T) (*pgxpool.Pool, *queryCounter) {
	t.Helper()
	base := testdb.NewPool(t)
	counter := &queryCounter{}
	cfg := base.Config().Copy()
	cfg.ConnConfig.Tracer = counter
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		t.Fatalf("create traced pool: %v", err)
	}
	t.Cleanup(pool.Close)
	return pool, counter
}

func mustExec(t *testing.T, pool *pgxpool.Pool, query string, args ...any) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), query, args...); err != nil {
		t.Fatalf("exec %q: %v", query, err)
	}
}

func seedProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, displayName string) {
	t.Helper()
	mustExec(t, pool,
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 0, 'en')`,
		id, strings.ToLower(displayName)+"@example.com", displayName)
}

func seedGroup(t *testing.T, pool *pgxpool.Pool, groupID, ownerID uuid.UUID) {
	t.Helper()
	mustExec(t, pool,
		`INSERT INTO groups (id, name, currency, icon, color, created_by) VALUES ($1, 'Trip', 'EUR', 'plane', 0, $2)`,
		groupID, ownerID)
}

func seedActiveMember(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID) {
	t.Helper()
	mustExec(t, pool,
		`INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`,
		groupID, userID)
}

func insertIdempotencyKey(t *testing.T, pool *pgxpool.Pool, userID uuid.UUID, key string, expiresAt time.Time) {
	t.Helper()
	mustExec(t, pool,
		`INSERT INTO idempotency_keys (user_id, key, method, path, expires_at) VALUES ($1, $2, 'POST', '/v1/groups', $3)`,
		userID, key, expiresAt)
}

func insertInvite(t *testing.T, pool *pgxpool.Pool, groupID, creatorID uuid.UUID, expiresAt time.Time, revokedAt *time.Time) uuid.UUID {
	t.Helper()
	id := uuid.New()
	mustExec(t, pool,
		`INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses, revoked_at)
		 VALUES ($1, $2, $3, $4, $5, 1, $6)`,
		id, groupID, id[:], creatorID, expiresAt, revokedAt)
	return id
}

func insertChangeLog(t *testing.T, pool *pgxpool.Pool, groupID, entityID, actorID uuid.UUID, createdAt time.Time) int64 {
	t.Helper()
	var seq int64
	err := pool.QueryRow(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id, created_at)
		 VALUES ($1, 'expense', $2, 'delete', 1, $3, $4)
		 RETURNING seq`,
		groupID, entityID, actorID, createdAt).Scan(&seq)
	if err != nil {
		t.Fatalf("insert change_log: %v", err)
	}
	return seq
}

func TestIdempotencyCleanupDeletesExpiredAndKeepsFresh(t *testing.T) {
	pool, _ := newTracedPool(t)
	ctx := context.Background()
	clock := newFakeClock(baseTime)
	userID := uuid.New()
	seedProfile(t, pool, userID, "Alice")

	insertIdempotencyKey(t, pool, userID, "expired", baseTime.Add(-time.Second))
	insertIdempotencyKey(t, pool, userID, "expired-long", baseTime.Add(-48*time.Hour))
	insertIdempotencyKey(t, pool, userID, "fresh", baseTime.Add(24*time.Hour))

	sw := New(clock.Now, 30, nil)
	if err := sw.OnRequest(ctx, store.New(pool)); err != nil {
		t.Fatalf("OnRequest: %v", err)
	}

	rows, err := pool.Query(ctx, `SELECT key FROM idempotency_keys ORDER BY key`)
	if err != nil {
		t.Fatalf("query idempotency keys: %v", err)
	}
	defer rows.Close()
	var remaining []string
	for rows.Next() {
		var key string
		if err := rows.Scan(&key); err != nil {
			t.Fatalf("scan idempotency key: %v", err)
		}
		remaining = append(remaining, key)
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate idempotency keys: %v", err)
	}
	if len(remaining) != 1 || remaining[0] != "fresh" {
		t.Fatalf("remaining idempotency keys = %v, want [fresh]", remaining)
	}
}

func TestChangeLogPruneAdvancesWatermarkToMaxRemovedSeq(t *testing.T) {
	pool, _ := newTracedPool(t)
	ctx := context.Background()
	clock := newFakeClock(baseTime)
	userID := uuid.New()
	groupID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	seedGroup(t, pool, groupID, userID)
	seedActiveMember(t, pool, groupID, userID)

	oldAt := baseTime.Add(-60 * 24 * time.Hour)
	freshAt := baseTime.Add(-1 * 24 * time.Hour)
	seq1 := insertChangeLog(t, pool, groupID, uuid.New(), userID, oldAt)
	insertChangeLog(t, pool, groupID, uuid.New(), userID, freshAt) // seq2 stays
	seq3 := insertChangeLog(t, pool, groupID, uuid.New(), userID, oldAt)
	seq4 := insertChangeLog(t, pool, groupID, uuid.New(), userID, freshAt) // seq4 stays
	if seq1 >= seq3 || seq3 >= seq4 {
		t.Fatalf("test sequence ordering broken: %d %d %d", seq1, seq3, seq4)
	}

	sw := New(clock.Now, 30, nil)
	if err := sw.OnRequest(ctx, store.New(pool)); err != nil {
		t.Fatalf("OnRequest: %v", err)
	}

	rows, err := pool.Query(ctx, `SELECT seq FROM change_log ORDER BY seq`)
	if err != nil {
		t.Fatalf("query change_log: %v", err)
	}
	defer rows.Close()
	var remaining []int64
	for rows.Next() {
		var seq int64
		if err := rows.Scan(&seq); err != nil {
			t.Fatalf("scan seq: %v", err)
		}
		remaining = append(remaining, seq)
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate change_log: %v", err)
	}
	if len(remaining) != 2 || remaining[0] != seq1+1 || remaining[1] != seq4 {
		t.Fatalf("remaining change_log seqs = %v, want [%d %d]", remaining, seq1+1, seq4)
	}

	var prunedBefore int64
	var prunedAtSet bool
	if err := pool.QueryRow(ctx, `SELECT pruned_before_seq, pruned_at IS NOT NULL FROM sync_meta WHERE id = true`).
		Scan(&prunedBefore, &prunedAtSet); err != nil {
		t.Fatalf("query sync_meta: %v", err)
	}
	if prunedBefore != seq3 {
		t.Fatalf("pruned_before_seq = %d, want max removed seq %d (not max existing %d)", prunedBefore, seq3, seq4)
	}
	if !prunedAtSet {
		t.Fatal("sync_meta.pruned_at is NULL, want set after prune")
	}

	// A cursor older than the retained watermark now receives 410 cursor_expired.
	_, err = syncpkg.Pull(ctx, store.New(pool), userID, 0, 100)
	var appErr *apperr.Error
	if !errors.As(err, &appErr) {
		t.Fatalf("Pull old cursor error = %T %v, want *apperr.Error", err, err)
	}
	if appErr.Code != "cursor_expired" || appErr.Status != 410 {
		t.Fatalf("Pull old cursor error = %s/%d, want cursor_expired/410", appErr.Code, appErr.Status)
	}
	_, err = syncpkg.Pull(ctx, store.New(pool), userID, prunedBefore-1, 100)
	if !errors.As(err, &appErr) || appErr.Code != "cursor_expired" || appErr.Status != 410 {
		t.Fatalf("Pull cursor prunedBefore-1 error = %v, want cursor_expired/410", err)
	}
	res, err := syncpkg.Pull(ctx, store.New(pool), userID, prunedBefore, 100)
	if err != nil {
		t.Fatalf("Pull at pruned_before_seq: %v", err)
	}
	if len(res.Changes) != 1 || res.Changes[0].Seq != seq4 || res.Cursor != seq4 {
		t.Fatalf("Pull at pruned_before_seq = %+v, want only seq %d", res, seq4)
	}
}

func TestActivityRowsAreNeverPruned(t *testing.T) {
	pool, _ := newTracedPool(t)
	ctx := context.Background()
	clock := newFakeClock(baseTime)
	userID := uuid.New()
	groupID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	seedGroup(t, pool, groupID, userID)

	activityID := uuid.New()
	mustExec(t, pool,
		`INSERT INTO activity (id, group_id, type, actor_id, payload, created_at)
		 VALUES ($1, $2, 'group_created', $3, '{}'::jsonb, $4)`,
		activityID, groupID, userID, baseTime.Add(-500*24*time.Hour))
	insertChangeLog(t, pool, groupID, uuid.New(), userID, baseTime.Add(-500*24*time.Hour))

	sw := New(clock.Now, 1, nil)
	if err := sw.OnRequest(ctx, store.New(pool)); err != nil {
		t.Fatalf("OnRequest: %v", err)
	}

	var activityCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM activity WHERE id = $1`, activityID).Scan(&activityCount); err != nil {
		t.Fatalf("count activity: %v", err)
	}
	if activityCount != 1 {
		t.Fatalf("old activity rows remaining = %d, want 1 (activity is never pruned)", activityCount)
	}
	var changeCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM change_log`).Scan(&changeCount); err != nil {
		t.Fatalf("count change_log: %v", err)
	}
	if changeCount != 0 {
		t.Fatalf("old change_log rows remaining = %d, want 0", changeCount)
	}
}

func TestInviteCleanupDeletesOnlyRowsOlderThan24HoursPastExpiryOrRevocation(t *testing.T) {
	pool, _ := newTracedPool(t)
	ctx := context.Background()
	clock := newFakeClock(baseTime)
	userID := uuid.New()
	groupID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	seedGroup(t, pool, groupID, userID)

	revokedOld := baseTime.Add(-25 * time.Hour)
	revokedRecent := baseTime.Add(-time.Hour)
	revokedBoundary := baseTime.Add(-24 * time.Hour)
	future := baseTime.Add(24 * time.Hour)

	type inviteCase struct {
		name      string
		expiresAt time.Time
		revokedAt *time.Time
		keep      bool
	}
	cases := []inviteCase{
		{name: "expired-old", expiresAt: baseTime.Add(-25 * time.Hour), keep: false},
		{name: "expired-recent", expiresAt: baseTime.Add(-time.Hour), keep: true},
		{name: "expired-boundary", expiresAt: baseTime.Add(-24 * time.Hour), keep: true},
		{name: "revoked-old", expiresAt: future, revokedAt: &revokedOld, keep: false},
		{name: "revoked-recent", expiresAt: future, revokedAt: &revokedRecent, keep: true},
		{name: "revoked-boundary", expiresAt: future, revokedAt: &revokedBoundary, keep: true},
		{name: "active", expiresAt: future, keep: true},
	}
	wantKept := map[uuid.UUID]bool{}
	keptNames := map[string]bool{}
	for _, tc := range cases {
		id := insertInvite(t, pool, groupID, userID, tc.expiresAt, tc.revokedAt)
		if tc.keep {
			wantKept[id] = true
			keptNames[tc.name] = true
		}
	}

	sw := New(clock.Now, 30, nil)
	if err := sw.OnRequest(ctx, store.New(pool)); err != nil {
		t.Fatalf("OnRequest: %v", err)
	}

	rows, err := pool.Query(ctx, `SELECT id FROM group_invites`)
	if err != nil {
		t.Fatalf("query invites: %v", err)
	}
	defer rows.Close()
	gotKept := map[uuid.UUID]bool{}
	for rows.Next() {
		var id uuid.UUID
		if err := rows.Scan(&id); err != nil {
			t.Fatalf("scan invite id: %v", err)
		}
		gotKept[id] = true
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate invites: %v", err)
	}
	if len(gotKept) != len(wantKept) {
		t.Fatalf("remaining invites = %d, want %d (%v)", len(gotKept), len(wantKept), keptNames)
	}
	for id := range wantKept {
		if !gotKept[id] {
			t.Fatalf("expected invite to be kept but it was deleted; kept=%v", keptNames)
		}
	}
}

func TestIdleSweeperIssuesNoSQL(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	clock := newFakeClock(baseTime)
	var wakes atomic.Int64
	sw := New(clock.Now, 30, func() { wakes.Add(1) })
	counter.Reset()

	for i := 0; i < 4; i++ {
		clock.Advance(24 * time.Hour)
	}
	time.Sleep(50 * time.Millisecond)

	if got := counter.Count(); got != 0 {
		t.Fatalf("SQL queries while idle = %d, want 0", got)
	}
	if got := wakes.Load(); got != 0 {
		t.Fatalf("worker wakes while idle = %d, want 0", got)
	}
	if sw == nil {
		t.Fatal("New returned nil sweeper")
	}
}

func TestSweeperSpawnsNoGoroutinesOrTimers(t *testing.T) {
	runtime.GC()
	before := runtime.NumGoroutine()
	clock := newFakeClock(baseTime)
	sw := New(clock.Now, 30, func() { t.Error("unexpected wake while idle") })
	for i := 0; i < 10; i++ {
		clock.Advance(24 * time.Hour)
	}
	time.Sleep(20 * time.Millisecond)
	sw.OnActivity(context.Background(), nil)
	if err := sw.OnRequest(context.Background(), nil); err == nil {
		t.Fatal("OnRequest with nil queries returned nil error")
	}
	runtime.GC()
	after := runtime.NumGoroutine()
	if after > before {
		t.Fatalf("goroutines grew from %d to %d; sweeper must not spawn goroutines or timers", before, after)
	}
}

func TestOnRequestRunsDueSweepsAtExactIntervals(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	q := store.New(pool)
	var wakes atomic.Int64
	clock := newFakeClock(baseTime)
	sw := New(clock.Now, 30, func() { wakes.Add(1) })

	run := func(want int64, label string) {
		t.Helper()
		counter.Reset()
		if err := sw.OnRequest(ctx, q); err != nil {
			t.Fatalf("%s: OnRequest: %v", label, err)
		}
		if got := counter.Count(); got != want {
			t.Fatalf("%s: SQL query count = %d, want %d", label, got, want)
		}
	}

	// First request after start runs the due check plus all three sweeps.
	run(4, "initial")
	if wakes.Load() != 0 {
		t.Fatalf("initial wakes = %d, want 0", wakes.Load())
	}

	// One nanosecond before the hourly boundary: only the cheap due check.
	clock.Set(baseTime.Add(time.Hour - time.Nanosecond))
	run(1, "just before hourly")

	// Exactly at the hourly boundary: due check + idempotency cleanup.
	clock.Set(baseTime.Add(time.Hour))
	run(2, "exact hourly")

	// Same instant again: only the due check.
	run(1, "same instant after hourly")

	// Advance near the daily boundary. Hourly cleanup is due, daily is not.
	clock.Set(baseTime.Add(24*time.Hour - time.Nanosecond))
	run(2, "just before daily")

	// Exactly at the daily boundary: due check + change_log prune + invite cleanup.
	// The idempotency cleanup ran one nanosecond earlier, so it is not due.
	clock.Set(baseTime.Add(24 * time.Hour))
	run(3, "exact daily")

	run(1, "same instant after daily")
}

func TestOnActivityRunsOpportunisticSweepsOnlyWhenElapsed(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	q := store.New(pool)
	clock := newFakeClock(baseTime)
	sw := New(clock.Now, 30, func() { t.Error("OnActivity must not wake the worker") })

	run := func(want int64, label string) {
		t.Helper()
		counter.Reset()
		sw.OnActivity(ctx, q)
		if got := counter.Count(); got != want {
			t.Fatalf("%s: SQL query count = %d, want %d", label, got, want)
		}
	}

	// OnActivity has no every-call due-job query; initial call runs 3 sweeps.
	run(3, "initial activity")

	// No elapsed interval: zero SQL, even while the DB is awake.
	run(0, "same instant")

	clock.Set(baseTime.Add(time.Hour - time.Nanosecond))
	run(0, "just before hourly")

	clock.Set(baseTime.Add(time.Hour))
	run(1, "exact hourly")

	run(0, "same instant after hourly")

	// Fresh sweeper to isolate the exact 24h daily boundary.
	clock2 := newFakeClock(baseTime)
	sw2 := New(clock2.Now, 30, nil)
	counter.Reset()
	sw2.OnActivity(ctx, q)
	if got := counter.Count(); got != 3 {
		t.Fatalf("fresh OnActivity query count = %d, want 3", got)
	}
	clock2.Set(baseTime.Add(24*time.Hour - time.Nanosecond))
	counter.Reset()
	sw2.OnActivity(ctx, q)
	if got := counter.Count(); got != 1 {
		t.Fatalf("just before daily OnActivity query count = %d, want 1 (hourly only)", got)
	}
	clock2.Set(baseTime.Add(24 * time.Hour))
	counter.Reset()
	sw2.OnActivity(ctx, q)
	if got := counter.Count(); got != 2 {
		t.Fatalf("exact daily OnActivity query count = %d, want 2 (daily sweeps only)", got)
	}
}

func TestOnRequestWakesWorkerForDueDeletionJobsOnly(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	userID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	availableAt := baseTime.Add(10 * time.Minute)
	mustExec(t, pool,
		`INSERT INTO account_deletion_jobs (user_id, available_at) VALUES ($1, $2)`,
		userID, availableAt)

	var wakes atomic.Int64
	clock := newFakeClock(baseTime)
	sw := New(clock.Now, 30, func() { wakes.Add(1) })
	q := store.New(pool)

	call := func(at time.Time, wantWake int64, label string) {
		t.Helper()
		clock.Set(at)
		counter.Reset()
		if err := sw.OnRequest(ctx, q); err != nil {
			t.Fatalf("%s: OnRequest: %v", label, err)
		}
		if got := wakes.Load(); got != wantWake {
			t.Fatalf("%s: wakes = %d, want %d", label, got, wantWake)
		}
	}

	call(baseTime, 0, "before available_at")
	call(availableAt.Add(-time.Nanosecond), 0, "one ns before available_at")
	// Every request checks HasDueDeletionJobs; at available_at it wakes once.
	call(availableAt, 1, "at exact available_at")

	// Simulate a failed deletion retry moving available_at forward.
	clock.Set(availableAt)
	retryAt := availableAt.Add(10 * time.Minute)
	mustExec(t, pool, `UPDATE account_deletion_jobs SET available_at = $2 WHERE user_id = $1`, userID, retryAt)
	call(availableAt.Add(time.Minute), 1, "before retry available_at")
	call(retryAt, 2, "at retry available_at")

	// Completing the job stops future wakes.
	mustExec(t, pool, `UPDATE account_deletion_jobs SET completed_at = $2 WHERE user_id = $1`, userID, retryAt)
	call(retryAt, 2, "after completion")
}

func TestFirstRequestAfterRestartSweepsOnce(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	userID := uuid.New()
	groupID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	seedGroup(t, pool, groupID, userID)
	insertIdempotencyKey(t, pool, userID, "expired", baseTime.Add(-time.Hour))
	insertInvite(t, pool, groupID, userID, baseTime.Add(-48*time.Hour), nil)
	insertChangeLog(t, pool, groupID, uuid.New(), userID, baseTime.Add(-100*24*time.Hour))

	clock := newFakeClock(baseTime)
	q := store.New(pool)

	sw := New(clock.Now, 30, nil)
	counter.Reset()
	if err := sw.OnRequest(ctx, q); err != nil {
		t.Fatalf("first OnRequest: %v", err)
	}
	if got := counter.Count(); got != 4 {
		t.Fatalf("first request query count = %d, want 4 (due check + 3 sweeps)", got)
	}

	counter.Reset()
	if err := sw.OnRequest(ctx, q); err != nil {
		t.Fatalf("second OnRequest: %v", err)
	}
	if got := counter.Count(); got != 1 {
		t.Fatalf("second request query count = %d, want 1 (due check only)", got)
	}

	// A new Sweeper (process restart) starts with zero in-memory timestamps
	// and sweeps once on its first request even for the same clock instant.
	restarted := New(clock.Now, 30, nil)
	counter.Reset()
	if err := restarted.OnRequest(ctx, q); err != nil {
		t.Fatalf("restarted first OnRequest: %v", err)
	}
	if got := counter.Count(); got != 4 {
		t.Fatalf("restarted first request query count = %d, want 4", got)
	}
	counter.Reset()
	if err := restarted.OnRequest(ctx, q); err != nil {
		t.Fatalf("restarted second OnRequest: %v", err)
	}
	if got := counter.Count(); got != 1 {
		t.Fatalf("restarted second request query count = %d, want 1", got)
	}
}

func TestConcurrentOnRequestIsSafeAndDoesNotDuplicateSweeps(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	userID := uuid.New()
	seedProfile(t, pool, userID, "Alice")
	insertIdempotencyKey(t, pool, userID, "expired", baseTime.Add(-time.Hour))

	clock := newFakeClock(baseTime)
	var wakes atomic.Int64
	sw := New(clock.Now, 30, func() { wakes.Add(1) })
	q := store.New(pool)

	runConcurrent := func(n int, wantQueries int64, label string) {
		t.Helper()
		counter.Reset()
		start := make(chan struct{})
		errs := make(chan error, n)
		var wg sync.WaitGroup
		for i := 0; i < n; i++ {
			wg.Add(1)
			go func() {
				defer wg.Done()
				<-start
				errs <- sw.OnRequest(ctx, q)
			}()
		}
		close(start)
		wg.Wait()
		close(errs)
		for err := range errs {
			if err != nil {
				t.Fatalf("%s: concurrent OnRequest: %v", label, err)
			}
		}
		if got := counter.Count(); got != wantQueries {
			t.Fatalf("%s: query count = %d, want %d", label, got, wantQueries)
		}
	}

	// One goroutine claims all 3 due sweeps; all 16 issue the due-job check.
	runConcurrent(16, 16+3, "initial concurrent burst")
	if wakes.Load() != 0 {
		t.Fatalf("initial concurrent wakes = %d, want 0", wakes.Load())
	}
	var remaining int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM idempotency_keys`).Scan(&remaining); err != nil {
		t.Fatalf("count idempotency keys: %v", err)
	}
	if remaining != 0 {
		t.Fatalf("expired idempotency keys remaining = %d, want 0", remaining)
	}

	// At the exact hourly boundary only one goroutine claims the hourly sweep.
	clock.Set(baseTime.Add(time.Hour))
	runConcurrent(8, 8+1, "hourly concurrent burst")
}

func TestOnRequestErrorsJoinAndAttemptTimestampsAdvance(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "SELECT 1"); err != nil {
		t.Fatalf("warm pool: %v", err)
	}
	clock := newFakeClock(baseTime)
	sw := New(clock.Now, 30, nil)
	q := store.New(pool)

	canceled, cancel := context.WithCancel(ctx)
	cancel()
	err := sw.OnRequest(canceled, q)
	if err == nil {
		t.Fatal("OnRequest with canceled context returned nil error")
	}
	for _, want := range []string{
		"check due deletion jobs",
		"delete expired idempotency keys",
		"prune change log",
		"delete expired invites",
	} {
		if !strings.Contains(err.Error(), want) {
			t.Fatalf("OnRequest error %q missing %q; all failed steps should be joined", err.Error(), want)
		}
	}

	// Failed attempts still count as attempts so requests do not hammer the DB
	// retrying a failing interval sweep on every call.
	clock.Set(baseTime.Add(30 * time.Minute))
	counter.Reset()
	if err := sw.OnRequest(ctx, q); err != nil {
		t.Fatalf("OnRequest after failed attempt: %v", err)
	}
	if got := counter.Count(); got != 1 {
		t.Fatalf("query count after failed attempt = %d, want 1 (due check only)", got)
	}

	// OnActivity swallows sweep errors safely and also advances attempt stamps.
	clock2 := newFakeClock(baseTime)
	sw2 := New(clock2.Now, 30, nil)
	sw2.OnActivity(canceled, q)
	clock2.Set(baseTime.Add(30 * time.Minute))
	counter.Reset()
	sw2.OnActivity(ctx, q)
	if got := counter.Count(); got != 0 {
		t.Fatalf("OnActivity query count after failed attempt = %d, want 0", got)
	}

	var nilSweeper *Sweeper
	if err := nilSweeper.OnRequest(ctx, q); err != nil {
		t.Fatalf("nil receiver OnRequest error = %v, want nil", err)
	}
	nilSweeper.OnActivity(ctx, q)
	sw.OnActivity(ctx, nil)
}

func TestSweeperDefaultsAndNilPaths(t *testing.T) {
	var nilCtx context.Context
	s := New(nil, 0, nil)
	if s.currentTime().IsZero() {
		t.Fatal("New(nil, 0, nil).currentTime() is zero")
	}
	if s.retentionDays != defaultRetentionDays {
		t.Fatalf("retentionDays = %d, want %d", s.retentionDays, defaultRetentionDays)
	}
	(&Sweeper{}).currentTime()

	var nilSweeper *Sweeper
	if err := nilSweeper.OnRequest(context.Background(), nil); err != nil {
		t.Fatalf("nil Sweeper.OnRequest() error = %v", err)
	}
	nilSweeper.OnActivity(context.Background(), nil)
	if err := s.OnRequest(context.Background(), nil); err == nil {
		t.Fatal("OnRequest(nil queries) error = nil")
	}
	s.OnActivity(context.Background(), nil)

	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	if err := s.OnRequest(nilCtx, q); err == nil {
		t.Fatal("OnRequest(closed pool) error = nil")
	}
	s.OnActivity(nilCtx, q)
}
