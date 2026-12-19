package notifications

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/propagation"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/sdk/trace/tracetest"
	"go.opentelemetry.io/otel/trace"
)

func setupSpanCapture(t *testing.T) *tracetest.InMemoryExporter {
	t.Helper()
	prevTP := otel.GetTracerProvider()
	prevProp := otel.GetTextMapPropagator()
	exporter := tracetest.NewInMemoryExporter()
	tp := sdktrace.NewTracerProvider(sdktrace.WithSyncer(exporter))
	otel.SetTracerProvider(tp)
	otel.SetTextMapPropagator(propagation.NewCompositeTextMapPropagator(propagation.TraceContext{}))
	t.Cleanup(func() {
		_ = tp.Shutdown(context.Background())
		if prevTP != otel.GetTracerProvider() {
			otel.SetTracerProvider(prevTP)
		}
		if prevProp != otel.GetTextMapPropagator() {
			otel.SetTextMapPropagator(prevProp)
		}
	})
	return exporter
}

func spanAttributes(span tracetest.SpanStub) map[string]string {
	attrs := make(map[string]string, len(span.Attributes))
	for _, attr := range span.Attributes {
		attrs[string(attr.Key)] = attr.Value.String()
	}
	return attrs
}

func spanText(span tracetest.SpanStub) string {
	var b strings.Builder
	b.WriteString(span.Name)
	for _, attr := range span.Attributes {
		b.WriteByte(' ')
		b.WriteString(string(attr.Key))
		b.WriteByte('=')
		b.WriteString(attr.Value.String())
	}
	for _, ev := range span.Events {
		b.WriteString(" event=")
		b.WriteString(ev.Name)
		for _, attr := range ev.Attributes {
			b.WriteByte(' ')
			b.WriteString(string(attr.Key))
			b.WriteByte('=')
			b.WriteString(attr.Value.String())
		}
	}
	if span.Status.Description != "" {
		b.WriteString(" status=")
		b.WriteString(span.Status.Description)
	}
	return b.String()
}

func TestWorkerJobAndFCMSpansAreSafe(t *testing.T) {
	exporter := setupSpanCapture(t)
	pool := testdb.NewPool(t)
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)
	ctx := context.Background()

	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "AliceSecretName", "alice-secret@example.com", "en", "")
	insertProfile(t, pool, bob, "BobSecretName", "bob-secret@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "SecretTrip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "push-token-secret-999")
	insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id":   uuid.New().String(),
		"group_id":     groupID.String(),
		"description":  "SecretDinnerDescription",
		"amount_minor": 987654,
		"currency":     "EUR",
		"split_mode":   "equal",
		"seq":          12,
	}, time.Time{})

	var sendSpanCtx trace.SpanContext
	sender := &fakeSender{fn: func(ctx context.Context, token string, msg Message) (PushResult, error) {
		sendSpanCtx = trace.SpanContextFromContext(ctx)
		return PushResult{}, nil
	}}
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(ctx)
	if sender.Count() != 1 {
		t.Fatalf("sender calls = %d, want 1", sender.Count())
	}
	if !sendSpanCtx.IsValid() {
		t.Fatal("FCM sender context has no active trace span")
	}

	spans := exporter.GetSpans()
	var workerSpan, fcmSpan *tracetest.SpanStub
	for i := range spans {
		if spans[i].Name == "fcm.send" {
			fcmSpan = &spans[i]
		}
	}
	if fcmSpan == nil {
		t.Fatalf("missing fcm.send span among %d spans", len(spans))
	}
	for i := range spans {
		if spans[i].Name == "worker notification_outbox" && spans[i].SpanContext.SpanID() == fcmSpan.Parent.SpanID() {
			workerSpan = &spans[i]
			break
		}
	}
	if workerSpan == nil {
		t.Fatalf("missing worker notification_outbox parent span among %d spans", len(spans))
	}
	if attrs := spanAttributes(*workerSpan); attrs["worker_job"] != "notification_outbox" {
		t.Errorf("worker span attrs = %v, want worker_job=notification_outbox", attrs)
	}
	fcmAttrs := spanAttributes(*fcmSpan)
	if fcmAttrs["provider"] != "fcm" || fcmAttrs["worker_job"] != "notification_outbox" {
		t.Errorf("fcm span attrs = %v, want provider=fcm worker_job=notification_outbox", fcmAttrs)
	}
	if fcmSpan.SpanKind != trace.SpanKindClient {
		t.Errorf("fcm span kind = %v, want client", fcmSpan.SpanKind)
	}
	if fcmSpan.Parent.SpanID() != workerSpan.SpanContext.SpanID() {
		t.Errorf("fcm parent = %s, want worker span %s", fcmSpan.Parent.SpanID(), workerSpan.SpanContext.SpanID())
	}
	if sendSpanCtx.SpanID() != fcmSpan.SpanContext.SpanID() {
		t.Errorf("sender context span = %s, want fcm span %s", sendSpanCtx.SpanID(), fcmSpan.SpanContext.SpanID())
	}

	secrets := []string{
		"AliceSecretName", "BobSecretName", "alice-secret@example.com", "bob-secret@example.com",
		"SecretTrip", "push-token-secret-999", "SecretDinnerDescription", "987654",
	}
	rendered := ""
	for _, span := range spans {
		rendered += spanText(span) + "\n"
	}
	for _, secret := range secrets {
		if strings.Contains(rendered, secret) {
			t.Errorf("worker spans leaked %q: %s", secret, rendered)
		}
	}
	logText := logs.String()
	for _, secret := range secrets {
		if strings.Contains(logText, secret) {
			t.Errorf("worker logs leaked %q: %s", secret, logText)
		}
	}
}

