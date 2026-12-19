package httpapi

import (
	"bytes"
	"context"
	"encoding/hex"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/codes"
	logglobal "go.opentelemetry.io/otel/log/global"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/sdk/trace/tracetest"
	collectorlogs "go.opentelemetry.io/proto/otlp/collector/logs/v1"
	collectortrace "go.opentelemetry.io/proto/otlp/collector/trace/v1"
	commonpb "go.opentelemetry.io/proto/otlp/common/v1"
	tracepb "go.opentelemetry.io/proto/otlp/trace/v1"
	"google.golang.org/protobuf/proto"
)

func saveHTTPAPIGlobalOTel(t *testing.T) {
	t.Helper()
	prevTP := otel.GetTracerProvider()
	prevMP := otel.GetMeterProvider()
	prevLP := logglobal.GetLoggerProvider()
	prevProp := otel.GetTextMapPropagator()
	t.Cleanup(func() {
		if prevTP != otel.GetTracerProvider() {
			otel.SetTracerProvider(prevTP)
		}
		if prevMP != otel.GetMeterProvider() {
			otel.SetMeterProvider(prevMP)
		}
		if prevLP != logglobal.GetLoggerProvider() {
			logglobal.SetLoggerProvider(prevLP)
		}
		if prevProp != otel.GetTextMapPropagator() {
			otel.SetTextMapPropagator(prevProp)
		}
	})
}

type httpapiOTLPSink struct {
	t      *testing.T
	server *httptest.Server

	mu           sync.Mutex
	traceBodies  [][]byte
	metricBodies [][]byte
	logBodies    [][]byte
	traces       []*collectortrace.ExportTraceServiceRequest
}

func newHTTPAPIOTLPSink(t *testing.T) *httpapiOTLPSink {
	t.Helper()
	sink := &httpapiOTLPSink{t: t}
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
	}))
	t.Cleanup(sink.server.Close)
	return sink
}

func (s *httpapiOTLPSink) bodies() [][]byte {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([][]byte, 0, len(s.traceBodies)+len(s.metricBodies)+len(s.logBodies))
	out = append(out, s.traceBodies...)
	out = append(out, s.metricBodies...)
	out = append(out, s.logBodies...)
	return out
}

func (s *httpapiOTLPSink) spans() []*tracepb.Span {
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

func otlpAnyValueString(v *commonpb.AnyValue) string {
	if v == nil {
		return ""
	}
	if s, ok := v.Value.(*commonpb.AnyValue_StringValue); ok {
		return s.StringValue
	}
	return v.String()
}

func otlpSpanString(span *tracepb.Span) string {
	var b strings.Builder
	b.WriteString(span.GetName())
	for _, attr := range span.GetAttributes() {
		b.WriteByte(' ')
		b.WriteString(attr.GetKey())
		b.WriteByte('=')
		b.WriteString(otlpAnyValueString(attr.GetValue()))
	}
	for _, ev := range span.GetEvents() {
		b.WriteString(" event=")
		b.WriteString(ev.GetName())
		for _, attr := range ev.GetAttributes() {
			b.WriteByte(' ')
			b.WriteString(attr.GetKey())
			b.WriteByte('=')
			b.WriteString(otlpAnyValueString(attr.GetValue()))
		}
	}
	if st := span.GetStatus(); st != nil {
		b.WriteString(" status=")
		b.WriteString(st.GetMessage())
	}
	return b.String()
}

func newInstrumentedTestPool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	return testdb.NewPoolWithTracer(t, newSanitizingTracer(newOTelPGXTracer()))
}

