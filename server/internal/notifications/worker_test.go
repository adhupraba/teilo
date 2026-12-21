package notifications

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"firebase.google.com/go/v4/messaging"
	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/testutil"
)

var baseTestTime = time.Date(2030, 1, 2, 3, 4, 5, 0, time.UTC)

const defaultPrefsJSON = `{"expense_added":true,"expense_updated":true,"expense_deleted":true,"settlement_recorded":true,"comment_added":true,"member_joined":true}`

func prefsJSON(overrides map[string]bool) string {
	prefs := map[string]bool{
		"expense_added": true, "expense_updated": true, "expense_deleted": true,
		"settlement_recorded": true, "comment_added": true, "member_joined": true,
	}
	for key, value := range overrides {
		prefs[key] = value
	}
	data, _ := json.Marshal(prefs)
	return string(data)
}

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

func (c *fakeClock) Advance(d time.Duration) {
	c.mu.Lock()
	c.now = c.now.Add(d)
	c.mu.Unlock()
}

type safeBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *safeBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *safeBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func newTestTelemetry(t *testing.T) (*obs.Telemetry, *safeBuffer) {
	t.Helper()
	buf := &safeBuffer{}
	logger := slog.New(slog.NewJSONHandler(buf, &slog.HandlerOptions{Level: slog.LevelDebug}))
	registry := prometheus.NewRegistry()
	metrics, err := obs.NewMetrics(registry)
	if err != nil {
		t.Fatalf("obs.NewMetrics: %v", err)
	}
	return &obs.Telemetry{
		Logger:   logger,
		Registry: registry,
		Metrics:  metrics,
		Attr:     obs.Attr,
	}, buf
}

type sentCall struct {
	Token string
	Msg   Message
}

type fakeSender struct {
	mu    sync.Mutex
	calls []sentCall
	fn    func(ctx context.Context, token string, msg Message) (PushResult, error)
}

func (f *fakeSender) Send(ctx context.Context, token string, msg Message) (PushResult, error) {
	data := make(map[string]string, len(msg.Data))
	for key, value := range msg.Data {
		data[key] = value
	}
	f.mu.Lock()
	f.calls = append(f.calls, sentCall{Token: token, Msg: Message{Title: msg.Title, Body: msg.Body, Data: data}})
	fn := f.fn
	f.mu.Unlock()
	if fn != nil {
		return fn(ctx, token, msg)
	}
	return PushResult{}, nil
}

func (f *fakeSender) Calls() []sentCall {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]sentCall(nil), f.calls...)
}

func (f *fakeSender) Count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.calls)
}

func newTestWorker(pool *pgxpool.Pool, sender PushSender, admin *auth.AdminClient, telemetry *obs.Telemetry, clock func() time.Time) *Worker {
	w := NewWorker(config.Config{}, pool, sender, admin, telemetry, clock)
	w.jobsListener = nil
	return w
}

func waitForCondition(t *testing.T, timeout time.Duration, cond func() bool, msg string) {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for %s", msg)
}

func waitForSignal(t *testing.T, ch <-chan struct{}, msg string) {
	t.Helper()
	select {
	case <-ch:
	case <-time.After(3 * time.Second):
		t.Fatalf("timed out waiting for %s", msg)
	}
}

func insertProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, name, email, locale, prefs string) {
	t.Helper()
	if prefs == "" {
		prefs = defaultPrefsJSON
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale, notification_prefs)
		 VALUES ($1, $2, $3, 0, $4, $5::jsonb)`,
		id, email, name, locale, prefs); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
}

func insertGroup(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, name, currency string, createdBy uuid.UUID) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by)
		 VALUES ($1, $2, $3, '', 0, true, $4)`,
		id, name, currency, createdBy); err != nil {
		t.Fatalf("insert group: %v", err)
	}
}

func insertMember(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, muted, left bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, $4, CASE WHEN $5 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, muted, left); err != nil {
		t.Fatalf("insert membership: %v", err)
	}
}

func insertDevice(t *testing.T, pool *pgxpool.Pool, id, userID uuid.UUID, platform, token string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, $3, $4)`,
		id, userID, platform, token); err != nil {
		t.Fatalf("insert device: %v", err)
	}
}

func markProfileDeleted(t *testing.T, pool *pgxpool.Pool, userID uuid.UUID) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `UPDATE profiles SET deleted_at = now() WHERE id = $1`, userID); err != nil {
		t.Fatalf("mark profile deleted: %v", err)
	}
}

var dueEpoch = time.Date(2000, 1, 1, 0, 0, 0, 0, time.UTC)

func insertOutboxRaw(t *testing.T, pool *pgxpool.Pool, typ string, groupID, actorID uuid.UUID, payload string, availableAt time.Time) int64 {
	t.Helper()
	if availableAt.IsZero() {
		availableAt = dueEpoch
	}
	var id int64
	if err := pool.QueryRow(context.Background(),
		`INSERT INTO notification_outbox (type, group_id, actor_id, payload, available_at)
		 VALUES ($1, $2, $3, $4::jsonb, $5) RETURNING id`,
		typ, groupID, actorID, payload, availableAt).Scan(&id); err != nil {
		t.Fatalf("insert outbox: %v", err)
	}
	return id
}

func insertOutbox(t *testing.T, pool *pgxpool.Pool, typ string, groupID, actorID uuid.UUID, payload any, availableAt time.Time) int64 {
	t.Helper()
	data, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal outbox payload: %v", err)
	}
	return insertOutboxRaw(t, pool, typ, groupID, actorID, string(data), availableAt)
}

type outboxRow struct {
	Attempts    int32
	LastError   *string
	AvailableAt pgtype.Timestamptz
	ProcessedAt pgtype.Timestamptz
	CreatedAt   pgtype.Timestamptz
}

func loadOutbox(t *testing.T, pool *pgxpool.Pool, id int64) outboxRow {
	t.Helper()
	var row outboxRow
	if err := pool.QueryRow(context.Background(),
		`SELECT attempts, last_error, available_at, processed_at, created_at
		 FROM notification_outbox WHERE id = $1`, id).
		Scan(&row.Attempts, &row.LastError, &row.AvailableAt, &row.ProcessedAt, &row.CreatedAt); err != nil {
		t.Fatalf("load outbox row: %v", err)
	}
	return row
}

func insertDeletionJobAt(t *testing.T, pool *pgxpool.Pool, userID uuid.UUID, availableAt time.Time) {
	t.Helper()
	if availableAt.IsZero() {
		availableAt = dueEpoch
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO account_deletion_jobs (user_id, requested_at, attempts, last_error, completed_at, available_at)
		 VALUES ($1, now(), 0, NULL, NULL, $2)`,
		userID, availableAt); err != nil {
		t.Fatalf("insert deletion job: %v", err)
	}
}

type deletionJobRow struct {
	Attempts    int32
	LastError   *string
	AvailableAt pgtype.Timestamptz
	CompletedAt pgtype.Timestamptz
}

func loadDeletionJob(t *testing.T, pool *pgxpool.Pool, userID uuid.UUID) deletionJobRow {
	t.Helper()
	var row deletionJobRow
	if err := pool.QueryRow(context.Background(),
		`SELECT attempts, last_error, available_at, completed_at
		 FROM account_deletion_jobs WHERE user_id = $1`, userID).
		Scan(&row.Attempts, &row.LastError, &row.AvailableAt, &row.CompletedAt); err != nil {
		t.Fatalf("load deletion job: %v", err)
	}
	return row
}

type adminCall struct {
	Method string
	Path   string
	APIKey string
}

type fakeAdmin struct {
	mu          sync.Mutex
	calls       []adminCall
	pathCounts  map[string]int
	statusFn    func(pathCall int, path string) int
	server      *httptest.Server
	client      *auth.AdminClient
	secretValue string
}

func newFakeAdmin(t *testing.T, statusFn func(pathCall int, path string) int) (*auth.AdminClient, *fakeAdmin) {
	t.Helper()
	const secret = "synthetic-test-admin-key"
	f := &fakeAdmin{
		pathCounts:  make(map[string]int),
		statusFn:    statusFn,
		secretValue: secret,
	}
	f.server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		f.mu.Lock()
		pathCall := f.pathCounts[r.URL.Path]
		f.pathCounts[r.URL.Path] = pathCall + 1
		f.calls = append(f.calls, adminCall{Method: r.Method, Path: r.URL.Path, APIKey: r.Header.Get("apikey")})
		statusFn := f.statusFn
		f.mu.Unlock()
		status := http.StatusOK
		if statusFn != nil {
			status = statusFn(pathCall, r.URL.Path)
		}
		w.WriteHeader(status)
	}))
	t.Cleanup(f.server.Close)
	f.client = auth.NewAdminClient(f.server.URL, secret, f.server.Client())
	return f.client, f
}