func TestWorkerDeletionAdminSpanAndTraceparentPropagation(t *testing.T) {
	exporter := setupSpanCapture(t)
	pool := testdb.NewPool(t)
	telemetry, _ := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)

	bob := uuid.New()
	insertProfile(t, pool, bob, "BobSecretName", "bob-secret@example.com", "en", "")
	insertDeletionJobAt(t, pool, bob, time.Time{})

	const adminSecret = "synthetic-test-admin-key"
	var (
		mu          sync.Mutex
		traceparent string
		gotPath     string
	)
	adminServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		traceparent = r.Header.Get("traceparent")
		gotPath = r.URL.Path
		mu.Unlock()
		w.WriteHeader(http.StatusOK)
	}))
	t.Cleanup(adminServer.Close)
	admin := auth.NewAdminClient(adminServer.URL, adminSecret, adminServer.Client())

	parentCtx, parentSpan := otel.Tracer("worker-test").Start(context.Background(), "request")
	defer parentSpan.End()

	w := newTestWorker(pool, nil, admin, telemetry, clock.Now)
	w.drain(parentCtx)

	mu.Lock()
	gotTraceparent := traceparent
	gotAdminPath := gotPath
	mu.Unlock()
	if gotAdminPath != "/auth/v1/admin/users/"+bob.String() {
		t.Fatalf("admin path = %q, want deletion user path", gotAdminPath)
	}
	spans := exporter.GetSpans()
	var workerSpan, adminSpan *tracetest.SpanStub
	for i := range spans {
		if spans[i].Name == "admin.delete_user" {
			adminSpan = &spans[i]
		}
	}
	if adminSpan == nil {
		t.Fatalf("missing admin.delete_user span among %d spans", len(spans))
	}
	for i := range spans {
		if spans[i].Name == "worker deletion" && spans[i].SpanContext.SpanID() == adminSpan.Parent.SpanID() {
			workerSpan = &spans[i]
			break
		}
	}
	if workerSpan == nil {
		t.Fatalf("missing worker deletion parent span among %d spans", len(spans))
	}
	if attrs := spanAttributes(*workerSpan); attrs["worker_job"] != "deletion" {
		t.Errorf("worker span attrs = %v, want worker_job=deletion", attrs)
	}
	adminAttrs := spanAttributes(*adminSpan)
	if adminAttrs["provider"] != "admin" || adminAttrs["method"] != "DELETE" || adminAttrs["user_id"] != bob.String() || adminAttrs["status"] != "200" {
		t.Errorf("admin span attrs = %v, want provider/method/user_id/status", adminAttrs)
	}
	if adminSpan.SpanKind != trace.SpanKindClient {
		t.Errorf("admin span kind = %v, want client", adminSpan.SpanKind)
	}
	if workerSpan.Parent.SpanID() != parentSpan.SpanContext().SpanID() {
		t.Errorf("worker parent = %s, want request span %s", workerSpan.Parent.SpanID(), parentSpan.SpanContext().SpanID())
	}
	if adminSpan.Parent.SpanID() != workerSpan.SpanContext.SpanID() {
		t.Errorf("admin parent = %s, want worker span %s", adminSpan.Parent.SpanID(), workerSpan.SpanContext.SpanID())
	}
	if !strings.HasPrefix(gotTraceparent, "00-"+parentSpan.SpanContext().TraceID().String()+"-"+adminSpan.SpanContext.SpanID().String()+"-") {
		t.Errorf("traceparent = %q, want parent trace %s and admin span %s", gotTraceparent, parentSpan.SpanContext().TraceID(), adminSpan.SpanContext.SpanID())
	}

	secrets := []string{adminSecret, "BobSecretName", "bob-secret@example.com"}
	rendered := ""
	for _, span := range spans {
		rendered += spanText(span) + "\n"
	}
	for _, secret := range secrets {
		if strings.Contains(rendered, secret) {
			t.Errorf("deletion spans leaked %q: %s", secret, rendered)
		}
	}
}

