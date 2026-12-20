package sync

import (
	"bufio"
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func hubTestTelemetry(t *testing.T) *obs.Telemetry {
	t.Helper()
	tel, err := obs.New(config.Config{LogLevel: "error", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	tel.Logger = slog.New(slog.NewTextHandler(io.Discard, nil))
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	return tel
}

type hubTestFixture struct {
	pool    *pgxpool.Pool
	hub     *Hub
	alice   uuid.UUID
	bob     uuid.UUID
	carol   uuid.UUID
	group1  uuid.UUID
	group2  uuid.UUID
	queries atomic.Int64
}

func newHubTestFixture(t *testing.T) *hubTestFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	ctx := context.Background()
	f := &hubTestFixture{
		pool:   pool,
		alice:  idgen.NewUUIDv7(),
		bob:    idgen.NewUUIDv7(),
		carol:  idgen.NewUUIDv7(),
		group1: idgen.NewUUIDv7(),
		group2: idgen.NewUUIDv7(),
	}
	for _, u := range []uuid.UUID{f.alice, f.bob, f.carol} {
		if _, err := pool.Exec(ctx,
			`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 0, 'en')`,
			u, u.String()+"@example.com", "User"); err != nil {
			t.Fatalf("insert profile fixture: %v", err)
		}
	}
	for _, g := range []uuid.UUID{f.group1, f.group2} {
		if _, err := pool.Exec(ctx,
			`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`,
			g, f.alice); err != nil {
			t.Fatalf("insert group fixture: %v", err)
		}
	}
	// Alice is an active member of both groups, Bob only of group1, and Carol
	// has left group1. Repeated group ids therefore still wake Alice once.
	if _, err := pool.Exec(ctx, `
		INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		VALUES ($1, $3, 'owner', false, NULL, 1),
		       ($2, $3, 'member', false, NULL, 1),
		       ($1, $4, 'member', false, NULL, 1),
		       ($1, $5, 'member', false, now(), 1)`,
		f.group1, f.group2, f.alice, f.bob, f.carol); err != nil {
		t.Fatalf("insert membership fixtures: %v", err)
	}
	tel := hubTestTelemetry(t)
	f.hub = NewHub(pool, tel)
	f.hub.HeartbeatInterval = time.Hour
	orig := f.hub.lookupMembers
	f.hub.lookupMembers = func(ctx context.Context, groupIDs []uuid.UUID) ([]uuid.UUID, error) {
		f.queries.Add(1)
		if orig == nil {
			return store.New(pool).ListActiveMemberIDsForGroups(ctx, groupIDs)
		}
		return orig(ctx, groupIDs)
	}
	return f
}

type sseStream struct {
	resp       *http.Response
	lines      chan string
	errCh      chan error
	closed     chan struct{}
	cancel     context.CancelFunc
	closeMu    sync.Mutex
	closedFlag bool
}

func openSSE(t *testing.T, url string) *sseStream {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		cancel()
		t.Fatalf("new SSE request: %v", err)
	}
	resp, err := http.DefaultClient.Do(req) //nolint:bodyclose // sseStream.close closes the body via t.Cleanup.
	if err != nil {
		cancel()
		t.Fatalf("open SSE stream: %v", err)
	}
	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		_ = resp.Body.Close()
		cancel()
		t.Fatalf("SSE status = %d, want 200; body=%s", resp.StatusCode, body)
	}
	s := &sseStream{
		resp:   resp,
		lines:  make(chan string, 64),
		errCh:  make(chan error, 1),
		closed: make(chan struct{}),
		cancel: cancel,
	}
	go func() {
		defer close(s.closed)
		defer close(s.lines)
		scanner := bufio.NewScanner(resp.Body)
		scanner.Buffer(make([]byte, 0, 4096), 64*1024)
		for scanner.Scan() {
			line := strings.TrimSuffix(scanner.Text(), "\r")
			select {
			case s.lines <- line:
			case <-ctx.Done():
				return
			}
		}
		if err := scanner.Err(); err != nil && ctx.Err() == nil {
			s.errCh <- err
		}
	}()
	t.Cleanup(s.close)
	return s
}