func (f *fakeAdmin) Calls() []adminCall {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]adminCall(nil), f.calls...)
}

func TestResolveRecipientsFiltersExclusionsWithSingleQuery(t *testing.T) {
	pool, counter := newTracedPool(t)
	ctx := context.Background()

	groupID := uuid.New()
	alice := uuid.New()
	bob := uuid.New()
	carol := uuid.New()
	dave := uuid.New()
	erin := uuid.New()
	frank := uuid.New()
	gina := uuid.New()
	for _, p := range []struct {
		id     uuid.UUID
		name   string
		prefs  string
		locale string
	}{
		{alice, "Alice", "", "en"},
		{bob, "Bob", "", "en"},
		{carol, "Carol", "", "en"},
		{dave, "Dave", "", "en"},
		{erin, "Erin", "", "en"},
		{frank, "Frank", prefsJSON(map[string]bool{"expense_added": false}), "en"},
		{gina, "Gina", "", "en"},
	} {
		insertProfile(t, pool, p.id, p.name, strings.ToLower(p.name)+"@example.com", p.locale, p.prefs)
	}
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertMember(t, pool, groupID, carol, "member", true, false)
	insertMember(t, pool, groupID, dave, "member", false, true)
	insertMember(t, pool, groupID, erin, "member", false, false)
	insertMember(t, pool, groupID, frank, "member", false, false)
	insertMember(t, pool, groupID, gina, "member", false, false)
	markProfileDeleted(t, pool, erin)

	bobDevice1 := uuid.New()
	bobDevice2 := uuid.New()
	bobToken1 := "bob-token-ios"
	bobToken2 := "bob-token-android"
	insertDevice(t, pool, bobDevice1, bob, "ios", bobToken1)
	insertDevice(t, pool, bobDevice2, bob, "android", bobToken2)
	insertDevice(t, pool, uuid.New(), alice, "ios", "alice-actor-token")
	insertDevice(t, pool, uuid.New(), carol, "ios", "carol-muted-token")
	insertDevice(t, pool, uuid.New(), dave, "ios", "dave-left-token")
	insertDevice(t, pool, uuid.New(), erin, "ios", "erin-deleted-token")
	insertDevice(t, pool, uuid.New(), frank, "ios", "frank-pref-token")
	// gina has no devices

	q := store.New(pool)
	counter.Reset()
	recipients, err := resolveRecipients(ctx, q, groupID, "expense_added", alice)
	if err != nil {
		t.Fatalf("resolveRecipients: %v", err)
	}
	if got := counter.Count(); got != 1 {
		t.Fatalf("resolveRecipients SQL query count = %d, want 1", got)
	}
	if len(recipients) != 2 {
		t.Fatalf("recipients = %+v, want 2 devices for Bob", recipients)
	}
	gotTokens := map[string]bool{}
	for _, rec := range recipients {
		gotTokens[rec.PushToken] = true
		if rec.UserID != bob {
			t.Errorf("recipient user_id = %s, want Bob %s", rec.UserID, bob)
		}
		if rec.Locale != "en" {
			t.Errorf("recipient locale = %q, want en", rec.Locale)
		}
	}
	if !gotTokens[bobToken1] || !gotTokens[bobToken2] || len(gotTokens) != 2 {
		t.Fatalf("recipient tokens = %v, want %s and %s", gotTokens, bobToken1, bobToken2)
	}
	if recipients[0].DeviceID != bobDevice1 && recipients[0].DeviceID != bobDevice2 {
		t.Errorf("unexpected recipient device id %s", recipients[0].DeviceID)
	}

	// Per-type preference: Frank has expense_added off but expense_updated on.
	updated, err := resolveRecipients(ctx, q, groupID, "expense_updated", alice)
	if err != nil {
		t.Fatalf("resolveRecipients expense_updated: %v", err)
	}
	updatedTokens := map[string]bool{}
	for _, rec := range updated {
		updatedTokens[rec.PushToken] = true
	}
	if len(updated) != 3 || !updatedTokens["frank-pref-token"] {
		t.Fatalf("expense_updated recipients = %+v, want Bob's two devices and Frank", updated)
	}

	// member_joined uses the joined user as actor: Bob is excluded, while
	// Alice (previously the actor) is now an eligible recipient.
	joined, err := resolveRecipients(ctx, q, groupID, "member_joined", bob)
	if err != nil {
		t.Fatalf("resolveRecipients member_joined: %v", err)
	}
	joinedTokens := map[string]bool{}
	for _, rec := range joined {
		joinedTokens[rec.PushToken] = true
		if rec.UserID == bob || rec.UserID == carol || rec.UserID == dave || rec.UserID == erin || rec.UserID == gina {
			t.Fatalf("unexpected member_joined recipient %+v", rec)
		}
	}
	if len(joined) != 2 || !joinedTokens["alice-actor-token"] || !joinedTokens["frank-pref-token"] {
		t.Fatalf("member_joined recipients = %+v, want Alice and Frank", joined)
	}
}

func TestWorkerDeliversOutboxToRecipientDevices(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob, carol := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	insertProfile(t, pool, carol, "Carol", "carol@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertMember(t, pool, groupID, carol, "member", false, false)
	insertDevice(t, pool, uuid.New(), alice, "ios", "alice-token")
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	insertDevice(t, pool, uuid.New(), carol, "android", "carol-token")

	expenseID := uuid.New()
	// Keep the raw payload stable so it can be scanned for leaks in logs.
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": expenseID.String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 42,
	}, time.Time{})

	var observedAge atomic.Int64
	sender := &fakeSender{fn: func(context.Context, string, Message) (PushResult, error) {
		if observedAge.Load() == 0 {
			observedAge.Store(int64(testutil.ToFloat64(telemetry.Metrics.OutboxAge) * 1e9))
		}
		return PushResult{}, nil
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)

	calls := sender.Calls()
	if len(calls) != 2 {
		t.Fatalf("sender calls = %d, want 2 (%+v)", len(calls), calls)
	}
	if observedAge.Load() <= 0 {
		t.Fatalf("outbox age metric observed during send = %d, want > 0", observedAge.Load())
	}
	tokens := map[string]bool{}
	wantData := map[string]string{
		"type": "expense_added", "group_id": groupID.String(),
		"expense_id": expenseID.String(), "seq": "42",
		"actor_id": alice.String(),
	}
	for _, call := range calls {
		tokens[call.Token] = true
		if call.Msg.Title != "Trip" {
			t.Errorf("title = %q, want Trip", call.Msg.Title)
		}
		if call.Msg.Body != "Alice added Dinner · €45.00" {
			t.Errorf("body = %q, want Alice added Dinner · €45.00", call.Msg.Body)
		}
		assertMessageData(t, call.Msg.Data, wantData)
	}
	if !tokens["bob-token"] || !tokens["carol-token"] || len(tokens) != 2 {
		t.Fatalf("sent tokens = %v, want bob-token and carol-token (actor excluded)", tokens)
	}

	row := loadOutbox(t, pool, rowID)
	if !row.ProcessedAt.Valid || !row.ProcessedAt.Time.Equal(clock.Now()) {
		t.Fatalf("processed_at = %+v, want %s", row.ProcessedAt, clock.Now())
	}
	if row.Attempts != 0 || row.LastError != nil {
		t.Fatalf("row attempts/last_error = %d/%v, want 0/nil", row.Attempts, row.LastError)
	}
	if failures := testutil.ToFloat64(telemetry.Metrics.OutboxFailures); failures != 0 {
		t.Fatalf("outbox failures metric = %v, want 0", failures)
	}
	if got := logs.String(); strings.Contains(got, "push-token") || strings.Contains(got, "Dinner") {
		t.Fatalf("logs leaked PII: %s", got)
	}
}

func TestWorkerActorDeletedFallsBackToSomeone(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	markProfileDeleted(t, pool, alice)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 7,
	}, time.Time{})

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	calls := sender.Calls()
	if len(calls) != 1 {
		t.Fatalf("sender calls = %d, want 1", len(calls))
	}
	if calls[0].Msg.Body != "Someone added Dinner · €45.00" {
		t.Fatalf("body = %q, want Someone fallback", calls[0].Msg.Body)
	}
}

