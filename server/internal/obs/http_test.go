package obs

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/config"
	"go.opentelemetry.io/otel"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/sdk/trace/tracetest"
)

func newHTTPTestTelemetry(t *testing.T) (*Telemetry, *bytes.Buffer) {
	t.Helper()
	buf := &bytes.Buffer{}
	prev := logOutput
	logOutput = buf
	t.Cleanup(func() { logOutput = prev })
	tel, err := New(config.Config{LogLevel: "debug", LogFormat: "json"}, "1.0.0")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	return tel, buf
}

func setInMemoryTracer(t *testing.T) *tracetest.InMemoryExporter {
	t.Helper()
	prevProvider := otel.GetTracerProvider()
	exporter := tracetest.NewInMemoryExporter()
	tp := sdktrace.NewTracerProvider(sdktrace.WithSyncer(exporter))
	otel.SetTracerProvider(tp)
	t.Cleanup(func() {
		_ = tp.Shutdown(context.Background())
		otel.SetTracerProvider(prevProvider)
	})
	return exporter
}

func TestHTTPMiddlewareCapturesSafeLogsSpansAndMetrics(t *testing.T) {
	tel, logBuf := newHTTPTestTelemetry(t)
	exporter := setInMemoryTracer(t)

	const requestID = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f"
	secrets := []string{
		"super-secret-invite-token",
		"alice@example.com",
		"Dinner at Time Out Market",
		"4500",
		"Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature",
	}
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})
	handler := tel.HTTPMiddleware(next, func(r *http.Request) string { return "/join/{token}" })
	req := httptest.NewRequest(http.MethodGet, "http://example.com/join/super-secret-invite-token?email=alice@example.com&description=Dinner%20at%20Time%20Out%20Market&amount=4500", nil)
	req.Header.Set("Authorization", secrets[4])
	req = req.WithContext(WithRequestID(req.Context(), requestID))
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK || rec.Body.String() != "ok" {
		t.Fatalf("response = %d %q, want 200 ok", rec.Code, rec.Body.String())
	}

	// Span name and attributes are route-template-safe and contain no secrets.
	spans := exporter.GetSpans()
	if len(spans) != 1 {
		t.Fatalf("recorded spans = %d, want 1", len(spans))
	}
	span := spans[0]
	if span.Name != "GET /join/{token}" {
		t.Fatalf("span name = %q, want %q", span.Name, "GET /join/{token}")
	}
	allowedAttrKeys := map[string]bool{
		"route": true, "method": true, "status": true, "duration_ms": true, "request_id": true,
	}
	attrs := map[string]string{}
	for _, attr := range span.Attributes {
		key := string(attr.Key)
		if !allowedAttrKeys[key] {
			t.Errorf("span has unexpected attribute key %q", key)
		}
		attrs[key] = attr.Value.AsString()
	}
	if attrs["route"] != "/join/{token}" || attrs["method"] != "GET" || attrs["status"] != "200" || attrs["request_id"] != requestID {
		t.Fatalf("span attrs = %v, want safe route/method/status/request_id", attrs)
	}
	spanText := span.Name
	for _, A := range span.Attributes {
		spanText += " " + string(A.Key) + "=" + A.Value.String()
	}
	for _, secret := range secrets {
		if strings.Contains(spanText, secret) {
			t.Errorf("span leaked secret %q: %s", secret, spanText)
		}
	}
	for _, bad := range []string{"url.path", "url.query", "http.url", "?email", "/join/super-secret"} {
		if strings.Contains(spanText, bad) {
			t.Errorf("span contains unsafe fragment %q: %s", bad, spanText)
		}
	}

	// Log line is one safe structured access-log record.
	logText := logBuf.String()
	if logText == "" {
		t.Fatal("expected access log output")
	}
	lines := strings.Split(strings.TrimSpace(logText), "\n")
	if len(lines) != 1 {
		t.Fatalf("log lines = %d, want 1: %s", len(lines), logText)
	}
	for _, secret := range secrets {
		if strings.Contains(logText, secret) {
			t.Errorf("log output leaked secret %q: %s", secret, logText)
		}
	}
	for _, bad := range []string{"/join/super-secret", "?email", "description", "amount"} {
		if strings.Contains(logText, bad) {
			t.Errorf("log output contains unsafe fragment %q: %s", bad, logText)
		}
	}
	var record map[string]any
	if err := json.Unmarshal([]byte(lines[0]), &record); err != nil {
		t.Fatalf("log line is not JSON: %v: %s", err, lines[0])
	}
	allowedLogKeys := map[string]bool{
		"time": true, "level": true, "msg": true, "service": true, "version": true,
		"route": true, "method": true, "status": true, "duration_ms": true, "request_id": true,
	}
	for key := range record {
		if !allowedLogKeys[key] {
			t.Errorf("log record has unexpected key %q: %s", key, lines[0])
		}
	}
	if record["msg"] != "http_request" || record["route"] != "/join/{token}" || record["method"] != "GET" || record["status"] != "200" || record["request_id"] != requestID {
		t.Fatalf("log record = %v, want safe request fields", record)
	}

	// Prometheus labels are bounded route templates without secrets.
	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather() error = %v", err)
	}
	foundHTTPMetric := false
	for _, mf := range families {
		for _, metric := range mf.GetMetric() {
			for _, label := range metric.GetLabel() {
				value := label.GetValue()
				for _, secret := range secrets {
					if strings.Contains(value, secret) {
						t.Errorf("metric %s label %s leaked secret %q", mf.GetName(), label.GetName(), value)
					}
				}
				if mf.GetName() == "teilo_http_requests_total" {
					foundHTTPMetric = true
					if label.GetName() == "route" && value != "/join/{token}" {
						t.Errorf("metric route label = %q, want /join/{token}", value)
					}
				}
			}
		}
	}
	if !foundHTTPMetric {
		t.Fatal("teilo_http_requests_total metric was not observed")
	}
}

