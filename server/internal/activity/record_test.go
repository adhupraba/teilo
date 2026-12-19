package activity

import (
	"context"
	"encoding/json"
	"reflect"
	"strings"
	"testing"
	"time"

	"errors"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

type recordFixture struct {
	pool  *pgxpool.Pool
	alice uuid.UUID
	bob   uuid.UUID
}

func setupRecordFixture(t *testing.T) recordFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	for _, p := range []struct {
		id    uuid.UUID
		email string
		name  string
	}{
		{alice, "alice@example.com", "Alice"},
		{bob, "bob@example.com", "Bob"},
	} {
		if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`, p.id, p.email, p.name); err != nil {
			t.Fatalf("insert profile: %v", err)
		}
	}
	return recordFixture{pool: pool, alice: alice, bob: bob}
}

func (f recordFixture) newGroup(t *testing.T) uuid.UUID {
	t.Helper()
	groupID := idgen.NewUUIDv7()
	if _, err := f.pool.Exec(context.Background(), `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, $2, 'EUR', '', 2, true, $3)`, groupID, "Trip", f.alice); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	return groupID
}

func (f recordFixture) newExpense(t *testing.T, groupID uuid.UUID) uuid.UUID {
	t.Helper()
	expenseID := idgen.NewUUIDv7()
	if _, err := f.pool.Exec(context.Background(), `
		INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
		VALUES ($1, $2, 'Dinner at Time Out Market', 4500, 'EUR', 'food_drink', '2026-12-19', 'equal', $3)`,
		expenseID, groupID, f.alice); err != nil {
		t.Fatalf("insert expense: %v", err)
	}
	return expenseID
}

func (f recordFixture) newSettlement(t *testing.T, groupID uuid.UUID) uuid.UUID {
	t.Helper()
	settlementID := idgen.NewUUIDv7()
	if _, err := f.pool.Exec(context.Background(), `
		INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, created_by)
		VALUES ($1, $2, $3, $4, 1200, 'EUR', '2026-12-19', $3)`,
		settlementID, groupID, f.bob, f.alice); err != nil {
		t.Fatalf("insert settlement: %v", err)
	}
	return settlementID
}

func (f recordFixture) newComment(t *testing.T, groupID, expenseID uuid.UUID) uuid.UUID {
	t.Helper()
	commentID := idgen.NewUUIDv7()
	if _, err := f.pool.Exec(context.Background(), `
		INSERT INTO comments (id, group_id, expense_id, author_id, body)
		VALUES ($1, $2, $3, $4, 'Thanks for dinner')`,
		commentID, groupID, expenseID, f.bob); err != nil {
		t.Fatalf("insert comment: %v", err)
	}
	return commentID
}

func assertJSONEqual(t *testing.T, got []byte, want any) {
	t.Helper()
	wantBytes, err := json.Marshal(want)
	if err != nil {
		t.Fatalf("marshal want: %v", err)
	}
	var gotVal, wantVal any
	if err := json.Unmarshal(got, &gotVal); err != nil {
		t.Fatalf("unmarshal got %q: %v", got, err)
	}
	if err := json.Unmarshal(wantBytes, &wantVal); err != nil {
		t.Fatalf("unmarshal want %q: %v", wantBytes, err)
	}
	if !reflect.DeepEqual(gotVal, wantVal) {
		t.Fatalf("JSON mismatch:\n got: %s\nwant: %s", got, wantBytes)
	}
}

func assertJSONKeys(t *testing.T, data []byte, expected ...string) {
	t.Helper()
	var obj map[string]json.RawMessage
	if err := json.Unmarshal(data, &obj); err != nil {
		t.Fatalf("unmarshal object %q: %v", data, err)
	}
	if len(obj) != len(expected) {
		t.Fatalf("JSON keys = %v, want %v", keysOf(obj), expected)
	}
	for _, key := range expected {
		if _, ok := obj[key]; !ok {
			t.Fatalf("JSON missing key %q in %s", key, data)
		}
	}
}

func keysOf(m map[string]json.RawMessage) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	return keys
}

func TestRecordNotificationTypesWriteActivityChangeLogAndOutbox(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()

	t.Run("expense events", func(t *testing.T) {
		for _, typ := range []string{"expense_added", "expense_updated", "expense_deleted"} {
			t.Run(typ, func(t *testing.T) {
				groupID := fx.newGroup(t)
				expenseID := fx.newExpense(t, groupID)
				collector := &syncpkg.CommitEvents{}
				txCtx := syncpkg.WithCommitCollector(ctx, collector)
				payload := map[string]any{
					"description":  "Dinner at Time Out Market",
					"amount_minor": 4500,
					"currency":     "EUR",
					"split_mode":   "equal",
				}
				var act Activity
				err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
					var err error
					act, err = Record(txCtx, q, Event{
						GroupID:   groupID,
						Type:      typ,
						ActorID:   fx.alice,
						ExpenseID: &expenseID,
						Payload:   payload,
					})
					return err
				})
				if err != nil {
					t.Fatalf("Record: %v", err)
				}
				if parsed, err := uuid.Parse(act.ID.String()); err != nil || parsed.Version() != 7 {
					t.Fatalf("activity id %s is not UUIDv7: %v", act.ID, err)
				}
				if act.GroupID != groupID || act.Type != typ || act.ActorID != fx.alice || act.ExpenseID == nil || *act.ExpenseID != expenseID {
					t.Fatalf("activity fields mismatch: %+v", act)
				}
				if act.CreatedAt.IsZero() || act.CreatedAt.Location() != time.UTC {
					t.Fatalf("activity created_at not UTC: %v", act.CreatedAt)
				}
				assertJSONEqual(t, act.Payload, payload)
				assertOutboxAndChangeLog(t, fx.pool, groupID, typ, fx.alice, collector, act, map[string]any{
					"expense_id":   expenseID.String(),
					"group_id":     groupID.String(),
					"description":  "Dinner at Time Out Market",
					"amount_minor": 4500,
					"currency":     "EUR",
					"split_mode":   "equal",
				})
			})
		}
	})

	t.Run("settlement_recorded", func(t *testing.T) {
		groupID := fx.newGroup(t)
		settlementID := fx.newSettlement(t, groupID)
		collector := &syncpkg.CommitEvents{}
		txCtx := syncpkg.WithCommitCollector(ctx, collector)
		payload := map[string]any{
			"from_user_id": fx.bob.String(),
			"to_user_id":   fx.alice.String(),
			"amount_minor": 1200,
			"currency":     "EUR",
		}
		var act Activity
		err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
			var err error
			act, err = Record(txCtx, q, Event{
				GroupID:      groupID,
				Type:         "settlement_recorded",
				ActorID:      fx.alice,
				SettlementID: &settlementID,
				Payload:      payload,
			})
			return err
		})
		if err != nil {
			t.Fatalf("Record: %v", err)
		}
		assertJSONEqual(t, act.Payload, payload)
		assertOutboxAndChangeLog(t, fx.pool, groupID, "settlement_recorded", fx.alice, collector, act, map[string]any{
			"settlement_id": settlementID.String(),
			"group_id":      groupID.String(),
			"from_user_id":  fx.bob.String(),
			"to_user_id":    fx.alice.String(),
			"amount_minor":  1200,
			"currency":      "EUR",
		})
	})

	t.Run("comment_added", func(t *testing.T) {
		groupID := fx.newGroup(t)
		expenseID := fx.newExpense(t, groupID)
		commentID := fx.newComment(t, groupID, expenseID)
		collector := &syncpkg.CommitEvents{}
		txCtx := syncpkg.WithCommitCollector(ctx, collector)
		payload := map[string]any{
			"expense_id": expenseID.String(),
			"body":       "Thanks for dinner",
		}
		var act Activity
		err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
			var err error
			act, err = Record(txCtx, q, Event{
				GroupID:            groupID,
				Type:               "comment_added",
				ActorID:            fx.bob,
				ExpenseID:          &expenseID,
				CommentID:          &commentID,
				Payload:            payload,
				ExpenseDescription: "Dinner at Time Out Market",
			})
			return err
		})
		if err != nil {
			t.Fatalf("Record: %v", err)
		}
		assertJSONEqual(t, act.Payload, payload)
		assertOutboxAndChangeLog(t, fx.pool, groupID, "comment_added", fx.bob, collector, act, map[string]any{
			"comment_id":          commentID.String(),
			"expense_id":          expenseID.String(),
			"group_id":            groupID.String(),
			"expense_description": "Dinner at Time Out Market",
		})
	})

	t.Run("member_joined", func(t *testing.T) {
		groupID := fx.newGroup(t)
		collector := &syncpkg.CommitEvents{}
		txCtx := syncpkg.WithCommitCollector(ctx, collector)
		payload := map[string]any{"user_id": fx.bob.String()}
		var act Activity
		err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
			var err error
			act, err = Record(txCtx, q, Event{
				GroupID: groupID,
				Type:    "member_joined",
				ActorID: fx.bob,
				Payload: payload,
			})
			return err
		})
		if err != nil {
			t.Fatalf("Record: %v", err)
		}
		assertOutboxAndChangeLog(t, fx.pool, groupID, "member_joined", fx.bob, collector, act, map[string]any{
			"user_id":  fx.bob.String(),
			"group_id": groupID.String(),
		})
	})
}

func assertOutboxAndChangeLog(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string, actorID uuid.UUID, collector *syncpkg.CommitEvents, act Activity, expectedFields map[string]any) {
	t.Helper()
	ctx := context.Background()
	events := collector.Events()
	if len(events) != 1 {
		t.Fatalf("collector events = %d, want 1", len(events))
	}
	seq := events[0].Seq
	if events[0].GroupID != groupID {
		t.Fatalf("collector group = %s, want %s", events[0].GroupID, groupID)
	}

	var entityType, op string
	var entityID, actor, clGroup uuid.UUID
	var version int
	if err := pool.QueryRow(ctx, `SELECT group_id, entity_type, entity_id, op, entity_version, actor_id FROM change_log WHERE seq = $1`, seq).
		Scan(&clGroup, &entityType, &entityID, &op, &version, &actor); err != nil {
		t.Fatalf("query change_log: %v", err)
	}
	if clGroup != groupID || entityType != "activity" || entityID != act.ID || op != "upsert" || version != 1 || actor != actorID {
		t.Fatalf("change_log = (%s,%s,%s,%s,%d,%s), want activity/upsert/1", clGroup, entityType, entityID, op, version, actor)
	}

	var outboxActor uuid.UUID
	var outboxPayload []byte
	if err := pool.QueryRow(ctx, `
		SELECT actor_id, payload FROM notification_outbox
		WHERE group_id = $1 AND type = $2 ORDER BY id DESC LIMIT 1`, groupID, typ).
		Scan(&outboxActor, &outboxPayload); err != nil {
		t.Fatalf("query notification_outbox: %v", err)
	}
	if outboxActor != actorID {
		t.Fatalf("outbox actor = %s, want %s", outboxActor, actorID)
	}
	expected := make(map[string]any, len(expectedFields)+1)
	for k, v := range expectedFields {
		expected[k] = v
	}
	expected["seq"] = seq
	keys := make([]string, 0, len(expected))
	for k := range expected {
		keys = append(keys, k)
	}
	assertJSONKeys(t, outboxPayload, keys...)
	assertJSONEqual(t, outboxPayload, expected)
}

func TestRecordNonNotificationTypesSkipOutbox(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	for _, tc := range []struct {
		typ     string
		payload map[string]any
	}{
		{"group_created", map[string]any{"name": "Trip", "currency": "EUR"}},
		{"member_left", map[string]any{"user_id": fx.bob.String()}},
		{"group_settings_changed", map[string]any{"changed": []string{"currency"}, "simplify_debts": false}},
	} {
		t.Run(tc.typ, func(t *testing.T) {
			groupID := fx.newGroup(t)
			collector := &syncpkg.CommitEvents{}
			txCtx := syncpkg.WithCommitCollector(ctx, collector)
			var act Activity
			err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
				var err error
				act, err = Record(txCtx, q, Event{
					GroupID: groupID,
					Type:    tc.typ,
					ActorID: fx.alice,
					Payload: tc.payload,
				})
				return err
			})
			if err != nil {
				t.Fatalf("Record: %v", err)
			}
			assertJSONEqual(t, act.Payload, tc.payload)
			events := collector.Events()
			if len(events) != 1 {
				t.Fatalf("collector events = %d, want 1", len(events))
			}
			var count int
			if err := fx.pool.QueryRow(ctx, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID).Scan(&count); err != nil {
				t.Fatalf("count outbox: %v", err)
			}
			if count != 0 {
				t.Fatalf("outbox rows = %d for %s, want 0", count, tc.typ)
			}
			var entityID uuid.UUID
			if err := fx.pool.QueryRow(ctx, `SELECT entity_id FROM change_log WHERE seq = $1`, events[0].Seq).Scan(&entityID); err != nil {
				t.Fatalf("query change_log: %v", err)
			}
			if entityID != act.ID {
				t.Fatalf("change_log entity_id = %s, want activity id %s", entityID, act.ID)
			}
		})
	}
}

func TestRecordRejectsInvalidEvents(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	if _, err := Record(ctx, q, Event{Type: "bogus", GroupID: fx.newGroup(t), ActorID: fx.alice}); err == nil || !strings.Contains(err.Error(), "invalid type") {
		t.Fatalf("Record invalid type error = %v, want invalid type", err)
	}
	if _, err := Record(ctx, nil, Event{}); err == nil {
		t.Fatal("Record(nil queries) error = nil, want error")
	}
	if _, err := Record(ctx, q, Event{Type: "group_created"}); err == nil {
		t.Fatal("Record missing ids error = nil, want error")
	}
}

func TestRecordAllEventTypesMapping(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	// The shared Activity payload schema has exactly these keys per type.
	payloadKeys := map[string][]string{
		"group_created":          {"name", "currency"},
		"member_joined":          {"user_id"},
		"member_left":            {"user_id"},
		"expense_added":          {"description", "amount_minor", "currency", "split_mode"},
		"expense_updated":        {"description", "amount_minor", "currency", "split_mode"},
		"expense_deleted":        {"description", "amount_minor", "currency", "split_mode"},
		"settlement_recorded":    {"from_user_id", "to_user_id", "amount_minor", "currency"},
		"comment_added":          {"expense_id", "body"},
		"group_settings_changed": {"changed", "currency", "simplify_debts"},
	}
	notification := map[string]bool{
		"expense_added": true, "expense_updated": true, "expense_deleted": true,
		"settlement_recorded": true, "comment_added": true, "member_joined": true,
	}

	cases := []struct {
		typ   string
		build func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any)
	}{
		{
			typ: "group_created",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				payload := map[string]any{"name": "Trip", "currency": "EUR"}
				return Event{GroupID: groupID, Type: "group_created", ActorID: fx.alice, Payload: payload}, payload, nil
			},
		},
		{
			typ: "member_joined",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				payload := map[string]any{"user_id": fx.bob.String()}
				return Event{GroupID: groupID, Type: "member_joined", ActorID: fx.bob, Payload: payload}, payload, map[string]any{
					"user_id":  fx.bob.String(),
					"group_id": groupID.String(),
				}
			},
		},
		{
			typ: "member_left",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				payload := map[string]any{"user_id": fx.bob.String()}
				return Event{GroupID: groupID, Type: "member_left", ActorID: fx.alice, Payload: payload}, payload, nil
			},
		},
		{
			typ: "expense_added",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				expenseID := fx.newExpense(t, groupID)
				payload := expensePayloadForTest()
				return Event{GroupID: groupID, Type: "expense_added", ActorID: fx.alice, ExpenseID: &expenseID, Payload: payload}, payload, map[string]any{
					"expense_id": expenseID.String(), "group_id": groupID.String(),
					"description": "Dinner at Time Out Market", "amount_minor": 4500,
					"currency": "EUR", "split_mode": "equal",
				}
			},
		},
		{
			typ: "expense_updated",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				expenseID := fx.newExpense(t, groupID)
				payload := expensePayloadForTest()
				return Event{GroupID: groupID, Type: "expense_updated", ActorID: fx.alice, ExpenseID: &expenseID, Payload: payload}, payload, map[string]any{
					"expense_id": expenseID.String(), "group_id": groupID.String(),
					"description": "Dinner at Time Out Market", "amount_minor": 4500,
					"currency": "EUR", "split_mode": "equal",
				}
			},
		},
		{
			typ: "expense_deleted",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				expenseID := fx.newExpense(t, groupID)
				payload := expensePayloadForTest()
				return Event{GroupID: groupID, Type: "expense_deleted", ActorID: fx.alice, ExpenseID: &expenseID, Payload: payload}, payload, map[string]any{
					"expense_id": expenseID.String(), "group_id": groupID.String(),
					"description": "Dinner at Time Out Market", "amount_minor": 4500,
					"currency": "EUR", "split_mode": "equal",
				}
			},
		},
		{
			typ: "settlement_recorded",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				settlementID := fx.newSettlement(t, groupID)
				payload := map[string]any{
					"from_user_id": fx.bob.String(),
					"to_user_id":   fx.alice.String(),
					"amount_minor": 1200,
					"currency":     "EUR",
				}
				return Event{GroupID: groupID, Type: "settlement_recorded", ActorID: fx.alice, SettlementID: &settlementID, Payload: payload}, payload, map[string]any{
					"settlement_id": settlementID.String(), "group_id": groupID.String(),
					"from_user_id": fx.bob.String(), "to_user_id": fx.alice.String(),
					"amount_minor": 1200, "currency": "EUR",
				}
			},
		},
		{
			typ: "comment_added",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				expenseID := fx.newExpense(t, groupID)
				commentID := fx.newComment(t, groupID, expenseID)
				payload := map[string]any{"expense_id": expenseID.String(), "body": "Thanks for dinner"}
				return Event{
					GroupID: groupID, Type: "comment_added", ActorID: fx.bob,
					ExpenseID: &expenseID, CommentID: &commentID, Payload: payload,
					ExpenseDescription: "Dinner at Time Out Market",
				}, payload, map[string]any{
					"comment_id": commentID.String(), "expense_id": expenseID.String(),
					"group_id": groupID.String(), "expense_description": "Dinner at Time Out Market",
				}
			},
		},
		{
			typ: "group_settings_changed",
			build: func(t *testing.T, groupID uuid.UUID) (Event, map[string]any, map[string]any) {
				payload := map[string]any{
					"changed":        []string{"currency", "simplify_debts"},
					"currency":       "USD",
					"simplify_debts": false,
				}
				return Event{GroupID: groupID, Type: "group_settings_changed", ActorID: fx.alice, Payload: payload}, payload, nil
			},
		},
	}
	if len(cases) != len(activityTypes) {
		t.Fatalf("matrix has %d types, want %d", len(cases), len(activityTypes))
	}

	for _, tc := range cases {
		t.Run(tc.typ, func(t *testing.T) {
			groupID := fx.newGroup(t)
			ev, payload, outboxFields := tc.build(t, groupID)
			collector := &syncpkg.CommitEvents{}
			txCtx := syncpkg.WithCommitCollector(ctx, collector)
			var act Activity
			err := store.WithTx(txCtx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
				var err error
				act, err = Record(txCtx, q, ev)
				return err
			})
			if err != nil {
				t.Fatalf("Record: %v", err)
			}
			parsed, err := uuid.Parse(act.ID.String())
			if err != nil || parsed.Version() != 7 {
				t.Fatalf("activity id %s is not UUIDv7: %v", act.ID, err)
			}
			if act.GroupID != groupID || act.Type != tc.typ || act.ActorID != ev.ActorID {
				t.Fatalf("activity fields = %+v", act)
			}
			if act.CreatedAt.IsZero() || act.CreatedAt.Location() != time.UTC {
				t.Fatalf("created_at = %v, want non-zero UTC", act.CreatedAt)
			}
			if (act.ExpenseID == nil) != (ev.ExpenseID == nil) ||
				(act.SettlementID == nil) != (ev.SettlementID == nil) ||
				(act.CommentID == nil) != (ev.CommentID == nil) {
				t.Fatalf("activity references = %+v, want %+v", act, ev)
			}
			assertJSONKeys(t, act.Payload, payloadKeys[tc.typ]...)
			assertJSONEqual(t, act.Payload, payload)
			if notification[tc.typ] {
				assertOutboxAndChangeLog(t, fx.pool, groupID, tc.typ, ev.ActorID, collector, act, outboxFields)
			} else {
				events := collector.Events()
				if len(events) != 1 {
					t.Fatalf("collector events = %d, want 1", len(events))
				}
				var entityType, op string
				var entityID, actor uuid.UUID
				var version int
				if err := fx.pool.QueryRow(ctx, `SELECT entity_type, entity_id, op, entity_version, actor_id FROM change_log WHERE seq = $1`, events[0].Seq).
					Scan(&entityType, &entityID, &op, &version, &actor); err != nil {
					t.Fatalf("query change_log: %v", err)
				}
				if entityType != "activity" || entityID != act.ID || op != "upsert" || version != 1 || actor != ev.ActorID {
					t.Fatalf("change_log = (%s,%s,%s,%d,%s)", entityType, entityID, op, version, actor)
				}
				var count int
				if err := fx.pool.QueryRow(ctx, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID).Scan(&count); err != nil {
					t.Fatalf("count outbox: %v", err)
				}
				if count != 0 {
					t.Fatalf("outbox rows = %d for %s, want 0", count, tc.typ)
				}
			}
		})
	}
}

func expensePayloadForTest() map[string]any {
	return map[string]any{
		"description":  "Dinner at Time Out Market",
		"amount_minor": 4500,
		"currency":     "EUR",
		"split_mode":   "equal",
	}
}

func TestRecordRejectsMissingOutboxReferences(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	groupID := fx.newGroup(t)
	expenseID := fx.newExpense(t, groupID)
	expensePayload := expensePayloadForTest()
	settlementPayload := map[string]any{
		"from_user_id": fx.bob.String(), "to_user_id": fx.alice.String(),
		"amount_minor": 1200, "currency": "EUR",
	}
	commentPayload := map[string]any{"expense_id": expenseID.String(), "body": "Hello"}

	if _, err := Record(ctx, q, Event{GroupID: groupID, Type: "expense_added", ActorID: fx.alice, Payload: expensePayload}); err == nil || !strings.Contains(err.Error(), "expense_id is required") {
		t.Fatalf("expense_added missing expense_id error = %v", err)
	}
	if _, err := Record(ctx, q, Event{GroupID: groupID, Type: "settlement_recorded", ActorID: fx.alice, Payload: settlementPayload}); err == nil || !strings.Contains(err.Error(), "settlement_id is required") {
		t.Fatalf("settlement_recorded missing settlement_id error = %v", err)
	}
	if _, err := Record(ctx, q, Event{GroupID: groupID, Type: "comment_added", ActorID: fx.bob, ExpenseID: &expenseID, Payload: commentPayload}); err == nil || !strings.Contains(err.Error(), "comment_id is required") {
		t.Fatalf("comment_added missing comment_id error = %v", err)
	}
	commentID := fx.newComment(t, groupID, expenseID)
	noExpensePayload := map[string]any{"body": "Hello"}
	if _, err := Record(ctx, q, Event{GroupID: groupID, Type: "comment_added", ActorID: fx.bob, CommentID: &commentID, Payload: noExpensePayload}); err == nil || !strings.Contains(err.Error(), "expense_id is required") {
		t.Fatalf("comment_added missing expense_id error = %v", err)
	}
	if _, err := Record(ctx, q, Event{GroupID: groupID, Type: "group_created", ActorID: fx.alice, Payload: func() {}}); err == nil || !strings.Contains(err.Error(), "marshal payload") {
		t.Fatalf("Record unmarshalable payload error = %v", err)
	}
}

func TestRecordNotifiesTeiloJobsChannel(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	groupID := fx.newGroup(t)
	expenseID := fx.newExpense(t, groupID)

	setupCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	conn, err := pgx.ConnectConfig(setupCtx, fx.pool.Config().ConnConfig.Copy())
	if err != nil {
		t.Fatalf("connect listener: %v", err)
	}
	t.Cleanup(func() { _ = conn.Close(context.Background()) })
	if _, err := conn.Exec(setupCtx, "LISTEN teilo_jobs"); err != nil {
		t.Fatalf("listen teilo_jobs: %v", err)
	}

	err = store.WithTx(ctx, fx.pool, func(tx pgx.Tx, q *store.Queries) error {
		_, err := Record(ctx, q, Event{
			GroupID:   groupID,
			Type:      "expense_added",
			ActorID:   fx.alice,
			ExpenseID: &expenseID,
			Payload: map[string]any{
				"description":  "Dinner at Time Out Market",
				"amount_minor": 4500,
				"currency":     "EUR",
				"split_mode":   "equal",
			},
		})
		return err
	})
	if err != nil {
		t.Fatalf("Record: %v", err)
	}

	waitCtx, waitCancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer waitCancel()
	notification, err := conn.WaitForNotification(waitCtx)
	if err != nil {
		t.Fatalf("wait for teilo_jobs notification: %v", err)
	}
	if notification.Channel != "teilo_jobs" {
		t.Fatalf("channel = %q, want teilo_jobs", notification.Channel)
	}
	if strings.Contains(notification.Payload, "Dinner") || strings.Contains(notification.Payload, "4500") || strings.Contains(notification.Payload, "alice@example.com") {
		t.Fatalf("teilo_jobs payload leaked fixture secret: %q", notification.Payload)
	}
	assertJSONEqual(t, []byte(notification.Payload), map[string]any{"job": "notification_outbox"})
}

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