func TestWorkerMemberJoinedUsesJoinedUserFromPayload(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob, carol := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	insertProfile(t, pool, carol, "Carol", "carol@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertMember(t, pool, groupID, carol, "member", false, false)
	insertDevice(t, pool, uuid.New(), alice, "ios", "alice-token")
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	insertDevice(t, pool, uuid.New(), carol, "ios", "carol-token")

	// Even if the row actor_id holds the inviter, member_joined treats the
	// payload user as the joined actor for template and exclusion.
	insertOutbox(t, pool, "member_joined", groupID, alice, map[string]any{
		"user_id": bob.String(), "group_id": groupID.String(), "seq": 31,
	}, time.Time{})

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	calls := sender.Calls()
	if len(calls) != 2 {
		t.Fatalf("sender calls = %d, want 2", len(calls))
	}
	tokens := map[string]bool{}
	for _, call := range calls {
		tokens[call.Token] = true
		if call.Msg.Title != "Trip" || call.Msg.Body != "Bob joined the group" {
			t.Fatalf("message = %q/%q, want Trip / Bob joined the group", call.Msg.Title, call.Msg.Body)
		}
		assertMessageData(t, call.Msg.Data, map[string]string{
			"type": "member_joined", "group_id": groupID.String(), "seq": "31",
			"actor_id": bob.String(),
		})
	}
	if tokens["bob-token"] {
		t.Fatal("joined user Bob received member_joined notification")
	}
	if !tokens["alice-token"] || !tokens["carol-token"] || len(tokens) != 2 {
		t.Fatalf("sent tokens = %v, want alice-token and carol-token", tokens)
	}
}

func TestRetryBackoffFormulaAndCap(t *testing.T) {
	cases := []struct {
		attempts int32
		want     time.Duration
	}{
		{attempts: 1, want: 60 * time.Second},
		{attempts: 2, want: 120 * time.Second},
		{attempts: 3, want: 240 * time.Second},
		{attempts: 4, want: 480 * time.Second},
		{attempts: 7, want: time.Hour},
		{attempts: 100, want: time.Hour},
	}
	for _, tc := range cases {
		if got := retryBackoff(tc.attempts); got != tc.want {
			t.Errorf("retryBackoff(%d) = %s, want %s", tc.attempts, got, tc.want)
		}
	}
}

func TestWorkerRetriesWithBackoffAndStopsAfterFiveAttempts(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 5,
	}, time.Time{})

	secretErrText := "transient fcm secret error bob-token Dinner"
	sender := &fakeSender{fn: func(context.Context, string, Message) (PushResult, error) {
		return PushResult{}, errors.New(secretErrText)
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)

	backoffs := []time.Duration{60 * time.Second, 120 * time.Second, 240 * time.Second, 480 * time.Second}
	for attempt := 1; attempt <= 5; attempt++ {
		now := clock.Now()
		w.drain(ctx)
		if got := sender.Count(); got != attempt {
			t.Fatalf("sender calls after attempt %d = %d, want %d", attempt, got, attempt)
		}
		row := loadOutbox(t, pool, rowID)
		if row.Attempts != int32(attempt) {
			t.Fatalf("attempts = %d, want %d", row.Attempts, attempt)
		}
		if row.LastError == nil || *row.LastError != "push_failed" {
			t.Fatalf("last_error = %v, want safe code push_failed", row.LastError)
		}
		if row.LastError != nil && strings.Contains(*row.LastError, secretErrText) {
			t.Fatal("last_error leaked sender error text")
		}
		if attempt < 5 {
			if row.ProcessedAt.Valid {
				t.Fatalf("attempt %d processed_at = %v, want null", attempt, row.ProcessedAt)
			}
			wantAvailable := now.Add(backoffs[attempt-1])
			if !row.AvailableAt.Valid || !row.AvailableAt.Time.Equal(wantAvailable) {
				t.Fatalf("attempt %d available_at = %+v, want %s", attempt, row.AvailableAt, wantAvailable)
			}
			// Same fake clock: not due yet, so a dry drain must not send again.
			w.drain(ctx)
			if got := sender.Count(); got != attempt {
				t.Fatalf("sender calls before backoff elapsed = %d, want %d", got, attempt)
			}
			clock.Advance(backoffs[attempt-1])
		} else {
			if !row.ProcessedAt.Valid || !row.ProcessedAt.Time.Equal(now) {
				t.Fatalf("terminal processed_at = %+v, want %s", row.ProcessedAt, now)
			}
		}
	}
	clock.Advance(24 * time.Hour)
	w.drain(ctx)
	if got := sender.Count(); got != 5 {
		t.Fatalf("sender calls after terminal failure = %d, want 5", got)
	}
	if failures := testutil.ToFloat64(telemetry.Metrics.OutboxFailures); failures != 5 {
		t.Fatalf("outbox failures metric = %v, want 5", failures)
	}
}

func TestWorkerSendTimeoutMarksRowFailedAndReleasesLocks(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-timeout-token")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 11,
	}, time.Time{})

	release := make(chan struct{})
	var releaseOnce sync.Once
	releaseFn := func() { releaseOnce.Do(func() { close(release) }) }
	sender := &fakeSender{fn: func(sendCtx context.Context, _ string, _ Message) (PushResult, error) {
		select {
		case <-sendCtx.Done():
			return PushResult{}, sendCtx.Err()
		case <-release:
			return PushResult{}, errors.New("test released blocked sender")
		}
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.sendTimeout = 75 * time.Millisecond

	done := make(chan struct{})
	start := time.Now()
	go func() {
		w.drain(ctx)
		close(done)
	}()
	t.Cleanup(func() {
		releaseFn()
		select {
		case <-done:
		case <-time.After(2 * time.Second):
		}
	})
	select {
	case <-done:
	case <-time.After(1 * time.Second):
		t.Fatal("worker did not return within bounded send timeout")
	}
	elapsed := time.Since(start)
	if elapsed > 500*time.Millisecond {
		t.Fatalf("worker drain took %s with 75ms send timeout, want bounded return", elapsed)
	}

	row := loadOutbox(t, pool, rowID)
	if row.ProcessedAt.Valid || row.Attempts != 1 || row.LastError == nil || *row.LastError != "push_failed" {
		t.Fatalf("row after timed-out send = %+v, want retryable push_failed with attempts 1", row)
	}
	if !row.AvailableAt.Valid || !row.AvailableAt.Time.Equal(baseTestTime.Add(60*time.Second)) {
		t.Fatalf("row available_at = %+v, want retry backoff %s", row.AvailableAt, baseTestTime.Add(60*time.Second))
	}

	lockCtx, cancel := context.WithTimeout(ctx, time.Second)
	defer cancel()
	if err := store.WithTx(lockCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var id int64
		return tx.QueryRow(lockCtx, `SELECT id FROM notification_outbox WHERE id = $1 FOR UPDATE NOWAIT`, rowID).Scan(&id)
	}); err != nil {
		t.Fatalf("outbox row lock was not released after bounded send: %v", err)
	}
}