func TestSanitizeSQLEdgeCases(t *testing.T) {
	cases := []struct {
		name string
		sql  string
		want string
	}{
		{
			name: "simple literal",
			sql:  "SELECT * FROM profiles WHERE email = 'alice@example.com' AND id = $1",
			want: "SELECT * FROM profiles WHERE email = '?' AND id = $1",
		},
		{
			name: "doubled quote",
			sql:  "SELECT 'it''s Dinner at Time Out Market'",
			want: "SELECT '?'",
		},
		{
			name: "escape string with escaped quote",
			sql:  `SELECT E'it\'s Dinner at Time Out Market', E'\\'`,
			want: "SELECT '?', '?'",
		},
		{
			name: "dollar quoted literals",
			sql:  "SELECT $$Secret note about dinner$$, $tag$Secret comment body$tag$, $1::text",
			want: "SELECT '?', '?', $1::text",
		},
		{
			name: "whitespace collapse",
			sql:  "SELECT\n\t  id\nFROM profiles",
			want: "SELECT id FROM profiles",
		},
		{
			name: "unterminated single quote",
			sql:  "SELECT 'unterminated SecretDinnerDescription",
			want: "SELECT '?'",
		},
		{
			name: "unterminated dollar quote",
			sql:  "SELECT $$unterminated SecretDinnerDescription",
			want: "SELECT '?'",
		},
		{
			name: "unterminated tagged dollar quote",
			sql:  "SELECT $tag$unterminated SecretDinnerDescription",
			want: "SELECT '?'",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := sanitizeSQL(tc.sql)
			if got != tc.want {
				t.Fatalf("sanitizeSQL(%q) = %q, want %q", tc.sql, got, tc.want)
			}
		})
	}

	plain := "SELECT " + strings.Repeat("a", 2000)
	got := sanitizeSQL(plain)
	if len(got) != 1024 {
		t.Fatalf("sanitized plain length = %d, want exact 1024 bound", len(got))
	}
	if got != plain[:1024] {
		t.Fatalf("sanitized plain = %q, want first 1024 bytes", got)
	}

	multibyte := "SELECT " + strings.Repeat("é", 600)
	got = sanitizeSQL(multibyte)
	if len(got) > 1024 {
		t.Fatalf("sanitized multibyte length = %d, want <= 1024", len(got))
	}
	if !utf8.ValidString(got) {
		t.Fatalf("sanitized SQL is not valid UTF-8")
	}
	if len(got) != 1023 || !strings.HasPrefix(got, "SELECT ") {
		t.Fatalf("sanitized multibyte len/prefix = %d/%q, want 1023 bytes with SELECT prefix", len(got), got[:min(len(got), 16)])
	}
	if strings.Count(got, "é") != 508 {
		t.Fatalf("sanitized multibyte rune count = %d, want 508 whole runes", strings.Count(got, "é"))
	}
}

func TestDBSpansSanitizeStatementsAndErrorsWithoutSecrets(t *testing.T) {
	saveHTTPAPIGlobalOTel(t)
	exporter := setHTTPAPISpanCapture(t)
	pool := newInstrumentedTestPool(t)
	ctx, parentSpan := otel.Tracer("httpapi-db-test").Start(context.Background(), "db-parent")
	defer parentSpan.End()

	const (
		email        = "alice@example.com"
		displayName  = "Alice Secret Display"
		description  = "Dinner at Time Out Market"
		note         = "Secret note about dinner"
		comment      = "Secret comment body"
		amount       = "987654"
		pushToken    = "push-token-secret-999"
		querySecret  = "super-secret-invite-token"
		queryString  = "?email=alice@example.com&amount=987654"
		rawJoinPath  = "/join/super-secret-invite-token"
		bearerSecret = "Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature"
	)
	secrets := []string{
		email, displayName, description, note, comment, amount, pushToken,
		querySecret, queryString, rawJoinPath, bearerSecret,
	}

	var gotEmail, gotDescription, gotNote, gotComment string
	if err := pool.QueryRow(ctx,
		`SELECT $1::text AS email, E'it\'s Dinner at Time Out Market' AS description, $$Secret note about dinner$$ AS notes, $2::text AS comment`,
		email, comment,
	).Scan(&gotEmail, &gotDescription, &gotNote, &gotComment); err != nil {
		t.Fatalf("query with literals: %v", err)
	}
	if gotDescription != "it's "+description || gotNote != note || gotComment != comment {
		t.Fatalf("query values = %q/%q/%q, want fixture values", gotDescription, gotNote, gotComment)
	}

	userID := uuid.New()
	if _, err := pool.Exec(ctx,
		`INSERT INTO profiles (id, email, display_name, avatar_color) VALUES ($1, $2, $3, 0)`,
		userID, email, displayName); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
	if _, err := pool.Exec(ctx,
		`INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`,
		uuid.New(), userID, pushToken); err != nil {
		t.Fatalf("insert device: %v", err)
	}
	if _, err := pool.Exec(ctx,
		`INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`,
		uuid.New(), userID, pushToken); err == nil {
		t.Fatal("duplicate push token insert succeeded, want unique violation")
	}
	if conn, err := pool.Acquire(ctx); err == nil {
		_, _ = conn.Exec(ctx, `SELECT * FROM table_that_does_not_exist WHERE note = $1`, note)
		if _, err := conn.Exec(ctx, `SELECT $1::text -- tag`, note); err != nil {
			t.Logf("unexpected simple query error: %v", err)
		}
		conn.Release()
	} else {
		t.Fatalf("acquire conn: %v", err)
	}
	spans := exporter.GetSpans()
	if len(spans) == 0 {
		t.Fatal("expected DB spans")
	}
	foundSanitizedQuery := false
	foundErrorSpan := false
	allText := strings.Builder{}
	for _, span := range spans {
		text := span.Name
		isDeviceInsert := false
		for _, attr := range span.Attributes {
			key := string(attr.Key)
			value := attr.Value.Emit()
			text += " " + key + "=" + value
			if key == "pgx.query.parameters" {
				t.Errorf("span has query parameter attribute: %s", value)
			}
			if key == "db.query.text" && strings.Contains(value, "AS notes") {
				foundSanitizedQuery = true
				if !strings.Contains(value, "'?'") {
					t.Errorf("DB query text missing placeholder: %q", value)
				}
			}
			if key == "db.query.text" && strings.Contains(value, "INSERT INTO devices") {
				isDeviceInsert = true
			}
		}
		if isDeviceInsert && span.Status.Code == codes.Error {
			foundErrorSpan = true
			if span.Status.Description != "" {
				t.Errorf("DB error span status description = %q, want empty", span.Status.Description)
			}
			if len(span.Events) != 0 {
				t.Errorf("DB error span recorded exception events: %+v", span.Events)
			}
		}
		for _, ev := range span.Events {
			text += " event=" + ev.Name
			for _, attr := range ev.Attributes {
				text += " " + string(attr.Key) + "=" + attr.Value.Emit()
			}
		}
		if span.Status.Description != "" {
			text += " status=" + span.Status.Description
		}
		allText.WriteString(text)
		allText.WriteByte('\n')
	}
	if !foundSanitizedQuery {
		t.Fatalf("DB span missing sanitized query text: %s", allText.String())
	}
	if !foundErrorSpan {
		t.Fatalf("duplicate-key DB span missing Error status: %s", allText.String())
	}
	rendered := allText.String()
	for _, secret := range secrets {
		if strings.Contains(rendered, secret) {
			t.Errorf("DB span leaked secret %q: %s", secret, rendered)
		}
	}
}

