package obs

import (
	"bytes"
	"context"
	"encoding/hex"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"go.opentelemetry.io/otel"
	nooplog "go.opentelemetry.io/otel/log/noop"
	noopmetric "go.opentelemetry.io/otel/metric/noop"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/trace"
	nooptrace "go.opentelemetry.io/otel/trace/noop"
	collectorlogs "go.opentelemetry.io/proto/otlp/collector/logs/v1"
	collectortrace "go.opentelemetry.io/proto/otlp/collector/trace/v1"
	commonpb "go.opentelemetry.io/proto/otlp/common/v1"
	tracepb "go.opentelemetry.io/proto/otlp/trace/v1"
	"google.golang.org/protobuf/proto"
)

type otlpSink struct {
	t      *testing.T
	server *httptest.Server

	mu           sync.Mutex
	traceBodies  [][]byte
	metricBodies [][]byte
	logBodies    [][]byte
	traces       []*collectortrace.ExportTraceServiceRequest
}

func newOTLPSink(t *testing.T) *otlpSink {
	t.Helper()
	sink := &otlpSink{t: t}
	sink.server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		body, err := io.ReadAll(io.LimitReader(r.Body, 16<<20))
		if err != nil {
			http.Error(w, "read failed", http.StatusBadRequest)
			return
		}
		sink.mu.Lock()
		switch r.URL.Path {
		case "/v1/traces":
			sink.traceBodies = append(sink.traceBodies, append([]byte(nil), body...))
			req := &collectortrace.ExportTraceServiceRequest{}
			if err := proto.Unmarshal(body, req); err != nil {
				sink.t.Errorf("decode OTLP traces: %v", err)
			} else {
				sink.traces = append(sink.traces, req)
			}
		case "/v1/metrics":
			sink.metricBodies = append(sink.metricBodies, append([]byte(nil), body...))
		case "/v1/logs":
			sink.logBodies = append(sink.logBodies, append([]byte(nil), body...))
			req := &collectorlogs.ExportLogsServiceRequest{}
			if err := proto.Unmarshal(body, req); err != nil {
				sink.t.Errorf("decode OTLP logs: %v", err)
			}
		default:
			sink.t.Errorf("unexpected OTLP path %q", r.URL.Path)
		}
		sink.mu.Unlock()
		w.Header().Set("Content-Type", "application/x-protobuf")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(nil)
	}))
	t.Cleanup(sink.server.Close)
	return sink
}

func (s *otlpSink) bodies() [][]byte {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([][]byte, 0, len(s.traceBodies)+len(s.metricBodies)+len(s.logBodies))
	out = append(out, s.traceBodies...)
	out = append(out, s.metricBodies...)
	out = append(out, s.logBodies...)
	return out
}

func (s *otlpSink) spans() []*tracepb.Span {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []*tracepb.Span
	for _, req := range s.traces {
		for _, rs := range req.GetResourceSpans() {
			for _, ss := range rs.GetScopeSpans() {
				out = append(out, ss.GetSpans()...)
			}
		}
	}
	return out
}

func otlpSpanText(span *tracepb.Span) string {
	var b strings.Builder
	b.WriteString(span.GetName())
	for _, attr := range span.GetAttributes() {
		b.WriteByte(' ')
		b.WriteString(attr.GetKey())
		b.WriteByte('=')
		b.WriteString(anyValueText(attr.GetValue()))
	}
	for _, ev := range span.GetEvents() {
		b.WriteString(" event=")
		b.WriteString(ev.GetName())
		for _, attr := range ev.GetAttributes() {
			b.WriteByte(' ')
			b.WriteString(attr.GetKey())
			b.WriteByte('=')
			b.WriteString(anyValueText(attr.GetValue()))
		}
	}
	if st := span.GetStatus(); st != nil {
		b.WriteString(" status=")
		b.WriteString(st.GetMessage())
	}
	return b.String()
}

func anyValueText(v *commonpb.AnyValue) string {
	if v == nil {
		return ""
	}
	if s, ok := v.Value.(*commonpb.AnyValue_StringValue); ok {
		return s.StringValue
	}
	return v.String()
}

