package settlements

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

type settlementFixture struct {
	pool           *pgxpool.Pool
	alice          uuid.UUID
	bob            uuid.UUID
	carol          uuid.UUID
	leftMember     uuid.UUID
	outsider       uuid.UUID
	groupID        uuid.UUID
	otherGroupID   uuid.UUID
	deletedGroupID uuid.UUID
}

func requireNoSettlementError(t *testing.T, err error, what string) {
	t.Helper()
	if err != nil {
		t.Fatalf("%s: %v", what, err)
	}
}

func assertSettlementAppError(t *testing.T, err error, status int, code string) *apperr.Error {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want status %d code %q", status, code)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error type = %T (%v), want *apperr.Error", err, err)
	}
	if ae.Status != status || ae.Code != code {
		t.Fatalf("error status/code = %d/%q, want %d/%q (detail=%q)", ae.Status, ae.Code, status, code, ae.Detail)
	}
	return ae
}

func assertSettlementFieldError(t *testing.T, ae *apperr.Error, field string) {
	t.Helper()
	if len(ae.FieldErrors) == 0 {
		t.Fatalf("error %s has no field errors; detail=%q", ae.Code, ae.Detail)
	}
	for _, fe := range ae.FieldErrors {
		if fe.Field == field {
			return
		}
	}
	t.Fatalf("field errors = %+v, want field %q", ae.FieldErrors, field)
}

func assertNoSettlementSecrets(t *testing.T, label, text string, secrets ...string) {
	t.Helper()
	for _, secret := range secrets {
		if secret != "" && strings.Contains(text, secret) {
			t.Errorf("%s leaked fixture value %q: %s", label, secret, text)
		}
	}
}

func withSettlementTx[T any](t *testing.T, ctx context.Context, pool *pgxpool.Pool, fn func(ctx context.Context, q *store.Queries) (T, error)) (T, error) {
	t.Helper()
	var out T
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		out, err = fn(ctx, q)
		return err
	})
	return out, err
}

func insertSettlementProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, name string) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`,
		id, email, name)
	requireNoSettlementError(t, err, "insert profile fixture")
}

func insertSettlementGroup(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name, currency string, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		 VALUES ($1, $2, $3, 'plane', 1, true, $4, CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, name, currency, owner, deleted)
	requireNoSettlementError(t, err, "insert group fixture")
}

func insertSettlementMembership(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left)
	requireNoSettlementError(t, err, "insert membership fixture")
}

func newSettlementFixture(t *testing.T, currency string) settlementFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	f := settlementFixture{
		pool:           pool,
		alice:          idgen.NewUUIDv7(),
		bob:            idgen.NewUUIDv7(),
		carol:          idgen.NewUUIDv7(),
		leftMember:     idgen.NewUUIDv7(),
		outsider:       idgen.NewUUIDv7(),
		groupID:        idgen.NewUUIDv7(),
		otherGroupID:   idgen.NewUUIDv7(),
		deletedGroupID: idgen.NewUUIDv7(),
	}
	insertSettlementProfile(t, pool, f.alice, "alice@example.com", "Alice Fixture")
	insertSettlementProfile(t, pool, f.bob, "bob@example.com", "Bob Fixture")
	insertSettlementProfile(t, pool, f.carol, "carol@example.com", "Carol Fixture")
	insertSettlementProfile(t, pool, f.leftMember, "left@example.com", "Left Fixture")
	insertSettlementProfile(t, pool, f.outsider, "outsider@example.com", "Outsider Fixture")
	insertSettlementGroup(t, pool, f.groupID, f.alice, "Secret Settlement Group", currency, false)
	insertSettlementMembership(t, pool, f.groupID, f.alice, "owner", false)
	insertSettlementMembership(t, pool, f.groupID, f.bob, "member", false)
	insertSettlementMembership(t, pool, f.groupID, f.carol, "member", false)
	insertSettlementMembership(t, pool, f.groupID, f.leftMember, "member", true)
	insertSettlementGroup(t, pool, f.otherGroupID, f.alice, "Other Secret Settlement Group", currency, false)
	insertSettlementMembership(t, pool, f.otherGroupID, f.alice, "owner", false)
	insertSettlementMembership(t, pool, f.otherGroupID, f.bob, "member", false)
	insertSettlementGroup(t, pool, f.deletedGroupID, f.alice, "Deleted Secret Settlement Group", currency, true)
	insertSettlementMembership(t, pool, f.deletedGroupID, f.alice, "owner", false)
	insertSettlementMembership(t, pool, f.deletedGroupID, f.bob, "member", false)
	return f
}

func settlementNote(s string) *string { return &s }

func (f settlementFixture) validInput() SettlementInput {
	return SettlementInput{
		ID:             idgen.NewUUIDv7(),
		GroupID:        f.groupID,
		FromUserID:     f.alice,
		ToUserID:       f.bob,
		AmountMinor:    12345,
		SettlementDate: "2026-12-19",
		Note:           settlementNote("Secret settlement note"),
	}
}

func createSettlementForTest(t *testing.T, f settlementFixture, actor uuid.UUID, input SettlementInput) Settlement {
	t.Helper()
	created, err := withSettlementTx(t, context.Background(), f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Create(ctx, q, actor, input)
	})
	requireNoSettlementError(t, err, "create settlement fixture")
	return created
}

func countSettlementRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int64 {
	t.Helper()
	var n int64
	requireNoSettlementError(t, pool.QueryRow(context.Background(), query, args...).Scan(&n), "count rows")
	return n
}

type settlementActivityRow struct {
	ID           uuid.UUID
	Type         string
	ActorID      uuid.UUID
	SettlementID *uuid.UUID
	Payload      map[string]any
}

func latestSettlementActivity(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) settlementActivityRow {
	t.Helper()
	var row settlementActivityRow
	var raw []byte
	requireNoSettlementError(t, pool.QueryRow(context.Background(),
		`SELECT id, type, actor_id, settlement_id, payload FROM activity
		 WHERE group_id = $1 AND type = $2 ORDER BY created_at DESC, id DESC LIMIT 1`,
		groupID, typ).Scan(&row.ID, &row.Type, &row.ActorID, &row.SettlementID, &raw), "load latest activity")
	requireNoSettlementError(t, json.Unmarshal(raw, &row.Payload), "decode activity payload")
	return row
}

type settlementOutboxRow struct {
	Type    string
	ActorID uuid.UUID
	Payload map[string]any
}

func latestSettlementOutbox(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) settlementOutboxRow {
	t.Helper()
	var row settlementOutboxRow
	var raw []byte
	requireNoSettlementError(t, pool.QueryRow(context.Background(),
		`SELECT type, actor_id, payload FROM notification_outbox
		 WHERE group_id = $1 AND type = $2 ORDER BY id DESC LIMIT 1`,
		groupID, typ).Scan(&row.Type, &row.ActorID, &raw), "load latest outbox")
	requireNoSettlementError(t, json.Unmarshal(raw, &row.Payload), "decode outbox payload")
	return row
}

func settlementActivityChangeSeq(t *testing.T, pool *pgxpool.Pool, activityID uuid.UUID) int64 {
	t.Helper()
	var seq int64
	requireNoSettlementError(t, pool.QueryRow(context.Background(),
		`SELECT seq FROM change_log WHERE entity_type = 'activity' AND entity_id = $1 ORDER BY seq DESC LIMIT 1`,
		activityID).Scan(&seq), "load activity change seq")
	return seq
}

func assertSettlementActivityPayload(t *testing.T, payload map[string]any, from, to uuid.UUID, amount int64, currency string) {
	t.Helper()
	if len(payload) != 4 {
		t.Fatalf("activity payload keys = %v, want 4 keys", payload)
	}
	if payload["from_user_id"] != from.String() || payload["to_user_id"] != to.String() ||
		payload["amount_minor"] != float64(amount) || payload["currency"] != currency {
		t.Fatalf("activity payload = %v, want from=%s to=%s amount=%d currency=%q",
			payload, from, to, amount, currency)
	}
}

func assertSettlementOutbox(t *testing.T, payload map[string]any, settlementID, groupID, from, to uuid.UUID, amount int64, currency string, seq int64) {
	t.Helper()
	if len(payload) != 7 {
		t.Fatalf("outbox payload keys = %v, want 7 keys", payload)
	}
	if payload["settlement_id"] != settlementID.String() || payload["group_id"] != groupID.String() ||
		payload["from_user_id"] != from.String() || payload["to_user_id"] != to.String() ||
		payload["amount_minor"] != float64(amount) || payload["currency"] != currency ||
		payload["seq"] != float64(seq) {
		t.Fatalf("outbox payload = %v, want settlement=%s group=%s from=%s to=%s amount=%d currency=%q seq=%d",
			payload, settlementID, groupID, from, to, amount, currency, seq)
	}
}

func TestSettlementCreateUpdateDeleteLifecycleAndEffects(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()

	input := f.validInput()
	created, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Create(ctx, q, f.alice, input)
	})
	requireNoSettlementError(t, err, "Create")
	if created.ID != input.ID || created.GroupID != f.groupID || created.FromUserID != f.alice ||
		created.ToUserID != f.bob || created.AmountMinor != 12345 || created.Currency != "EUR" ||
		created.SettlementDate != "2026-12-19" || created.Note == nil || *created.Note != "Secret settlement note" ||
		created.CreatedBy != f.alice || created.Version != 1 {
		t.Fatalf("created settlement = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}
	rawJSON, err := json.Marshal(created)
	requireNoSettlementError(t, err, "marshal created settlement")
	if !strings.Contains(string(rawJSON), `"settlement_date":"2026-12-19"`) {
		t.Fatalf("settlement JSON date not plain: %s", rawJSON)
	}

	// Stored row, change_log, activity, and outbox on create.
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM settlements WHERE id = $1 AND version = 1`, input.ID); n != 1 {
		t.Fatalf("stored settlement rows = %d, want 1", n)
	}
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'settlement' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 1 AND actor_id = $3`,
		f.groupID, input.ID, f.alice); n != 1 {
		t.Fatalf("create settlement change rows = %d, want 1", n)
	}
	act := latestSettlementActivity(t, f.pool, f.groupID, "settlement_recorded")
	if act.ActorID != f.alice || act.SettlementID == nil || *act.SettlementID != input.ID {
		t.Fatalf("settlement_recorded activity = %+v", act)
	}
	assertSettlementActivityPayload(t, act.Payload, f.alice, f.bob, 12345, "EUR")
	actSeq := settlementActivityChangeSeq(t, f.pool, act.ID)
	ob := latestSettlementOutbox(t, f.pool, f.groupID, "settlement_recorded")
	if ob.ActorID != f.alice {
		t.Fatalf("settlement_recorded outbox actor = %s, want %s", ob.ActorID, f.alice)
	}
	assertSettlementOutbox(t, ob.Payload, input.ID, f.groupID, f.alice, f.bob, 12345, "EUR", actSeq)

	// Update is a full replacement by another active member and writes only
	// change_log (no activity and no notification outbox).
	activityBefore := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID)
	outboxBefore := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID)
	updateInput := SettlementInput{
		GroupID:        f.groupID,
		FromUserID:     f.bob,
		ToUserID:       f.carol,
		AmountMinor:    54321,
		SettlementDate: "2026-12-20",
		Note:           nil,
	}
	updated, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.bob, input.ID, updateInput, 1)
	})
	requireNoSettlementError(t, err, "Update")
	if updated.ID != input.ID || updated.GroupID != f.groupID || updated.FromUserID != f.bob ||
		updated.ToUserID != f.carol || updated.AmountMinor != 54321 || updated.Currency != "EUR" ||
		updated.SettlementDate != "2026-12-20" || updated.Note != nil ||
		updated.CreatedBy != f.alice || updated.CreatedBy == f.bob || updated.Version != 2 {
		t.Fatalf("updated settlement = %+v", updated)
	}
	if !updated.CreatedAt.Equal(created.CreatedAt) || updated.UpdatedAt.Before(created.UpdatedAt) {
		t.Fatalf("updated timestamps created=%v/%v updated=%v/%v", created.CreatedAt, updated.CreatedAt, created.UpdatedAt, updated.UpdatedAt)
	}
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'settlement' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 2 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("update settlement change rows = %d, want 1", n)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != activityBefore {
		t.Fatalf("update settlement wrote activity rows: %d -> %d", activityBefore, got)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != outboxBefore {
		t.Fatalf("update settlement wrote outbox rows: %d -> %d", outboxBefore, got)
	}

	// Delete soft-deletes, bumps version, writes change_log delete only and
	// records no activity or push.
	deleted, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, input.ID, 2)
	})
	requireNoSettlementError(t, err, "Delete")
	if deleted.ID != input.ID || !deleted.Deleted || deleted.Version != 3 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM settlements WHERE id = $1 AND version = 3 AND deleted_at IS NOT NULL`, input.ID); n != 1 {
		t.Fatal("settlement not soft deleted with version 3")
	}
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'settlement' AND entity_id = $2
		 AND op = 'delete' AND entity_version = 3 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("delete settlement change rows = %d, want 1", n)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != activityBefore {
		t.Fatalf("delete settlement wrote activity rows: %d -> %d", activityBefore, got)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != outboxBefore {
		t.Fatalf("delete settlement wrote outbox rows: %d -> %d", outboxBefore, got)
	}

	// Deleting an already-deleted settlement succeeds with the current version
	// and writes nothing new, even with a stale base_version.
	beforeChanges := countSettlementRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID)
	beforeActivity := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID)
	beforeOutbox := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID)
	again, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, input.ID, 1)
	})
	requireNoSettlementError(t, err, "Delete already deleted")
	if again.ID != input.ID || !again.Deleted || again.Version != 3 {
		t.Fatalf("already deleted result = %+v", again)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("already-deleted delete added change rows: %d -> %d", beforeChanges, got)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != beforeActivity {
		t.Fatalf("already-deleted delete added activity rows: %d -> %d", beforeActivity, got)
	}
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != beforeOutbox {
		t.Fatalf("already-deleted delete added outbox rows: %d -> %d", beforeOutbox, got)
	}

	// Updating a soft-deleted settlement returns conflict_version with
	// current_deleted=true, current_version and the latest settlement-change
	// actor (bob from the delete), with no entity data and no writes.
	rejectedInput := f.validInput()
	rejectedInput.GroupID = f.groupID
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, input.ID, rejectedInput, 3)
	})
	ae := assertSettlementAppError(t, err, 409, "conflict_version")
	if ae.CurrentDeleted == nil || !*ae.CurrentDeleted {
		t.Fatalf("conflict current_deleted = %v, want true", ae.CurrentDeleted)
	}
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 3 {
		t.Fatalf("conflict current_version = %v, want 3", ae.CurrentVersion)
	}
	if ae.ActorID == nil || *ae.ActorID != f.bob {
		t.Fatalf("conflict actor_id = %v, want %s", ae.ActorID, f.bob)
	}
	if len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict field errors = %+v, want none", ae.FieldErrors)
	}
	assertNoSettlementSecrets(t, "conflict detail", ae.Detail,
		"Secret settlement note", "12345", "54321", "Secret Settlement Group", f.alice.String(), f.bob.String())
	if got := countSettlementRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("deleted-update conflict added change rows: %d -> %d", beforeChanges, got)
	}
}