func (s *sseStream) close() {
	s.closeMu.Lock()
	if s.closedFlag {
		s.closeMu.Unlock()
		return
	}
	s.closedFlag = true
	s.closeMu.Unlock()
	s.cancel()
	_ = s.resp.Body.Close()
	select {
	case <-s.closed:
	case <-time.After(2 * time.Second):
	}
}

func (s *sseStream) nextLine(t *testing.T, timeout time.Duration) string {
	t.Helper()
	select {
	case line, ok := <-s.lines:
		if !ok {
			select {
			case err := <-s.errCh:
				if err != nil {
					t.Fatalf("SSE stream closed: %v", err)
				}
			default:
			}
			t.Fatal("SSE stream closed unexpectedly")
		}
		return line
	case <-time.After(timeout):
		t.Fatalf("timeout waiting for SSE line after %s", timeout)
		return ""
	}
}

func (s *sseStream) expectInitial(t *testing.T) {
	t.Helper()
	if line := s.nextLine(t, 2*time.Second); line != ": connected" {
		t.Fatalf("initial SSE line = %q, want %q", line, ": connected")
	}
	if blank := s.nextLine(t, 2*time.Second); blank != "" {
		t.Fatalf("initial SSE terminator = %q, want blank line", blank)
	}
}

func (s *sseStream) expectCursor(t *testing.T, seq int64, timeout time.Duration) {
	t.Helper()
	if line := s.nextLine(t, timeout); line != "event: cursor" {
		t.Fatalf("SSE event line = %q, want event: cursor", line)
	}
	wantData := fmt.Sprintf(`data: {"seq": %d}`, seq)
	if line := s.nextLine(t, timeout); line != wantData {
		t.Fatalf("SSE data line = %q, want %q", line, wantData)
	}
	if blank := s.nextLine(t, timeout); blank != "" {
		t.Fatalf("SSE event terminator = %q, want blank line", blank)
	}
}

func (s *sseStream) expectNoLine(t *testing.T, wait time.Duration) {
	t.Helper()
	select {
	case line, ok := <-s.lines:
		if !ok {
			return
		}
		if line != "" {
			t.Fatalf("unexpected SSE line %q", line)
		}
	case <-time.After(wait):
	}
}

func newHubServer(t *testing.T, hub *Hub, userID uuid.UUID) *httptest.Server {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hub.ServeHTTP(w, r, userID)
	}))
	t.Cleanup(srv.Close)
	return srv
}

func waitForCondition(t *testing.T, timeout time.Duration, cond func() bool, msg string) {
	t.Helper()
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(2 * time.Millisecond)
	}
	t.Fatalf("condition not met within %s: %s", timeout, msg)
}

func (h *Hub) testClientCount() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	total := 0
	for _, clients := range h.clients {
		total += len(clients)
	}
	return total
}

func hubTestGaugeValue(t *testing.T, tel *obs.Telemetry, name string) float64 {
	t.Helper()
	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("gather metrics: %v", err)
	}
	for _, family := range families {
		if family.GetName() != name {
			continue
		}
		metrics := family.GetMetric()
		if len(metrics) == 0 || metrics[0].GetGauge() == nil {
			return 0
		}
		return metrics[0].GetGauge().GetValue()
	}
	return 0
}

