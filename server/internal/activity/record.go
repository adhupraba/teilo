// Package activity writes immutable activity rows together with their
// change-log entry and notification-outbox event.
package activity

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

// Activity is the wire-shaped activity row shared with sync and HTTP responses.
type Activity struct {
	ID           uuid.UUID       `json:"id"`
	GroupID      uuid.UUID       `json:"group_id"`
	Type         string          `json:"type"`
	ActorID      uuid.UUID       `json:"actor_id"`
	ExpenseID    *uuid.UUID      `json:"expense_id"`
	SettlementID *uuid.UUID      `json:"settlement_id"`
	CommentID    *uuid.UUID      `json:"comment_id"`
	Payload      json.RawMessage `json:"payload"`
	CreatedAt    time.Time       `json:"created_at"`
}

// Event describes one activity to record. Payload is marshalled as the
// activity payload JSON object and must follow the per-type schema in the
// shared conventions (for example expense_added carries description,
// amount_minor, currency and split_mode). ExpenseDescription is additional
// context needed only for the comment_added outbox payload.
type Event struct {
	GroupID            uuid.UUID
	Type               string
	ActorID            uuid.UUID
	ExpenseID          *uuid.UUID
	SettlementID       *uuid.UUID
	CommentID          *uuid.UUID
	Payload            any
	ExpenseDescription string
}

var activityTypes = map[string]struct{}{
	"group_created":          {},
	"member_joined":          {},
	"member_left":            {},
	"expense_added":          {},
	"expense_updated":        {},
	"expense_deleted":        {},
	"settlement_recorded":    {},
	"comment_added":          {},
	"group_settings_changed": {},
}

var notificationTypes = map[string]struct{}{
	"expense_added":       {},
	"expense_updated":     {},
	"expense_deleted":     {},
	"settlement_recorded": {},
	"comment_added":       {},
	"member_joined":       {},
}

type expenseActivityPayload struct {
	Description string `json:"description"`
	AmountMinor int64  `json:"amount_minor"`
	Currency    string `json:"currency"`
	SplitMode   string `json:"split_mode"`
}

type settlementActivityPayload struct {
	FromUserID  uuid.UUID `json:"from_user_id"`
	ToUserID    uuid.UUID `json:"to_user_id"`
	AmountMinor int64     `json:"amount_minor"`
	Currency    string    `json:"currency"`
}

type commentActivityPayload struct {
	ExpenseID uuid.UUID `json:"expense_id"`
	Body      string    `json:"body"`
}

type memberActivityPayload struct {
	UserID uuid.UUID `json:"user_id"`
}

type expenseOutboxPayload struct {
	ExpenseID   uuid.UUID `json:"expense_id"`
	GroupID     uuid.UUID `json:"group_id"`
	Description string    `json:"description"`
	AmountMinor int64     `json:"amount_minor"`
	Currency    string    `json:"currency"`
	SplitMode   string    `json:"split_mode"`
	Seq         int64     `json:"seq"`
}

type settlementOutboxPayload struct {
	SettlementID uuid.UUID `json:"settlement_id"`
	GroupID      uuid.UUID `json:"group_id"`
	FromUserID   uuid.UUID `json:"from_user_id"`
	ToUserID     uuid.UUID `json:"to_user_id"`
	AmountMinor  int64     `json:"amount_minor"`
	Currency     string    `json:"currency"`
	Seq          int64     `json:"seq"`
}

type commentOutboxPayload struct {
	CommentID          uuid.UUID `json:"comment_id"`
	ExpenseID          uuid.UUID `json:"expense_id"`
	GroupID            uuid.UUID `json:"group_id"`
	ExpenseDescription string    `json:"expense_description"`
	Seq                int64     `json:"seq"`
}

type memberOutboxPayload struct {
	UserID  uuid.UUID `json:"user_id"`
	GroupID uuid.UUID `json:"group_id"`
	Seq     int64     `json:"seq"`
}