func TestHTTPMiddlewareSanitizesRawFormatterAndDefaultFallback(t *testing.T) {
	tel, logBuf := newHTTPTestTelemetry(t)
	exporter := setInMemoryTracer(t)
	const secret = "raw-path-token-1234567890"
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusNoContent) })

	handler := tel.HTTPMiddleware(next, func(r *http.Request) string { return "/join/" + secret })
	req := httptest.NewRequest(http.MethodGet, "http://example.com/join/"+secret+"?token="+secret, nil)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204", rec.Code)
	}
	if strings.Contains(logBuf.String(), secret) {
		t.Fatalf("access log leaked raw route secret: %s", logBuf.String())
	}
	spans := exporter.GetSpans()
	if len(spans) != 1 {
		t.Fatalf("spans = %d, want 1", len(spans))
	}
	if spans[0].Name != "GET /unknown" {
		t.Fatalf("raw route span name = %q, want GET /unknown", spans[0].Name)
	}
	for _, attr := range spans[0].Attributes {
		if strings.Contains(attr.Value.String(), secret) {
			t.Fatalf("span attribute %s leaked raw route secret", attr.Key)
		}
	}

	// Default fallback maps secret-bearing paths to their templates and only
	// allows an explicit whitelist of static routes; everything else is unknown.
	defaultHandler := tel.HTTPMiddleware(next, nil)
	longToken := strings.Repeat("tokensegment", 2)
	for _, tc := range []struct {
		path string
		want string
	}{
		{"/join/" + secret, "GET /join/{token}"},
		{"/v1/invites/" + secret, "GET /v1/invites/{token}"},
		{"/v1/invites/" + secret + "/accept", "GET /v1/invites/{token}/accept"},
		{"/healthz", "GET /healthz"},
		{"/v1/groups/123456", "GET /unknown"},
		{"/v1/expenses/secret-value", "GET /unknown"},
		{"/anything/mytoken", "GET /unknown"},
		{"/v1/expenses/" + longToken, "GET /unknown"},
	} {
		before := len(exporter.GetSpans())
		req := httptest.NewRequest(http.MethodGet, "http://example.com"+tc.path+"?q="+secret, nil)
		rec := httptest.NewRecorder()
		defaultHandler.ServeHTTP(rec, req)
		spans := exporter.GetSpans()
		if len(spans) != before+1 {
			t.Fatalf("spans after %s = %d, want %d", tc.path, len(spans), before+1)
		}
		if got := spans[len(spans)-1].Name; got != tc.want {
			t.Fatalf("fallback span name for %s = %q, want %q", tc.path, got, tc.want)
		}
	}
	fallbackLogs := logBuf.String()
	for _, leaked := range []string{secret, "secret-value", "mytoken", longToken, "/v1/expenses/", "/anything/"} {
		if strings.Contains(fallbackLogs, leaked) {
			t.Fatalf("fallback access log leaked raw path segment %q: %s", leaked, fallbackLogs)
		}
	}
}

func TestHTTPMiddlewareLogsPanicAs500WithoutPanicValue(t *testing.T) {
	tel, logBuf := newHTTPTestTelemetry(t)
	exporter := setInMemoryTracer(t)
	secret := "panic-secret-alice@example.com"
	panicHandler := tel.HTTPMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		panic("boom " + secret)
	}), func(r *http.Request) string { return "/healthz" })

	outer := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				w.WriteHeader(http.StatusInternalServerError)
			}
		}()
		panicHandler.ServeHTTP(w, r)
	})
	rec := httptest.NewRecorder()
	outer.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/boom", nil))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, want 500", rec.Code)
	}
	if strings.Contains(logBuf.String(), secret) {
		t.Fatalf("panic log leaked panic value: %s", logBuf.String())
	}
	if !strings.Contains(logBuf.String(), `"status":"500"`) {
		t.Fatalf("panic log did not record status 500: %s", logBuf.String())
	}
	spans := exporter.GetSpans()
	if len(spans) != 1 || spans[0].Name != "GET /healthz" {
		t.Fatalf("panic spans = %+v, want GET /healthz", spans)
	}
	statusVal := ""
	for _, attr := range spans[0].Attributes {
		if string(attr.Key) == "status" {
			statusVal = attr.Value.AsString()
		}
	}
	if statusVal != "500" {
		t.Fatalf("panic span status = %q, want 500", statusVal)
	}
}