func TestAdminSpanFailureStatusHasNoSecret(t *testing.T) {
	exporter := setupSpanCapture(t)
	const adminSecret = "synthetic-test-admin-key"
	var traceparent string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		traceparent = r.Header.Get("traceparent")
		w.WriteHeader(http.StatusServiceUnavailable)
	}))
	t.Cleanup(srv.Close)
	client := auth.NewAdminClient(srv.URL, adminSecret, srv.Client())
	ctx, parent := otel.Tracer("admin-test").Start(context.Background(), "request")
	defer parent.End()
	userID := uuid.New()
	if err := client.DeleteUser(ctx, userID); err == nil {
		t.Fatal("DeleteUser() error = nil, want 503 AdminHTTPError")
	}
	if !strings.HasPrefix(traceparent, "00-"+parent.SpanContext().TraceID().String()+"-") {
		t.Errorf("traceparent = %q, want parent trace id", traceparent)
	}
	spans := exporter.GetSpans()
	if len(spans) != 1 || spans[0].Name != "admin.delete_user" {
		t.Fatalf("spans = %+v, want one admin.delete_user span", spans)
	}
	span := spans[0]
	if span.Status.Code != codes.Error {
		t.Errorf("span status = %v, want Error", span.Status.Code)
	}
	if strings.Contains(spanText(span), adminSecret) || strings.Contains(span.Status.Description, adminSecret) {
		t.Errorf("admin span leaked secret: %s", spanText(span))
	}
}

func TestWorkerSpanLogsAreJSONPIIFree(t *testing.T) {
	// Guard that the worker still emits only allowlisted structured log keys
	// when spans are active.
	setupSpanCapture(t)
	pool := testdb.NewPool(t)
	telemetry, logs := newTestTelemetry(t)
	clock := newFakeClock(baseTestTime)
	sender := &fakeSender{fn: func(context.Context, string, Message) (PushResult, error) {
		return PushResult{}, context.DeadlineExceeded
	}}
	alice, bob := uuid.New(), uuid.New()
	insertProfile(t, pool, alice, "AliceSecretName", "alice-secret@example.com", "en", "")
	insertProfile(t, pool, bob, "BobSecretName", "bob-secret@example.com", "en", "")
	groupID := uuid.New()
	insertGroup(t, pool, groupID, "SecretTrip", "EUR", alice)
	insertMember(t, pool, groupID, alice, "owner", false, false)
	insertMember(t, pool, groupID, bob, "member", false, false)
	insertDevice(t, pool, uuid.New(), bob, "ios", "push-token-secret-999")
	insertOutbox(t, pool, "expense_added", groupID, alice, map[string]any{
		"expense_id": uuid.New().String(), "group_id": groupID.String(),
		"description": "SecretDinnerDescription", "amount_minor": 987654,
		"currency": "EUR", "split_mode": "equal", "seq": 12,
	}, time.Time{})
	w := newTestWorker(pool, sender, nil, telemetry, clock.Now)
	w.drain(context.Background())
	text := logs.String()
	if text == "" {
		t.Fatal("expected worker failure log")
	}
	for _, secret := range []string{"alice-secret@example.com", "bob-secret@example.com", "SecretTrip", "push-token-secret-999", "SecretDinnerDescription", "987654"} {
		if strings.Contains(text, secret) {
			t.Errorf("worker log leaked %q: %s", secret, text)
		}
	}
	for _, line := range strings.Split(strings.TrimSpace(text), "\n") {
		var record map[string]any
		if err := json.Unmarshal([]byte(line), &record); err != nil {
			t.Fatalf("log line not JSON: %v: %s", err, line)
		}
		for key := range record {
			switch key {
			case "time", "level", "msg", "worker_job", "error_code":
			default:
				t.Errorf("worker log has unexpected key %q: %s", key, line)
			}
		}
	}
}
