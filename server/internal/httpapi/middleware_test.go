package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"go.opentelemetry.io/otel"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/sdk/trace/tracetest"
)

const (
	testUUIDv7     = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f"
	testUUIDv7Alt  = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f"
	testUUIDv4     = "550e8400-e29b-41d4-a716-446655440000"
	testBearer     = "valid-test-token"
	testSecret     = "super-secret-invite-token"
	testAuthSecret = "Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature"
)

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

type fakeVerifier struct{}

func (fakeVerifier) Verify(ctx context.Context, rawJWT string) (auth.Claims, error) {
	if rawJWT != testBearer {
		return auth.Claims{}, auth.ErrUnauthorized
	}
	userID := uuid.MustParse(testUUIDv7)
	return auth.Claims{
		UserID:      userID,
		Email:       "alice@example.com",
		DisplayName: "Alice",
		Locale:      "en",
		Role:        "authenticated",
	}, nil
}

type testAPI struct {
	srv   *Server
	tel   *obs.Telemetry
	logs  *safeBuffer
	spans *tracetest.InMemoryExporter
}

func testConfig() config.Config {
	return config.Config{
		Addr:                   ":8080",
		PublicURL:              "https://teilo.example.com",
		SupabaseURL:            "https://auth.example.com",
		SupabasePublishableKey: "sb_publishable_placeholder",
		LogLevel:               "debug",
		LogFormat:              "json",
	}
}

