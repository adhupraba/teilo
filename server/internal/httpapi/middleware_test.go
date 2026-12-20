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

	"errors"
	"io"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	openapi_types "github.com/oapi-codegen/runtime/types"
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
		rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/me", "", authHeaders(""))
		assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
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
		if strings.Contains(attr.Value.String(), secret) {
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
			spanText.WriteString(attr.Value.String())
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

func assertTypedError(t *testing.T, err error, status int, code string) {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want %d %s", status, code)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error type = %T, want *apperr.Error", err)
	}
	if ae.Status != status || ae.Code != code {
		t.Fatalf("error = %d/%s, want %d/%s", ae.Status, ae.Code, status, code)
	}
}

func TestHandlersRequirePrincipalAndBody(t *testing.T) {
	srv := New(testConfig(), nil, Dependencies{})
	unauth := []struct {
		name string
		call func(context.Context) error
	}{
		{"GetMe", func(ctx context.Context) error { _, err := srv.GetMe(ctx, GetMeRequestObject{}); return err }},
		{"UpdateMe", func(ctx context.Context) error { _, err := srv.UpdateMe(ctx, UpdateMeRequestObject{}); return err }},
		{"DeleteMe", func(ctx context.Context) error { _, err := srv.DeleteMe(ctx, DeleteMeRequestObject{}); return err }},
		{"PutDevice", func(ctx context.Context) error { _, err := srv.PutDevice(ctx, PutDeviceRequestObject{}); return err }},
		{"DeleteDevice", func(ctx context.Context) error {
			_, err := srv.DeleteDevice(ctx, DeleteDeviceRequestObject{})
			return err
		}},
		{"CreateGroup", func(ctx context.Context) error {
			_, err := srv.CreateGroup(ctx, CreateGroupRequestObject{})
			return err
		}},
		{"UpdateGroup", func(ctx context.Context) error {
			_, err := srv.UpdateGroup(ctx, UpdateGroupRequestObject{})
			return err
		}},
		{"DeleteGroup", func(ctx context.Context) error {
			_, err := srv.DeleteGroup(ctx, DeleteGroupRequestObject{})
			return err
		}},
		{"CreateComment", func(ctx context.Context) error {
			_, err := srv.CreateComment(ctx, CreateCommentRequestObject{})
			return err
		}},
		{"UpdateComment", func(ctx context.Context) error {
			_, err := srv.UpdateComment(ctx, UpdateCommentRequestObject{})
			return err
		}},
		{"DeleteComment", func(ctx context.Context) error {
			_, err := srv.DeleteComment(ctx, DeleteCommentRequestObject{})
			return err
		}},
		{"CreateExpense", func(ctx context.Context) error {
			_, err := srv.CreateExpense(ctx, CreateExpenseRequestObject{})
			return err
		}},
		{"UpdateExpense", func(ctx context.Context) error {
			_, err := srv.UpdateExpense(ctx, UpdateExpenseRequestObject{})
			return err
		}},
		{"DeleteExpense", func(ctx context.Context) error {
			_, err := srv.DeleteExpense(ctx, DeleteExpenseRequestObject{})
			return err
		}},
		{"CreateSettlement", func(ctx context.Context) error {
			_, err := srv.CreateSettlement(ctx, CreateSettlementRequestObject{})
			return err
		}},
		{"UpdateSettlement", func(ctx context.Context) error {
			_, err := srv.UpdateSettlement(ctx, UpdateSettlementRequestObject{})
			return err
		}},
		{"DeleteSettlement", func(ctx context.Context) error {
			_, err := srv.DeleteSettlement(ctx, DeleteSettlementRequestObject{})
			return err
		}},
		{"AddGroupMember", func(ctx context.Context) error {
			_, err := srv.AddGroupMember(ctx, AddGroupMemberRequestObject{})
			return err
		}},
		{"UpdateMyMembership", func(ctx context.Context) error {
			_, err := srv.UpdateMyMembership(ctx, UpdateMyMembershipRequestObject{})
			return err
		}},
		{"RemoveGroupMember", func(ctx context.Context) error {
			_, err := srv.RemoveGroupMember(ctx, RemoveGroupMemberRequestObject{})
			return err
		}},
		{"ListInvites", func(ctx context.Context) error {
			_, err := srv.ListInvites(ctx, ListInvitesRequestObject{})
			return err
		}},
		{"CreateInvite", func(ctx context.Context) error {
			_, err := srv.CreateInvite(ctx, CreateInviteRequestObject{})
			return err
		}},
		{"RevokeInvite", func(ctx context.Context) error {
			_, err := srv.RevokeInvite(ctx, RevokeInviteRequestObject{})
			return err
		}},
		{"PreviewInvite", func(ctx context.Context) error {
			_, err := srv.PreviewInvite(ctx, PreviewInviteRequestObject{})
			return err
		}},
		{"AcceptInvite", func(ctx context.Context) error {
			_, err := srv.AcceptInvite(ctx, AcceptInviteRequestObject{})
			return err
		}},
		{"ListActivity", func(ctx context.Context) error {
			_, err := srv.ListActivity(ctx, ListActivityRequestObject{})
			return err
		}},
		{"PullSync", func(ctx context.Context) error { _, err := srv.PullSync(ctx, PullSyncRequestObject{}); return err }},
		{"BootstrapSync", func(ctx context.Context) error {
			_, err := srv.BootstrapSync(ctx, BootstrapSyncRequestObject{})
			return err
		}},
		{"WatchSync", func(ctx context.Context) error { _, err := srv.WatchSync(ctx, WatchSyncRequestObject{}); return err }},
		{"GetGroupSnapshot", func(ctx context.Context) error {
			_, err := srv.GetGroupSnapshot(ctx, GetGroupSnapshotRequestObject{})
			return err
		}},
	}
	for _, tc := range unauth {
		t.Run(tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(context.Background()), http.StatusUnauthorized, "unauthorized")
		})
	}

	authCtx := WithPrincipal(context.Background(), auth.Principal{UserID: uuid.MustParse(testUUIDv7)})
	deviceID := openapi_types.UUID(uuid.MustParse(testUUIDv7))
	bodyCases := []struct {
		name string
		call func(context.Context) error
	}{
		{"UpdateMe", func(ctx context.Context) error { _, err := srv.UpdateMe(ctx, UpdateMeRequestObject{}); return err }},
		{"PutDevice", func(ctx context.Context) error {
			_, err := srv.PutDevice(ctx, PutDeviceRequestObject{InstallationId: deviceID})
			return err
		}},
		{"CreateGroup", func(ctx context.Context) error {
			_, err := srv.CreateGroup(ctx, CreateGroupRequestObject{})
			return err
		}},
		{"UpdateGroup", func(ctx context.Context) error {
			_, err := srv.UpdateGroup(ctx, UpdateGroupRequestObject{})
			return err
		}},
		{"CreateComment", func(ctx context.Context) error {
			_, err := srv.CreateComment(ctx, CreateCommentRequestObject{})
			return err
		}},
		{"UpdateComment", func(ctx context.Context) error {
			_, err := srv.UpdateComment(ctx, UpdateCommentRequestObject{})
			return err
		}},
		{"CreateExpense", func(ctx context.Context) error {
			_, err := srv.CreateExpense(ctx, CreateExpenseRequestObject{})
			return err
		}},
		{"UpdateExpense", func(ctx context.Context) error {
			_, err := srv.UpdateExpense(ctx, UpdateExpenseRequestObject{})
			return err
		}},
		{"CreateSettlement", func(ctx context.Context) error {
			_, err := srv.CreateSettlement(ctx, CreateSettlementRequestObject{})
			return err
		}},
		{"UpdateSettlement", func(ctx context.Context) error {
			_, err := srv.UpdateSettlement(ctx, UpdateSettlementRequestObject{})
			return err
		}},
		{"AddGroupMember", func(ctx context.Context) error {
			_, err := srv.AddGroupMember(ctx, AddGroupMemberRequestObject{})
			return err
		}},
		{"UpdateMyMembership", func(ctx context.Context) error {
			_, err := srv.UpdateMyMembership(ctx, UpdateMyMembershipRequestObject{})
			return err
		}},
	}
	for _, tc := range bodyCases {
		t.Run("body-"+tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(authCtx), http.StatusBadRequest, "validation_error")
		})
	}

	invalidID := openapi_types.UUID(uuid.Nil)
	assertTypedError(t, func() error {
		_, err := srv.PutDevice(authCtx, PutDeviceRequestObject{InstallationId: invalidID})
		return err
	}(), http.StatusBadRequest, "validation_error")
	assertTypedError(t, func() error {
		_, err := srv.DeleteDevice(authCtx, DeleteDeviceRequestObject{InstallationId: invalidID})
		return err
	}(), http.StatusBadRequest, "validation_error")

	poolNilCases := []struct {
		name string
		call func(context.Context) error
	}{
		{"GetMe", func(ctx context.Context) error { _, err := srv.GetMe(ctx, GetMeRequestObject{}); return err }},
		{"ListInvites", func(ctx context.Context) error {
			_, err := srv.ListInvites(ctx, ListInvitesRequestObject{})
			return err
		}},
		{"PreviewInvite", func(ctx context.Context) error {
			_, err := srv.PreviewInvite(ctx, PreviewInviteRequestObject{})
			return err
		}},
		{"ListActivity", func(ctx context.Context) error {
			_, err := srv.ListActivity(ctx, ListActivityRequestObject{})
			return err
		}},
		{"PullSync", func(ctx context.Context) error { _, err := srv.PullSync(ctx, PullSyncRequestObject{}); return err }},
		{"BootstrapSync", func(ctx context.Context) error {
			_, err := srv.BootstrapSync(ctx, BootstrapSyncRequestObject{})
			return err
		}},
		{"GetGroupSnapshot", func(ctx context.Context) error {
			_, err := srv.GetGroupSnapshot(ctx, GetGroupSnapshotRequestObject{})
			return err
		}},
	}
	for _, tc := range poolNilCases {
		t.Run("pool-"+tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(authCtx), http.StatusInternalServerError, "internal_error")
		})
	}

	noTelemetry := &Server{}
	assertTypedError(t, func() error {
		_, err := noTelemetry.GetMetrics(context.Background(), GetMetricsRequestObject{})
		return err
	}(), http.StatusInternalServerError, "internal_error")
	resp, err := srv.GetReadyz(authCtx, GetReadyzRequestObject{})
	if err != nil {
		t.Fatalf("GetReadyz(nil pool) error = %v", err)
	}
	rec := httptest.NewRecorder()
	if err := resp.VisitGetReadyzResponse(rec); err != nil {
		t.Fatalf("visit readyz response: %v", err)
	}
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("GetReadyz(nil pool) status = %d, want 503", rec.Code)
	}
}

func TestHandlerPaginationValidationBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	srv := New(testConfig(), pool, Dependencies{
		Verifier: fakeVerifier{},
	})
	authCtx := WithPrincipal(context.Background(), auth.Principal{UserID: uuid.MustParse(testUUIDv7)})

	negCursor := int64(-1)
	badLimit := 0
	_, err := srv.PullSync(authCtx, PullSyncRequestObject{Params: PullSyncParams{Cursor: &negCursor}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
	_, err = srv.PullSync(authCtx, PullSyncRequestObject{Params: PullSyncParams{Limit: &badLimit}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")

	activityLimit := 0
	_, err = srv.ListActivity(authCtx, ListActivityRequestObject{Params: ListActivityParams{Limit: &activityLimit}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
}

func TestProblemMappingAndWriteProblemEdgeCases(t *testing.T) {
	p := ProblemFromError(nil)
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" {
		t.Fatalf("ProblemFromError(nil) = %+v", p)
	}
	p = ProblemFromError(errors.New("private detail"))
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" || strings.Contains(p.Title, "private") {
		t.Fatalf("ProblemFromError(unknown) = %+v", p)
	}
	p = ProblemFromError(&apperr.Error{})
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" {
		t.Fatalf("ProblemFromError(empty apperr) = %+v", p)
	}
	p = ProblemFromError(&apperr.Error{Code: "odd", Status: 99})
	if p.Status != http.StatusInternalServerError || string(p.Code) != "odd" {
		t.Fatalf("ProblemFromError(invalid status) = %+v", p)
	}
	if got := problemFor("code", 999, ""); got.Title != "Error" {
		t.Fatalf("problemFor unknown status title = %q, want Error", got.Title)
	}

	rec := httptest.NewRecorder()
	WriteProblem(rec, nil, Problem{Status: 999, Code: "", Type: "", Title: ""})
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("WriteProblem invalid status code = %d, want 500", rec.Code)
	}
	var decoded Problem
	if err := json.Unmarshal(rec.Body.Bytes(), &decoded); err != nil {
		t.Fatalf("decode problem: %v", err)
	}
	if decoded.Code != "internal_error" || decoded.Title != "Internal Server Error" || decoded.Type != "https://teilo.app/problems/internal_error" {
		t.Fatalf("decoded problem = %+v", decoded)
	}
}

func TestRouteHelpersEdgeCases(t *testing.T) {
	for _, tc := range []struct{ path, want string }{
		{"", "/unknown"},
		{"/join/", "/unknown"},
		{"/join/a/b", "/unknown"},
		{"/join/token", "/join/{token}"},
		{"/v1/invites/", "/unknown"},
		{"/v1/invites/token", "/v1/invites/{token}"},
		{"/v1/invites/token/accept", "/v1/invites/{token}/accept"},
		{"/v1/invites/token/other", "/unknown"},
		{"/healthz", "/healthz"},
		{"/v1/unknown", "/unknown"},
	} {
		if got := routeFromPattern(tc.path); got != tc.want {
			t.Errorf("routeFromPattern(%q) = %q, want %q", tc.path, got, tc.want)
		}
	}
	for _, tc := range []struct{ pattern, want string }{
		{"", "/unknown"},
		{"/", "/unknown"},
		{"GET /v1/groups/{id}", "/v1/groups/{id}"},
		{"GET /v1/groups/{id}/{$}", "/v1/groups/{id}/"},
		{"GET /{$}", "/"},
	} {
		if got := patternToRoute(tc.pattern); got != tc.want {
			t.Errorf("patternToRoute(%q) = %q, want %q", tc.pattern, got, tc.want)
		}
	}
	if html := buildDocsHTML(nil); !strings.Contains(html, "Teilo API") {
		t.Fatalf("buildDocsHTML(nil) missing title: %s", html)
	}
	spec := &openapi3.T{Paths: openapi3.NewPaths()}
	if html := buildDocsHTML(spec); !strings.Contains(html, "<tbody>") {
		t.Fatalf("buildDocsHTML(empty) = %s", html)
	}
	for _, tag := range []string{"abc", "$1$", "$tag"} {
		if _, ok := dollarQuoteTag(tag); ok {
			t.Errorf("dollarQuoteTag(%q) = true, want false", tag)
		}
	}
}

func TestMiddlewareEdgeCases(t *testing.T) {
	var nilCtx context.Context
	if w, r, ok := responseContextFromContext(nilCtx); ok || w != nil || r != nil {
		t.Fatal("responseContextFromContext(nil) = non-zero")
	}
	if _, _, ok := responseContextFromContext(context.Background()); ok {
		t.Fatal("responseContextFromContext(missing) ok = true")
	}
	rec := httptest.NewRecorder()
	if _, _, ok := responseContextFromContext(context.WithValue(context.Background(), responseContextKey{}, responseContext{w: rec})); ok {
		t.Fatal("responseContextFromContext(partial) ok = true")
	}
	if RequestIDFromContext(nilCtx) != "" {
		t.Fatal("RequestIDFromContext(nil) != empty")
	}
	if p, ok := PrincipalFromContext(nilCtx); ok || p.UserID != uuid.Nil {
		t.Fatal("PrincipalFromContext(nil) ok = true")
	}
	ctx := WithPrincipal(nilCtx, auth.Principal{UserID: uuid.MustParse(testUUIDv7)})
	if p, ok := PrincipalFromContext(ctx); !ok || p.UserID.String() != testUUIDv7 {
		t.Fatalf("WithPrincipal(nil) principal = %+v, %v", p, ok)
	}

	srv := New(testConfig(), nil, Dependencies{})
	root := srv.handlerWithRoutes()
	rec = doRequest(t, root, http.MethodGet, "/no-such-route", "", nil)
	assertProblem(t, rec, http.StatusNotFound, "not_found")

	if srv.routeTemplate(nil) != "/unknown" {
		t.Fatal("routeTemplate(nil) != /unknown")
	}
	if got := (&Server{}).routeTemplate(&http.Request{Method: http.MethodGet}); got != "/unknown" {
		t.Fatalf("routeTemplate(no URL) = %q, want /unknown", got)
	}
	if got := srv.routeTemplate(httptest.NewRequest(http.MethodGet, "/v1/unknown", nil)); got != "/unknown" {
		t.Fatalf("routeTemplate(unknown) = %q, want /unknown", got)
	}
	if isPublicPath(nil) || isPublicPath(&http.Request{Method: http.MethodGet}) {
		t.Fatal("isPublicPath(nil/URL nil) = true")
	}
	if requiresAuth(nil) || requiresAuth(&http.Request{Method: http.MethodGet}) {
		t.Fatal("requiresAuth(nil/URL nil) = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{}}); ok {
		t.Fatal("bearerToken(empty) ok = true")
	}
	if _, ok := bearerToken(httptest.NewRequest(http.MethodGet, "/", nil)); ok {
		t.Fatal("bearerToken(missing) ok = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{"Authorization": []string{"Basic abc"}}}); ok {
		t.Fatal("bearerToken(non-bearer) ok = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{"Authorization": []string{"Bearer "}}}); ok {
		t.Fatal("bearerToken(empty token) ok = true")
	}
	if effectiveRateLimit(0, 5) != 5 || effectiveRateLimit(3, 5) != 3 {
		t.Fatal("effectiveRateLimit fallback logic broken")
	}
	if ClientIPWithHops(nil, false, 1) != "unknown" {
		t.Fatal("ClientIPWithHops(nil) != unknown")
	}
	reqNoXFF := httptest.NewRequest(http.MethodGet, "/", nil)
	reqNoXFF.RemoteAddr = "192.0.2.10:1234"
	if got := forwardedClientIP(reqNoXFF, 1); got != "" {
		t.Fatalf("forwardedClientIP(no XFF) = %q, want empty", got)
	}

	// Body limit: ContentLength over limit, read error, and oversized stream.
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusNoContent) })
	bodyLimit := srv.bodyLimitMiddleware(next)
	bigReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", strings.NewReader("{}"))
	bigReq.ContentLength = maxBodyBytes + 1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, bigReq)
	assertProblem(t, rec, http.StatusRequestEntityTooLarge, "payload_too_large")

	errReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", nil)
	errReq.Body = &errReadCloser{}
	errReq.ContentLength = 1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, errReq)
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")

	streamReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", io.NopCloser(strings.NewReader(strings.Repeat("a", int(maxBodyBytes)+1))))
	streamReq.ContentLength = -1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, streamReq)
	assertProblem(t, rec, http.StatusRequestEntityTooLarge, "payload_too_large")

	// Pre/post auth hook rejection returns without calling next.
	preReject := New(testConfig(), nil, Dependencies{Hooks: Hooks{
		PreAuthRateLimit: func(w http.ResponseWriter, r *http.Request) bool {
			w.WriteHeader(http.StatusTooManyRequests)
			return false
		},
		PostAuthRateLimit: func(w http.ResponseWriter, r *http.Request, p auth.Principal) bool {
			w.WriteHeader(http.StatusTooManyRequests)
			return false
		},
	}})
	called := false
	inner := http.HandlerFunc(func(http.ResponseWriter, *http.Request) { called = true })
	rec = httptest.NewRecorder()
	preReject.preAuthRateLimitMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/config", nil))
	if called || rec.Code != http.StatusTooManyRequests {
		t.Fatalf("preAuth reject called=%v code=%d", called, rec.Code)
	}
	called = false
	rec = httptest.NewRecorder()
	preReject.postAuthRateLimitMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if called || rec.Code != http.StatusTooManyRequests {
		t.Fatalf("postAuth reject called=%v code=%d", called, rec.Code)
	}

	// Nil router causes validationMiddleware to return 500.
	noRouter := &Server{}
	rec = httptest.NewRecorder()
	noRouter.validationMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("validationMiddleware nil router status = %d, want 500", rec.Code)
	}

	// authMiddleware rejects when no verifier is configured.
	noVerifier := New(testConfig(), nil, Dependencies{})
	noVerifierReq := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	noVerifierReq.Header.Set("Authorization", "Bearer "+testBearer)
	rec = httptest.NewRecorder()
	noVerifier.authMiddleware(inner).ServeHTTP(rec, noVerifierReq)
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// notifyCommit with no events returns without touching hooks.
	notifyCalled := false
	notifySrv := New(testConfig(), nil, Dependencies{Hooks: Hooks{OnCommit: func(context.Context, []CommitEvent) { notifyCalled = true }}})
	notifySrv.notifyCommit(context.Background(), nil)
	if notifyCalled {
		t.Fatal("notifyCommit(empty) invoked OnCommit")
	}
}

func TestAuthMiddlewareEnsureProfileFailureIs500(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	req := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	req.Header.Set("Authorization", "Bearer "+testBearer)
	rec := httptest.NewRecorder()
	api.srv.authMiddleware(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {})).
		ServeHTTP(rec, req)
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
}

type errReadCloser struct{}

func (errReadCloser) Read([]byte) (int, error) { return 0, errors.New("read failed") }

func (errReadCloser) Close() error { return nil }
