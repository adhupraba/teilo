package sync

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestSyncHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")

	var nilEvents *CommitEvents
	nilEvents.Append(CommitEvent{Seq: 1})
	if nilEvents.Events() != nil {
		t.Fatal("nil CommitEvents.Events() != nil")
	}
	if CommitCollectorFromContext(nilCtx) != nil {
		t.Fatal("CommitCollectorFromContext(nil) != nil")
	}
	if got := WithCommitCollector(nilCtx, nil); got == nil {
		t.Fatal("WithCommitCollector(nilCtx, nil) = nil")
	}
	events := &CommitEvents{}
	if events.Events() != nil {
		t.Fatal("empty CommitEvents.Events() != nil")
	}
	events.Append(CommitEvent{Seq: 2, GroupID: groupID})
	if got := events.Events(); len(got) != 1 || got[0].Seq != 2 {
		t.Fatalf("Events() = %+v", got)
	}

	if WithBootstrapPauseHook(nilCtx, nil) == nil {
		t.Fatal("WithBootstrapPauseHook(nilCtx, nil) = nil")
	}
	if WithSnapshotPauseHook(nilCtx, nil) == nil {
		t.Fatal("WithSnapshotPauseHook(nilCtx, nil) = nil")
	}
	runBootstrapPauseHook(ctx)
	runSnapshotPauseHook(ctx)

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}
	if _, err := dataMap(make(chan int)); err == nil {
		t.Fatal("dataMap(chan) error = nil")
	}
	if _, err := dataMap([]int{1, 2}); err == nil {
		t.Fatal("dataMap(array) error = nil")
	}
	if _, err := decodeSyncNotificationPrefs([]byte("{invalid")); err == nil {
		t.Fatal("decodeSyncNotificationPrefs(invalid) error = nil")
	}
	if prefs, err := decodeSyncNotificationPrefs(nil); err != nil || prefs != defaultSyncNotificationPrefs() {
		t.Fatalf("decodeSyncNotificationPrefs(nil) = %+v, %v", prefs, err)
	}
	if _, err := profileFromStore(store.Profile{NotificationPrefs: []byte("{invalid")}); err == nil {
		t.Fatal("profileFromStore(invalid prefs) error = nil")
	}
	if _, err := expensesFromRows([]store.ListSyncExpensesRow{{Payers: []byte("{invalid")}}); err == nil {
		t.Fatal("expensesFromRows(invalid payers) error = nil")
	}
	if _, err := expensesFromRows([]store.ListSyncExpensesRow{{Splits: []byte("{invalid")}}); err == nil {
		t.Fatal("expensesFromRows(invalid splits) error = nil")
	}
	emptyExpenses, err := expensesFromRows([]store.ListSyncExpensesRow{{Payers: []byte("null"), Splits: []byte("null")}})
	if err != nil || len(emptyExpenses) != 1 || emptyExpenses[0].Payers == nil || emptyExpenses[0].Splits == nil {
		t.Fatalf("expensesFromRows(null) = %+v, %v", emptyExpenses, err)
	}
	activities := activitiesFromRows([]store.Activity{{ID: userID, Payload: nil}})
	if len(activities) != 1 || string(activities[0].Payload) != "{}" {
		t.Fatalf("activitiesFromRows(empty payload) = %+v", activities)
	}
	rows := groupWithMembershipsFromRows([]store.Group{{ID: groupID}}, nil)
	if len(rows) != 1 || rows[0].Memberships == nil {
		t.Fatalf("groupWithMembershipsFromRows(no members) = %+v", rows)
	}

	if _, err := Pull(nilCtx, nil, uuid.Nil, 0, 0); err == nil {
		t.Fatal("Pull(nil caller) error = nil")
	}
	if _, err := Pull(ctx, nil, userID, 0, 0); err == nil {
		t.Fatal("Pull(nil queries) error = nil")
	}
	if err := withReadSnapshot(ctx, nil, func(*store.Queries) error { return nil }); err == nil {
		t.Fatal("withReadSnapshot(nil pool) error = nil")
	}
	if _, err := Bootstrap(nilCtx, nil, uuid.Nil); err == nil {
		t.Fatal("Bootstrap(nil caller) error = nil")
	}
	if _, err := Bootstrap(nilCtx, nil, userID); err == nil {
		t.Fatal("Bootstrap(nil pool) error = nil")
	}
	if _, err := Snapshot(nilCtx, nil, userID, groupID); err == nil {
		t.Fatal("Snapshot(nil pool) error = nil")
	}
	if _, err := buildChange(ctx, store.New(nil), store.ListVisibleChangesRow{
		EntityType: "unsupported", EntityID: userID, GroupID: groupID, Op: "upsert",
	}); err == nil {
		t.Fatal("buildChange(unsupported type) error = nil")
	}

	// A panic inside a read-snapshot rolls back the transaction and propagates.
	pool := testdb.NewPool(t)
	func() {
		defer func() {
			if rec := recover(); rec == nil {
				t.Fatal("withReadSnapshot did not propagate panic")
			}
		}()
		_ = withReadSnapshot(ctx, pool, func(*store.Queries) error {
			panic("snapshot panic")
		})
	}()
}

