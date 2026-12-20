package obs

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sort"
	"strings"
	"testing"
	"time"

	"errors"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/prometheus/client_golang/prometheus"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	nooplog "go.opentelemetry.io/otel/log/noop"
	noopmetric "go.opentelemetry.io/otel/metric/noop"
	nooptrace "go.opentelemetry.io/otel/trace/noop"
)

const (
	testUserID  = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f"
	testGroupID = "0190f5e1-1b2c-7d3e-9f40-5a6b7c8d9e0f"
	testEntity  = "0190f5e2-2c3d-7e4f-a051-6b7c8d9e0f1a"
	testSeq     = "42"
)

func TestNewNoOTelByDefault(t *testing.T) {
	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	if tel.Logger == nil || tel.Registry == nil || tel.Metrics == nil || tel.Attr == nil || tel.Shutdown == nil {
		t.Fatalf("Telemetry has nil field: %+v", tel)
	}

	if _, ok := tel.tracerProvider.(nooptrace.TracerProvider); !ok {
		t.Fatalf("tracer provider = %T, want noop", tel.tracerProvider)
	}
	if _, ok := tel.meterProvider.(noopmetric.MeterProvider); !ok {
		t.Fatalf("meter provider = %T, want noop", tel.meterProvider)
	}
	if _, ok := tel.loggerProvider.(nooplog.LoggerProvider); !ok {
		t.Fatalf("logger provider = %T, want noop", tel.loggerProvider)
	}

	ctx, span := otel.Tracer("obs-test").Start(context.Background(), "noop-span")
	defer span.End()
	if span.IsRecording() {
		t.Fatal("global tracer recorded a span with OTLP endpoint unset")
	}
	if span.SpanContext().IsValid() {
		t.Fatal("global tracer produced a valid span context with OTLP endpoint unset")
	}

	shutdownCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	if err := tel.Shutdown(shutdownCtx); err != nil {
		t.Fatalf("Shutdown() error = %v", err)
	}
}

