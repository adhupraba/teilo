package activity

import (
	"context"
	"encoding/json"
	"errors"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestActivityHelperEdgeCases(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e5f")

	if got, err := marshalPayload(nil); err != nil || string(got) != "{}" {
		t.Fatalf("marshalPayload(nil) = %q, %v", got, err)
	}
	if got, err := marshalPayload(json.RawMessage(nil)); err != nil || string(got) != "{}" {
		t.Fatalf("marshalPayload(empty raw) = %q, %v", got, err)
	}
	if got, err := marshalPayload(json.RawMessage("null")); err != nil || string(got) != "{}" {
		t.Fatalf("marshalPayload(null raw) = %q, %v", got, err)
	}
	if _, err := marshalPayload(make(chan int)); err == nil {
		t.Fatal("marshalPayload(chan) error = nil")
	}
	if got := createdTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("createdTime(invalid) = %v", got)
	}
	if got := activityFromStore(store.Activity{}).Payload; string(got) != "{}" {
		t.Fatalf("activityFromStore(empty payload) = %q", got)
	}

	ev := Event{GroupID: groupID, Type: "expense_added", ActorID: userID, ExpenseID: &expenseID}
	if _, err := buildOutboxPayload(ev, []byte("{invalid"), 1); err == nil {
		t.Fatal("buildOutboxPayload(invalid expense payload) error = nil")
	}
	ev = Event{GroupID: groupID, Type: "settlement_recorded", ActorID: userID, SettlementID: &settlementID}
	if _, err := buildOutboxPayload(ev, []byte("{invalid"), 1); err == nil {
		t.Fatal("buildOutboxPayload(invalid settlement payload) error = nil")
	}
	ev = Event{GroupID: groupID, Type: "comment_added", ActorID: userID, ExpenseID: &expenseID, CommentID: &commentID}
	if _, err := buildOutboxPayload(ev, []byte("{invalid"), 1); err == nil {
		t.Fatal("buildOutboxPayload(invalid comment payload) error = nil")
	}
	ev = Event{GroupID: groupID, Type: "member_joined", ActorID: userID}
	if _, err := buildOutboxPayload(ev, []byte("{invalid"), 1); err == nil {
		t.Fatal("buildOutboxPayload(invalid member payload) error = nil")
	}
	ev = Event{GroupID: groupID, Type: "member_left", ActorID: userID}
	if _, err := buildOutboxPayload(ev, []byte("{}"), 1); err == nil {
		t.Fatal("buildOutboxPayload(no outbox type) error = nil")
	}
	// member_joined falls back to ActorID when payload user_id is nil.
	if out, err := buildOutboxPayload(Event{GroupID: groupID, Type: "member_joined", ActorID: userID}, []byte("{}"), 3); err != nil {
		t.Fatalf("buildOutboxPayload(member fallback) error = %v", err)
	} else if len(out) == 0 {
		t.Fatal("buildOutboxPayload(member fallback) returned empty")
	}

	if _, err := Record(nilCtx, nil, Event{}); err == nil {
		t.Fatal("Record(nil queries) error = nil")
	}

	// DB error branches on a closed schema pool.
	pool := testdb.NewPool(t)
	pool.Close()
	closedQ := store.New(pool)
	validEvent := Event{GroupID: groupID, Type: "group_created", ActorID: userID, Payload: map[string]any{"name": "Trip", "currency": "EUR"}}
	if _, err := Record(ctx, closedQ, validEvent); err == nil {
		t.Fatal("Record(closed pool) error = nil")
	}
	if _, err := List(ctx, closedQ, userID, ActivityFilter{GroupID: &groupID}); err == nil {
		t.Fatal("List(closed pool, group filter) error = nil")
	}
	if _, err := List(ctx, closedQ, userID, ActivityFilter{ExpenseID: &expenseID}); err == nil {
		t.Fatal("List(closed pool, expense filter) error = nil")
	}
	before := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e6f")
	if _, err := List(ctx, closedQ, userID, ActivityFilter{Before: &before}); err == nil {
		t.Fatal("List(closed pool, before) error = nil")
	}
	if _, err := List(ctx, closedQ, userID, ActivityFilter{}); err == nil {
		t.Fatal("List(closed pool) error = nil")
	}
	_ = errors.Is
}