func TestHubServeHTTPStreamsHeartbeatWithoutQueries(t *testing.T) {
	pool := testdb.NewPool(t)
	tel := hubTestTelemetry(t)
	hub := NewHub(pool, tel)
	hub.HeartbeatInterval = 20 * time.Millisecond

	var queries atomic.Int64
	orig := hub.lookupMembers
	hub.lookupMembers = func(ctx context.Context, groupIDs []uuid.UUID) ([]uuid.UUID, error) {
		queries.Add(1)
		if orig == nil {
			return store.New(pool).ListActiveMemberIDsForGroups(ctx, groupIDs)
		}
		return orig(ctx, groupIDs)
	}

	userID := idgen.NewUUIDv7()
	srv := newHubServer(t, hub, userID)
	stream := openSSE(t, srv.URL)
	if ct := stream.resp.Header.Get("Content-Type"); !strings.HasPrefix(ct, "text/event-stream") {
		t.Fatalf("Content-Type = %q, want text/event-stream", ct)
	}
	if cc := stream.resp.Header.Get("Cache-Control"); cc != "no-cache" {
		t.Fatalf("Cache-Control = %q, want no-cache", cc)
	}
	if conn := stream.resp.Header.Get("Connection"); conn != "keep-alive" {
		t.Fatalf("Connection = %q, want keep-alive", conn)
	}
	stream.expectInitial(t)

	heartbeats := 0
	deadline := time.Now().Add(2 * time.Second)
	for heartbeats < 2 && time.Now().Before(deadline) {
		line := stream.nextLine(t, 2*time.Second)
		if line == "" {
			continue
		}
		if line != ": heartbeat" {
			t.Fatalf("line = %q, want heartbeat comment", line)
		}
		heartbeats++
	}
	if heartbeats < 2 {
		t.Fatalf("heartbeats = %d, want at least 2", heartbeats)
	}
	if got := queries.Load(); got != 0 {
		t.Fatalf("queries during heartbeat = %d, want 0", got)
	}
	if got := hubTestGaugeValue(t, tel, "teilo_sse_connections"); got != 1 {
		t.Fatalf("SSE connections metric = %v, want 1", got)
	}

	stream.close()
	waitForCondition(t, 2*time.Second, func() bool {
		return hubTestGaugeValue(t, tel, "teilo_sse_connections") == 0 && hub.testClientCount() == 0
	}, "SSE connection removed and metric decremented")
}

func TestHubPublishIntersectsActiveMembersAndDedupesGroups(t *testing.T) {
	f := newHubTestFixture(t)
	aliceSrv := newHubServer(t, f.hub, f.alice)
	bobSrv := newHubServer(t, f.hub, f.bob)
	carolSrv := newHubServer(t, f.hub, f.carol)
	alice := openSSE(t, aliceSrv.URL)
	bob := openSSE(t, bobSrv.URL)
	carol := openSSE(t, carolSrv.URL)
	alice.expectInitial(t)
	bob.expectInitial(t)
	carol.expectInitial(t)

	f.hub.Publish(42, []uuid.UUID{f.group1, f.group1, f.group2})

	alice.expectCursor(t, 42, 2*time.Second)
	bob.expectCursor(t, 42, 2*time.Second)
	alice.expectNoLine(t, 150*time.Millisecond)
	bob.expectNoLine(t, 150*time.Millisecond)
	carol.expectNoLine(t, 150*time.Millisecond)
	if got := f.queries.Load(); got != 1 {
		t.Fatalf("membership queries = %d, want 1 batch query", got)
	}
}

func TestHubDedupesLocalAndListenerSeq(t *testing.T) {
	f := newHubTestFixture(t)
	srv := newHubServer(t, f.hub, f.alice)
	alice := openSSE(t, srv.URL)
	alice.expectInitial(t)

	seq := int64(100)
	f.hub.PublishLocal(seq, []uuid.UUID{f.group1})
	alice.expectCursor(t, seq, 2*time.Second)

	// The listener notification for the same committed seq must be suppressed.
	f.hub.Publish(seq, []uuid.UUID{f.group1})
	alice.expectNoLine(t, 150*time.Millisecond)

	// A repeated local publish for the same seq is also suppressed.
	f.hub.PublishLocal(seq, []uuid.UUID{f.group2})
	alice.expectNoLine(t, 150*time.Millisecond)

	// A newer sequence still delivers.
	f.hub.PublishLocal(seq+1, []uuid.UUID{f.group1})
	alice.expectCursor(t, seq+1, 2*time.Second)
}