func saveGlobalOTelForTest(t *testing.T) {
	t.Helper()
	prevTP := otel.GetTracerProvider()
	prevMP := otel.GetMeterProvider()
	prevLP := otel.GetLoggerProvider()
	prevProp := otel.GetTextMapPropagator()
	t.Cleanup(func() {
		if prevTP != otel.GetTracerProvider() {
			otel.SetTracerProvider(prevTP)
		}
		if prevMP != otel.GetMeterProvider() {
			otel.SetMeterProvider(prevMP)
		}
		if prevLP != otel.GetLoggerProvider() {
			otel.SetLoggerProvider(prevLP)
		}
		if prevProp != otel.GetTextMapPropagator() {
			otel.SetTextMapPropagator(prevProp)
		}
	})
}

func TestSetupOTelNoEndpointInstallsNoExportersAndW3CPropagator(t *testing.T) {
	saveGlobalOTelForTest(t)
	providers, err := setupOTel(config.Config{}, "1.2.3")
	if err != nil {
		t.Fatalf("setupOTel() error = %v", err)
	}
	if providers.enabled {
		t.Fatal("providers enabled with empty endpoint")
	}
	if providers.exporters != 0 {
		t.Fatalf("exporters = %d, want 0 with empty endpoint", providers.exporters)
	}
	if _, ok := providers.tracerProvider.(nooptrace.TracerProvider); !ok {
		t.Fatalf("tracer provider = %T, want noop", providers.tracerProvider)
	}
	if _, ok := providers.meterProvider.(noopmetric.MeterProvider); !ok {
		t.Fatalf("meter provider = %T, want noop", providers.meterProvider)
	}
	if _, ok := providers.loggerProvider.(nooplog.LoggerProvider); !ok {
		t.Fatalf("logger provider = %T, want noop", providers.loggerProvider)
	}
	if err := providers.shutdown(context.Background()); err != nil {
		t.Fatalf("noop shutdown error = %v", err)
	}

	// Even without exporters the server must extract/inject W3C trace context.
	fields := otel.GetTextMapPropagator().Fields()
	joined := strings.Join(fields, ",")
	for _, want := range []string{"traceparent", "tracestate"} {
		if !strings.Contains(joined, want) {
			t.Fatalf("propagator fields = %v, want %q", fields, want)
		}
	}
	if strings.Contains(joined, "baggage") {
		t.Fatalf("propagator fields = %v, want trace context only (baggage can carry PII)", fields)
	}
	header := http.Header{}
	header.Set("traceparent", "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01")
	ctx := otel.GetTextMapPropagator().Extract(context.Background(), propagation.HeaderCarrier(header))
	sc := trace.SpanContextFromContext(ctx)
	if sc.TraceID().String() != "4bf92f3577b34da6a3ce929d0e0e4736" {
		t.Fatalf("extracted trace id = %s, want incoming traceparent", sc.TraceID())
	}
}