// Record inserts the activity, appends its change_log row (entity_type
// "activity", op "upsert", version 1) and, for notification-producing event
// types, inserts a notification_outbox row carrying the change_log seq before
// notifying the jobs channel.
func Record(ctx context.Context, q *store.Queries, ev Event) (Activity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Activity{}, fmt.Errorf("activity: nil queries")
	}
	if _, ok := activityTypes[ev.Type]; !ok {
		return Activity{}, fmt.Errorf("activity: invalid type %q", ev.Type)
	}
	if ev.GroupID == uuid.Nil || ev.ActorID == uuid.Nil {
		return Activity{}, fmt.Errorf("activity: group_id and actor_id are required")
	}

	payloadBytes, err := marshalPayload(ev.Payload)
	if err != nil {
		return Activity{}, fmt.Errorf("activity: marshal payload: %w", err)
	}

	id := idgen.NewUUIDv7()
	created, err := q.InsertActivity(ctx, store.InsertActivityParams{
		ID:           id,
		GroupID:      ev.GroupID,
		Type:         ev.Type,
		ActorID:      ev.ActorID,
		ExpenseID:    ev.ExpenseID,
		SettlementID: ev.SettlementID,
		CommentID:    ev.CommentID,
		Payload:      payloadBytes,
	})
	if err != nil {
		return Activity{}, fmt.Errorf("activity: insert: %w", err)
	}

	seq, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
		GroupID:       ev.GroupID,
		EntityType:    "activity",
		EntityID:      id,
		Op:            "upsert",
		EntityVersion: 1,
		ActorID:       ev.ActorID,
	})
	if err != nil {
		return Activity{}, err
	}

	if _, ok := notificationTypes[ev.Type]; ok {
		outboxBytes, err := buildOutboxPayload(ev, payloadBytes, seq)
		if err != nil {
			return Activity{}, err
		}
		if err := q.InsertNotificationOutbox(ctx, store.InsertNotificationOutboxParams{
			Type:    ev.Type,
			GroupID: ev.GroupID,
			ActorID: ev.ActorID,
			Payload: outboxBytes,
		}); err != nil {
			return Activity{}, fmt.Errorf("activity: insert notification outbox: %w", err)
		}
		if err := q.NotifyTeiloJobs(ctx, `{"job":"notification_outbox"}`); err != nil {
			return Activity{}, fmt.Errorf("activity: notify teilo_jobs: %w", err)
		}
	}

	out := Activity{
		ID:           created.ID,
		GroupID:      created.GroupID,
		Type:         created.Type,
		ActorID:      created.ActorID,
		ExpenseID:    created.ExpenseID,
		SettlementID: created.SettlementID,
		CommentID:    created.CommentID,
		Payload:      append(json.RawMessage(nil), created.Payload...),
		CreatedAt:    createdTime(created.CreatedAt),
	}
	return out, nil
}

func marshalPayload(payload any) ([]byte, error) {
	if payload == nil {
		return []byte("{}"), nil
	}
	if raw, ok := payload.(json.RawMessage); ok && len(raw) == 0 {
		return []byte("{}"), nil
	}
	data, err := json.Marshal(payload)
	if err != nil {
		return nil, err
	}
	if len(data) == 0 || string(data) == "null" {
		return []byte("{}"), nil
	}
	return data, nil
}

func buildOutboxPayload(ev Event, payload []byte, seq int64) ([]byte, error) {
	switch ev.Type {
	case "expense_added", "expense_updated", "expense_deleted":
		if ev.ExpenseID == nil || *ev.ExpenseID == uuid.Nil {
			return nil, fmt.Errorf("activity: expense_id is required for %s", ev.Type)
		}
		var act expenseActivityPayload
		if err := json.Unmarshal(payload, &act); err != nil {
			return nil, fmt.Errorf("activity: decode expense payload: %w", err)
		}
		return json.Marshal(expenseOutboxPayload{
			ExpenseID:   *ev.ExpenseID,
			GroupID:     ev.GroupID,
			Description: act.Description,
			AmountMinor: act.AmountMinor,
			Currency:    act.Currency,
			SplitMode:   act.SplitMode,
			Seq:         seq,
		})
	case "settlement_recorded":
		if ev.SettlementID == nil || *ev.SettlementID == uuid.Nil {
			return nil, fmt.Errorf("activity: settlement_id is required for settlement_recorded")
		}
		var act settlementActivityPayload
		if err := json.Unmarshal(payload, &act); err != nil {
			return nil, fmt.Errorf("activity: decode settlement payload: %w", err)
		}
		return json.Marshal(settlementOutboxPayload{
			SettlementID: *ev.SettlementID,
			GroupID:      ev.GroupID,
			FromUserID:   act.FromUserID,
			ToUserID:     act.ToUserID,
			AmountMinor:  act.AmountMinor,
			Currency:     act.Currency,
			Seq:          seq,
		})
	case "comment_added":
		if ev.CommentID == nil || *ev.CommentID == uuid.Nil {
			return nil, fmt.Errorf("activity: comment_id is required for comment_added")
		}
		expenseID := uuid.Nil
		if ev.ExpenseID != nil {
			expenseID = *ev.ExpenseID
		}
		var act commentActivityPayload
		if err := json.Unmarshal(payload, &act); err != nil {
			return nil, fmt.Errorf("activity: decode comment payload: %w", err)
		}
		if expenseID == uuid.Nil {
			expenseID = act.ExpenseID
		}
		if expenseID == uuid.Nil {
			return nil, fmt.Errorf("activity: expense_id is required for comment_added")
		}
		return json.Marshal(commentOutboxPayload{
			CommentID:          *ev.CommentID,
			ExpenseID:          expenseID,
			GroupID:            ev.GroupID,
			ExpenseDescription: ev.ExpenseDescription,
			Seq:                seq,
		})
	case "member_joined":
		var act memberActivityPayload
		if err := json.Unmarshal(payload, &act); err != nil {
			return nil, fmt.Errorf("activity: decode member payload: %w", err)
		}
		userID := act.UserID
		if userID == uuid.Nil {
			userID = ev.ActorID
		}
		return json.Marshal(memberOutboxPayload{
			UserID:  userID,
			GroupID: ev.GroupID,
			Seq:     seq,
		})
	default:
		return nil, fmt.Errorf("activity: no outbox payload for %s", ev.Type)
	}
}

func createdTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}