func TestHubNilPoolAndNilTelemetryAreSafe(t *testing.T) {
	hub := NewHub(nil, nil)
	groupID := idgen.NewUUIDv7()
	hub.Publish(1, []uuid.UUID{groupID})
	hub.PublishLocal(2, []uuid.UUID{groupID})
	hub.Publish(3, nil)
	var nilHub *Hub
	nilHub.Publish(1, []uuid.UUID{groupID})
	nilHub.PublishLocal(1, []uuid.UUID{groupID})
}

type writeDeadlineRecorder struct {
	mu         sync.Mutex
	header     http.Header
	buf        bytes.Buffer
	deadlines  []time.Time
	writes     int
	flushes    int
	failOnData bool
	blockData  chan struct{}
}

func newWriteDeadlineRecorder() *writeDeadlineRecorder {
	return &writeDeadlineRecorder{header: make(http.Header)}
}

func (w *writeDeadlineRecorder) Header() http.Header { return w.header }

func (w *writeDeadlineRecorder) WriteHeader(int) {}

func (w *writeDeadlineRecorder) Write(p []byte) (int, error) {
	w.mu.Lock()
	w.writes++
	fail := w.failOnData && bytes.Contains(p, []byte("event: cursor"))
	block := w.blockData
	w.mu.Unlock()
	if fail {
		return 0, errors.New("write failed")
	}
	if block != nil && bytes.Contains(p, []byte("event: cursor")) {
		<-block
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	return w.buf.Write(p)
}

func (w *writeDeadlineRecorder) Flush() {
	w.mu.Lock()
	w.flushes++
	w.mu.Unlock()
}

func (w *writeDeadlineRecorder) SetWriteDeadline(t time.Time) error {
	w.mu.Lock()
	w.deadlines = append(w.deadlines, t)
	w.mu.Unlock()
	return nil
}

func (w *writeDeadlineRecorder) snapshot() (string, []time.Time, int) {
	w.mu.Lock()
	defer w.mu.Unlock()
	deadlines := append([]time.Time(nil), w.deadlines...)
	return w.buf.String(), deadlines, w.flushes
}

func TestHubServeHTTPWriteDeadlineAndSlowClientDrop(t *testing.T) {
	t.Run("per-write deadline and ctx cleanup", func(t *testing.T) {
		hub := NewHub(nil, nil)
		hub.HeartbeatInterval = time.Hour
		hub.WriteTimeout = 25 * time.Millisecond
		w := newWriteDeadlineRecorder()
		req := httptest.NewRequest(http.MethodGet, "/v1/sync/watch", nil)
		ctx, cancel := context.WithCancel(req.Context())
		req = req.WithContext(ctx)
		done := make(chan struct{})
		go func() {
			defer close(done)
			hub.ServeHTTP(w, req, idgen.NewUUIDv7())
		}()
		waitForCondition(t, 2*time.Second, func() bool {
			body, _, _ := w.snapshot()
			return strings.Contains(body, ": connected\n\n")
		}, "initial SSE comment written")
		cancel()
		select {
		case <-done:
		case <-time.After(2 * time.Second):
			t.Fatal("ServeHTTP did not return after context cancel")
		}
		body, deadlines, flushes := w.snapshot()
		if !strings.Contains(body, ": connected\n\n") {
			t.Fatalf("body = %q, want initial connected comment", body)
		}
		if len(deadlines) == 0 {
			t.Fatal("SetWriteDeadline was never called")
		}
		now := time.Now()
		for _, d := range deadlines {
			if d.IsZero() || !d.After(now.Add(-time.Second)) {
				t.Fatalf("write deadline = %v, want future bounded deadline", d)
			}
		}
		if flushes == 0 {
			t.Fatal("Flush was never called for initial comment")
		}
		if hub.testClientCount() != 0 {
			t.Fatalf("registered clients = %d, want 0 after ctx cancel", hub.testClientCount())
		}
	})

	t.Run("slow client is dropped when event buffer fills", func(t *testing.T) {
		f := newHubTestFixture(t)
		f.hub.WriteTimeout = 50 * time.Millisecond
		block := make(chan struct{})
		w := newWriteDeadlineRecorder()
		w.blockData = block
		req := httptest.NewRequest(http.MethodGet, "/v1/sync/watch", nil)
		ctx, cancel := context.WithCancel(req.Context())
		defer cancel()
		req = req.WithContext(ctx)
		done := make(chan struct{})
		go func() {
			defer close(done)
			f.hub.ServeHTTP(w, req, f.alice)
		}()
		waitForCondition(t, 2*time.Second, func() bool {
			body, _, _ := w.snapshot()
			return strings.Contains(body, ": connected\n\n")
		}, "slow client connected")

		// The first event blocks the writer; subsequent events fill the
		// bounded per-client buffer and then drop the slow client.
		f.hub.PublishLocal(1, []uuid.UUID{f.group1})
		for seq := int64(2); seq <= 40; seq++ {
			f.hub.PublishLocal(seq, []uuid.UUID{f.group1})
			if f.hub.testClientCount() == 0 {
				break
			}
		}
		if got := f.hub.testClientCount(); got != 0 {
			close(block)
			t.Fatalf("slow client still registered = %d, want dropped", got)
		}
		close(block)
		select {
		case <-done:
		case <-time.After(2 * time.Second):
			t.Fatal("slow client handler did not exit after drop")
		}
	})

	t.Run("write error removes client", func(t *testing.T) {
		f := newHubTestFixture(t)
		w := newWriteDeadlineRecorder()
		w.failOnData = true
		req := httptest.NewRequest(http.MethodGet, "/v1/sync/watch", nil)
		ctx, cancel := context.WithCancel(req.Context())
		defer cancel()
		req = req.WithContext(ctx)
		done := make(chan struct{})
		go func() {
			defer close(done)
			f.hub.ServeHTTP(w, req, f.alice)
		}()
		waitForCondition(t, 2*time.Second, func() bool {
			return f.hub.testClientCount() == 1
		}, "client registered")
		f.hub.PublishLocal(1, []uuid.UUID{f.group1})
		select {
		case <-done:
		case <-time.After(2 * time.Second):
			t.Fatal("ServeHTTP did not return after write error")
		}
		if got := f.hub.testClientCount(); got != 0 {
			t.Fatalf("clients after write error = %d, want 0", got)
		}
	})
}

func TestHubPublishFromAppendChangeWithStoreQuery(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	groupID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'a@example.com', 'A', 0, 'en')`, userID); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted, version) VALUES ($1, $2, 'owner', false, 1)`, groupID, userID); err != nil {
		t.Fatalf("insert membership: %v", err)
	}
	hub := NewHub(pool, hubTestTelemetry(t))
	hub.HeartbeatInterval = time.Hour
	srv := newHubServer(t, hub, userID)
	stream := openSSE(t, srv.URL)
	stream.expectInitial(t)

	var seq int64
	if err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		seq, err = AppendChange(ctx, q, ChangeParam{
			GroupID:       groupID,
			EntityType:    "group",
			EntityID:      groupID,
			Op:            "upsert",
			EntityVersion: 1,
			ActorID:       userID,
		})
		return err
	}); err != nil {
		t.Fatalf("AppendChange: %v", err)
	}
	hub.PublishLocal(seq, []uuid.UUID{groupID})
	stream.expectCursor(t, seq, 2*time.Second)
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

func (w *failingResponseWriter) WriteHeader(int) {}

func (w *failingResponseWriter) Flush() {}

func (w *failingResponseWriter) FlushError() error { return w.flushErr }

func (w *failingResponseWriter) Unwrap() http.ResponseWriter { return nil }

func cancelled() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