func TestAttrAllowlist(t *testing.T) {
	allowed := []struct {
		key   string
		value string
	}{
		{"route", "/v1/groups/{id}/expenses"},
		{"route", "/join/{token}"},
		{"route", "/v1/invites/{token}"},
		{"route", "/healthz"},
		{"method", "GET"},
		{"method", "POST"},
		{"status", "200"},
		{"status", "409"},
		{"user_id", testUserID},
		{"group_id", testGroupID},
		{"entity_id", testEntity},
		{"entity_type", "expense"},
		{"entity_type", "group_member"},
		{"error_code", "validation_error"},
		{"provider", "fcm"},
		{"attempt", "3"},
		{"worker_job", "notification_outbox"},
		{"seq", testSeq},
		{"request_id", testUserID},
	}
	for _, tc := range allowed {
		attr := Attr(tc.key, tc.value)
		if attr.Key != tc.key || attr.Value.String() != tc.value {
			t.Errorf("Attr(%q, %q) = %q=%q, want allowed", tc.key, tc.value, attr.Key, attr.Value.String())
		}
	}

	disallowedKeys := []string{
		"email", "token", "description", "amount", "body", "url",
		"query", "authorization", "jwt", "invite_token", "push_token",
		"notes", "comment", "ip", "cookie", "password", "secret",
	}
	for _, key := range disallowedKeys {
		attr := Attr(key, "alice@example.com")
		if attr.Key != "redacted" || attr.Value.String() != "redacted" {
			t.Errorf("Attr(%q, ...) = %q=%q, want redacted=redacted", key, attr.Key, attr.Value.String())
		}
		if strings.Contains(attr.Value.String(), "alice@example.com") {
			t.Errorf("Attr(%q, ...) leaked value", key)
		}
	}

	disallowedValues := []struct {
		key   string
		value string
	}{
		{"route", "/join/secret-invite-token"},
		{"route", "/v1/invites/secret-invite-token"},
		{"route", "/v1/groups/" + testGroupID},
		{"route", "/v1/groups/12345"},
		{"route", "/v1/groups/{id}?include=email"},
		{"route", "/v1/groups/{id}\n"},
		{"route", "https://teilo.example.com/join/secret"},
		{"route", "Bearer eyJhbGciOiJIUzI1NiJ9.secret"},
		{"route", ""},
		{"method", "get"},
		{"method", "GET\n"},
		{"method", "Bearer eyJhbGciOiJIUzI1NiJ9.secret"},
		{"status", "abc"},
		{"status", "999"},
		{"status", "200\n"},
		{"user_id", "alice@example.com"},
		{"user_id", "Bearer eyJhbGciOiJIUzI1NiJ9.secret"},
		{"group_id", "not-a-uuid"},
		{"entity_id", "Dinner at Time Out Market"},
		{"entity_type", "evil_type"},
		{"entity_type", "expense\n"},
		{"error_code", "custom_error_not_bounded"},
		{"error_code", "internal_error; DROP TABLE"},
		{"provider", "Bearer eyJhbGciOiJIUzI1NiJ9.secret"},
		{"provider", "random"},
		{"attempt", "-1"},
		{"attempt", "999999999999999999999999"},
		{"attempt", "1\n"},
		{"worker_job", "arbitrary_job"},
		{"worker_job", "outbox\n"},
		{"seq", "-1"},
		{"seq", "1\n"},
		{"seq", "eyJhbGciOiJIUzI1NiJ9"},
		{"seq", strings.Repeat("9", 300)},
		{"request_id", "alice@example.com"},
	}
	for _, tc := range disallowedValues {
		attr := Attr(tc.key, tc.value)
		if attr.Value.String() != "redacted" {
			t.Errorf("Attr(%q, %q) = %q=%q, want redacted value", tc.key, tc.value, attr.Key, attr.Value.String())
		}
		if tc.value != "" && strings.Contains(attr.Value.String(), tc.value) {
			t.Errorf("Attr(%q, %q) leaked value", tc.key, tc.value)
		}
		renderedKey := attr.Key + "=" + attr.Value.String()
		if tc.value != "" && strings.Contains(renderedKey, tc.value) {
			t.Errorf("Attr(%q, %q) leaked value in attr %q", tc.key, tc.value, renderedKey)
		}
	}

	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	attr := tel.Attr("route", "/v1/groups/{id}")
	if attr.Key != "route" || attr.Value.String() != "/v1/groups/{id}" {
		t.Errorf("Telemetry.Attr() = %q=%q, want route template", attr.Key, attr.Value.String())
	}
}