func TestHTTPRouteTemplateSpanAndW3CTracePropagation(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	exporter := api.enableSpanCapture(t)

	const (
		traceID  = "4bf92f3577b34da6a3ce929d0e0e4736"
		parentID = "00f067aa0ba902b7"
		secret   = "super-secret-invite-token"
		email    = "alice@example.com"
		desc     = "Dinner at Time Out Market"
	)
	req := httptest.NewRequest(http.MethodGet,
		"http://example.com/join/"+secret+"?email="+email+"&description=Dinner%20at%20Time%20Out%20Market&amount=987654",
		nil)
	req.Header.Set("traceparent", "00-"+traceID+"-"+parentID+"-01")
	rec := httptest.NewRecorder()
	api.srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /join status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	spans := exporter.GetSpans()
	if len(spans) == 0 {
		t.Fatal("expected HTTP server span")
	}
	var serverSpanFound bool
	for _, span := range spans {
		if span.Name != "GET /join/{token}" {
			continue
		}
		serverSpanFound = true
		if got := span.SpanContext.TraceID().String(); got != traceID {
			t.Errorf("span trace id = %s, want %s", got, traceID)
		}
		if got := span.Parent.SpanID().String(); got != parentID {
			t.Errorf("span parent id = %s, want %s", got, parentID)
		}
	}
	if !serverSpanFound {
		t.Fatalf("no GET /join/{token} span among %d spans", len(spans))
	}

	// routeTemplate prefers r.Pattern when ServeMux has populated it.
	if got := api.srv.routeTemplate(&http.Request{Pattern: "PATCH /v1/groups/{id}", URL: req.URL}); got != "/v1/groups/{id}" {
		t.Fatalf("routeTemplate with Pattern = %q, want /v1/groups/{id}", got)
	}

	logs := api.logs.String()
	for _, leaked := range []string{secret, email, desc, "987654", "?email", "/join/" + secret} {
		if strings.Contains(logs, leaked) {
			t.Errorf("access logs leaked %q: %s", leaked, logs)
		}
	}
	if !strings.Contains(logs, `"route":"/join/{token}"`) {
		t.Errorf("access logs missing route template: %s", logs)
	}
	if !strings.Contains(logs, `"status":"200"`) {
		t.Errorf("access logs missing status: %s", logs)
	}
}

