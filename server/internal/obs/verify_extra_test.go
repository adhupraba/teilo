package obs

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/prometheus/client_golang/prometheus"
)

func TestMetricsNilReceiverAndNegativeInputsAreSafe(t *testing.T) {
	var nilMetrics *Metrics
	nilMetrics.ObserveHTTP("/healthz", "GET", 200, time.Millisecond)
	nilMetrics.ObserveSyncPull(time.Millisecond, 1)
	nilMetrics.SetChangeLogLag(time.Second)
	nilMetrics.SetOutboxAge(time.Second)
	nilMetrics.IncOutboxFailure()
	nilMetrics.SetDBPoolUsage("acquired", 1)
	nilMetrics.IncRateLimitHit("mutations")
	nilMetrics.AddSSEConnections(1)
	nilMetrics.SetSSEConnections(1)

	reg := prometheus.NewRegistry()
	metrics, err := NewMetrics(reg)
	if err != nil {
		t.Fatalf("NewMetrics() error = %v", err)
	}
	metrics.ObserveHTTP("/healthz", "GET", 200, -time.Second)
	metrics.ObserveSyncPull(-time.Second, -5)
	metrics.SetChangeLogLag(-time.Second)
	metrics.SetOutboxAge(-time.Second)
	metrics.SetDBPoolUsage("acquired", -1)
	metrics.SetSSEConnections(-1)

	families, err := reg.Gather()
	if err != nil {
		t.Fatalf("Gather() error = %v", err)
	}
	for _, mf := range families {
		for _, metric := range mf.GetMetric() {
			if v := metric.GetGauge().GetValue(); v < 0 {
				t.Errorf("%s gauge = %v, want non-negative", mf.GetName(), v)
			}
			if h := metric.GetHistogram(); h != nil && h.GetSampleCount() > 0 {
				if h.GetSampleSum() < 0 {
					t.Errorf("%s histogram sum = %v, want non-negative", mf.GetName(), h.GetSampleSum())
				}
			}
		}
	}
}

func TestNewMetricsRejectsDuplicateRegistration(t *testing.T) {
	reg := prometheus.NewRegistry()
	if _, err := NewMetrics(reg); err != nil {
		t.Fatalf("first NewMetrics() error = %v", err)
	}
	if _, err := NewMetrics(reg); err == nil {
		t.Fatal("second NewMetrics() on the same registry error = nil, want duplicate registration error")
	}
}

type failingSlogHandler struct {
	enabled bool
	err     error
	groups  []string
	attrs   int
}

func (h *failingSlogHandler) Enabled(context.Context, slog.Level) bool { return h.enabled }
func (h *failingSlogHandler) Handle(context.Context, slog.Record) error {
	return h.err
}
func (h *failingSlogHandler) WithAttrs([]slog.Attr) slog.Handler {
	h.attrs++
	return h
}
func (h *failingSlogHandler) WithGroup(name string) slog.Handler {
	h.groups = append(h.groups, name)
	return h
}

func TestFanoutHandlerAggregatesErrorsAndDelegates(t *testing.T) {
	sentinel := errors.New("export failed")
	disabled := &failingSlogHandler{enabled: false}
	failing := &failingSlogHandler{enabled: true, err: sentinel}
	okHandler := &failingSlogHandler{enabled: true}
	handler := fanoutHandler{handlers: []slog.Handler{disabled, failing, okHandler}}

	ctx := context.Background()
	if !handler.Enabled(ctx, slog.LevelInfo) {
		t.Fatal("fanout Enabled() = false, want true")
	}
	if err := handler.Handle(ctx, slog.NewRecord(time.Now(), slog.LevelInfo, "msg", 0)); !errors.Is(err, sentinel) {
		t.Fatalf("fanout Handle() error = %v, want %v", err, sentinel)
	}
	if err := (fanoutHandler{handlers: []slog.Handler{disabled}}).Handle(ctx, slog.NewRecord(time.Now(), slog.LevelInfo, "msg", 0)); err != nil {
		t.Fatalf("fanout with no enabled handler error = %v, want nil", err)
	}
	if (fanoutHandler{handlers: []slog.Handler{disabled}}).Enabled(ctx, slog.LevelInfo) {
		t.Fatal("fanout Enabled() = true with only disabled handlers")
	}

	child := handler.WithAttrs([]slog.Attr{slog.String("k", "v")}).WithGroup("grp")
	if okHandler.attrs != 1 || len(okHandler.groups) != 1 || okHandler.groups[0] != "grp" {
		t.Fatalf("delegation attrs=%d groups=%v, want 1 and [grp]", okHandler.attrs, okHandler.groups)
	}
	if _, ok := child.(fanoutHandler); !ok {
		t.Fatalf("WithGroup returned %T, want fanoutHandler", child)
	}
}

func TestSanitisingHandlerGroupsAndInvalidMetadata(t *testing.T) {
	var buf bytes.Buffer
	previousOutput := logOutput
	logOutput = &buf
	t.Cleanup(func() { logOutput = previousOutput })

	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })

	secret := "bad-group-secret-token"
	tel.Logger.WithGroup("").Info("empty group")
	tel.Logger.WithGroup("bad group " + secret).Info("invalid group")
	tel.Logger.Info("grouped",
		slog.Group("bad group "+secret, slog.String("route", "/healthz")),
		slog.Group("safe_group", slog.String("route", "/healthz"), slog.String("email", "alice@example.com")),
		slog.String("service", strings.Repeat("x", 300)),
		slog.String("version", "bad\nversion"),
	)
	out := buf.String()
	if strings.Contains(out, secret) || strings.Contains(out, "alice@example.com") {
		t.Fatalf("log output leaked secret/email: %s", out)
	}
	if strings.Contains(out, `"service":"xxx`) || strings.Contains(out, `"version":"bad`) {
		t.Fatalf("invalid metadata was not redacted: %s", out)
	}
	if !strings.Contains(out, `"safe_group"`) || !strings.Contains(out, `"route":"/healthz"`) {
		t.Fatalf("valid group was not preserved: %s", out)
	}
}

func TestNewLoggerRejectsUnknownFormat(t *testing.T) {
	if _, err := newLogger("xml", slog.LevelInfo, "1.0.0", &bytes.Buffer{}, nil); err == nil {
		t.Fatal("newLogger(xml) error = nil, want error")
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
