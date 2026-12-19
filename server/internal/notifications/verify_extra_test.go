package notifications

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

func TestTemplateEdgeCases(t *testing.T) {
	if _, err := parseOutboxPayload(nil); err == nil {
		t.Fatal("parseOutboxPayload(nil) error = nil")
	}
	if _, err := parseOutboxPayload([]byte("{invalid")); err == nil {
		t.Fatal("parseOutboxPayload(invalid) error = nil")
	}
	if _, err := parseOutboxPayload([]byte(`{"seq":1}`)); err == nil {
		t.Fatal("parseOutboxPayload(missing group) error = nil")
	}
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e01")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e02")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e03")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e04")
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e05")

	base := map[string]any{"group_id": groupID.String(), "seq": 1}
	cases := []struct {
		typ     string
		payload map[string]any
	}{
		{"expense_added", base},
		{"expense_updated", base},
		{"expense_deleted", base},
		{"settlement_recorded", base},
		{"comment_added", map[string]any{"group_id": groupID.String(), "expense_id": expenseID.String(), "seq": 1}},
		{"member_joined", base},
		{"unknown_type", base},
	}
	for _, tc := range cases {
		raw, _ := jsonMarshal(tc.payload)
		if _, err := BuildMessage(tc.typ, raw, "Alice", "Trip", "en"); !errors.Is(err, errInvalidPayload) {
			t.Errorf("BuildMessage(%s missing refs) error = %v, want errInvalidPayload", tc.typ, err)
		}
	}
	valid := map[string]any{
		"expense_id": expenseID.String(), "comment_id": commentID.String(),
		"settlement_id": settlementID.String(), "user_id": userID.String(),
		"group_id": groupID.String(), "description": "Dinner",
		"expense_description": "Dinner", "amount_minor": 100, "currency": "EUR", "seq": 2,
	}
	raw, _ := jsonMarshal(valid)
	if msg, err := BuildMessage("member_joined", raw, "Deleted user", "Trip", "en"); err != nil || msg.Body != "Someone joined the group" {
		t.Fatalf("BuildMessage(member_joined deleted actor) = %+v, %v", msg, err)
	}
}

func jsonMarshal(v any) ([]byte, error) {
	return json.Marshal(v)
}

func TestRecipientAndWorkerEdgeCases(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e01")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e02")
	if got, err := resolveRecipients(nilCtx, store.New(pool), groupID, "expense_added", userID); err != nil || len(got) != 0 {
		t.Fatalf("resolveRecipients(nil ctx) = %v, %v", got, err)
	}
	closedPool := testdb.NewPool(t)
	closedPool.Close()
	if _, err := resolveRecipients(ctx, store.New(closedPool), groupID, "expense_added", userID); err == nil {
		t.Fatal("resolveRecipients(closed pool) error = nil")
	}

	if worker := NewWorker(config.Config{}, nil, nil, nil, nil, nil); worker.nowTime().IsZero() {
		t.Fatal("NewWorker(nil clock) nowTime() is zero")
	}
	var nilWorker *Worker
	if nilWorker.nowTime().IsZero() {
		t.Fatal("nil Worker.nowTime() is zero")
	}
	nilWorker.recordDeletionDrainFailure(nilCtx)

	// Run returns immediately when stopped, and handles nil ctx via bounded stop.
	stopped := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(time.Unix(0, 0)))
	stopped.jobsListener = nil
	stopped.Stop()
	stopped.Run(nilCtx)
	stoppedAgain := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(time.Unix(1, 0)))
	stoppedAgain.jobsListener = nil
	close(stoppedAgain.stop)
	stoppedAgain.Run(nilCtx)

	// Drain is nil/canceled-context safe and never touches a nil pool.
	(&Worker{}).drain(ctx)
	canceled := cancelledContext()
	(&Worker{pool: &pgxpool.Pool{}}).drain(canceled)

	// ObserveOutboxAge handles empty, invalid and future rows.
	tel, _ := newTestTelemetry(t)
	observer := &Worker{telemetry: tel}
	now := time.Now().UTC()
	observer.observeOutboxAge(now, nil)
	observer.observeOutboxAge(now, []store.NotificationOutbox{
		{CreatedAt: pgtype.Timestamptz{}},
		{CreatedAt: pgtype.Timestamptz{}},
	})
	observer.observeOutboxAge(now, []store.NotificationOutbox{
		{CreatedAt: pgtype.Timestamptz{Time: now.Add(time.Hour), Valid: true}},
		{CreatedAt: pgtype.Timestamptz{}},
		{CreatedAt: pgtype.Timestamptz{Time: now.Add(2 * time.Hour), Valid: true}},
	})

	// Nil ctx and nil Attr fallbacks in tracing/logging helpers are safe.
	worker := NewWorker(config.Config{}, nil, nil, nil, nil, fixedClock(now))
	worker.WakeFromRequest(nilCtx)
	worker.jobsListener.Stop()
	_, finish := startWorkerSpan(nilCtx, workerJobOutbox)
	finish(nil)
	fake := &fakeSender{}
	if _, err := sendTraced(nilCtx, fake, -1, "token", Message{}); err != nil {
		t.Fatalf("sendTraced(nil ctx) error = %v", err)
	}
	logger := slog.New(slog.NewTextHandler(&safeBuffer{}, nil))
	worker.telemetry = &obs.Telemetry{Logger: logger, Attr: nil}
	worker.logEvent(nilCtx, slog.LevelWarn, "msg", workerJobOutbox, "error_code")
	(&Worker{telemetry: &obs.Telemetry{}}).logEvent(ctx, slog.LevelError, "msg", workerJobDeletion, "")
}

func TestFCMSenderNilAndFallbackEdges(t *testing.T) {
	var nilCtx context.Context
	if sender, err := NewFCMSender(nilCtx, config.Config{FCMCredentialsFile: "missing-file.json"}); err == nil || sender != nil {
		t.Fatalf("NewFCMSender(nil ctx missing file) = %v, %v", sender, err)
	}
	client := &stubFCMClient{err: errors.New("send failed")}
	sender := &fcmSender{client: client}
	if _, err := sender.Send(context.Background(), "token", Message{}); err == nil {
		t.Fatal("fcmSender.Send with nil isUnregistered error = nil")
	}
	var nilSender *fcmSender
	if _, err := nilSender.Send(context.Background(), "token", Message{}); err == nil {
		t.Fatal("nil fcmSender.Send error = nil")
	}
}

func fixedClock(t time.Time) func() time.Time {
	return func() time.Time { return t }
}

func cancelledContext() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
