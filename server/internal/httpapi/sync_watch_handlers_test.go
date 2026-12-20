package httpapi

import (
	"bufio"
	"context"
	"encoding/json"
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
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

func newWatchTestAPI(t *testing.T, pool *pgxpool.Pool, hooks Hooks) (*testAPI, *syncpkg.Hub) {
	t.Helper()
	tel, err := obs.New(config.Config{LogLevel: "debug", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	logs := &safeBuffer{}
	tel.Logger = slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	hub := syncpkg.NewHub(pool, tel)
	hub.HeartbeatInterval = time.Hour
	srv := New(testConfig(), pool, Dependencies{
		Telemetry: tel,
		Verifier:  fakeVerifier{},
		Hooks:     hooks,
		Hub:       hub,
	})
	return &testAPI{srv: srv, tel: tel, logs: logs}, hub
}

type watchSSEStream struct {
	resp      *http.Response
	lines     chan string
	errCh     chan error
	closed    chan struct{}
	cancel    context.CancelFunc
	closeMu   sync.Mutex
	closedFlg bool
}

func openWatchSSE(t *testing.T, url string, headers map[string]string) *watchSSEStream {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		cancel()
		t.Fatalf("new watch request: %v", err)
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	resp, err := http.DefaultClient.Do(req) //nolint:bodyclose // stream.close closes the body via t.Cleanup.
	if err != nil {
		cancel()
		t.Fatalf("open watch SSE: %v", err)
	}
	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		_ = resp.Body.Close()
		cancel()
		t.Fatalf("watch status = %d, want 200; body=%s", resp.StatusCode, body)
	}
	s := &watchSSEStream{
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

func (s *watchSSEStream) close() {
	s.closeMu.Lock()
	if s.closedFlg {
		s.closeMu.Unlock()
		return
	}
	s.closedFlg = true
	s.closeMu.Unlock()
	s.cancel()
	_ = s.resp.Body.Close()
	select {
	case <-s.closed:
	case <-time.After(2 * time.Second):
	}
}

func (s *watchSSEStream) nextLine(t *testing.T, timeout time.Duration) string {
	t.Helper()
	select {
	case line, ok := <-s.lines:
		if !ok {
			select {
			case err := <-s.errCh:
				if err != nil {
					t.Fatalf("watch stream closed: %v", err)
				}
			default:
			}
			t.Fatal("watch stream closed unexpectedly")
		}
		return line
	case <-time.After(timeout):
		t.Fatalf("timeout waiting for watch line after %s", timeout)
		return ""
	}
}

func (s *watchSSEStream) expectInitial(t *testing.T) {
	t.Helper()
	if line := s.nextLine(t, 2*time.Second); line != ": connected" {
		t.Fatalf("initial watch line = %q, want : connected", line)
	}
	if blank := s.nextLine(t, 2*time.Second); blank != "" {
		t.Fatalf("initial watch terminator = %q, want blank", blank)
	}
}

func (s *watchSSEStream) nextCursorSeq(t *testing.T, timeout time.Duration) int64 {
	t.Helper()
	if line := s.nextLine(t, timeout); line != "event: cursor" {
		t.Fatalf("watch event = %q, want event: cursor", line)
	}
	data := s.nextLine(t, timeout)
	if !strings.HasPrefix(data, `data: {"seq": `) || !strings.HasSuffix(data, "}") {
		t.Fatalf("watch data = %q, want data: {\"seq\": N}", data)
	}
	raw := strings.TrimSuffix(strings.TrimPrefix(data, `data: {"seq": `), "}")
	seq, err := parseInt64(raw)
	if err != nil {
		t.Fatalf("parse watch seq %q: %v", raw, err)
	}
	if blank := s.nextLine(t, timeout); blank != "" {
		t.Fatalf("watch event terminator = %q, want blank", blank)
	}
	return seq
}

func (s *watchSSEStream) expectNoEvent(t *testing.T, wait time.Duration) {
	t.Helper()
	deadline := time.After(wait)
	for {
		select {
		case line, ok := <-s.lines:
			if !ok {
				return
			}
			if line == "" || strings.HasPrefix(line, ":") {
				continue
			}
			t.Fatalf("unexpected watch line %q", line)
		case <-deadline:
			return
		}
	}
}

func parseInt64(raw string) (int64, error) {
	var n int64
	_, err := fmt.Sscan(raw, &n)
	return n, err
}

func watchHTTPRequest(t *testing.T, client *http.Client, method, url, body string, headers map[string]string) (int, string) {
	t.Helper()
	req, err := http.NewRequestWithContext(context.Background(), method, url, strings.NewReader(body))
	if err != nil {
		t.Fatalf("new %s request: %v", method, err)
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	resp, err := client.Do(req)
	if err != nil {
		t.Fatalf("%s %s: %v", method, url, err)
	}
	defer func() { _ = resp.Body.Close() }()
	data, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatalf("read %s response: %v", method, err)
	}
	return resp.StatusCode, string(data)
}

func TestWatchSyncRequiresAuthAndNilHubFailsClosed(t *testing.T) {
	api, _ := newWatchTestAPI(t, nil, Hooks{})
	handler := api.srv.Handler()

	for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong-token"}} {
		rec := doRequest(t, handler, http.MethodGet, "/v1/sync/watch", "", headers)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
		assertNoSecrets(t, "watch unauthorized problem", rec.Body.String(), testBearer)
	}

	apiNilHub := newTestAPI(t, testConfig(), nil, Hooks{})
	rec := doRequest(t, apiNilHub.srv.Handler(), http.MethodGet, "/v1/sync/watch", "", authHeaders(""))
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
}

func TestWatchSyncStreamsCursorAfterCommitAndSkipsReplay(t *testing.T) {
	pool := testdb.NewPool(t)
	var wakeCalls, commitCalls atomic.Int64
	api, _ := newWatchTestAPI(t, pool, Hooks{
		OnRequestWake: func(context.Context) { wakeCalls.Add(1) },
		OnCommit: func(context.Context, []CommitEvent) {
			commitCalls.Add(1)
		},
	})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Secret Watch Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)

	srv := httptest.NewServer(handler)
	t.Cleanup(srv.Close)
	stream := openWatchSSE(t, srv.URL+"/v1/sync/watch", authHeaders(""))
	if ct := stream.resp.Header.Get("Content-Type"); !strings.HasPrefix(ct, "text/event-stream") {
		t.Fatalf("watch Content-Type = %q, want text/event-stream", ct)
	}
	if cc := stream.resp.Header.Get("Cache-Control"); cc != "no-cache" {
		t.Fatalf("watch Cache-Control = %q, want no-cache", cc)
	}
	stream.expectInitial(t)

	client := srv.Client()
	key := idgen.NewUUIDv7().String()
	headers := jsonHeaders(key)
	body := profileUpdateBody(t, "Alice Watch", 1, "en", allTruePrefs(), 1)
	status, respBody := watchHTTPRequest(t, client, http.MethodPatch, srv.URL+"/v1/me", body, headers)
	if status != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", status, respBody)
	}
	seq := stream.nextCursorSeq(t, 5*time.Second)
	var maxSeq int64
	if err := pool.QueryRow(context.Background(), `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&maxSeq); err != nil {
		t.Fatalf("query max seq: %v", err)
	}
	if seq != maxSeq {
		t.Fatalf("watch cursor seq = %d, want committed max seq %d", seq, maxSeq)
	}
	if got := commitCalls.Load(); got != 1 {
		t.Fatalf("OnCommit calls = %d, want 1 after fresh commit", got)
	}
	if got := wakeCalls.Load(); got < 1 {
		t.Fatalf("OnRequestWake calls = %d, want >= 1", got)
	}

	// Replaying the same idempotency key must not publish again.
	status, respBody = watchHTTPRequest(t, client, http.MethodPatch, srv.URL+"/v1/me", body, headers)
	if status != http.StatusOK {
		t.Fatalf("replayed PATCH status = %d, want 200; body=%s", status, respBody)
	}
	stream.expectNoEvent(t, 250*time.Millisecond)
	if got := commitCalls.Load(); got != 1 {
		t.Fatalf("OnCommit calls after replay = %d, want 1", got)
	}
}

func TestWatchSyncRearmsBeforeStreamingAndWhileOpen(t *testing.T) {
	pool := testdb.NewPool(t)
	rearmed := make(chan struct{}, 1)
	var rearmCalls, wakeCalls atomic.Int64
	api, _ := newWatchTestAPI(t, pool, Hooks{
		OnWatchOpen: func(context.Context) {
			rearmCalls.Add(1)
			select {
			case rearmed <- struct{}{}:
			default:
			}
		},
		OnRequestWake: func(context.Context) { wakeCalls.Add(1) },
	})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Rearm Watch Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)
	wakeCalls.Store(0)
	rearmCalls.Store(0)

	srv := httptest.NewServer(handler)
	t.Cleanup(srv.Close)
	stream := openWatchSSE(t, srv.URL+"/v1/sync/watch", authHeaders(""))
	defer stream.close()

	select {
	case <-rearmed:
	case <-time.After(time.Second):
		t.Fatal("watch stream opened without invoking OnWatchOpen re-arm hook")
	}
	if got := rearmCalls.Load(); got != 1 {
		t.Fatalf("OnWatchOpen calls = %d, want 1", got)
	}
	if got := wakeCalls.Load(); got != 0 {
		t.Fatalf("OnRequestWake calls while stream open = %d, want 0 (post-handler hook must wait for close)", got)
	}
	stream.expectInitial(t)

	// The stream remains usable after the pre-open re-arm.
	key := idgen.NewUUIDv7().String()
	status, body := watchHTTPRequest(t, srv.Client(), http.MethodPatch, srv.URL+"/v1/me",
		profileUpdateBody(t, "Alice Reamed", 1, "en", allTruePrefs(), 1), jsonHeaders(key))
	if status != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", status, body)
	}
	if seq := stream.nextCursorSeq(t, 5*time.Second); seq <= 0 {
		t.Fatalf("watch cursor seq = %d, want positive", seq)
	}
	if got := rearmCalls.Load(); got != 1 {
		t.Fatalf("OnWatchOpen calls after events = %d, want 1", got)
	}
}

func TestWatchSyncHeartbeats(t *testing.T) {
	pool := testdb.NewPool(t)
	api, hub := newWatchTestAPI(t, pool, Hooks{})
	hub.HeartbeatInterval = 20 * time.Millisecond
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Heartbeat Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)

	srv := httptest.NewServer(handler)
	t.Cleanup(srv.Close)
	stream := openWatchSSE(t, srv.URL+"/v1/sync/watch", authHeaders(""))
	stream.expectInitial(t)
	heartbeats := 0
	deadline := time.Now().Add(2 * time.Second)
	for heartbeats < 2 && time.Now().Before(deadline) {
		line := stream.nextLine(t, 2*time.Second)
		if line == "" {
			continue
		}
		if line != ": heartbeat" {
			t.Fatalf("watch heartbeat line = %q, want : heartbeat", line)
		}
		heartbeats++
	}
	if heartbeats < 2 {
		t.Fatalf("watch heartbeats = %d, want at least 2", heartbeats)
	}
}

func TestWatchSyncLogsSpansAndStreamsContainNoSecrets(t *testing.T) {
	pool := testdb.NewPool(t)
	api, _ := newWatchTestAPI(t, pool, Hooks{})
	exporter := api.enableSpanCapture(t)
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Secret Span Watch Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)

	srv := httptest.NewServer(handler)
	t.Cleanup(srv.Close)
	stream := openWatchSSE(t, srv.URL+"/v1/sync/watch?secret-query-token=leak", authHeaders(""))
	stream.expectInitial(t)

	key := idgen.NewUUIDv7().String()
	status, respBody := watchHTTPRequest(t, srv.Client(), http.MethodPatch, srv.URL+"/v1/me",
		profileUpdateBody(t, "Secret Watch Name", 1, "en", allTruePrefs(), 1), jsonHeaders(key))
	if status != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", status, respBody)
	}
	seq := stream.nextCursorSeq(t, 5*time.Second)
	stream.close()

	secrets := []string{
		"Secret Span Watch Group", "Secret Watch Name", "secret-query-token",
		"alice@example.com", testBearer, groupID.String(),
	}
	// Wait for the stream handler to finalize its access log and span.
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) && !strings.Contains(api.logs.String(), `"route":"/v1/sync/watch"`) {
		time.Sleep(5 * time.Millisecond)
	}
	logs := api.logs.String()
	if !strings.Contains(logs, `"route":"/v1/sync/watch"`) {
		t.Errorf("watch access log missing route template /v1/sync/watch: %s", logs)
	}
	assertNoSecrets(t, "watch logs", logs, secrets...)
	if strings.Contains(logs, "?") {
		t.Errorf("watch logs contain raw query separator: %s", logs)
	}
	_ = seq

	spanText := strings.Builder{}
	for _, span := range exporter.GetSpans() {
		spanText.WriteString(span.Name)
		spanText.WriteByte(' ')
		for _, attr := range span.Attributes {
			spanText.WriteString(string(attr.Key))
			spanText.WriteByte('=')
			spanText.WriteString(attr.Value.String())
			spanText.WriteByte(' ')
		}
		spanText.WriteByte('\n')
	}
	spanStr := spanText.String()
	assertNoSecrets(t, "watch spans", spanStr, secrets...)
	if !strings.Contains(spanStr, "GET /v1/sync/watch") {
		t.Errorf("watch spans missing route-template name GET /v1/sync/watch: %s", spanStr)
	}
}

func TestWatchSyncMalformedQueryDoesNotLeak(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/sync/watch?cursor=secret-query-token", "", authHeaders(""))
	if rec.Code != http.StatusBadRequest && rec.Code != http.StatusInternalServerError {
		t.Fatalf("watch query status = %d, want 400/500", rec.Code)
	}
	assertNoSecrets(t, "watch query problem", rec.Body.String(), "secret-query-token")
	if strings.HasPrefix(rec.Header().Get("Content-Type"), "application/problem+json") {
		var raw map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
			t.Fatalf("decode problem: %v", err)
		}
	}
}