func TestAttrDurationMSIsBounded(t *testing.T) {
	if a := Attr("duration_ms", "123"); a.Key != "duration_ms" || a.Value.String() != "123" {
		t.Fatalf("Attr(duration_ms, 123) = %q=%q, want allowed", a.Key, a.Value.String())
	}
	for _, bad := range []string{"", "-1", "1.5", "abc", strings.Repeat("9", 20)} {
		a := Attr("duration_ms", bad)
		if a.Value.String() != "redacted" {
			t.Errorf("Attr(duration_ms, %q) = %q, want redacted", bad, a.Value.String())
		}
	}
}

func TestRequestIDAndHTTPMiddlewareEdgeCases(t *testing.T) {
	var nilCtx context.Context
	if RequestIDFromContext(nilCtx) != "" {
		t.Fatal("RequestIDFromContext(nil) != empty")
	}
	ctx := WithRequestID(nilCtx, "req-1")
	if got := RequestIDFromContext(ctx); got != "req-1" {
		t.Fatalf("RequestIDFromContext() = %q, want req-1", got)
	}

	tel, _ := newHTTPTestTelemetry(t)
	exporter := setInMemoryTracer(t)

	// A nil next handler becomes 404 and a handler that writes nothing defaults to 200.
	notFound := tel.HTTPMiddleware(nil, nil)
	rec := httptest.NewRecorder()
	notFound.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/healthz", nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("nil next status = %d, want 404", rec.Code)
	}

	noWrite := tel.HTTPMiddleware(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {}), func(*http.Request) string { return "GET /healthz" })
	rec = httptest.NewRecorder()
	noWrite.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/healthz", nil))
	spans := exporter.GetSpans()
	if got := spans[len(spans)-1].Name; got != "GET /healthz" {
		t.Fatalf("method-prefixed route span name = %q, want GET /healthz", got)
	}

	emptyRoute := tel.HTTPMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}), func(*http.Request) string { return "" })
	rec = httptest.NewRecorder()
	emptyRoute.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/x", nil))
	spans = exporter.GetSpans()
	if got := spans[len(spans)-1].Name; got != "GET /unknown" {
		t.Fatalf("empty route span name = %q, want GET /unknown", got)
	}

	// ServeMux populates r.Pattern, so the middleware renames the span to the template.
	mux := http.NewServeMux()
	mux.HandleFunc("GET /v1/groups/{id}", func(http.ResponseWriter, *http.Request) {})
	withPattern := tel.HTTPMiddleware(mux, func(*http.Request) string { return "/unknown" })
	rec = httptest.NewRecorder()
	withPattern.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/v1/groups/123", nil))
	spans = exporter.GetSpans()
	if got := spans[len(spans)-1].Name; got != "GET /v1/groups/{id}" {
		t.Fatalf("pattern route span name = %q, want GET /v1/groups/{id}", got)
	}

	// Flusher sets an implicit 200 status before flushing.
	flush := tel.HTTPMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.(http.Flusher).Flush()
	}), func(*http.Request) string { return "/healthz" })
	rec = httptest.NewRecorder()
	flush.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/healthz", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("flush status = %d, want 200", rec.Code)
	}
}

func TestRoutePatternFallbacksAndSpanAttr(t *testing.T) {
	cases := []struct {
		path string
		want string
	}{
		{"/v1/invites/", "/unknown"},
		{"/v1/invites/token/extra", "/unknown"},
		{"/v1/invites//accept", "/unknown"},
		{"/join", "/unknown"},
	}
	for _, tc := range cases {
		if got := routeFromPattern(tc.path); got != tc.want {
			t.Errorf("routeFromPattern(%q) = %q, want %q", tc.path, got, tc.want)
		}
	}
	if _, ok := SpanAttr("email", "alice@example.com"); ok {
		t.Fatal("SpanAttr accepted disallowed key")
	}
	if _, ok := SpanAttr("route", "/join/secret"); ok {
		t.Fatal("SpanAttr accepted disallowed value")
	}
	if attr, ok := SpanAttr("route", "/v1/groups/{id}"); !ok || attr.Value.AsString() != "/v1/groups/{id}" {
		t.Fatalf("SpanAttr valid = %v %v, want route attribute", attr, ok)
	}
	if validRoute("/v1//groups") {
		t.Fatal("validRoute accepted empty segment")
	}
	if validRoute("/v1/groups/secret token") {
		t.Fatal("validRoute accepted whitespace")
	}
}