func TestOTLPExportIsPIIFreeAndPropagatesInboundTrace(t *testing.T) {
	sink := newOTLPSink(t)
	saveGlobalOTelForTest(t)
	prevOutput := logOutput
	logOutput = io.Discard
	t.Cleanup(func() { logOutput = prevOutput })

	tel, err := New(config.Config{
		LogLevel:         "debug",
		LogFormat:        "json",
		OTelOTLPEndpoint: sink.server.URL,
	}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}

	secrets := []string{
		"alice@example.com",
		"Alice Secret Display",
		"Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature",
		"super-secret-invite-token",
		"push-token-secret-999",
		"Dinner at Time Out Market",
		"Secret note about dinner",
		"Secret comment body",
		"987654",
		"/join/super-secret-invite-token",
		"?email=alice@example.com",
	}

	handler := tel.HTTPMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}), func(*http.Request) string { return "/join/{token}" })

	const incomingTraceID = "4bf92f3577b34da6a3ce929d0e0e4736"
	const incomingParentID = "00f067aa0ba902b7"
	req := httptest.NewRequest(http.MethodGet,
		"http://example.com/join/super-secret-invite-token?email=alice@example.com&description=Dinner%20at%20Time%20Out%20Market&amount=987654&token=Bearer%20eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature",
		nil)
	req.Header.Set("traceparent", "00-"+incomingTraceID+"-"+incomingParentID+"-01")
	req.Header.Set("Authorization", secrets[2])
	req = req.WithContext(WithRequestID(req.Context(), "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f"))
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204", rec.Code)
	}

	// Raw slog calls with both allowlisted and unlisted attributes.
	tel.Logger.Error("request failed",
		"email", secrets[0],
		"display_name", secrets[1],
		"token", secrets[2],
		"invite_token", secrets[3],
		"push_token", secrets[4],
		"description", secrets[5],
		"notes", secrets[6],
		"comment", secrets[7],
		"amount_minor", secrets[8],
		"route", secrets[9],
		"query", secrets[10],
		"error_code", "internal_error",
		"status", 500,
		"method", "POST",
		"user_id", testUserID,
	)
	child := tel.Logger.With("email", secrets[0], "description", secrets[5])
	child.Warn("child event", "token", secrets[2], "route", "/v1/groups/{id}")

	// Force an invalid route/status/method through metrics as a defence check.
	tel.Metrics.ObserveHTTP(secrets[9], "get", 999, time.Millisecond)
	tel.Metrics.ObserveHTTP("/join/{token}", "POST", 409, time.Millisecond)

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	err = tel.Shutdown(shutdownCtx)
	cancel()
	if err != nil {
		t.Fatalf("Shutdown() error = %v", err)
	}

	if len(sink.traceBodies) == 0 {
		t.Fatal("no OTLP trace export received")
	}
	if len(sink.logBodies) == 0 {
		t.Fatal("no OTLP log export received")
	}
	for _, body := range sink.bodies() {
		for _, secret := range secrets {
			if bytes.Contains(body, []byte(secret)) {
				t.Errorf("OTLP export leaked fixture secret %q", secret)
			}
		}
	}

	spans := sink.spans()
	foundHTTP := false
	for _, span := range spans {
		if span.GetName() != "GET /join/{token}" {
			continue
		}
		foundHTTP = true
		gotTrace := hex.EncodeToString(span.GetTraceId())
		gotParent := hex.EncodeToString(span.GetParentSpanId())
		if gotTrace != incomingTraceID {
			t.Errorf("span trace id = %s, want incoming %s", gotTrace, incomingTraceID)
		}
		if gotParent != incomingParentID {
			t.Errorf("span parent id = %s, want incoming %s", gotParent, incomingParentID)
		}
		text := otlpSpanText(span)
		for _, secret := range secrets {
			if strings.Contains(text, secret) {
				t.Errorf("span text leaked fixture secret %q: %s", secret, text)
			}
		}
		for _, bad := range []string{"url.path", "url.query", "http.url", "/join/super-secret"} {
			if strings.Contains(text, bad) {
				t.Errorf("span contains unsafe fragment %q: %s", bad, text)
			}
		}
	}
	if !foundHTTP {
		t.Fatalf("expected GET /join/{token} span, got %d spans", len(spans))
	}

	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather() error = %v", err)
	}
	for _, mf := range families {
		for _, metric := range mf.GetMetric() {
			for _, label := range metric.GetLabel() {
				for _, secret := range secrets {
					if strings.Contains(label.GetValue(), secret) {
						t.Errorf("metric %s label %s leaked secret %q", mf.GetName(), label.GetName(), label.GetValue())
					}
				}
			}
		}
	}
}

func TestSignalEndpointURLPreservesBasePathAndAppendsSignalSuffix(t *testing.T) {
	cases := []struct {
		base string
		path string
		want string
	}{
		{base: "http://collector.example.com:4318", path: "/v1/traces", want: "http://collector.example.com:4318/v1/traces"},
		{base: "https://collector.example.com/otlp", path: "/v1/traces", want: "https://collector.example.com/otlp/v1/traces"},
		{base: "https://collector.example.com/otlp/", path: "/v1/traces", want: "https://collector.example.com/otlp/v1/traces"},
		{base: "https://collector.example.com/a%2Fb/otlp", path: "/v1/metrics", want: "https://collector.example.com/a%2Fb/otlp/v1/metrics"},
	}
	for _, tc := range cases {
		base, err := url.Parse(tc.base)
		if err != nil {
			t.Fatalf("url.Parse(%q): %v", tc.base, err)
		}
		if got := signalEndpointURL(base, tc.path); got != tc.want {
			t.Errorf("signalEndpointURL(%q, %q) = %q, want %q", tc.base, tc.path, got, tc.want)
		}
	}
}