func TestSettlementCurrencyComesFromGroup(t *testing.T) {
	f := newSettlementFixture(t, "USD")
	created := createSettlementForTest(t, f, f.alice, f.validInput())
	if created.Currency != "USD" {
		t.Fatalf("created currency = %q, want group currency USD", created.Currency)
	}
	var stored string
	requireNoSettlementError(t, f.pool.QueryRow(context.Background(),
		`SELECT currency FROM settlements WHERE id = $1`, created.ID).Scan(&stored), "load stored settlement currency")
	if stored != "USD" {
		t.Fatalf("stored currency = %q, want USD", stored)
	}
}

func TestSettlementCreateValidation(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()

	cases := []struct {
		name   string
		actor  uuid.UUID
		mutate func(in *SettlementInput)
		status int
		code   string
		field  string
	}{
		{
			name: "nil actor", actor: uuid.Nil,
			status: 400, code: "validation_error", field: "actor_id",
		},
		{
			name: "non-member actor", actor: f.outsider,
			status: 404, code: "not_member",
		},
		{
			name: "left actor", actor: f.leftMember,
			status: 404, code: "not_member",
		},
		{
			name: "deleted group", mutate: func(in *SettlementInput) { in.GroupID = f.deletedGroupID },
			status: 404, code: "not_member",
		},
		{
			name: "nonexistent group", mutate: func(in *SettlementInput) { in.GroupID = idgen.NewUUIDv7() },
			status: 404, code: "not_member",
		},
		{
			name: "uuid v4 settlement id", mutate: func(in *SettlementInput) {
				in.ID = uuid.MustParse("550e8400-e29b-41d4-a716-446655440000")
			},
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "nil settlement id", mutate: func(in *SettlementInput) { in.ID = uuid.Nil },
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "same from and to user", mutate: func(in *SettlementInput) { in.ToUserID = in.FromUserID },
			status: 400, code: "validation_error", field: "to_user_id",
		},
		{
			name: "left from user", mutate: func(in *SettlementInput) { in.FromUserID = f.leftMember },
			status: 400, code: "validation_error", field: "from_user_id",
		},
		{
			name: "outsider from user", mutate: func(in *SettlementInput) { in.FromUserID = f.outsider },
			status: 400, code: "validation_error", field: "from_user_id",
		},
		{
			name: "left to user", mutate: func(in *SettlementInput) { in.ToUserID = f.leftMember },
			status: 400, code: "validation_error", field: "to_user_id",
		},
		{
			name: "outsider to user", mutate: func(in *SettlementInput) { in.ToUserID = f.outsider },
			status: 400, code: "validation_error", field: "to_user_id",
		},
		{
			name: "amount zero", mutate: func(in *SettlementInput) { in.AmountMinor = 0 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "amount negative", mutate: func(in *SettlementInput) { in.AmountMinor = -1 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "amount over max", mutate: func(in *SettlementInput) { in.AmountMinor = 1_000_000_000_000 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "invalid calendar date", mutate: func(in *SettlementInput) { in.SettlementDate = "2026-02-30" },
			status: 400, code: "validation_error", field: "settlement_date",
		},
		{
			name: "date with time", mutate: func(in *SettlementInput) { in.SettlementDate = "2026-12-19T00:00:00Z" },
			status: 400, code: "validation_error", field: "settlement_date",
		},
		{
			name: "note too long", mutate: func(in *SettlementInput) { in.Note = settlementNote(strings.Repeat("n", 201)) },
			status: 400, code: "validation_error", field: "note",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			input := f.validInput()
			if tc.mutate != nil {
				tc.mutate(&input)
			}
			actor := tc.actor
			if actor == uuid.Nil && tc.name != "nil actor" {
				actor = f.alice
			}
			_, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
				return Create(ctx, q, actor, input)
			})
			ae := assertSettlementAppError(t, err, tc.status, tc.code)
			if tc.field != "" {
				assertSettlementFieldError(t, ae, tc.field)
			}
			assertNoSettlementSecrets(t, "validation error detail", ae.Detail,
				"Secret settlement note", "12345", "Secret Settlement Group", "alice@example.com",
				"bob@example.com", f.alice.String(), f.outsider.String())
		})
	}

	// Rejected creates must not write any settlement/activity/change rows.
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM settlements`); n != 0 {
		t.Fatalf("rejected creates wrote %d settlement rows", n)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM change_log`); n != 0 {
		t.Fatalf("rejected creates wrote %d change_log rows", n)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity`); n != 0 {
		t.Fatalf("rejected creates wrote %d activity rows", n)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("rejected creates wrote %d outbox rows", n)
	}
}

func TestSettlementDuplicateIDReturnsAlreadyExists(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()
	input := f.validInput()
	_ = createSettlementForTest(t, f, f.alice, input)
	duplicate := input
	duplicate.AmountMinor = 999
	duplicate.Note = nil
	_, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Create(ctx, q, f.bob, duplicate)
	})
	ae := assertSettlementAppError(t, err, 409, "already_exists")
	assertNoSettlementSecrets(t, "already exists detail", ae.Detail,
		"Secret settlement note", "12345", "999", "Secret Settlement Group", f.alice.String(), f.bob.String())
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM settlements`); n != 1 {
		t.Fatalf("duplicate create left %d settlement rows, want 1", n)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE type = 'settlement_recorded'`); n != 1 {
		t.Fatalf("duplicate create left %d settlement_recorded activities, want 1", n)
	}
}

func TestSettlementUpdateRulesAndConflicts(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()
	created := createSettlementForTest(t, f, f.alice, f.validInput())

	updateInput := func() SettlementInput {
		return SettlementInput{
			GroupID:        f.groupID,
			FromUserID:     f.bob,
			ToUserID:       f.carol,
			AmountMinor:    2222,
			SettlementDate: "2026-12-21",
			Note:           settlementNote("Updated Secret Note"),
		}
	}

	// Non-member, left member and unknown settlements collapse to 404 not_member.
	_, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.outsider, created.ID, updateInput(), 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.leftMember, created.ID, updateInput(), 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, idgen.NewUUIDv7(), updateInput(), 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, uuid.MustParse("550e8400-e29b-41d4-a716-446655440000"), updateInput(), 1)
	})
	ae := assertSettlementAppError(t, err, 400, "validation_error")
	assertSettlementFieldError(t, ae, "id")

	// Group mismatch is validation_error and never moves the settlement.
	mismatch := updateInput()
	mismatch.GroupID = f.otherGroupID
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, created.ID, mismatch, 1)
	})
	ae = assertSettlementAppError(t, err, 400, "validation_error")
	assertSettlementFieldError(t, ae, "group_id")
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM settlements WHERE id = $1 AND group_id = $2 AND version = 1`, created.ID, f.groupID); n != 1 {
		t.Fatal("group mismatch moved or mutated the settlement")
	}

	// base_version must be >= 1.
	for _, baseVersion := range []int{0, -1} {
		_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
			return Update(ctx, q, f.alice, created.ID, updateInput(), baseVersion)
		})
		ae = assertSettlementAppError(t, err, 400, "validation_error")
		assertSettlementFieldError(t, ae, "base_version")
	}

	// Update validates members and fields too.
	badUpdate := updateInput()
	badUpdate.AmountMinor = 0
	badUpdate.ToUserID = badUpdate.FromUserID
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, created.ID, badUpdate, 1)
	})
	ae = assertSettlementAppError(t, err, 400, "validation_error")
	assertSettlementFieldError(t, ae, "amount_minor")
	assertSettlementFieldError(t, ae, "to_user_id")

	// Simulate a concurrent change by Bob: bump the row and append a settlement
	// change row, then a later unrelated group change by Carol. The conflict
	// actor must come from the latest settlement change row only.
	_, err = f.pool.Exec(ctx, `UPDATE settlements SET version = 5 WHERE id = $1`, created.ID)
	requireNoSettlementError(t, err, "bump settlement version fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'settlement', $2, 'upsert', 5, $3)`, f.groupID, created.ID, f.bob)
	requireNoSettlementError(t, err, "insert settlement change fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.carol)
	requireNoSettlementError(t, err, "insert group change fixture")

	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, created.ID, updateInput(), 1)
	})
	ae = assertSettlementAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 5 {
		t.Fatalf("conflict current_version = %v, want 5", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil {
		t.Fatalf("active conflict current_deleted = %v, want nil", *ae.CurrentDeleted)
	}
	if ae.ActorID == nil || *ae.ActorID != f.bob {
		t.Fatalf("conflict actor_id = %v, want bob %s", ae.ActorID, f.bob)
	}
	if len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict field errors = %+v, want none", ae.FieldErrors)
	}
	assertNoSettlementSecrets(t, "update conflict detail", ae.Detail,
		"Updated Secret Note", "2222", "Secret settlement note", "12345", f.alice.String(), f.outsider.String())

	// Successful update by another active member keeps created_by and bumps to 6.
	updated, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.bob, created.ID, updateInput(), 5)
	})
	requireNoSettlementError(t, err, "Update after conflict")
	if updated.Version != 6 || updated.CreatedBy != f.alice || updated.AmountMinor != 2222 ||
		updated.FromUserID != f.bob || updated.ToUserID != f.carol || updated.Note == nil ||
		*updated.Note != "Updated Secret Note" || updated.SettlementDate != "2026-12-21" {
		t.Fatalf("updated settlement = %+v", updated)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); n != 1 {
		t.Fatalf("activity rows after update = %d, want 1", n)
	}
	if n := countSettlementRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); n != 1 {
		t.Fatalf("outbox rows after update = %d, want 1", n)
	}
}