func TestLogsContainNoFixtureSecrets(t *testing.T) {
	var buf bytes.Buffer
	previousOutput := logOutput
	logOutput = &buf
	t.Cleanup(func() { logOutput = previousOutput })

	tel, err := New(config.Config{LogLevel: "debug", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })

	secrets := []string{
		"alice@example.com",
		"Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature",
		"€45.00",
		"Dinner at Time Out Market",
		"/join/super-secret-invite-token",
		"raw request body {\"amount_minor\":4500}",
		"?access_token=secret",
	}
	attrs := []any{
		tel.Attr("error_code", "conflict_version"),
		tel.Attr("route", "/v1/groups/{id}/expenses"),
		tel.Attr("method", "POST"),
		tel.Attr("status", "409"),
		tel.Attr("user_id", testUserID),
		tel.Attr("group_id", testGroupID),
		tel.Attr("entity_type", "expense"),
		tel.Attr("entity_id", testEntity),
		tel.Attr("attempt", "2"),
		tel.Attr("seq", testSeq),
		tel.Attr("email", secrets[0]),
		tel.Attr("token", secrets[1]),
		tel.Attr("amount", secrets[2]),
		tel.Attr("description", secrets[3]),
		tel.Attr("body", secrets[5]),
		tel.Attr("url", "https://teilo.example.com"+secrets[4]),
		tel.Attr("route", secrets[4]),
	}
	tel.Logger.Error("request failed", attrs...)
	tel.Logger.Info("other event", tel.Attr("error_code", "rate_limited"), tel.Attr("provider", secrets[1]))

	output := buf.String()
	if output == "" {
		t.Fatal("expected log output")
	}
	lines := strings.Split(strings.TrimSpace(output), "\n")
	if len(lines) != 2 {
		t.Fatalf("log lines = %d, want 2: %s", len(lines), output)
	}
	for _, line := range lines {
		var record map[string]any
		if err := json.Unmarshal([]byte(line), &record); err != nil {
			t.Fatalf("log line is not JSON: %v: %s", err, line)
		}
		if _, ok := record["source"]; ok {
			t.Fatalf("log record contains source path: %s", line)
		}
		if record["service"] != "teilo" || record["version"] != "1.2.3" {
			t.Fatalf("log record missing service/version: %s", line)
		}
	}
	for _, secret := range secrets {
		if strings.Contains(output, secret) {
			t.Errorf("log output leaked fixture secret %q: %s", secret, output)
		}
	}
	for _, expected := range []string{
		`"error_code":"conflict_version"`,
		`"route":"/v1/groups/{id}/expenses"`,
		`"method":"POST"`,
		`"status":"409"`,
		`"user_id":"` + testUserID + `"`,
	} {
		if !strings.Contains(output, expected) {
			t.Errorf("log output missing allowed field %s: %s", expected, output)
		}
	}
}

func TestRawSlogAttrsAreSanitized(t *testing.T) {
	var buf bytes.Buffer
	previousOutput := logOutput
	logOutput = &buf
	t.Cleanup(func() { logOutput = previousOutput })

	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })

	secrets := []string{
		"alice@example.com",
		"Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature",
		"€45.00",
		"Dinner at Time Out Market",
		"/join/super-secret-invite-token",
	}
	// Raw slog key/value args bypass obs.Attr; the handler itself must enforce
	// the allowlist.
	tel.Logger.Error("raw request failed",
		"email", secrets[0],
		"token", secrets[1],
		"amount", secrets[2],
		"description", secrets[3],
		"route", secrets[4],
		"error_code", "internal_error",
		"status", 500,
		"user_id", testUserID,
		"method", "POST",
		slog.String("provider", secrets[1]),
		slog.Int("seq", 42),
	)
	child := tel.Logger.With("email", secrets[0], "description", secrets[3])
	child.Error("child logger failed", "token", secrets[1], "route", "/v1/groups/{id}")

	output := buf.String()
	for _, secret := range secrets {
		if strings.Contains(output, secret) {
			t.Errorf("raw slog output leaked fixture secret %q: %s", secret, output)
		}
	}
	if strings.Contains(output, `"email"`) || strings.Contains(output, `"token"`) || strings.Contains(output, `"description"`) || strings.Contains(output, `"amount"`) {
		t.Errorf("raw slog output retained disallowed attribute keys: %s", output)
	}
	for _, expected := range []string{
		`"error_code":"internal_error"`,
		`"status":"500"`,
		`"user_id":"` + testUserID + `"`,
		`"method":"POST"`,
		`"seq":"42"`,
		`"route":"/v1/groups/{id}"`,
		`"service":"teilo"`,
		`"version":"1.2.3"`,
	} {
		if !strings.Contains(output, expected) {
			t.Errorf("raw slog output missing allowed field %s: %s", expected, output)
		}
	}
}