func TestOTLPHTTPInstrumentationExportsNoSecrets(t *testing.T) {
	sink := newHTTPAPIOTLPSink(t)
	saveHTTPAPIGlobalOTel(t)
	cfg := testConfig()
	cfg.OTelOTLPEndpoint = sink.server.URL
	tel, err := obs.New(cfg, "test-version")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	pool := newInstrumentedTestPool(t)
	srv := New(cfg, pool, Dependencies{
		Telemetry: tel,
		Verifier:  fakeVerifier{},
		Hooks:     Hooks{},
	})

	const (
		traceID       = "4bf92f3577b34da6a3ce929d0e0e4736"
		parentID      = "00f067aa0ba902b7"
		email         = "alice@example.com"
		displayName   = "Alice Secret Display"
		bearer        = "Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhbGljZSJ9.signature"
		inviteToken   = "super-secret-invite-token"
		pushToken     = "push-token-secret-999"
		description   = "Dinner at Time Out Market"
		note          = "Secret note about dinner"
		comment       = "Secret comment body"
		amount        = "987654"
		rawJoinPath   = "/join/super-secret-invite-token"
		queryFragment = "?email=alice@example.com"
	)
	secrets := []string{
		email, displayName, bearer, inviteToken, pushToken, description, note,
		comment, amount, rawJoinPath, queryFragment,
	}

	req := httptest.NewRequest(http.MethodGet,
		"http://example.com/join/"+inviteToken+"?email="+email+"&description=Dinner%20at%20Time%20Out%20Market&amount="+amount+"&note=Secret%20note%20about%20dinner",
		nil)
	req.Header.Set("traceparent", "00-"+traceID+"-"+parentID+"-01")
	req.Header.Set("Authorization", bearer)
	rec := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /join status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	ctx, dbParentSpan := otel.Tracer("httpapi-otlp-test").Start(context.Background(), "db-parent")
	var gotEmail, gotDescription, gotNote, gotComment string
	if err := pool.QueryRow(ctx,
		`SELECT $1::text, E'it\'s Dinner at Time Out Market', $$Secret note about dinner$$, $2::text`,
		email, comment,
	).Scan(&gotEmail, &gotDescription, &gotNote, &gotComment); err != nil {
		t.Fatalf("query with fixture secrets: %v", err)
	}
	userID := uuid.New()
	if _, err := pool.Exec(ctx,
		`INSERT INTO profiles (id, email, display_name, avatar_color) VALUES ($1, $2, $3, 0)`,
		userID, email, displayName); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
	if _, err := pool.Exec(ctx,
		`INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`,
		uuid.New(), userID, pushToken); err != nil {
		t.Fatalf("insert device: %v", err)
	}
	if _, err := pool.Exec(ctx,
		`INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`,
		uuid.New(), userID, pushToken); err == nil {
		t.Fatal("duplicate push token insert succeeded, want unique violation")
	}

	tel.Logger.Error("pii_probe_event",
		"email", email,
		"display_name", displayName,
		"token", bearer,
		"invite_token", inviteToken,
		"push_token", pushToken,
		"description", description,
		"notes", note,
		"comment", comment,
		"amount_minor", amount,
		"route", rawJoinPath,
		"query", queryFragment,
		"error_code", "internal_error",
	)
	tel.Metrics.ObserveHTTP(rawJoinPath, "GET", 200, time.Millisecond)

	dbParentSpan.End()
	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	err = tel.Shutdown(shutdownCtx)
	cancel()
	if err != nil {
		t.Fatalf("Shutdown: %v", err)
	}

	if len(sink.traceBodies) == 0 {
		t.Fatal("no OTLP trace export")
	}
	if len(sink.logBodies) == 0 {
		t.Fatal("no OTLP log export")
	}
	for _, body := range sink.bodies() {
		for _, secret := range secrets {
			if bytes.Contains(body, []byte(secret)) {
				t.Errorf("OTLP export leaked fixture secret %q", secret)
			}
		}
	}

	foundHTTP := false
	for _, span := range sink.spans() {
		if span.GetName() == "GET /join/{token}" {
			foundHTTP = true
			if got := hex.EncodeToString(span.GetTraceId()); got != traceID {
				t.Errorf("exported HTTP span trace id = %s, want %s", got, traceID)
			}
			if got := hex.EncodeToString(span.GetParentSpanId()); got != parentID {
				t.Errorf("exported HTTP span parent id = %s, want %s", got, parentID)
			}
		}
		text := otlpSpanString(span)
		for _, secret := range secrets {
			if strings.Contains(text, secret) {
				t.Errorf("OTLP span leaked %q: %s", secret, text)
			}
		}
	}
	if !foundHTTP {
		t.Fatalf("exported spans missing route-template span GET /join/{token}")
	}

	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather: %v", err)
	}
	for _, mf := range families {
		for _, metric := range mf.GetMetric() {
			for _, label := range metric.GetLabel() {
				for _, secret := range secrets {
					if strings.Contains(label.GetValue(), secret) {
						t.Errorf("metric %s label %s leaked %q", mf.GetName(), label.GetName(), secret)
					}
				}
			}
		}
	}
}

func enableHTTPAPISpanCapture(t *testing.T) *tracetest.InMemoryExporter {
	t.Helper()
	prev := otel.GetTracerProvider()
	exporter := tracetest.NewInMemoryExporter()
	tp := sdktrace.NewTracerProvider(sdktrace.WithSyncer(exporter))
	otel.SetTracerProvider(tp)
	t.Cleanup(func() {
		_ = tp.Shutdown(context.Background())
		otel.SetTracerProvider(prev)
	})
	return exporter
}

func setHTTPAPISpanCapture(t *testing.T) *tracetest.InMemoryExporter {
	t.Helper()
	return enableHTTPAPISpanCapture(t)
}