func TestWorkerUnregisteredDeletesDeviceAndContinues(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob, carol := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	insertProfile(t, pool, carol, "Carol", "carol@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertMember(t, pool, groupID, carol, "member", false, false)
	deadDevice := uuid.New()
	liveDevice := uuid.New()
	carolDevice := uuid.New()
	insertDevice(t, pool, deadDevice, bob, "ios", "bob-dead-token")
	insertDevice(t, pool, liveDevice, bob, "android", "bob-live-token")
	insertDevice(t, pool, carolDevice, carol, "ios", "carol-token")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 8,
	}, time.Time{})

	sender := &fakeSender{fn: func(_ context.Context, token string, _ Message) (PushResult, error) {
		if token == "bob-dead-token" {
			return PushResult{Unregistered: true}, nil
		}
		return PushResult{}, nil
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)

	if got := sender.Count(); got != 3 {
		t.Fatalf("sender calls = %d, want 3 (continue after unregistered)", got)
	}
	var deadCount, liveCount, carolCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE push_token = 'bob-dead-token'`).Scan(&deadCount); err != nil {
		t.Fatalf("count dead device: %v", err)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, liveDevice).Scan(&liveCount); err != nil {
		t.Fatalf("count live device: %v", err)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, carolDevice).Scan(&carolCount); err != nil {
		t.Fatalf("count carol device: %v", err)
	}
	if deadCount != 0 || liveCount != 1 || carolCount != 1 {
		t.Fatalf("devices after unregistered = dead:%d live:%d carol:%d, want 0/1/1", deadCount, liveCount, carolCount)
	}
	row := loadOutbox(t, pool, rowID)
	if !row.ProcessedAt.Valid || row.Attempts != 0 || row.LastError != nil {
		t.Fatalf("row = %+v, want processed with no attempts/error", row)
	}
}

func TestWorkerTransientRecipientFailureRetriesWholeRow(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob, carol := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	insertProfile(t, pool, carol, "Carol", "carol@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertMember(t, pool, groupID, carol, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	insertDevice(t, pool, uuid.New(), carol, "ios", "carol-token")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 6,
	}, time.Time{})

	var mu sync.Mutex
	bobFails := true
	counts := map[string]int{}
	sender := &fakeSender{fn: func(_ context.Context, token string, _ Message) (PushResult, error) {
		mu.Lock()
		counts[token]++
		fail := false
		if token == "bob-token" && bobFails {
			bobFails = false
			fail = true
		}
		mu.Unlock()
		if fail {
			return PushResult{}, errors.New("transient recipient failure")
		}
		return PushResult{}, nil
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)

	row := loadOutbox(t, pool, rowID)
	if row.ProcessedAt.Valid || row.Attempts != 1 || row.LastError == nil || *row.LastError != "push_failed" {
		t.Fatalf("row after partial failure = %+v, want retryable push_failed", row)
	}
	mu.Lock()
	if counts["bob-token"] != 1 || counts["carol-token"] != 1 {
		t.Fatalf("first attempt sends = %v, want one each", counts)
	}
	mu.Unlock()

	clock.Advance(60 * time.Second)
	w.drain(ctx)
	row = loadOutbox(t, pool, rowID)
	if !row.ProcessedAt.Valid || row.Attempts != 1 {
		t.Fatalf("row after retry = %+v, want processed with attempts 1", row)
	}
	if row.LastError == nil || *row.LastError != "push_failed" {
		t.Fatalf("last_error after retry = %v, want previous reason preserved", row.LastError)
	}
	mu.Lock()
	if counts["bob-token"] != 2 || counts["carol-token"] != 2 {
		t.Fatalf("retry sends = %v, want whole-row idempotent resend (2 each)", counts)
	}
	mu.Unlock()
}

func TestWorkerPushDisabledMarksOutboxProcessedAndRunsDeletionJobs(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 9,
	}, time.Time{})
	insertDeletionJobAt(t, pool, bob, time.Time{})

	admin, fake := newFakeAdmin(t, func(int, string) int { return http.StatusOK })
	sender, err := NewFCMSender(ctx, config.Config{})
	if err != nil {
		t.Fatalf("NewFCMSender without credentials: %v", err)
	}
	if sender != nil {
		t.Fatal("NewFCMSender without credentials returned non-nil sender")
	}
	w := newTestWorker(pool, sender, admin, telemetry, clock.Now)
	w.drain(ctx)

	row := loadOutbox(t, pool, rowID)
	if !row.ProcessedAt.Valid || row.Attempts != 0 {
		t.Fatalf("outbox row = %+v, want processed with 0 attempts", row)
	}
	if row.LastError == nil || *row.LastError != "push_disabled" {
		t.Fatalf("last_error = %v, want push_disabled", row.LastError)
	}
	job := loadDeletionJob(t, pool, bob)
	if !job.CompletedAt.Valid || job.Attempts != 0 {
		t.Fatalf("deletion job = %+v, want completed", job)
	}
	if calls := fake.Calls(); len(calls) != 1 || calls[0].Method != http.MethodDelete || !strings.HasSuffix(calls[0].Path, "/"+bob.String()) {
		t.Fatalf("admin calls = %+v, want one DELETE for Bob", calls)
	}
}

func TestWorkerDeletionJobsRetry404AndCompletion(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	u1, u2, u3 := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, u1, "User One", "user1@example.com", "en", "")
	insertProfile(t, pool, u2, "User Two", "user2@example.com", "en", "")
	insertProfile(t, pool, u3, "User Three", "user3@example.com", "en", "")
	insertDeletionJobAt(t, pool, u1, time.Time{})
	insertDeletionJobAt(t, pool, u2, time.Time{})
	insertDeletionJobAt(t, pool, u3, time.Time{})

	admin, fake := newFakeAdmin(t, func(pathCall int, path string) int {
		switch {
		case strings.HasSuffix(path, "/"+u1.String()):
			if pathCall == 0 {
				return http.StatusInternalServerError
			}
			return http.StatusOK
		case strings.HasSuffix(path, "/"+u2.String()):
			return http.StatusNotFound
		default:
			return http.StatusOK
		}
	})
	w := newTestWorker(pool, &fakeSender{}, admin, telemetry, clock.Now)
	w.drain(ctx)

	job1 := loadDeletionJob(t, pool, u1)
	if job1.CompletedAt.Valid || job1.Attempts != 1 {
		t.Fatalf("job1 = %+v, want retryable failure", job1)
	}
	if job1.LastError == nil || *job1.LastError != "admin_status_500" {
		t.Fatalf("job1 last_error = %v, want admin_status_500", job1.LastError)
	}
	if !job1.AvailableAt.Valid || !job1.AvailableAt.Time.Equal(baseTestTime.Add(60*time.Second)) {
		t.Fatalf("job1 available_at = %+v, want %s", job1.AvailableAt, baseTestTime.Add(60*time.Second))
	}
	job2 := loadDeletionJob(t, pool, u2)
	if !job2.CompletedAt.Valid || !job2.CompletedAt.Time.Equal(baseTestTime) || job2.Attempts != 0 || job2.LastError != nil {
		t.Fatalf("job2 (404) = %+v, want completed with 0 attempts", job2)
	}
	job3 := loadDeletionJob(t, pool, u3)
	if !job3.CompletedAt.Valid || !job3.CompletedAt.Time.Equal(baseTestTime) {
		t.Fatalf("job3 (200) = %+v, want completed", job3)
	}
	if calls := fake.Calls(); len(calls) != 3 {
		t.Fatalf("admin calls after first drain = %d, want 3", len(calls))
	} else {
		for _, call := range calls {
			if call.Method != http.MethodDelete || call.APIKey != "synthetic-test-admin-key" {
				t.Fatalf("admin call = %+v, want DELETE with admin key header", call)
			}
		}
	}

	// Not due yet at the same fake clock.
	w.drain(ctx)
	if calls := fake.Calls(); len(calls) != 3 {
		t.Fatalf("admin calls before backoff = %d, want 3", len(calls))
	}

	clock.Advance(60 * time.Second)
	w.drain(ctx)
	job1 = loadDeletionJob(t, pool, u1)
	if !job1.CompletedAt.Valid || !job1.CompletedAt.Time.Equal(baseTestTime.Add(60*time.Second)) {
		t.Fatalf("job1 after retry = %+v, want completed at %s", job1, baseTestTime.Add(60*time.Second))
	}
	if job1.Attempts != 1 {
		t.Fatalf("job1 attempts after success = %d, want 1", job1.Attempts)
	}
	if calls := fake.Calls(); len(calls) != 4 {
		t.Fatalf("admin calls after retry = %d, want 4", len(calls))
	}
}

func TestWorkerDeletionJobRetriesBeyondFiveAttemptsWithBackoffCap(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	userID := uuid.New()
	insertProfile(t, pool, userID, "User", "user@example.com", "en", "")
	insertDeletionJobAt(t, pool, userID, time.Time{})
	if _, err := pool.Exec(ctx, `UPDATE account_deletion_jobs SET attempts = 10 WHERE user_id = $1`, userID); err != nil {
		t.Fatalf("set attempts: %v", err)
	}
	admin, fake := newFakeAdmin(t, func(pathCall int, _ string) int {
		if pathCall == 0 {
			return http.StatusServiceUnavailable
		}
		return http.StatusOK
	})
	w := newTestWorker(pool, &fakeSender{}, admin, telemetry, clock.Now)
	w.drain(ctx)

	job := loadDeletionJob(t, pool, userID)
	if job.CompletedAt.Valid || job.Attempts != 11 {
		t.Fatalf("job after failure = %+v, want attempts 11 and not completed (no terminal max)", job)
	}
	if job.LastError == nil || *job.LastError != "admin_status_503" {
		t.Fatalf("last_error = %v, want admin_status_503", job.LastError)
	}
	if !job.AvailableAt.Valid || !job.AvailableAt.Time.Equal(baseTestTime.Add(time.Hour)) {
		t.Fatalf("available_at = %+v, want capped 1h backoff", job.AvailableAt)
	}
	clock.Advance(time.Hour)
	w.drain(ctx)
	job = loadDeletionJob(t, pool, userID)
	if !job.CompletedAt.Valid || !job.CompletedAt.Time.Equal(baseTestTime.Add(time.Hour)) {
		t.Fatalf("job after retry = %+v, want completed", job)
	}
	if calls := fake.Calls(); len(calls) != 2 {
		t.Fatalf("admin calls = %d, want 2", len(calls))
	}
}

func TestWorkerNilAdminFailsDeletionSafely(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	userID := uuid.New()
	insertProfile(t, pool, userID, "User", "user@example.com", "en", "")
	insertDeletionJobAt(t, pool, userID, time.Time{})
	w := newTestWorker(pool, &fakeSender{}, nil, telemetry, clock.Now)
	w.drain(ctx)

	job := loadDeletionJob(t, pool, userID)
	if job.CompletedAt.Valid || job.Attempts != 1 {
		t.Fatalf("job with nil admin = %+v, want retryable failure", job)
	}
	if job.LastError == nil || *job.LastError != "admin_unavailable" {
		t.Fatalf("last_error = %v, want admin_unavailable", job.LastError)
	}
	if !job.AvailableAt.Valid || !job.AvailableAt.Time.Equal(baseTestTime.Add(60*time.Second)) {
		t.Fatalf("available_at = %+v, want %s", job.AvailableAt, baseTestTime.Add(60*time.Second))
	}
	if logs.String() == "" {
		t.Fatal("expected safe log for deletion failure")
	}
}

func TestWorkerRunStaysAliveAfterDrainErrorAndRetriesNextWake(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	activityCh := make(chan struct{}, 8)
	w.SetOnActivity(func(context.Context, *store.Queries) {
		select {
		case activityCh <- struct{}{}:
		default:
		}
	})

	if _, err := pool.Exec(ctx, `ALTER TABLE notification_outbox RENAME TO notification_outbox_away`); err != nil {
		t.Fatalf("rename outbox table: %v", err)
	}
	restored := false
	restore := func() {
		if restored {
			return
		}
		restored = true
		if _, err := pool.Exec(ctx, `ALTER TABLE notification_outbox_away RENAME TO notification_outbox`); err != nil {
			t.Fatalf("restore outbox table: %v", err)
		}
	}
	t.Cleanup(func() {
		if !restored {
			_, _ = pool.Exec(context.Background(), `ALTER TABLE IF EXISTS notification_outbox_away RENAME TO notification_outbox`)
		}
	})

	runCtx, cancel := context.WithCancel(context.Background())
	runDone := make(chan struct{})
	go func() {
		w.Run(runCtx)
		close(runDone)
	}()

	w.Notify()
	waitForSignal(t, activityCh, "first drain after wake (with failing outbox table)")
	select {
	case <-runDone:
		t.Fatal("Run exited after drain error")
	default:
	}
	if got := logs.String(); !strings.Contains(got, "notification_outbox_drain_failed") {
		t.Fatalf("logs = %q, want safe drain error record", got)
	}
	if strings.Contains(logs.String(), "bob-token") || strings.Contains(logs.String(), "bob@example.com") {
		t.Fatalf("drain error log leaked PII: %s", logs.String())
	}

	restore()
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 3,
	}, time.Time{})
	w.Notify()
	waitForCondition(t, 3*time.Second, func() bool {
		return loadOutbox(t, pool, rowID).ProcessedAt.Valid
	}, "outbox row processed after Run retried next wake")
	select {
	case <-runDone:
		t.Fatal("Run exited after second wake")
	default:
	}
	if got := sender.Count(); got != 1 {
		t.Fatalf("sender calls = %d, want 1", got)
	}

	cancel()
	select {
	case <-runDone:
	case <-time.After(3 * time.Second):
		t.Fatal("Run did not exit after context cancel")
	}
	w.Stop()
}

func TestWorkerNotifyCoalesces(t *testing.T) {
	pool := testdb.NewPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	var drains atomic.Int64
	w := newTestWorker(pool, &fakeSender{}, nil, telemetry, clock.Now)
	w.SetOnActivity(func(context.Context, *store.Queries) {
		drains.Add(1)
	})

	ctx, cancel := context.WithCancel(context.Background())
	runDone := make(chan struct{})
	go func() {
		w.Run(ctx)
		close(runDone)
	}()
	t.Cleanup(func() {
		cancel()
		w.Stop()
		select {
		case <-runDone:
		case <-time.After(2 * time.Second):
		}
	})

	for i := 0; i < 10; i++ {
		w.Notify()
	}
	waitForCondition(t, 2*time.Second, func() bool { return drains.Load() >= 1 }, "first coalesced drain")
	time.Sleep(150 * time.Millisecond)
	if got := drains.Load(); got != 1 {
		t.Fatalf("drains after burst = %d, want 1 (coalesced)", got)
	}
	w.Notify()
	waitForCondition(t, 2*time.Second, func() bool { return drains.Load() >= 2 }, "second drain")
	time.Sleep(100 * time.Millisecond)
	if got := drains.Load(); got != 2 {
		t.Fatalf("drains after single notify = %d, want 2", got)
	}
	cancel()
	select {
	case <-runDone:
	case <-time.After(2 * time.Second):
		t.Fatal("Run did not exit")
	}
}

func TestWorkerDrainsMultipleOutboxBatches(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice := uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	payload := fmt.Sprintf(`{"expense_id":%q,"group_id":%q,"description":"Dinner","amount_minor":4500,"currency":"EUR","split_mode":"equal","seq":1}`,
		uuid.New().String(), groupID.String())
	if _, err := pool.Exec(ctx,
		`INSERT INTO notification_outbox (type, group_id, actor_id, payload, available_at)
		 SELECT 'expense_added', $1, $2, $3::jsonb, $4 FROM generate_series(1, 55)`,
		groupID, alice, payload, dueEpoch); err != nil {
		t.Fatalf("bulk insert outbox: %v", err)
	}

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	var processed int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM notification_outbox WHERE processed_at IS NOT NULL`).Scan(&processed); err != nil {
		t.Fatalf("count processed outbox: %v", err)
	}
	if processed != 55 {
		t.Fatalf("processed outbox rows = %d, want 55", processed)
	}
	if sender.Count() != 0 {
		t.Fatalf("sender calls = %d, want 0 (actor excluded / no recipients)", sender.Count())
	}
}