func TestSettlementUpdateConflictWithoutSettlementChangeRowOmitsActor(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()
	settlementID := idgen.NewUUIDv7()
	_, err := f.pool.Exec(ctx,
		`INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, created_by)
		 VALUES ($1, $2, $3, $4, 1000, 'EUR', '2026-12-19', $3)`,
		settlementID, f.groupID, f.alice, f.bob)
	requireNoSettlementError(t, err, "insert settlement fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.bob)
	requireNoSettlementError(t, err, "insert group change fixture")
	input := SettlementInput{
		GroupID:        f.groupID,
		FromUserID:     f.alice,
		ToUserID:       f.bob,
		AmountMinor:    1000,
		SettlementDate: "2026-12-19",
	}
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Update(ctx, q, f.alice, settlementID, input, 99)
	})
	ae := assertSettlementAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 1 {
		t.Fatalf("conflict current_version = %v, want 1", ae.CurrentVersion)
	}
	if ae.ActorID != nil {
		t.Fatalf("conflict actor_id = %v, want nil (no settlement change row)", ae.ActorID)
	}
}

func TestSettlementDeleteRulesAndConflicts(t *testing.T) {
	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()
	created := createSettlementForTest(t, f, f.alice, f.validInput())

	// Access errors collapse to 404 not_member.
	_, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.outsider, created.ID, 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.leftMember, created.ID, 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, idgen.NewUUIDv7(), 1)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, uuid.MustParse("550e8400-e29b-41d4-a716-446655440000"), 1)
	})
	ae := assertSettlementAppError(t, err, 400, "validation_error")
	assertSettlementFieldError(t, ae, "id")

	// base_version must be >= 1.
	for _, baseVersion := range []int{0, -1} {
		_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, f.alice, created.ID, baseVersion)
		})
		ae = assertSettlementAppError(t, err, 400, "validation_error")
		assertSettlementFieldError(t, ae, "base_version")
	}

	// Simulate version 4 changed by Bob (settlement change row), then a later
	// group change by Carol so the actor query must be scoped to the settlement.
	_, err = f.pool.Exec(ctx, `UPDATE settlements SET version = 4 WHERE id = $1`, created.ID)
	requireNoSettlementError(t, err, "bump settlement version fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'settlement', $2, 'upsert', 4, $3)`, f.groupID, created.ID, f.bob)
	requireNoSettlementError(t, err, "insert settlement change fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 3, $2)`, f.groupID, f.carol)
	requireNoSettlementError(t, err, "insert group change fixture")

	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, created.ID, 1)
	})
	ae = assertSettlementAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 4 {
		t.Fatalf("delete conflict current_version = %v, want 4", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil {
		t.Fatalf("delete conflict current_deleted = %v, want nil", *ae.CurrentDeleted)
	}
	if ae.ActorID == nil || *ae.ActorID != f.bob {
		t.Fatalf("delete conflict actor_id = %v, want bob %s", ae.ActorID, f.bob)
	}
	assertNoSettlementSecrets(t, "delete conflict detail", ae.Detail,
		"Secret settlement note", "12345", "Secret Settlement Group", f.alice.String(), f.outsider.String())
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM settlements WHERE id = $1 AND deleted_at IS NULL AND version = 4`, created.ID); n != 1 {
		t.Fatal("conflicted delete mutated the settlement")
	}

	// Successful delete at version 4 -> version 5 by Bob.
	deleted, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, created.ID, 4)
	})
	requireNoSettlementError(t, err, "Delete")
	if deleted.ID != created.ID || !deleted.Deleted || deleted.Version != 5 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	if n := countSettlementRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'settlement' AND entity_id = $2
		 AND op = 'delete' AND entity_version = 5 AND actor_id = $3`,
		f.groupID, created.ID, f.bob); n != 1 {
		t.Fatalf("delete change rows = %d, want 1", n)
	}

	// Non-member still gets not_member on a deleted settlement.
	_, err = withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.outsider, created.ID, 5)
	})
	_ = assertSettlementAppError(t, err, 404, "not_member")
}

