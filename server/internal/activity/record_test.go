package activity

import (
	"context"
	"encoding/json"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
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