func TestWorkerInvalidPayloadMarksFailureWithoutSending(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	rowID := insertOutboxRaw(t, pool, "expense_added", groupID, alice, `{"group_id":"not-a-uuid","seq":1}`, time.Time{})

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	if sender.Count() != 0 {
		t.Fatalf("sender calls = %d, want 0 for invalid payload", sender.Count())
	}
	row := loadOutbox(t, pool, rowID)
	if row.ProcessedAt.Valid || row.Attempts != 1 || row.LastError == nil || *row.LastError != "invalid_payload" {
		t.Fatalf("row = %+v, want retryable invalid_payload", row)
	}
}

func TestWorkerBatchTransactionAtomicity(t *testing.T) {
	pool := testdb.NewPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob, carol := uuid.New(), uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	insertProfile(t, pool, carol, "Carol", "carol@example.com", "en", "")
	group1 := uuid.New()
	group2 := uuid.New()
	insertGroup(t, pool, group1, "Trip One", "EUR", alice)
	insertGroup(t, pool, group2, "Trip Two", "EUR", alice)
	insertMember(t, pool, group1, alice, "owner", false, false)
	insertMember(t, pool, group1, bob, "member", false, false)
	insertMember(t, pool, group2, alice, "owner", false, false)
	insertMember(t, pool, group2, carol, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "token-1")
	insertDevice(t, pool, uuid.New(), carol, "ios", "token-2")

	payload1 := map[string]any{
		"expense_id": uuid.New().String(), "group_id": group1.String(),
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR",
		"split_mode": "equal", "seq": 4,
	}
	payload2 := map[string]any{
		"expense_id": uuid.New().String(), "group_id": group2.String(),
		"description": "Lunch", "amount_minor": 1200, "currency": "EUR",
		"split_mode": "equal", "seq": 5,
	}
	// Deterministic order: row1 is due earlier than row2.
	row1 := insertOutbox(t, pool, "expense_added", group1, alice, payload1, dueEpoch)
	row2 := insertOutbox(t, pool, "expense_added", group2, alice, payload2, dueEpoch.Add(time.Second))

	runCtx, cancel := context.WithCancel(context.Background())
	defer cancel()
	sender := &fakeSender{fn: func(_ context.Context, token string, _ Message) (PushResult, error) {
		if token == "token-2" {
			cancel()
			return PushResult{}, errors.New("cancel mid batch")
		}
		return PushResult{}, nil
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(runCtx)

	if got := sender.Count(); got != 2 {
		t.Fatalf("sender calls = %d, want 2", got)
	}
	// The first row's processed mark happened inside the batch transaction and
	// must be rolled back when the second row's failure handling loses the ctx.
	first := loadOutbox(t, pool, row1)
	second := loadOutbox(t, pool, row2)
	if first.ProcessedAt.Valid || first.Attempts != 0 {
		t.Fatalf("first row committed partially: %+v", first)
	}
	if second.ProcessedAt.Valid || second.Attempts != 0 {
		t.Fatalf("second row committed partially: %+v", second)
	}
}

func TestActivityToOutboxToFCMDataEndToEnd(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")
	expenseID := uuid.New()
	if _, err := pool.Exec(ctx,
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
		 VALUES ($1, $2, 'Dinner', 4500, 'EUR', 'food_drink', '2030-01-01', 'equal', $3)`,
		expenseID, groupID, alice); err != nil {
		t.Fatalf("insert expense: %v", err)
	}

	var seq int64
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		if _, err := activity.Record(ctx, q, activity.Event{
			GroupID:   groupID,
			Type:      "expense_added",
			ActorID:   alice,
			ExpenseID: &expenseID,
			Payload: map[string]any{
				"description": "Dinner", "amount_minor": 4500, "currency": "EUR", "split_mode": "equal",
			},
		}); err != nil {
			return err
		}
		var err error
		seq, err = q.GetCurrentSeq(ctx)
		return err
	})
	if err != nil {
		t.Fatalf("record activity: %v", err)
	}

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	calls := sender.Calls()
	if len(calls) != 1 || calls[0].Token != "bob-token" {
		t.Fatalf("sender calls = %+v, want one call to bob-token", calls)
	}
	msg := calls[0].Msg
	if msg.Title != "Trip" || msg.Body != "Alice added Dinner · €45.00" {
		t.Fatalf("message = %q/%q", msg.Title, msg.Body)
	}
	wantData := map[string]string{
		"type": "expense_added", "group_id": groupID.String(),
		"expense_id": expenseID.String(), "seq": strconv.FormatInt(seq, 10),
		"actor_id": alice.String(),
	}
	assertMessageData(t, msg.Data, wantData)

	fcm := buildFCMMessage(calls[0].Token, msg)
	if fcm.Fid != "bob-token" {
		t.Fatalf("fcm token = %q, want bob-token", fcm.Fid)
	}
	if fcm.Notification == nil || fcm.Notification.Title != "Trip" || fcm.Notification.Body != "Alice added Dinner · €45.00" {
		t.Fatalf("fcm notification = %+v", fcm.Notification)
	}
	if !reflect.DeepEqual(fcm.Data, wantData) {
		t.Fatalf("fcm data = %#v, want %#v", fcm.Data, wantData)
	}
	if fcm.Android == nil || fcm.Android.Priority != "high" || fcm.Android.Notification == nil || fcm.Android.Notification.ChannelID != "teilo_default" {
		t.Fatalf("fcm android config = %+v", fcm.Android)
	}
	if fcm.APNS == nil || fcm.APNS.Payload == nil || fcm.APNS.Payload.Aps == nil ||
		fcm.APNS.Payload.Aps.Sound != "default" || fcm.APNS.Payload.Aps.ThreadID != groupID.String() {
		t.Fatalf("fcm apns config = %+v", fcm.APNS)
	}
}

func TestActivityMemberJoinedExcludesJoinedUserEndToEnd(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "Alice", "alice@example.com", "en", "")
	insertProfile(t, pool, bob, "Bob", "bob@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "Trip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), alice, "ios", "alice-token")
	insertDevice(t, pool, uuid.New(), bob, "ios", "bob-token")

	var seq int64
	if err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		if _, err := activity.Record(ctx, q, activity.Event{
			GroupID: groupID,
			Type:    "member_joined",
			ActorID: bob,
			Payload: map[string]any{"user_id": bob.String()},
		}); err != nil {
			return err
		}
		var err error
		seq, err = q.GetCurrentSeq(ctx)
		return err
	}); err != nil {
		t.Fatalf("record member_joined: %v", err)
	}

	sender := &fakeSender{}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	calls := sender.Calls()
	if len(calls) != 1 || calls[0].Token != "alice-token" {
		t.Fatalf("sender calls = %+v, want one call to alice-token", calls)
	}
	if calls[0].Msg.Body != "Bob joined the group" {
		t.Fatalf("body = %q, want Bob joined the group", calls[0].Msg.Body)
	}
	assertMessageData(t, calls[0].Msg.Data, map[string]string{
		"type": "member_joined", "group_id": groupID.String(), "seq": strconv.FormatInt(seq, 10),
		"actor_id": bob.String(),
	})
}

func TestWorkerWakeFromRequestListenerLazyRearmAndStop(t *testing.T) {
	pool := testdb.NewPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)
	dialer := &fakeJobsDialer{}

	w := NewWorker(config.Config{}, pool, &fakeSender{}, nil, telemetry, clock.Now)
	w.jobsListener = syncpkg.NewListener("postgres://example", "teilo_jobs", w.handleJobsNotify, telemetry, dialer.dial)
	w.jobsListener.ConnectTimeout = 100 * time.Millisecond
	activityCh := make(chan struct{}, 16)
	w.SetOnActivity(func(context.Context, *store.Queries) {
		select {
		case activityCh <- struct{}{}:
		default:
		}
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	runDone := make(chan struct{})
	go func() {
		w.Run(ctx)
		close(runDone)
	}()

	waitForCondition(t, 2*time.Second, func() bool {
		return w.jobsListener.Connected() && dialer.AttemptCount() == 1
	}, "jobs listener connected")
	execCalls := dialer.Conn(0).ExecCalls()
	if len(execCalls) != 1 || execCalls[0] != "LISTEN teilo_jobs" {
		t.Fatalf("listener exec calls = %v, want [LISTEN teilo_jobs]", execCalls)
	}

	// Connection drop marks rearm and exits the read loop without reconnecting.
	dialer.Conn(0).Drop()
	waitForCondition(t, 2*time.Second, func() bool {
		return !w.jobsListener.Connected() && w.jobsListener.RearmNeeded()
	}, "listener marks rearm after drop")
	time.Sleep(100 * time.Millisecond)
	if got := dialer.AttemptCount(); got != 1 {
		t.Fatalf("dial attempts while idle after drop = %d, want 1", got)
	}

	// Request wake lazily re-arms the jobs listener and notifies the worker.
	w.WakeFromRequest(ctx)
	waitForCondition(t, 2*time.Second, func() bool {
		return w.jobsListener.Connected() && dialer.AttemptCount() == 2
	}, "listener rearmed by WakeFromRequest")
	waitForSignal(t, activityCh, "drain after WakeFromRequest notify")

	dialer.Conn(1).Push(`{"job":"notification_outbox"}`)
	waitForSignal(t, activityCh, "drain after LISTEN notification")

	w.Stop()
	select {
	case <-runDone:
	case <-time.After(3 * time.Second):
		t.Fatal("Run did not exit after Stop")
	}
	if w.jobsListener.Connected() {
		t.Fatal("listener still connected after Stop")
	}
	if got := dialer.Conn(1).CloseCalls(); got != 1 {
		t.Fatalf("listener close calls = %d, want 1", got)
	}
	w.Stop()
	w.WakeFromRequest(ctx)
	time.Sleep(80 * time.Millisecond)
	if got := dialer.AttemptCount(); got != 2 {
		t.Fatalf("dial attempts after Stop = %d, want 2 (no reconnect)", got)
	}
}

func TestWorkerJobsListenerConnectFailureRearmsOnlyOnRequest(t *testing.T) {
	pool := testdb.NewPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)
	dialer := &fakeJobsDialer{fail: true}

	w := NewWorker(config.Config{}, pool, &fakeSender{}, nil, telemetry, clock.Now)
	w.jobsListener = syncpkg.NewListener("postgres://example", "teilo_jobs", w.handleJobsNotify, telemetry, dialer.dial)
	w.jobsListener.ConnectTimeout = 100 * time.Millisecond
	activityCh := make(chan struct{}, 16)
	w.SetOnActivity(func(context.Context, *store.Queries) {
		select {
		case activityCh <- struct{}{}:
		default:
		}
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	runDone := make(chan struct{})
	go func() {
		w.Run(ctx)
		close(runDone)
	}()
	t.Cleanup(func() {
		cancel()
		w.Stop()
		select {
		case <-runDone:
		case <-time.After(2 * time.Second):
		}
	})

	waitForCondition(t, 2*time.Second, func() bool {
		return dialer.AttemptCount() == 1 && w.jobsListener.RearmNeeded()
	}, "initial failed connect")
	time.Sleep(100 * time.Millisecond)
	if got := dialer.AttemptCount(); got != 1 {
		t.Fatalf("dial attempts while idle after failed connect = %d, want 1", got)
	}
	w.WakeFromRequest(ctx)
	waitForCondition(t, 2*time.Second, func() bool { return dialer.AttemptCount() == 2 }, "second lazy attempt")
	if w.jobsListener.Connected() {
		t.Fatal("listener connected while dialer fails")
	}
	dialer.SetFail(false)
	w.WakeFromRequest(ctx)
	waitForCondition(t, 2*time.Second, func() bool {
		return dialer.AttemptCount() == 3 && w.jobsListener.Connected()
	}, "listener connects after dialer recovers")
	waitForSignal(t, activityCh, "drain after request wake")
	cancel()
	select {
	case <-runDone:
	case <-time.After(2 * time.Second):
		t.Fatal("Run did not exit")
	}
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

func TestWorkerIdleIssuesZeroDBQueries(t *testing.T) {
	pool, counter := newTracedPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	w := newTestWorker(pool, &fakeSender{}, nil, telemetry, clock.Now)
	activityCh := make(chan struct{}, 4)
	w.SetOnActivity(func(context.Context, *store.Queries) {
		select {
		case activityCh <- struct{}{}:
		default:
		}
	})

	ctx, cancel := context.WithCancel(context.Background())
	runDone := make(chan struct{})
	go func() {
		w.Run(ctx)
		close(runDone)
	}()
	t.Cleanup(func() {
		cancel()
		w.Stop()
		select {
		case <-runDone:
		case <-time.After(2 * time.Second):
		}
	})

	// No wake: worker stays idle and issues no SQL at all.
	time.Sleep(200 * time.Millisecond)
	if got := counter.Count(); got != 0 {
		t.Fatalf("DB queries while idle = %d, want 0", got)
	}
	w.Notify()
	waitForSignal(t, activityCh, "drain after explicit Notify")
	if counter.Count() == 0 {
		t.Fatal("query counter recorded no queries during drain; tracer not active")
	}
	counter.Reset()
	time.Sleep(200 * time.Millisecond)
	if got := counter.Count(); got != 0 {
		t.Fatalf("DB queries after drain while idle = %d, want 0", got)
	}
	cancel()
	select {
	case <-runDone:
	case <-time.After(2 * time.Second):
		t.Fatal("Run did not exit")
	}
}

type stubFCMClient struct {
	mu       sync.Mutex
	messages []*messaging.Message
	err      error
}

func (s *stubFCMClient) Send(_ context.Context, msg *messaging.Message) (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.messages = append(s.messages, msg)
	if s.err != nil {
		return "", s.err
	}
	return "projects/test/messages/1", nil
}

func TestNewFCMSenderDisabledWhenNoCredentials(t *testing.T) {
	for _, path := range []string{"", "   "} {
		sender, err := NewFCMSender(context.Background(), config.Config{FCMCredentialsFile: path})
		if err != nil {
			t.Fatalf("NewFCMSender(%q) error = %v", path, err)
		}
		if sender != nil {
			t.Fatalf("NewFCMSender(%q) sender = %#v, want nil", path, sender)
		}
	}
}

func TestFCMSenderSendMapping(t *testing.T) {
	t.Run("success", func(t *testing.T) {
		client := &stubFCMClient{}
		sender := &fcmSender{client: client, isUnregistered: defaultFCMUnregistered}
		msg := Message{
			Title: "Trip", Body: "Alice added Dinner · €45.00",
			Data: map[string]string{"type": "expense_added", "group_id": "group-1", "expense_id": "expense-1", "seq": "17"},
		}
		var nilCtx context.Context
		result, err := sender.Send(nilCtx, "device-token", msg)
		if err != nil {
			t.Fatalf("Send: %v", err)
		}
		if result.Unregistered {
			t.Fatal("Unregistered = true, want false")
		}
		if len(client.messages) != 1 {
			t.Fatalf("sent messages = %d, want 1", len(client.messages))
		}
		got := client.messages[0]
		if got.Fid != "device-token" || got.Notification == nil || got.Notification.Title != "Trip" || got.Notification.Body != "Alice added Dinner · €45.00" {
			t.Fatalf("fcm message = %+v", got)
		}
		if !reflect.DeepEqual(got.Data, msg.Data) {
			t.Fatalf("fcm data = %#v, want %#v", got.Data, msg.Data)
		}
	})

	t.Run("unregistered token", func(t *testing.T) {
		client := &stubFCMClient{err: errors.New("unregistered")}
		sender := &fcmSender{client: client, isUnregistered: func(error) bool { return true }}
		result, err := sender.Send(context.Background(), "dead-token", Message{})
		if err != nil {
			t.Fatalf("Send unregistered error = %v, want nil", err)
		}
		if !result.Unregistered {
			t.Fatal("Unregistered = false, want true")
		}
	})

	t.Run("transient error", func(t *testing.T) {
		sentinel := errors.New("fcm unavailable")
		client := &stubFCMClient{err: sentinel}
		sender := &fcmSender{client: client, isUnregistered: func(error) bool { return false }}
		result, err := sender.Send(context.Background(), "live-token", Message{})
		if !errors.Is(err, sentinel) {
			t.Fatalf("Send error = %v, want %v", err, sentinel)
		}
		if result.Unregistered {
			t.Fatal("Unregistered = true on transient error")
		}
	})

	t.Run("missing client is safe", func(t *testing.T) {
		sender := &fcmSender{}
		if _, err := sender.Send(context.Background(), "token", Message{}); err == nil {
			t.Fatal("Send with nil client error = nil, want error")
		}
		if defaultFCMUnregistered(errors.New("generic transport error")) {
			t.Fatal("defaultFCMUnregistered(generic) = true, want false")
		}
	})
}

func TestBuildFCMMessageStructure(t *testing.T) {
	msg := Message{
		Title: "Trip",
		Body:  "Alice added Dinner · €45.00",
		Data: map[string]string{
			"type": "expense_added", "group_id": "group-1",
			"expense_id": "expense-1", "seq": "17",
		},
	}
	fcm := buildFCMMessage("device-token", msg)
	if fcm.Fid != "device-token" {
		t.Fatalf("Fid = %q, want device-token", fcm.Fid)
	}
	if fcm.Notification == nil || fcm.Notification.Title != "Trip" || fcm.Notification.Body != "Alice added Dinner · €45.00" {
		t.Fatalf("Notification = %+v", fcm.Notification)
	}
	wantData := map[string]string{
		"type": "expense_added", "group_id": "group-1",
		"expense_id": "expense-1", "seq": "17",
	}
	if !reflect.DeepEqual(fcm.Data, wantData) {
		t.Fatalf("Data = %#v, want %#v", fcm.Data, wantData)
	}
	fcm.Data["type"] = "mutated"
	if msg.Data["type"] != "expense_added" {
		t.Fatal("buildFCMMessage mutated the caller's Data map")
	}
	if fcm.Android == nil || fcm.Android.Priority != "high" {
		t.Fatalf("Android = %+v, want high priority", fcm.Android)
	}
	if fcm.Android.Notification == nil || fcm.Android.Notification.ChannelID != "teilo_default" {
		t.Fatalf("Android.Notification = %+v, want channel teilo_default", fcm.Android.Notification)
	}
	if fcm.APNS == nil || fcm.APNS.Payload == nil || fcm.APNS.Payload.Aps == nil {
		t.Fatalf("APNS = %+v, want aps payload", fcm.APNS)
	}
	if fcm.APNS.Payload.Aps.Sound != "default" {
		t.Fatalf("APNs sound = %q, want default", fcm.APNS.Payload.Aps.Sound)
	}
	if fcm.APNS.Payload.Aps.ThreadID != "group-1" {
		t.Fatalf("APNs thread-id = %q, want group-1", fcm.APNS.Payload.Aps.ThreadID)
	}
}

func TestWorkerNilSafetyAndHelpers(t *testing.T) {
	var w *Worker
	w.Notify()
	w.WakeFromRequest(context.Background())
	w.Stop()
	w.SetOnActivity(func(context.Context, *store.Queries) {})
	w.Run(context.Background())

	if got := classifyDeletionError(errors.New("transport unavailable")); got != "admin_unavailable" {
		t.Fatalf("transport classification = %q, want admin_unavailable", got)
	}
	if got := classifyDeletionError(&auth.AdminHTTPError{Status: http.StatusServiceUnavailable}); got != "admin_status_503" {
		t.Fatalf("HTTP 503 classification = %q, want admin_status_503", got)
	}
	if got := classifyDeletionError(&auth.AdminHTTPError{Status: 0}); got != "admin_unavailable" {
		t.Fatalf("invalid status classification = %q, want admin_unavailable", got)
	}
	if got := retryBackoff(0); got != 60*time.Second {
		t.Fatalf("retryBackoff(0) = %s, want 60s", got)
	}
	if sender, err := NewFCMSender(context.Background(), config.Config{FCMCredentialsFile: "missing-test-credentials.json"}); err == nil || sender != nil {
		t.Fatalf("NewFCMSender missing file = %v/%v, want error and nil sender", sender, err)
	}
}

func TestWorkerLogsAndLastErrorContainNoPII(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "AliceSecretName", "alice-secret@example.com", "en", "")
	insertProfile(t, pool, bob, "BobSecretName", "bob-secret@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "SecretTrip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "push-token-secret-999")
	rowID := insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "SecretDinnerDescription", "amount_minor": 987654, "currency": "EUR",
		"split_mode": "equal", "seq": 12,
	}, time.Time{})
	insertDeletionJobAt(t, pool, bob, time.Time{})

	// The sender error deliberately embeds secrets to prove error text is
	// never copied into logs or last_error.
	sender := &fakeSender{fn: func(context.Context, string, Message) (PushResult, error) {
		return PushResult{}, errors.New("upstream leaked push-token-secret-999 SecretDinnerDescription alice-secret@example.com")
	}}
	admin, _ := newFakeAdmin(t, func(int, string) int { return http.StatusInternalServerError })
	w := newTestWorker(pool, sender, admin, telemetry, clock.Now)
	w.drain(ctx)

	row := loadOutbox(t, pool, rowID)
	if row.LastError == nil || *row.LastError != "push_failed" {
		t.Fatalf("outbox last_error = %v, want push_failed", row.LastError)
	}
	job := loadDeletionJob(t, pool, bob)
	if job.LastError == nil || *job.LastError != "admin_status_500" {
		t.Fatalf("deletion last_error = %v, want admin_status_500", job.LastError)
	}

	logText := logs.String()
	if logText == "" {
		t.Fatal("expected worker logs on failures")
	}
	secrets := []string{
		"alice-secret@example.com", "bob-secret@example.com",
		"AliceSecretName", "BobSecretName", "SecretTrip",
		"push-token-secret-999", "SecretDinnerDescription",
		"987654", "9,876.54", "synthetic-test-admin-key",
	}
	for _, secret := range secrets {
		if strings.Contains(logText, secret) {
			t.Fatalf("logs leaked %q: %s", secret, logText)
		}
	}
	for _, lastErr := range []string{*row.LastError, *job.LastError} {
		for _, secret := range secrets {
			if strings.Contains(lastErr, secret) {
				t.Fatalf("last_error leaked %q: %q", secret, lastErr)
			}
		}
	}

	allowedKeys := map[string]bool{
		"time": true, "level": true, "msg": true,
		"worker_job": true, "error_code": true,
	}
	for _, line := range strings.Split(strings.TrimSpace(logText), "\n") {
		if line == "" {
			continue
		}
		var record map[string]any
		if err := json.Unmarshal([]byte(line), &record); err != nil {
			t.Fatalf("log line is not JSON: %q (%v)", line, err)
		}
		for key := range record {
			if !allowedKeys[key] {
				t.Fatalf("log record contains unexpected key %q: %s", key, line)
			}
		}
		if job, ok := record["worker_job"].(string); ok && job != "notification_outbox" && job != "deletion" {
			t.Fatalf("unexpected worker_job value %q", job)
		}
		if code, ok := record["error_code"].(string); ok && code != "internal_error" && code != "push_disabled" {
			t.Fatalf("unexpected error_code value %q", code)
		}
	}
}

type fakeJobsConn struct {
	mu         sync.Mutex
	execCalls  []string
	notifCh    chan *pgconn.Notification
	dropCh     chan struct{}
	dropOnce   sync.Once
	closedCh   chan struct{}
	closeOnce  sync.Once
	closeCalls int
}

func newFakeJobsConn() *fakeJobsConn {
	return &fakeJobsConn{
		notifCh:  make(chan *pgconn.Notification, 8),
		dropCh:   make(chan struct{}),
		closedCh: make(chan struct{}),
	}
}

func (c *fakeJobsConn) Exec(ctx context.Context, sql string, arguments ...any) (pgconn.CommandTag, error) {
	c.mu.Lock()
	c.execCalls = append(c.execCalls, sql)
	c.mu.Unlock()
	return pgconn.NewCommandTag("LISTEN"), nil
}

func (c *fakeJobsConn) WaitForNotification(ctx context.Context) (*pgconn.Notification, error) {
	select {
	case n := <-c.notifCh:
		return n, nil
	case <-c.dropCh:
		return nil, errors.New("connection dropped")
	case <-c.closedCh:
		return nil, errors.New("connection closed")
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (c *fakeJobsConn) Close(context.Context) error {
	c.closeOnce.Do(func() {
		c.mu.Lock()
		c.closeCalls++
		c.mu.Unlock()
		close(c.closedCh)
	})
	return nil
}

func (c *fakeJobsConn) Push(payload string) {
	c.notifCh <- &pgconn.Notification{Channel: "teilo_jobs", Payload: payload}
}

func (c *fakeJobsConn) Drop() {
	c.dropOnce.Do(func() { close(c.dropCh) })
}

func (c *fakeJobsConn) ExecCalls() []string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]string(nil), c.execCalls...)
}

func (c *fakeJobsConn) CloseCalls() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.closeCalls
}

type fakeJobsDialer struct {
	mu       sync.Mutex
	attempts int
	fail     bool
	conns    []*fakeJobsConn
}

func (d *fakeJobsDialer) dial(ctx context.Context, _ string) (syncpkg.ListenerConn, error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.attempts++
	if d.fail {
		_ = ctx
		return nil, errors.New("dial failed")
	}
	conn := newFakeJobsConn()
	d.conns = append(d.conns, conn)
	return conn, nil
}

func (d *fakeJobsDialer) AttemptCount() int {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.attempts
}

func (d *fakeJobsDialer) SetFail(fail bool) {
	d.mu.Lock()
	d.fail = fail
	d.mu.Unlock()
}

func (d *fakeJobsDialer) Conn(i int) *fakeJobsConn {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.conns[i]
}

func TestRecipientAndWorkerEdgeCases(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e01")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e02")
	if got, err := resolveRecipients(nilCtx, store.New(pool), groupID, "expense_added", userID); err != nil || len(got) != 0 {
		t.Fatalf("resolveRecipients(nil ctx) = %v, %v", got, err)
	}
	closedPool := testdb.NewPool(t)
	closedPool.Close()
	if _, err := resolveRecipients(ctx, store.New(closedPool), groupID, "expense_added", userID); err == nil {
		t.Fatal("resolveRecipients(closed pool) error = nil")
	}

	if worker := NewWorker(config.Config{}, nil, nil, nil, nil, nil); worker.nowTime().IsZero() {
		t.Fatal("NewWorker(nil clock) nowTime() is zero")
	}
	var nilWorker *Worker
	if nilWorker.nowTime().IsZero() {
		t.Fatal("nil Worker.nowTime() is zero")
	}
	nilWorker.recordDeletionDrainFailure(nilCtx)

	// Run returns immediately when stopped, and handles nil ctx via bounded stop.
	stopped := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(time.Unix(0, 0)))
	stopped.jobsListener = nil
	stopped.Stop()
	stopped.Run(nilCtx)
	stoppedAgain := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(time.Unix(1, 0)))
	stoppedAgain.jobsListener = nil
	close(stoppedAgain.stop)
	stoppedAgain.Run(nilCtx)

	// Drain is nil/canceled-context safe and never touches a nil pool.
	(&Worker{}).drain(ctx)
	canceled := cancelledContext()
	(&Worker{pool: &pgxpool.Pool{}}).drain(canceled)

	// ObserveOutboxAge handles empty, invalid and future rows.
	tel, _ := newTestTelemetry(t)
	observer := &Worker{telemetry: tel}
	now := time.Now().UTC()
	observer.observeOutboxAge(now, nil)
	observer.observeOutboxAge(now, []store.NotificationOutbox{
		{CreatedAt: pgtype.Timestamptz{}},
		{CreatedAt: pgtype.Timestamptz{}},
	})
	observer.observeOutboxAge(now, []store.NotificationOutbox{
		{CreatedAt: pgtype.Timestamptz{Time: now.Add(time.Hour), Valid: true}},
		{CreatedAt: pgtype.Timestamptz{}},
		{CreatedAt: pgtype.Timestamptz{Time: now.Add(2 * time.Hour), Valid: true}},
	})

	// Nil ctx and nil Attr fallbacks in tracing/logging helpers are safe.
	worker := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(now))
	worker.WakeFromRequest(nilCtx)
	worker.jobsListener.Stop()
	_, finish := startWorkerSpan(nilCtx, workerJobOutbox)
	finish(nil)
	fake := &fakeSender{}
	if _, err := sendTraced(nilCtx, fake, -1, "token", Message{}); err != nil {
		t.Fatalf("sendTraced(nil ctx) error = %v", err)
	}
	logger := slog.New(slog.NewTextHandler(&safeBuffer{}, nil))
	worker.telemetry = &obs.Telemetry{Logger: logger, Attr: nil}
	worker.logEvent(nilCtx, slog.LevelWarn, "msg", workerJobOutbox, "error_code")
	(&Worker{telemetry: &obs.Telemetry{}}).logEvent(ctx, slog.LevelError, "msg", workerJobDeletion, "")
}

func TestFCMSenderNilAndFallbackEdges(t *testing.T) {
	var nilCtx context.Context
	if sender, err := NewFCMSender(nilCtx, config.Config{FCMCredentialsFile: "missing-file.json"}); err == nil || sender != nil {
		t.Fatalf("NewFCMSender(nil ctx missing file) = %v, %v", sender, err)
	}
	client := &stubFCMClient{err: errors.New("send failed")}
	sender := &fcmSender{client: client}
	if _, err := sender.Send(context.Background(), "token", Message{}); err == nil {
		t.Fatal("fcmSender.Send with nil isUnregistered error = nil")
	}
	var nilSender *fcmSender
	if _, err := nilSender.Send(context.Background(), "token", Message{}); err == nil {
		t.Fatal("nil fcmSender.Send error = nil")
	}
}

func fixedClock(t time.Time) func() time.Time {
	return func() time.Time { return t }
}

func cancelledContext() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