func TestSettlementDateAndTimestampsPreservePlainDateUTC(t *testing.T) {
	oldLocal := time.Local
	time.Local = time.FixedZone("FarAhead", 14*60*60)
	t.Cleanup(func() { time.Local = oldLocal })

	f := newSettlementFixture(t, "EUR")
	ctx := context.Background()
	input := f.validInput()
	input.SettlementDate = "2026-12-19"
	input.Note = nil
	created, err := withSettlementTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Settlement, error) {
		return Create(ctx, q, f.alice, input)
	})
	requireNoSettlementError(t, err, "Create date test")
	if created.SettlementDate != "2026-12-19" {
		t.Fatalf("settlement date = %q, want 2026-12-19 unchanged", created.SettlementDate)
	}
	if created.CreatedAt.Location() != time.UTC || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}
	var storedDate string
	requireNoSettlementError(t, f.pool.QueryRow(ctx,
		`SELECT to_char(settlement_date, 'YYYY-MM-DD') FROM settlements WHERE id = $1`, input.ID).Scan(&storedDate),
		"load stored settlement date")
	if storedDate != "2026-12-19" {
		t.Fatalf("stored settlement date = %q, want 2026-12-19", storedDate)
	}
	raw, err := json.Marshal(created)
	requireNoSettlementError(t, err, "marshal date settlement")
	if !strings.Contains(string(raw), `"settlement_date":"2026-12-19"`) {
		t.Fatalf("marshalled settlement date = %s", raw)
	}
	if got := created.CreatedAt.Format(time.RFC3339); !strings.HasSuffix(got, "Z") {
		t.Fatalf("created_at RFC3339 = %q, want UTC Z suffix", got)
	}
}

func TestSettlementHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}

	active := map[uuid.UUID]struct{}{userID: {}, otherID: {}}
	valid := SettlementInput{
		ID: settlementID, GroupID: groupID, FromUserID: userID, ToUserID: otherID,
		AmountMinor: 100, SettlementDate: "2026-12-19",
	}
	if _, err := validateSettlement(valid, "EUR", active); err != nil {
		t.Fatalf("validateSettlement(valid) error = %v", err)
	}
	if _, err := validateSettlement(valid, "ZZZ", active); err == nil {
		t.Fatal("validateSettlement(unsupported currency) error = nil")
	}

	if _, err := Create(nilCtx, nil, userID, valid); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, valid); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, settlementID, valid, 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, settlementID, valid, 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, settlementID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, settlementID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestSettlementDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")
	valid := SettlementInput{
		ID: settlementID, GroupID: groupID, FromUserID: userID, ToUserID: otherID,
		AmountMinor: 100, SettlementDate: "2026-12-19",
	}
	if _, err := Create(ctx, q, userID, valid); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, settlementID, valid, 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, settlementID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