func newTestAPI(t *testing.T, cfg config.Config, pool *pgxpool.Pool, hooks Hooks) *testAPI {
	t.Helper()
	tel, err := obs.New(config.Config{LogLevel: "debug", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	logs := &safeBuffer{}
	tel.Logger = slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	srv := New(cfg, pool, Dependencies{
		Telemetry: tel,
		Verifier:  fakeVerifier{},
		Hooks:     hooks,
	})
	return &testAPI{srv: srv, tel: tel, logs: logs}
}

func (a *testAPI) enableSpanCapture(t *testing.T) *tracetest.InMemoryExporter {
	t.Helper()
	prev := otel.GetTracerProvider()
	exporter := tracetest.NewInMemoryExporter()
	tp := sdktrace.NewTracerProvider(sdktrace.WithSyncer(exporter))
	otel.SetTracerProvider(tp)
	t.Cleanup(func() {
		_ = tp.Shutdown(context.Background())
		otel.SetTracerProvider(prev)
	})
	a.spans = exporter
	return exporter
}

func doRequest(t *testing.T, h http.Handler, method, target, body string, headers map[string]string) *httptest.ResponseRecorder {
	t.Helper()
	var reader *strings.Reader
	if body != "" {
		reader = strings.NewReader(body)
	} else {
		reader = strings.NewReader("")
	}
	req := httptest.NewRequest(method, target, reader)
	if body == "" {
		req.Body = http.NoBody
		req.ContentLength = 0
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func authHeaders(idempotencyKey string) map[string]string {
	headers := map[string]string{"Authorization": "Bearer " + testBearer}
	if idempotencyKey != "" {
		headers["Idempotency-Key"] = idempotencyKey
	}
	return headers
}

func assertProblem(t *testing.T, rec *httptest.ResponseRecorder, status int, code string) Problem {
	t.Helper()
	if rec.Code != status {
		t.Fatalf("status = %d, want %d; body=%s", rec.Code, status, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/problem+json" {
		t.Fatalf("Content-Type = %q, want application/problem+json", ct)
	}
	var p Problem
	if err := json.Unmarshal(rec.Body.Bytes(), &p); err != nil {
		t.Fatalf("problem body is not JSON: %v; body=%s", err, rec.Body.String())
	}
	if p.Status != status || string(p.Code) != code {
		t.Fatalf("problem status/code = %d/%q, want %d/%q; body=%s", p.Status, p.Code, status, code, rec.Body.String())
	}
	wantType := "https://teilo.app/problems/" + code
	if p.Type != wantType {
		t.Fatalf("problem type = %q, want %q", p.Type, wantType)
	}
	if p.Title == "" {
		t.Fatal("problem title is empty")
	}
	return p
}

func assertNoSecrets(t *testing.T, label, text string, secrets ...string) {
	t.Helper()
	for _, secret := range secrets {
		if secret != "" && strings.Contains(text, secret) {
			t.Errorf("%s leaked fixture secret %q: %s", label, secret, text)
		}
	}
}

func TestHooksInvokedAndNilSafe(t *testing.T) {
	cfg := testConfig()
	t.Run("nil hooks are safe", func(t *testing.T) {
		api := newTestAPI(t, cfg, nil, Hooks{})
		rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/healthz", "", nil)
		if rec.Code != http.StatusOK {
			t.Fatalf("healthz status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
	})

	t.Run("hooks run in order and receive principal", func(t *testing.T) {
		var pre, post, wake, sweep int
		var gotPrincipal auth.Principal
		api := newTestAPI(t, cfg, nil, Hooks{
			PreAuthRateLimit: func(w http.ResponseWriter, r *http.Request) bool {
				pre++
				return true
			},
			PostAuthRateLimit: func(w http.ResponseWriter, r *http.Request, p auth.Principal) bool {
				post++
				gotPrincipal = p
				return true
			},
			OnRequestWake: func(context.Context) { wake++ },
			OnSweep:       func(context.Context) { sweep++ },
		})
		rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/sync/bootstrap", "", authHeaders(""))
		assertProblem(t, rec, http.StatusNotImplemented, "not_implemented")
		if pre != 1 || post != 1 || wake != 1 || sweep != 1 {
			t.Fatalf("hook counts = pre:%d post:%d wake:%d sweep:%d, want all 1", pre, post, wake, sweep)
		}
		if gotPrincipal.UserID.String() != testUUIDv7 || gotPrincipal.Email != "alice@example.com" {
			t.Fatalf("post-auth principal = %+v, want alice fixture", gotPrincipal)
		}
	})

	t.Run("pre-auth denial stops the chain", func(t *testing.T) {
		handlerRan := false
		api := newTestAPI(t, cfg, nil, Hooks{
			PreAuthRateLimit: func(w http.ResponseWriter, r *http.Request) bool {
				WriteError(w, r, apperr.RateLimited())
				return false
			},
			OnRequestWake: func(context.Context) { handlerRan = true },
		})
		rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/config", "", nil)
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		if handlerRan {
			t.Fatal("downstream hook ran after pre-auth denial")
		}
	})

	t.Run("post-auth denial stops the chain", func(t *testing.T) {
		handlerRan := false
		api := newTestAPI(t, cfg, nil, Hooks{
			PostAuthRateLimit: func(w http.ResponseWriter, r *http.Request, p auth.Principal) bool {
				if p.UserID.String() != testUUIDv7 {
					t.Errorf("post-auth principal = %+v, want test user", p)
				}
				WriteError(w, r, apperr.RateLimited())
				return false
			},
			OnRequestWake: func(context.Context) { handlerRan = true },
		})
		rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/me", "", authHeaders(""))
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		if handlerRan {
			t.Fatal("downstream hook ran after post-auth denial")
		}
	})
}

func TestRequestIDEchoedOrGeneratedUUIDv7(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	handler := api.srv.Handler()

	rec := doRequest(t, handler, http.MethodGet, "/healthz", "", map[string]string{"X-Request-Id": testUUIDv7})
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	if got := rec.Header().Get("X-Request-Id"); got != testUUIDv7 {
		t.Fatalf("X-Request-Id = %q, want echoed %q", got, testUUIDv7)
	}
	if !strings.Contains(api.logs.String(), `"request_id":"`+testUUIDv7+`"`) {
		t.Fatalf("access log missing echoed request id: %s", api.logs.String())
	}

	rec = doRequest(t, handler, http.MethodGet, "/healthz", "", map[string]string{"X-Request-Id": "not-a-uuid"})
	generated := rec.Header().Get("X-Request-Id")
	parsed, err := uuid.Parse(generated)
	if err != nil || parsed.Version() != 7 || strings.Contains(generated, "not-a-uuid") {
		t.Fatalf("generated X-Request-Id = %q, want UUIDv7", generated)
	}
}

func TestPanicRecoveryWritesProblemWithoutStackOrSecret(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	api.enableSpanCapture(t)
	secret := "panic-secret-alice@example.com"
	panicHandler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		panic("boom " + secret)
	})
	handler := api.srv.recoverMiddleware(api.srv.requestIDMiddleware(api.srv.accessLogMiddleware(panicHandler)))
	rec := doRequest(t, handler, http.MethodGet, "/panic", "", nil)
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
	body := rec.Body.String()
	assertNoSecrets(t, "panic problem body", body, secret, "goroutine", "runtime/debug", "panic:")
	if rec.Header().Get("X-Request-Id") == "" {
		t.Fatal("panic response missing X-Request-Id")
	}
	logs := api.logs.String()
	assertNoSecrets(t, "panic access log", logs, secret, "goroutine")
	if !strings.Contains(logs, `"status":"500"`) {
		t.Fatalf("panic access log missing status 500: %s", logs)
	}
	spans := api.spans.GetSpans()
	if len(spans) != 1 {
		t.Fatalf("spans = %d, want 1", len(spans))
	}
	if strings.Contains(spans[0].Name, secret) {
		t.Fatalf("span name leaked panic secret: %s", spans[0].Name)
	}
	for _, attr := range spans[0].Attributes {
		if strings.Contains(attr.Value.Emit(), secret) {
			t.Fatalf("span attribute %s leaked panic secret", attr.Key)
		}
	}
}

func TestSecretPathNeverLeaksInLogsSpansOrProblemBodies(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	exporter := api.enableSpanCapture(t)
	handler := api.srv.Handler()

	secrets := []string{
		testSecret,
		"alice@example.com",
		"Dinner at Time Out Market",
		"4500",
		testAuthSecret,
	}

	// Public join fallback: 200 generic HTML with no token/query reflection.
	joinTarget := "/join/" + testSecret + "?email=alice@example.com&description=Dinner%20at%20Time%20Out%20Market&amount=4500"
	rec := doRequest(t, handler, http.MethodGet, joinTarget, "", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("join fallback status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if !strings.Contains(rec.Header().Get("Content-Type"), "text/html") {
		t.Fatalf("join fallback Content-Type = %q, want text/html", rec.Header().Get("Content-Type"))
	}
	assertNoSecrets(t, "join fallback body", rec.Body.String(), secrets...)

	// Authenticated invite preview: secret path token/query must not leak
	// into the problem body or telemetry. Without a database pool the handler
	// fails closed with a generic internal_error.
	inviteTarget := "/v1/invites/" + testSecret + "?email=alice@example.com&description=Dinner%20at%20Time%20Out%20Market&amount=4500"
	rec = doRequest(t, handler, http.MethodGet, inviteTarget, "", authHeaders(""))
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
	assertNoSecrets(t, "preview problem body", rec.Body.String(), secrets...)

	// Auth failure must not echo the bearer token.
	rec = doRequest(t, handler, http.MethodGet, "/v1/me", "", map[string]string{"Authorization": testAuthSecret})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
	assertNoSecrets(t, "unauthorized problem body", rec.Body.String(), secrets...)

	// Public config query string must not be logged.
	rec = doRequest(t, handler, http.MethodGet, "/v1/config?email=alice@example.com&description=Dinner", "", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("config status = %d, want 200", rec.Code)
	}
	assertNoSecrets(t, "config body", rec.Body.String(), testSecret, "Dinner at Time Out Market")

	logText := api.logs.String()
	if logText == "" {
		t.Fatal("expected access log output")
	}
	assertNoSecrets(t, "access log", logText, secrets...)
	for _, expected := range []string{`"route":"/join/{token}"`, `"route":"/v1/invites/{token}"`, `"route":"/v1/me"`, `"route":"/v1/config"`} {
		if !strings.Contains(logText, expected) {
			t.Errorf("access log missing safe route template %s: %s", expected, logText)
		}
	}
	for _, bad := range []string{`"url"`, `"query"`, `"token"`, `"email"`, `"description"`, `"body"`, "/join/" + testSecret, "/v1/invites/" + testSecret} {
		if strings.Contains(logText, bad) {
			t.Errorf("access log contains unsafe fragment %q: %s", bad, logText)
		}
	}
	allowedLogKeys := map[string]bool{
		"time": true, "level": true, "msg": true, "service": true, "version": true,
		"route": true, "method": true, "status": true, "duration_ms": true, "request_id": true,
	}
	for _, line := range strings.Split(strings.TrimSpace(logText), "\n") {
		var record map[string]any
		if err := json.Unmarshal([]byte(line), &record); err != nil {
			t.Fatalf("access log line is not JSON: %v: %s", err, line)
		}
		for key := range record {
			if !allowedLogKeys[key] {
				t.Errorf("access log has unexpected key %q: %s", key, line)
			}
		}
	}

	spans := exporter.GetSpans()
	if len(spans) < 4 {
		t.Fatalf("recorded spans = %d, want at least 4", len(spans))
	}
	spanText := strings.Builder{}
	for _, span := range spans {
		spanText.WriteString(span.Name)
		spanText.WriteByte(' ')
		for _, attr := range span.Attributes {
			spanText.WriteString(string(attr.Key))
			spanText.WriteByte('=')
			spanText.WriteString(attr.Value.Emit())
			spanText.WriteByte(' ')
			if key := string(attr.Key); key == "url.path" || key == "url.query" || key == "http.url" {
				t.Errorf("span has unsafe URL attribute %q", key)
			}
		}
		spanText.WriteByte('\n')
	}
	spanTextStr := spanText.String()
	assertNoSecrets(t, "spans", spanTextStr, secrets...)
	for _, expected := range []string{"GET /join/{token}", "GET /v1/invites/{token}", "GET /v1/me", "GET /v1/config"} {
		if !strings.Contains(spanTextStr, expected) {
			t.Errorf("spans missing route-template name %q: %s", expected, spanTextStr)
		}
	}
}

func TestTraceContextPropagationHeaderDoesNotLeak(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	api.enableSpanCapture(t)
	handler := api.srv.Handler()
	// An incoming traceparent is accepted safely and never logged or echoed in problems.
	rec := doRequest(t, handler, http.MethodGet, "/healthz", "", map[string]string{
		"traceparent": "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01",
	})
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", rec.Code)
	}
	if strings.Contains(api.logs.String(), "4bf92f3577b34da6a3ce929d0e0e4736") {
		t.Fatal("access log leaked traceparent value")
	}
}