func TestLoggerFormatAndLevel(t *testing.T) {
	var textBuf bytes.Buffer
	previousOutput := logOutput
	logOutput = &textBuf
	t.Cleanup(func() { logOutput = previousOutput })

	cfg := config.Config{LogLevel: "warn", LogFormat: "text"}
	tel, err := New(cfg, "0.1.0")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	tel.Logger.Info("hidden info message")
	tel.Logger.Warn("visible warning")
	out := textBuf.String()
	if strings.Contains(out, "hidden info message") {
		t.Fatalf("info log was not filtered at warn level: %s", out)
	}
	if !strings.Contains(out, "level=WARN") || !strings.Contains(out, "visible warning") {
		t.Fatalf("expected slog text output with WARN, got: %s", out)
	}
	if _, err := New(config.Config{LogLevel: "bogus", LogFormat: "json"}, "0.1.0"); err == nil {
		t.Fatal("New() with invalid log level error = nil, want error")
	}
	if _, err := New(config.Config{LogLevel: "info", LogFormat: "bogus"}, "0.1.0"); err == nil {
		t.Fatal("New() with invalid log format error = nil, want error")
	}
}

func TestMetricsRegister(t *testing.T) {
	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })

	// Exercise every labelled collector so it appears in Gather output.
	tel.Metrics.ObserveHTTP("/v1/groups/{id}/expenses", "POST", 201, 12*time.Millisecond)
	tel.Metrics.ObserveSyncPull(30*time.Millisecond, 25)
	tel.Metrics.SetChangeLogLag(1500 * time.Millisecond)
	tel.Metrics.SetOutboxAge(2 * time.Second)
	tel.Metrics.IncOutboxFailure()
	tel.Metrics.SetDBPoolUsage("acquired", 3)
	tel.Metrics.IncRateLimitHit("mutations")
	tel.Metrics.AddSSEConnections(1)
	tel.Metrics.AddSSEConnections(-1)

	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather() error = %v", err)
	}
	byName := make(map[string][]string)
	labelNamesByName := make(map[string][]string)
	for _, mf := range families {
		byName[mf.GetName()] = append(byName[mf.GetName()], mf.GetType().String())
		if len(mf.GetMetric()) > 0 {
			labels := mf.GetMetric()[0].GetLabel()
			names := make([]string, 0, len(labels))
			for _, label := range labels {
				names = append(names, label.GetName())
			}
			sort.Strings(names)
			labelNamesByName[mf.GetName()] = names
		}
	}

	expected := []string{
		"teilo_http_requests_total",
		"teilo_http_request_duration_seconds",
		"teilo_sync_pull_duration_seconds",
		"teilo_sync_pull_batch_size",
		"teilo_change_log_lag_seconds",
		"teilo_outbox_age_seconds",
		"teilo_outbox_failures_total",
		"teilo_db_pool_usage",
		"teilo_rate_limit_hits_total",
		"teilo_sse_connections",
	}
	for _, name := range expected {
		if _, ok := byName[name]; !ok {
			t.Errorf("metric %s not registered; got %v", name, byName)
		}
	}

	expectLabels := map[string][]string{
		"teilo_http_requests_total":           {"method", "route", "status"},
		"teilo_http_request_duration_seconds": {"method", "route", "status"},
		"teilo_sync_pull_duration_seconds":    nil,
		"teilo_sync_pull_batch_size":          nil,
		"teilo_change_log_lag_seconds":        nil,
		"teilo_outbox_age_seconds":            nil,
		"teilo_outbox_failures_total":         nil,
		"teilo_db_pool_usage":                 {"state"},
		"teilo_rate_limit_hits_total":         {"bucket"},
		"teilo_sse_connections":               nil,
	}
	for name, want := range expectLabels {
		got := labelNamesByName[name]
		if len(got) != len(want) {
			t.Errorf("metric %s label names = %v, want %v", name, got, want)
			continue
		}
		for i := range want {
			if got[i] != want[i] {
				t.Errorf("metric %s label names = %v, want %v", name, got, want)
				break
			}
		}
	}
}