func TestOTLPSubpathEndpointPreservesSignalPaths(t *testing.T) {
	saveGlobalOTelForTest(t)
	prevOutput := logOutput
	logOutput = io.Discard
	t.Cleanup(func() { logOutput = prevOutput })

	var mu sync.Mutex
	paths := map[string]bool{}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		mu.Lock()
		paths[r.URL.Path] = true
		mu.Unlock()
		w.Header().Set("Content-Type", "application/x-protobuf")
		w.WriteHeader(http.StatusOK)
	}))
	t.Cleanup(server.Close)

	tel, err := New(config.Config{
		LogLevel:         "debug",
		LogFormat:        "json",
		OTelOTLPEndpoint: server.URL + "/otlp",
	}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}

	_, span := otel.Tracer("subpath-test").Start(context.Background(), "subpath span")
	span.End()
	counter, err := otel.Meter("subpath-test").Int64Counter("teilo_subpath_test_total")
	if err != nil {
		t.Fatalf("Int64Counter() error = %v", err)
	}
	counter.Add(context.Background(), 1)
	tel.Logger.Info("subpath log event", tel.Attr("error_code", "internal_error"))

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	err = tel.Shutdown(shutdownCtx)
	cancel()
	if err != nil {
		t.Fatalf("Shutdown() error = %v", err)
	}

	mu.Lock()
	defer mu.Unlock()
	for _, want := range []string{"/otlp/v1/traces", "/otlp/v1/metrics", "/otlp/v1/logs"} {
		if !paths[want] {
			t.Errorf("OTLP request paths = %v, missing %q", paths, want)
		}
		if paths[strings.TrimPrefix(want, "/otlp")] {
			t.Errorf("OTLP request paths = %v, unexpectedly used root path for %q", paths, want)
		}
	}
}

func TestBoundedExporterFailureNeverBlocksRequestsOrLogs(t *testing.T) {
	release := make(chan struct{})
	var releaseOnce sync.Once
	unblock := func() { releaseOnce.Do(func() { close(release) }) }
	slowServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		select {
		case <-release:
			http.Error(w, "exporter down", http.StatusInternalServerError)
		case <-r.Context().Done():
		}
	}))
	t.Cleanup(func() {
		unblock()
		slowServer.Close()
	})

	saveGlobalOTelForTest(t)
	prevOutput := logOutput
	logOutput = io.Discard
	t.Cleanup(func() { logOutput = prevOutput })

	tel, err := New(config.Config{
		LogLevel:         "debug",
		LogFormat:        "json",
		OTelOTLPEndpoint: slowServer.URL,
	}, "1.2.3")
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() {
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = tel.Shutdown(shutdownCtx)
	})

	handler := tel.HTTPMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	}), func(*http.Request) string { return "/healthz" })
	tracer := otel.Tracer("obs-bounded-test")

	start := time.Now()
	for i := 0; i < 3000; i++ {
		tel.Logger.Info("flood event", tel.Attr("error_code", "rate_limited"))
		_, span := tracer.Start(context.Background(), "GET /healthz")
		span.End()
		tel.Metrics.ObserveHTTP("/healthz", "GET", 200, time.Millisecond)
	}
	elapsed := time.Since(start)
	if elapsed > 2*time.Second {
		t.Fatalf("telemetry calls took %s with blocked exporter, want non-blocking", elapsed)
	}

	reqStart := time.Now()
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "http://example.com/healthz", nil))
	if rec.Code != http.StatusOK || rec.Body.String() != "ok" {
		t.Fatalf("request with failing exporter = %d %q, want 200 ok", rec.Code, rec.Body.String())
	}
	if d := time.Since(reqStart); d > time.Second {
		t.Fatalf("request took %s with blocked exporter, want non-blocking", d)
	}

	unblock()
}