func TestListenerAndChangesListenerEdgeCases(t *testing.T) {
	var nilCtx context.Context
	var nilListener *Listener
	nilListener.Start(context.Background())
	nilListener.Ensure(context.Background())
	nilListener.Stop()
	if nilListener.Connected() || nilListener.RearmNeeded() {
		t.Fatal("nil Listener reported connected/rearm")
	}

	listener := NewListener("postgres://invalid", "bad channel", nil, nil, func(context.Context, string) (ListenerConn, error) {
		t.Fatal("dial should not be called for an invalid channel")
		return nil, errors.New("unreachable")
	})
	listener.Start(nilCtx)
	if listener.Connected() || !listener.RearmNeeded() {
		t.Fatalf("invalid channel listener connected=%v rearm=%v", listener.Connected(), listener.RearmNeeded())
	}
	listener.Stop()

	var nilChanges *ChangesListener
	nilChanges.Start(context.Background())
	nilChanges.Ensure(context.Background())
	nilChanges.WakeFromRequest(context.Background())
	nilChanges.Stop()
	if nilChanges.Connected() || nilChanges.RearmNeeded() {
		t.Fatal("nil ChangesListener reported connected/rearm")
	}
	empty := &ChangesListener{}
	empty.Start(context.Background())
	empty.Ensure(context.Background())
	empty.WakeFromRequest(context.Background())
	empty.Stop()
	if empty.Connected() || empty.RearmNeeded() {
		t.Fatal("empty ChangesListener reported connected/rearm")
	}

	c := &ChangesListener{}
	for _, payload := range []string{"{invalid", `{"seq":0}`, `{"seq":1,"groups":["not-a-uuid"]}`, `{"seq":1,"groups":["00000000-0000-0000-0000-000000000000"]}`} {
		c.handleNotification(payload)
	}
}

func TestHubEdgeCases(t *testing.T) {
	var nilHub *Hub
	nilHub.Publish(1, nil)
	nilHub.PublishLocal(1, []uuid.UUID{uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")})
	nilHub.ServeHTTP(nil, nil, uuid.Nil)

	hub := NewHub(nil, nil)
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	hub.PublishLocal(1, []uuid.UUID{groupID}) // no clients -> no query
	hub.publish(2, []uuid.UUID{uuid.Nil})     // all nil groups -> no query
	hub.lookupMembers = func(context.Context, []uuid.UUID) ([]uuid.UUID, error) {
		return nil, errors.New("lookup failed")
	}
	client := &sseClient{userID: userID, events: make(chan []byte, 1), done: make(chan struct{})}
	hub.register(client)
	hub.publish(3, []uuid.UUID{groupID}) // error path with nil telemetry
	hub.lookupMembers = nil
	hub.publish(4, []uuid.UUID{groupID})
	hub.lookupMembers = func(context.Context, []uuid.UUID) ([]uuid.UUID, error) {
		return []uuid.UUID{userID, userID}, nil
	}
	hub.publish(5, []uuid.UUID{groupID})
	if len(client.events) != 1 {
		t.Fatalf("client events = %d, want 1", len(client.events))
	}
	// Filling the buffer drops the slow client rather than blocking.
	hub.publish(6, []uuid.UUID{groupID})
	select {
	case <-client.done:
	default:
		t.Fatal("slow client was not dropped when its event buffer filled")
	}
	hub.publish(7, []uuid.UUID{groupID})
	for i := 0; i < hubSeenSeqCapacity+5; i++ {
		if !hub.markSeqSeen(int64(1000 + i)) {
			t.Fatalf("markSeqSeen(%d) returned false for fresh seq", 1000+i)
		}
	}
	if hub.markSeqSeen(int64(1000 + hubSeenSeqCapacity + 4)) {
		t.Fatal("markSeqSeen duplicate returned true")
	}
	hub.unregister(&sseClient{userID: uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f"), events: make(chan []byte), done: make(chan struct{})})

	// Zero-value Hub uses safe defaults in ServeHTTP and returns on cancel.
	zeroHub := &Hub{}
	req := httptest.NewRequest(http.MethodGet, "/v1/sync/watch", nil).WithContext(cancelled())
	rec := httptest.NewRecorder()
	zeroHub.ServeHTTP(rec, req, userID)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "text/event-stream" {
		t.Fatalf("zero Hub ServeHTTP = %d %q", rec.Code, rec.Header().Get("Content-Type"))
	}

	// Write and flush failures propagate from writeSSEChunk.
	writeFail := &failingResponseWriter{writeErr: errors.New("write failed")}
	if err := writeSSEChunk(http.NewResponseController(writeFail), writeFail, []byte("x"), time.Second); err == nil {
		t.Fatal("writeSSEChunk(write fail) error = nil")
	}
	flushFail := &failingResponseWriter{flushErr: errors.New("flush failed")}
	if err := writeSSEChunk(http.NewResponseController(flushFail), flushFail, []byte("x"), time.Second); err == nil {
		t.Fatal("writeSSEChunk(flush fail) error = nil")
	}
}

func TestHubPublishLogsLookupFailure(t *testing.T) {
	tel, err := obs.New(config.Config{LogLevel: "error", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	hub := NewHub(nil, tel)
	client := &sseClient{userID: uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f"), events: make(chan []byte, 1), done: make(chan struct{})}
	hub.register(client)
	hub.lookupMembers = func(context.Context, []uuid.UUID) ([]uuid.UUID, error) {
		return nil, errors.New("lookup failed")
	}
	hub.publish(9, []uuid.UUID{uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")})
}

type failingResponseWriter struct {
	header   http.Header
	writeErr error
	flushErr error
}

func (w *failingResponseWriter) Header() http.Header {
	if w.header == nil {
		w.header = make(http.Header)
	}
	return w.header
}
func (w *failingResponseWriter) Write(p []byte) (int, error) {
	if w.writeErr != nil {
		return 0, w.writeErr
	}
	return len(p), nil
}
func (w *failingResponseWriter) WriteHeader(int)             {}
func (w *failingResponseWriter) Flush()                      {}
func (w *failingResponseWriter) FlushError() error           { return w.flushErr }
func (w *failingResponseWriter) Unwrap() http.ResponseWriter { return nil }

func cancelled() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