func TestMetricLabelsAreBounded(t *testing.T) {
	tel, err := New(config.Config{LogLevel: "info", LogFormat: "json"}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })

	secret := "super-secret-invite-token"
	tel.Metrics.ObserveHTTP("/join/"+secret, "get", 999, time.Millisecond)
	tel.Metrics.IncRateLimitHit("not-a-bucket-" + secret)
	tel.Metrics.SetDBPoolUsage("not-a-state-"+secret, 1)

	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather() error = %v", err)
	}
	for _, mf := range families {
		for _, metric := range mf.GetMetric() {
			for _, label := range metric.GetLabel() {
				if strings.Contains(label.GetValue(), secret) {
					t.Errorf("metric %s label %s leaked secret %q", mf.GetName(), label.GetName(), label.GetValue())
				}
				if label.GetName() == "route" && label.GetValue() != "/unknown" {
					t.Errorf("raw route label = %q, want /unknown", label.GetValue())
				}
				if label.GetName() == "method" && label.GetValue() != "OTHER" {
					t.Errorf("invalid method label = %q, want OTHER", label.GetValue())
				}
				if label.GetName() == "status" && label.GetValue() != "unknown" {
					t.Errorf("invalid status label = %q, want unknown", label.GetValue())
				}
				if label.GetName() == "bucket" && label.GetValue() != "other" {
					t.Errorf("invalid bucket label = %q, want other", label.GetValue())
				}
				if label.GetName() == "state" && label.GetValue() != "other" {
					t.Errorf("invalid state label = %q, want other", label.GetValue())
				}
			}
		}
	}
}

func TestOTelEnabledWithFailingExporter(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Error(w, "exporter down", http.StatusInternalServerError)
	}))
	defer srv.Close()

	tel, err := New(config.Config{
		LogLevel:         "info",
		LogFormat:        "json",
		OTelOTLPEndpoint: srv.URL,
	}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	if _, ok := tel.tracerProvider.(nooptrace.TracerProvider); ok {
		t.Fatal("tracer provider is noop when OTLP endpoint is set")
	}
	if _, ok := tel.meterProvider.(noopmetric.MeterProvider); ok {
		t.Fatal("meter provider is noop when OTLP endpoint is set")
	}
	if _, ok := tel.loggerProvider.(nooplog.LoggerProvider); ok {
		t.Fatal("logger provider is noop when OTLP endpoint is set")
	}

	_, span := otel.Tracer("obs-test").Start(context.Background(), "export-failure-span")
	span.SetAttributes(attribute.String("route", "/v1/groups/{id}"))
	tel.Metrics.ObserveHTTP("/v1/groups/{id}", "GET", 200, time.Millisecond)
	tel.Logger.Error("export failure log", tel.Attr("error_code", "internal_error"))
	span.End()

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = tel.Shutdown(shutdownCtx)
}

func TestNewRejectsInvalidOTLPEndpoint(t *testing.T) {
	if _, err := New(config.Config{
		LogLevel:         "info",
		LogFormat:        "json",
		OTelOTLPEndpoint: "ftp://collector.example.com",
	}, "1.2.3"); err == nil {
		t.Fatal("New() with non-http OTLP endpoint error = nil, want error")
	}
	if _, err := New(config.Config{
		LogLevel:         "info",
		LogFormat:        "json",
		OTelOTLPEndpoint: "http://",
	}, "1.2.3"); err == nil {
		t.Fatal("New() with hostless OTLP endpoint error = nil, want error")
	}
	if _, err := New(config.Config{
		LogLevel:         "info",
		LogFormat:        "json",
		OTelOTLPEndpoint: "https://collector.example.com/otlp?token=secret",
	}, "1.2.3"); err == nil {
		t.Fatal("New() with query-bearing OTLP endpoint error = nil, want error")
	}
	if _, err := New(config.Config{
		LogLevel:         "info",
		LogFormat:        "json",
		OTelOTLPEndpoint: "https://collector.example.com/otlp#fragment",
	}, "1.2.3"); err == nil {
		t.Fatal("New() with fragment-bearing OTLP endpoint error = nil, want error")
	}
}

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
