package expenses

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

type expenseFixture struct {
	pool         *pgxpool.Pool
	alice        uuid.UUID
	bob          uuid.UUID
	carol        uuid.UUID // active member used for split-mode and multi-payer tests
	leftMember   uuid.UUID
	outsider     uuid.UUID
	groupID      uuid.UUID
	otherGroupID uuid.UUID
}

func requireNoError(t *testing.T, err error, what string) {
	t.Helper()
	if err != nil {
		t.Fatalf("%s: %v", what, err)
	}
}

func assertAppError(t *testing.T, err error, status int, code string) *apperr.Error {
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

func assertFieldError(t *testing.T, ae *apperr.Error, field string) {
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

func assertNoFixtureSecrets(t *testing.T, label, text string, secrets ...string) {
	t.Helper()
	for _, secret := range secrets {
		if secret != "" && strings.Contains(text, secret) {
			t.Errorf("%s leaked fixture value %q: %s", label, secret, text)
		}
	}
}

func withExpenseTx[T any](t *testing.T, ctx context.Context, pool *pgxpool.Pool, fn func(ctx context.Context, q *store.Queries) (T, error)) (T, error) {
	t.Helper()
	var out T
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		out, err = fn(ctx, q)
		return err
	})
	return out, err
}

func insertExpenseProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, name string) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`,
		id, email, name)
	requireNoError(t, err, "insert profile fixture")
}

func insertExpenseGroup(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name, currency string, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		 VALUES ($1, $2, $3, 'plane', 1, true, $4, CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, name, currency, owner, deleted)
	requireNoError(t, err, "insert group fixture")
}

func insertExpenseMembership(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left)
	requireNoError(t, err, "insert membership fixture")
}

func newExpenseFixture(t *testing.T, currency string) expenseFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	ctx := context.Background()
	f := expenseFixture{
		pool:       pool,
		alice:      idgen.NewUUIDv7(),
		bob:        idgen.NewUUIDv7(),
		carol:      idgen.NewUUIDv7(),
		leftMember: idgen.NewUUIDv7(),
		outsider:   idgen.NewUUIDv7(),
		groupID:    idgen.NewUUIDv7(),
	}
	insertExpenseProfile(t, pool, f.alice, "alice@example.com", "Alice Fixture")
	insertExpenseProfile(t, pool, f.bob, "bob@example.com", "Bob Fixture")
	insertExpenseProfile(t, pool, f.carol, "carol@example.com", "Carol Fixture")
	insertExpenseProfile(t, pool, f.leftMember, "left@example.com", "Left Fixture")
	insertExpenseProfile(t, pool, f.outsider, "outsider@example.com", "Outsider Fixture")
	insertExpenseGroup(t, pool, f.groupID, f.alice, "Secret Trip Group", currency, false)
	insertExpenseMembership(t, pool, f.groupID, f.alice, "owner", false)
	insertExpenseMembership(t, pool, f.groupID, f.bob, "member", false)
	insertExpenseMembership(t, pool, f.groupID, f.carol, "member", false)
	insertExpenseMembership(t, pool, f.groupID, f.leftMember, "member", true)

	f.otherGroupID = idgen.NewUUIDv7()
	insertExpenseGroup(t, pool, f.otherGroupID, f.alice, "Other Secret Group", currency, false)
	insertExpenseMembership(t, pool, f.otherGroupID, f.alice, "owner", false)
	insertExpenseMembership(t, pool, f.otherGroupID, f.bob, "member", false)
	insertExpenseMembership(t, pool, f.otherGroupID, f.carol, "member", false)
	insertExpenseMembership(t, pool, f.otherGroupID, f.leftMember, "member", true)

	if _, err := pool.Exec(ctx, `SELECT 1`); err != nil {
		t.Fatalf("fixture pool ping: %v", err)
	}
	return f
}

func notesPtr(s string) *string { return &s }

func int64Ptr(v int64) *int64 { return &v }

func (f expenseFixture) validEqualInput() ExpenseInput {
	return ExpenseInput{
		ID:          idgen.NewUUIDv7(),
		GroupID:     f.groupID,
		Description: "Secret Dinner",
		AmountMinor: 1000,
		Category:    "food_drink",
		ExpenseDate: "2026-12-19",
		Notes:       notesPtr("Secret note text"),
		SplitMode:   "equal",
		Payers:      []PayerInput{{UserID: f.alice, AmountMinor: 1000}},
		Splits: []SplitInput{
			{UserID: f.alice, AmountMinor: 500},
			{UserID: f.bob, AmountMinor: 500},
		},
	}
}

func createExpenseForTest(t *testing.T, f expenseFixture, actor uuid.UUID, input ExpenseInput) Expense {
	t.Helper()
	created, err := withExpenseTx(t, context.Background(), f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Create(ctx, q, actor, input)
	})
	requireNoError(t, err, "create expense fixture")
	return created
}

func countExpenseRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int64 {
	t.Helper()
	var n int64
	requireNoError(t, pool.QueryRow(context.Background(), query, args...).Scan(&n), "count rows")
	return n
}

type activityRow struct {
	ID        uuid.UUID
	Type      string
	ActorID   uuid.UUID
	ExpenseID *uuid.UUID
	Payload   map[string]any
}

func latestActivity(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) activityRow {
	t.Helper()
	var row activityRow
	var raw []byte
	requireNoError(t, pool.QueryRow(context.Background(),
		`SELECT id, type, actor_id, expense_id, payload FROM activity
		 WHERE group_id = $1 AND type = $2 ORDER BY created_at DESC, id DESC LIMIT 1`,
		groupID, typ).Scan(&row.ID, &row.Type, &row.ActorID, &row.ExpenseID, &raw), "load latest activity")
	requireNoError(t, json.Unmarshal(raw, &row.Payload), "decode activity payload")
	return row
}

type outboxRow struct {
	Type    string
	ActorID uuid.UUID
	Payload map[string]any
}

func latestOutbox(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) outboxRow {
	t.Helper()
	var row outboxRow
	var raw []byte
	requireNoError(t, pool.QueryRow(context.Background(),
		`SELECT type, actor_id, payload FROM notification_outbox
		 WHERE group_id = $1 AND type = $2 ORDER BY id DESC LIMIT 1`,
		groupID, typ).Scan(&row.Type, &row.ActorID, &raw), "load latest outbox")
	requireNoError(t, json.Unmarshal(raw, &row.Payload), "decode outbox payload")
	return row
}

func activityChangeSeq(t *testing.T, pool *pgxpool.Pool, activityID uuid.UUID) int64 {
	t.Helper()
	var seq int64
	requireNoError(t, pool.QueryRow(context.Background(),
		`SELECT seq FROM change_log WHERE entity_type = 'activity' AND entity_id = $1 ORDER BY seq DESC LIMIT 1`,
		activityID).Scan(&seq), "load activity change seq")
	return seq
}

func assertActivityPayload(t *testing.T, payload map[string]any, description string, amount int64, currency, splitMode string) {
	t.Helper()
	if len(payload) != 4 {
		t.Fatalf("activity payload keys = %v, want 4 keys", payload)
	}
	if payload["description"] != description || payload["amount_minor"] != float64(amount) ||
		payload["currency"] != currency || payload["split_mode"] != splitMode {
		t.Fatalf("activity payload = %v, want description=%q amount=%d currency=%q split_mode=%q",
			payload, description, amount, currency, splitMode)
	}
}

func assertExpenseOutbox(t *testing.T, payload map[string]any, expenseID, groupID uuid.UUID, description string, amount int64, currency, splitMode string, seq int64) {
	t.Helper()
	if len(payload) != 7 {
		t.Fatalf("outbox payload keys = %v, want 7 keys", payload)
	}
	if payload["expense_id"] != expenseID.String() || payload["group_id"] != groupID.String() ||
		payload["description"] != description || payload["amount_minor"] != float64(amount) ||
		payload["currency"] != currency || payload["split_mode"] != splitMode ||
		payload["seq"] != float64(seq) {
		t.Fatalf("outbox payload = %v, want expense=%s group=%s desc=%q amount=%d currency=%q mode=%q seq=%d",
			payload, expenseID, groupID, description, amount, currency, splitMode, seq)
	}
}

func TestCreateUpdateDeleteExpenseLifecycle(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()

	input := f.validEqualInput()
	created, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Create(ctx, q, f.alice, input)
	})
	requireNoError(t, err, "Create")
	if created.ID != input.ID || created.GroupID != f.groupID || created.Description != "Secret Dinner" ||
		created.AmountMinor != 1000 || created.Currency != "EUR" || created.Category != "food_drink" ||
		created.ExpenseDate != "2026-12-19" || created.Notes == nil || *created.Notes != "Secret note text" ||
		created.SplitMode != "equal" || created.CreatedBy != f.alice || created.Version != 1 {
		t.Fatalf("created expense = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}
	if len(created.Payers) != 1 || created.Payers[0].UserID != f.alice || created.Payers[0].AmountMinor != 1000 {
		t.Fatalf("created payers = %+v", created.Payers)
	}
	if len(created.Splits) != 2 {
		t.Fatalf("created splits = %+v", created.Splits)
	}
	splitAmounts := map[uuid.UUID]int64{}
	for _, s := range created.Splits {
		splitAmounts[s.UserID] = s.AmountMinor
		if s.InputValue != nil {
			t.Fatalf("equal split input_value = %v, want nil", *s.InputValue)
		}
	}
	if splitAmounts[f.alice] != 500 || splitAmounts[f.bob] != 500 {
		t.Fatalf("created split amounts = %v", splitAmounts)
	}
	rawJSON, err := json.Marshal(created)
	requireNoError(t, err, "marshal created expense")
	if !strings.Contains(string(rawJSON), `"expense_date":"2026-12-19"`) {
		t.Fatalf("expense JSON date not plain: %s", rawJSON)
	}

	// Stored child rows.
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, input.ID); n != 1 {
		t.Fatalf("stored payer rows = %d, want 1", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, input.ID); n != 2 {
		t.Fatalf("stored split rows = %d, want 2", n)
	}

	// change_log, activity and outbox rows for create.
	var changeCount int64
	requireNoError(t, f.pool.QueryRow(ctx,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'expense' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 1 AND actor_id = $3`,
		f.groupID, input.ID, f.alice).Scan(&changeCount), "count expense change rows")
	if changeCount != 1 {
		t.Fatalf("create expense change rows = %d, want 1", changeCount)
	}
	act := latestActivity(t, f.pool, f.groupID, "expense_added")
	if act.ActorID != f.alice || act.ExpenseID == nil || *act.ExpenseID != input.ID {
		t.Fatalf("expense_added activity = %+v", act)
	}
	assertActivityPayload(t, act.Payload, "Secret Dinner", 1000, "EUR", "equal")
	actSeq := activityChangeSeq(t, f.pool, act.ID)
	ob := latestOutbox(t, f.pool, f.groupID, "expense_added")
	if ob.ActorID != f.alice {
		t.Fatalf("expense_added outbox actor = %s, want %s", ob.ActorID, f.alice)
	}
	assertExpenseOutbox(t, ob.Payload, input.ID, f.groupID, "Secret Dinner", 1000, "EUR", "equal", actSeq)

	// Update is a full replacement by another active member.
	updateInput := ExpenseInput{
		GroupID:     f.groupID,
		Description: "Updated Secret Lunch",
		AmountMinor: 2000,
		Category:    "travel",
		ExpenseDate: "2026-12-20",
		Notes:       nil,
		SplitMode:   "exact",
		Payers: []PayerInput{
			{UserID: f.alice, AmountMinor: 1500},
			{UserID: f.bob, AmountMinor: 500},
		},
		Splits: []SplitInput{
			{UserID: f.alice, AmountMinor: 1200},
			{UserID: f.bob, AmountMinor: 800},
		},
	}
	updated, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.bob, input.ID, updateInput, 1)
	})
	requireNoError(t, err, "Update")
	if updated.ID != input.ID || updated.GroupID != f.groupID || updated.Description != "Updated Secret Lunch" ||
		updated.AmountMinor != 2000 || updated.Currency != "EUR" || updated.Category != "travel" ||
		updated.ExpenseDate != "2026-12-20" || updated.Notes != nil || updated.SplitMode != "exact" ||
		updated.CreatedBy != f.alice || updated.Version != 2 {
		t.Fatalf("updated expense = %+v", updated)
	}
	if !updated.CreatedAt.Equal(created.CreatedAt) || updated.UpdatedAt.Before(created.UpdatedAt) {
		t.Fatalf("updated timestamps created=%v/%v updated=%v/%v", created.CreatedAt, updated.CreatedAt, created.UpdatedAt, updated.UpdatedAt)
	}
	if len(updated.Payers) != 2 || len(updated.Splits) != 2 {
		t.Fatalf("updated children payers=%+v splits=%+v", updated.Payers, updated.Splits)
	}
	updatedPayers := map[uuid.UUID]int64{}
	for _, p := range updated.Payers {
		updatedPayers[p.UserID] = p.AmountMinor
	}
	if updatedPayers[f.alice] != 1500 || updatedPayers[f.bob] != 500 {
		t.Fatalf("updated payers = %v", updatedPayers)
	}
	updatedSplits := map[uuid.UUID]int64{}
	for _, s := range updated.Splits {
		updatedSplits[s.UserID] = s.AmountMinor
		if s.InputValue != nil {
			t.Fatalf("exact split input_value = %v, want nil", *s.InputValue)
		}
	}
	if updatedSplits[f.alice] != 1200 || updatedSplits[f.bob] != 800 {
		t.Fatalf("updated splits = %v", updatedSplits)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, input.ID); n != 2 {
		t.Fatalf("updated payer rows = %d, want 2", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, input.ID); n != 2 {
		t.Fatalf("updated split rows = %d, want 2", n)
	}
	if n := countExpenseRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'expense' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 2 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("update expense change rows = %d, want 1", n)
	}
	act = latestActivity(t, f.pool, f.groupID, "expense_updated")
	if act.ActorID != f.bob || act.ExpenseID == nil || *act.ExpenseID != input.ID {
		t.Fatalf("expense_updated activity = %+v", act)
	}
	assertActivityPayload(t, act.Payload, "Updated Secret Lunch", 2000, "EUR", "exact")
	actSeq = activityChangeSeq(t, f.pool, act.ID)
	ob = latestOutbox(t, f.pool, f.groupID, "expense_updated")
	if ob.ActorID != f.bob {
		t.Fatalf("expense_updated outbox actor = %s, want %s", ob.ActorID, f.bob)
	}
	assertExpenseOutbox(t, ob.Payload, input.ID, f.groupID, "Updated Secret Lunch", 2000, "EUR", "exact", actSeq)

	// Delete soft-deletes, bumps version, keeps payers/splits for history, and
	// records delete change/activity/outbox rows.
	deleted, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, input.ID, 2)
	})
	requireNoError(t, err, "Delete")
	if deleted.ID != input.ID || !deleted.Deleted || deleted.Version != 3 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expenses WHERE id = $1 AND version = 3 AND deleted_at IS NOT NULL`, input.ID); n != 1 {
		t.Fatal("expense not soft deleted with version 3")
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, input.ID); n != 2 {
		t.Fatalf("history payer rows after delete = %d, want 2", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, input.ID); n != 2 {
		t.Fatalf("history split rows after delete = %d, want 2", n)
	}
	if n := countExpenseRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'expense' AND entity_id = $2
		 AND op = 'delete' AND entity_version = 3 AND actor_id = $3`,
		f.groupID, input.ID, f.alice); n != 1 {
		t.Fatalf("delete expense change rows = %d, want 1", n)
	}
	act = latestActivity(t, f.pool, f.groupID, "expense_deleted")
	if act.ActorID != f.alice || act.ExpenseID == nil || *act.ExpenseID != input.ID {
		t.Fatalf("expense_deleted activity = %+v", act)
	}
	assertActivityPayload(t, act.Payload, "Updated Secret Lunch", 2000, "EUR", "exact")
	actSeq = activityChangeSeq(t, f.pool, act.ID)
	ob = latestOutbox(t, f.pool, f.groupID, "expense_deleted")
	assertExpenseOutbox(t, ob.Payload, input.ID, f.groupID, "Updated Secret Lunch", 2000, "EUR", "exact", actSeq)

	// Retaining children for history must not leak into balance/ledger queries.
	ledger, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) ([]store.ExpensePayer, error) {
		return q.ListGroupExpensePayers(ctx, f.groupID)
	})
	requireNoError(t, err, "list group expense payers")
	if len(ledger) != 0 {
		t.Fatalf("soft-deleted payers visible to ledger = %+v", ledger)
	}
	ledgerSplits, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) ([]store.ListGroupExpenseSplitsRow, error) {
		return q.ListGroupExpenseSplits(ctx, f.groupID)
	})
	requireNoError(t, err, "list group expense splits")
	if len(ledgerSplits) != 0 {
		t.Fatalf("soft-deleted splits visible to ledger = %+v", ledgerSplits)
	}

	// Soft-deleted expense still loads with its retained children.
	loaded, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return GetExpense(ctx, q, input.ID)
	})
	requireNoError(t, err, "GetExpense deleted")
	if loaded.Version != 3 || len(loaded.Payers) != 2 || len(loaded.Splits) != 2 {
		t.Fatalf("loaded deleted expense = %+v", loaded)
	}

	// Deleting an already-deleted expense returns the current tombstone and
	// writes nothing new, even with a stale base_version.
	beforeChanges := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID)
	beforeActivity := countExpenseRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID)
	beforeOutbox := countExpenseRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID)
	again, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, input.ID, 1)
	})
	requireNoError(t, err, "Delete already deleted")
	if again.ID != input.ID || !again.Deleted || again.Version != 3 {
		t.Fatalf("already deleted result = %+v", again)
	}
	if got := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("already-deleted delete added change rows: %d -> %d", beforeChanges, got)
	}
	if got := countExpenseRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != beforeActivity {
		t.Fatalf("already-deleted delete added activity rows: %d -> %d", beforeActivity, got)
	}
	if got := countExpenseRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != beforeOutbox {
		t.Fatalf("already-deleted delete added outbox rows: %d -> %d", beforeOutbox, got)
	}

	// Updating a soft-deleted expense is conflict_version with current_deleted
	// metadata only, never entity data, and writes nothing.
	rejectedInput := f.validEqualInput()
	rejectedInput.GroupID = f.groupID
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, input.ID, rejectedInput, 3)
	})
	ae := assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentDeleted == nil || !*ae.CurrentDeleted {
		t.Fatalf("conflict current_deleted = %v, want true", ae.CurrentDeleted)
	}
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 3 {
		t.Fatalf("conflict current_version = %v, want 3", ae.CurrentVersion)
	}
	if ae.ActorID == nil || *ae.ActorID != f.alice {
		t.Fatalf("conflict actor_id = %v, want %s", ae.ActorID, f.alice)
	}
	if len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict field errors = %+v, want none", ae.FieldErrors)
	}
	assertNoFixtureSecrets(t, "conflict detail", ae.Detail, "Secret Dinner", "Secret note text", "1000", f.alice.String())
	if got := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("deleted-update conflict added change rows: %d -> %d", beforeChanges, got)
	}
}

func TestExpenseSplitModes(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()

	base := func() ExpenseInput {
		return ExpenseInput{
			ID:          idgen.NewUUIDv7(),
			GroupID:     f.groupID,
			Description: "Split Mode Secret",
			AmountMinor: 1000,
			Category:    "general",
			ExpenseDate: "2026-12-19",
			SplitMode:   "equal",
			Payers:      []PayerInput{{UserID: f.alice, AmountMinor: 1000}},
		}
	}

	cases := []struct {
		mode       string
		splits     []SplitInput
		wantAlice  int64
		wantBob    int64
		wantAliceV *int64
		wantBobV   *int64
	}{
		{
			mode: "equal",
			splits: []SplitInput{
				{UserID: f.alice, AmountMinor: 500},
				{UserID: f.bob, AmountMinor: 500},
			},
			wantAlice: 500, wantBob: 500,
		},
		{
			mode: "exact",
			splits: []SplitInput{
				{UserID: f.alice, AmountMinor: 333},
				{UserID: f.bob, AmountMinor: 667},
			},
			wantAlice: 333, wantBob: 667,
		},
		{
			mode: "percent",
			splits: []SplitInput{
				{UserID: f.alice, AmountMinor: 333, InputValue: int64Ptr(3333)},
				{UserID: f.bob, AmountMinor: 667, InputValue: int64Ptr(6667)},
			},
			wantAlice: 333, wantBob: 667, wantAliceV: int64Ptr(3333), wantBobV: int64Ptr(6667),
		},
		{
			mode: "shares",
			splits: []SplitInput{
				{UserID: f.alice, AmountMinor: 333, InputValue: int64Ptr(1)},
				{UserID: f.bob, AmountMinor: 667, InputValue: int64Ptr(2)},
			},
			wantAlice: 333, wantBob: 667, wantAliceV: int64Ptr(1), wantBobV: int64Ptr(2),
		},
	}

	for _, tc := range cases {
		t.Run(tc.mode, func(t *testing.T) {
			input := base()
			input.SplitMode = tc.mode
			input.Splits = tc.splits
			created, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
				return Create(ctx, q, f.alice, input)
			})
			requireNoError(t, err, "Create "+tc.mode)
			if created.SplitMode != tc.mode || created.Version != 1 {
				t.Fatalf("created split mode expense = %+v", created)
			}
			if len(created.Splits) != 2 {
				t.Fatalf("created splits = %+v", created.Splits)
			}
			byUser := map[uuid.UUID]Split{}
			for _, s := range created.Splits {
				byUser[s.UserID] = s
			}
			aliceSplit := byUser[f.alice]
			bobSplit := byUser[f.bob]
			if aliceSplit.AmountMinor != tc.wantAlice || bobSplit.AmountMinor != tc.wantBob {
				t.Fatalf("split amounts alice=%d bob=%d, want %d/%d", aliceSplit.AmountMinor, bobSplit.AmountMinor, tc.wantAlice, tc.wantBob)
			}
			if (aliceSplit.InputValue == nil) != (tc.wantAliceV == nil) ||
				(tc.wantAliceV != nil && *aliceSplit.InputValue != *tc.wantAliceV) {
				t.Fatalf("alice input_value = %v, want %v", aliceSplit.InputValue, tc.wantAliceV)
			}
			if (bobSplit.InputValue == nil) != (tc.wantBobV == nil) ||
				(tc.wantBobV != nil && *bobSplit.InputValue != *tc.wantBobV) {
				t.Fatalf("bob input_value = %v, want %v", bobSplit.InputValue, tc.wantBobV)
			}
			// Stored split rows preserve input_value (NULL vs numeric, never 0 for nil).
			var nullInputs int64
			var numericInputs int64
			requireNoError(t, f.pool.QueryRow(ctx,
				`SELECT count(*) FILTER (WHERE input_value IS NULL), count(*) FILTER (WHERE input_value IS NOT NULL)
				 FROM expense_splits WHERE expense_id = $1`, input.ID).Scan(&nullInputs, &numericInputs), "query split input values")
			if strings.HasPrefix(tc.mode, "p") || tc.mode == "shares" {
				if nullInputs != 0 || numericInputs != 2 {
					t.Fatalf("stored input_value counts null=%d numeric=%d, want 0/2", nullInputs, numericInputs)
				}
			} else if nullInputs != 2 || numericInputs != 0 {
				t.Fatalf("stored input_value counts null=%d numeric=%d, want 2/0", nullInputs, numericInputs)
			}
		})
	}
}

func TestExpenseCurrencyComesFromGroup(t *testing.T) {
	f := newExpenseFixture(t, "USD")
	ctx := context.Background()
	input := f.validEqualInput()
	created, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Create(ctx, q, f.alice, input)
	})
	requireNoError(t, err, "Create in USD group")
	if created.Currency != "USD" {
		t.Fatalf("created currency = %q, want group currency USD", created.Currency)
	}
	var stored string
	requireNoError(t, f.pool.QueryRow(ctx, `SELECT currency FROM expenses WHERE id = $1`, input.ID).Scan(&stored), "load stored currency")
	if stored != "USD" {
		t.Fatalf("stored currency = %q, want USD", stored)
	}
	updateInput := ExpenseInput{
		GroupID:     f.groupID,
		Description: "Updated USD Secret",
		AmountMinor: 500,
		Category:    "other",
		ExpenseDate: "2026-12-19",
		SplitMode:   "equal",
		Payers:      []PayerInput{{UserID: f.alice, AmountMinor: 500}},
		Splits:      []SplitInput{{UserID: f.alice, AmountMinor: 500}},
	}
	updated, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, input.ID, updateInput, 1)
	})
	requireNoError(t, err, "Update in USD group")
	if updated.Currency != "USD" {
		t.Fatalf("updated currency = %q, want group currency USD", updated.Currency)
	}
	// Replacing children from two splits down to one removes the old child row.
	if len(updated.Payers) != 1 || len(updated.Splits) != 1 {
		t.Fatalf("updated children after shrink = payers:%+v splits:%+v, want 1/1", updated.Payers, updated.Splits)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, input.ID); n != 1 {
		t.Fatalf("stored split rows after shrink = %d, want 1", n)
	}
}

func TestExpenseCreateValidationErrors(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()

	deletedGroup := idgen.NewUUIDv7()
	insertExpenseGroup(t, f.pool, deletedGroup, f.alice, "Deleted Secret Group", "EUR", true)
	insertExpenseMembership(t, f.pool, deletedGroup, f.alice, "owner", false)

	type testCase struct {
		name     string
		actor    uuid.UUID
		mutate   func(*ExpenseInput)
		status   int
		code     string
		field    string
		noFields bool
	}
	cases := []testCase{
		{name: "non-member actor", actor: f.outsider, status: 404, code: "not_member"},
		{name: "left actor", actor: f.leftMember, status: 404, code: "not_member"},
		{
			name: "deleted group", mutate: func(in *ExpenseInput) { in.GroupID = deletedGroup },
			status: 404, code: "not_member",
		},
		{
			name: "nonexistent group", mutate: func(in *ExpenseInput) { in.GroupID = idgen.NewUUIDv7() },
			status: 404, code: "not_member",
		},
		{
			name: "uuid v4 expense id", mutate: func(in *ExpenseInput) {
				in.ID = uuid.MustParse("550e8400-e29b-41d4-a716-446655440000")
			},
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "nil expense id", mutate: func(in *ExpenseInput) { in.ID = uuid.Nil },
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "empty description", mutate: func(in *ExpenseInput) { in.Description = "" },
			status: 400, code: "validation_error", field: "description",
		},
		{
			name: "description too long", mutate: func(in *ExpenseInput) { in.Description = strings.Repeat("d", 201) },
			status: 400, code: "validation_error", field: "description",
		},
		{
			name: "amount zero", mutate: func(in *ExpenseInput) { in.AmountMinor = 0 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "amount negative", mutate: func(in *ExpenseInput) { in.AmountMinor = -1 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "amount over max", mutate: func(in *ExpenseInput) { in.AmountMinor = 1_000_000_000_000 },
			status: 400, code: "validation_error", field: "amount_minor",
		},
		{
			name: "invalid category", mutate: func(in *ExpenseInput) { in.Category = "bogus" },
			status: 400, code: "validation_error", field: "category",
		},
		{
			name: "invalid calendar date", mutate: func(in *ExpenseInput) { in.ExpenseDate = "2026-02-30" },
			status: 400, code: "validation_error", field: "expense_date",
		},
		{
			name: "date with time", mutate: func(in *ExpenseInput) { in.ExpenseDate = "2026-12-19T00:00:00Z" },
			status: 400, code: "validation_error", field: "expense_date",
		},
		{
			name: "notes too long", mutate: func(in *ExpenseInput) { in.Notes = notesPtr(strings.Repeat("n", 2001)) },
			status: 400, code: "validation_error", field: "notes",
		},
		{
			name: "invalid split mode", mutate: func(in *ExpenseInput) { in.SplitMode = "weighted" },
			status: 400, code: "validation_error", field: "split_mode",
		},
		{
			name: "no payers", mutate: func(in *ExpenseInput) { in.Payers = nil },
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "duplicate payer", mutate: func(in *ExpenseInput) {
				in.Payers = []PayerInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.alice, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "left payer", mutate: func(in *ExpenseInput) {
				in.Payers = []PayerInput{{UserID: f.leftMember, AmountMinor: 1000}}
			},
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "outsider payer", mutate: func(in *ExpenseInput) {
				in.Payers = []PayerInput{{UserID: f.outsider, AmountMinor: 1000}}
			},
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "payer amount zero", mutate: func(in *ExpenseInput) {
				in.Payers = []PayerInput{{UserID: f.alice, AmountMinor: 0}}
			},
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "payer sum mismatch", mutate: func(in *ExpenseInput) {
				in.Payers = []PayerInput{
					{UserID: f.alice, AmountMinor: 400},
					{UserID: f.bob, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "payers",
		},
		{
			name: "no splits", mutate: func(in *ExpenseInput) { in.Splits = nil },
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "duplicate split", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.alice, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "left split participant", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.leftMember, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "outsider split participant", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.outsider, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "negative split amount", mutate: func(in *ExpenseInput) {
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: -1},
					{UserID: f.bob, AmountMinor: 1001},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "equal split with input value", mutate: func(in *ExpenseInput) {
				in.SplitMode = "equal"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(1)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(1)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "exact split with input value", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(1)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(1)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "percent missing input value", mutate: func(in *ExpenseInput) {
				in.SplitMode = "percent"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.bob, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "percent input value out of range", mutate: func(in *ExpenseInput) {
				in.SplitMode = "percent"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(10001)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(0)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "percent input values do not sum to 10000", mutate: func(in *ExpenseInput) {
				in.SplitMode = "percent"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(5000)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(4000)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "shares missing input value", mutate: func(in *ExpenseInput) {
				in.SplitMode = "shares"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500},
					{UserID: f.bob, AmountMinor: 500},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "shares input value out of range", mutate: func(in *ExpenseInput) {
				in.SplitMode = "shares"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(1_000_001)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(1)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "shares sum not positive", mutate: func(in *ExpenseInput) {
				in.SplitMode = "shares"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 500, InputValue: int64Ptr(0)},
					{UserID: f.bob, AmountMinor: 500, InputValue: int64Ptr(0)},
				}
			},
			status: 400, code: "validation_error", field: "splits",
		},
		{
			name: "equal allocation mismatch", mutate: func(in *ExpenseInput) {
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 400},
					{UserID: f.bob, AmountMinor: 600},
				}
			},
			status: 422, code: "allocation_mismatch", noFields: true,
		},
		{
			name: "percent allocation mismatch", mutate: func(in *ExpenseInput) {
				in.SplitMode = "percent"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 400, InputValue: int64Ptr(5000)},
					{UserID: f.bob, AmountMinor: 600, InputValue: int64Ptr(5000)},
				}
			},
			status: 422, code: "allocation_mismatch", noFields: true,
		},
		{
			name: "shares allocation mismatch", mutate: func(in *ExpenseInput) {
				in.SplitMode = "shares"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 400, InputValue: int64Ptr(1)},
					{UserID: f.bob, AmountMinor: 600, InputValue: int64Ptr(1)},
				}
			},
			status: 422, code: "allocation_mismatch", noFields: true,
		},
		{
			name: "exact split sum below total", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 400},
					{UserID: f.bob, AmountMinor: 500},
				}
			},
			status: 422, code: "allocation_mismatch", noFields: true,
		},
		{
			name: "exact split sum above total", mutate: func(in *ExpenseInput) {
				in.SplitMode = "exact"
				in.Splits = []SplitInput{
					{UserID: f.alice, AmountMinor: 600},
					{UserID: f.bob, AmountMinor: 500},
				}
			},
			status: 422, code: "allocation_mismatch", noFields: true,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			input := f.validEqualInput()
			if tc.mutate != nil {
				tc.mutate(&input)
			}
			actor := tc.actor
			if actor == uuid.Nil {
				actor = f.alice
			}
			_, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
				return Create(ctx, q, actor, input)
			})
			ae := assertAppError(t, err, tc.status, tc.code)
			if tc.field != "" {
				assertFieldError(t, ae, tc.field)
			}
			if tc.noFields && len(ae.FieldErrors) != 0 {
				t.Fatalf("field errors = %+v, want none", ae.FieldErrors)
			}
			assertNoFixtureSecrets(t, "validation error detail", ae.Detail,
				"Secret Dinner", "Secret note text", "alice@example.com", f.alice.String(), f.outsider.String())
			if tc.status == 422 && ae.Detail != "The declared split amounts do not match the split inputs." {
				t.Fatalf("allocation mismatch detail = %q, want generic detail", ae.Detail)
			}
		})
	}

	// Rejected creates must not write any expense or activity/change rows.
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expenses`); n != 0 {
		t.Fatalf("rejected creates wrote %d expense rows", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log`); n != 0 {
		t.Fatalf("rejected creates wrote %d change_log rows", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM activity`); n != 0 {
		t.Fatalf("rejected creates wrote %d activity rows", n)
	}
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("rejected creates wrote %d outbox rows", n)
	}
}

func TestExpenseUpdateRulesAndConflicts(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()
	created := createExpenseForTest(t, f, f.alice, f.validEqualInput())

	updateInput := func() ExpenseInput {
		return ExpenseInput{
			GroupID:     f.groupID,
			Description: "Updated Secret Dinner",
			AmountMinor: 1200,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			Notes:       notesPtr("Secret updated note"),
			SplitMode:   "equal",
			Payers:      []PayerInput{{UserID: f.alice, AmountMinor: 1200}},
			Splits: []SplitInput{
				{UserID: f.alice, AmountMinor: 600},
				{UserID: f.bob, AmountMinor: 600},
			},
		}
	}

	// Non-member and unknown expenses collapse to 404 not_member.
	_, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.outsider, created.ID, updateInput(), 1)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.leftMember, created.ID, updateInput(), 1)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, idgen.NewUUIDv7(), updateInput(), 1)
	})
	_ = assertAppError(t, err, 404, "not_member")
	v4Input := updateInput()
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, uuid.MustParse("550e8400-e29b-41d4-a716-446655440000"), v4Input, 1)
	})
	ae := assertAppError(t, err, 400, "validation_error")
	assertFieldError(t, ae, "id")

	// Group mismatch is validation_error and never moves the expense.
	mismatch := updateInput()
	mismatch.GroupID = f.otherGroupID
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, created.ID, mismatch, 1)
	})
	ae = assertAppError(t, err, 400, "validation_error")
	assertFieldError(t, ae, "group_id")
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expenses WHERE id = $1 AND group_id = $2 AND version = 1`, created.ID, f.groupID); n != 1 {
		t.Fatal("group mismatch moved or mutated the expense")
	}

	// base_version must be >= 1.
	for _, baseVersion := range []int{0, -1} {
		_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
			return Update(ctx, q, f.alice, created.ID, updateInput(), baseVersion)
		})
		ae = assertAppError(t, err, 400, "validation_error")
		assertFieldError(t, ae, "base_version")
	}

	// Allocation validation also applies to updates.
	badAlloc := updateInput()
	badAlloc.SplitMode = "exact"
	badAlloc.Splits = []SplitInput{
		{UserID: f.alice, AmountMinor: 500},
		{UserID: f.bob, AmountMinor: 500},
	}
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, created.ID, badAlloc, 1)
	})
	ae = assertAppError(t, err, 422, "allocation_mismatch")
	assertNoFixtureSecrets(t, "update allocation detail", ae.Detail, "Updated Secret Dinner", "1200", f.alice.String())

	// Simulate a concurrent change by Bob: bump the row and append an expense
	// change row, then a later unrelated group change by Carol. The conflict
	// actor must come from the latest expense change row only.
	_, err = f.pool.Exec(ctx, `UPDATE expenses SET version = 5 WHERE id = $1`, created.ID)
	requireNoError(t, err, "bump expense version fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'expense', $2, 'upsert', 5, $3)`, f.groupID, created.ID, f.bob)
	requireNoError(t, err, "insert expense change fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.carol)
	requireNoError(t, err, "insert group change fixture")

	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, created.ID, updateInput(), 1)
	})
	ae = assertAppError(t, err, 409, "conflict_version")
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
	assertNoFixtureSecrets(t, "update conflict detail", ae.Detail,
		"Updated Secret Dinner", "Secret updated note", "1200", "Secret Dinner", f.alice.String())

	// Successful update by another active member keeps created_by and bumps to 6.
	updated, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.bob, created.ID, updateInput(), 5)
	})
	requireNoError(t, err, "Update after conflict")
	if updated.Version != 6 || updated.CreatedBy != f.alice || updated.Description != "Updated Secret Dinner" {
		t.Fatalf("updated expense = %+v", updated)
	}

	// Delete at version 6 -> version 7, then updating the deleted expense returns
	// current_deleted=true with the latest expense change actor and no entity data.
	deleted, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, created.ID, 6)
	})
	requireNoError(t, err, "Delete before update conflict")
	if deleted.Version != 7 {
		t.Fatalf("deleted version = %d, want 7", deleted.Version)
	}
	beforeChanges := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID)
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, created.ID, updateInput(), 7)
	})
	ae = assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentDeleted == nil || !*ae.CurrentDeleted {
		t.Fatalf("deleted update current_deleted = %v, want true", ae.CurrentDeleted)
	}
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 7 {
		t.Fatalf("deleted update current_version = %v, want 7", ae.CurrentVersion)
	}
	if ae.ActorID == nil || *ae.ActorID != f.alice {
		t.Fatalf("deleted update actor_id = %v, want alice %s", ae.ActorID, f.alice)
	}
	assertNoFixtureSecrets(t, "deleted update conflict detail", ae.Detail,
		"Updated Secret Dinner", "Secret updated note", "1200", f.alice.String())
	if got := countExpenseRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("deleted update conflict wrote change rows: %d -> %d", beforeChanges, got)
	}
}

func TestExpenseUpdateConflictWithoutExpenseChangeRowOmitsActor(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()
	expenseID := idgen.NewUUIDv7()
	_, err := f.pool.Exec(ctx,
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
		 VALUES ($1, $2, 'Fixture Expense', 1000, 'EUR', 'general', '2026-12-19', 'equal', $3)`,
		expenseID, f.groupID, f.alice)
	requireNoError(t, err, "insert expense fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.bob)
	requireNoError(t, err, "insert group change fixture")
	input := ExpenseInput{
		GroupID:     f.groupID,
		Description: "Updated Fixture",
		AmountMinor: 1000,
		Category:    "general",
		ExpenseDate: "2026-12-19",
		SplitMode:   "equal",
		Payers:      []PayerInput{{UserID: f.alice, AmountMinor: 1000}},
		Splits:      []SplitInput{{UserID: f.alice, AmountMinor: 1000}},
	}
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Update(ctx, q, f.alice, expenseID, input, 99)
	})
	ae := assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 1 {
		t.Fatalf("conflict current_version = %v, want 1", ae.CurrentVersion)
	}
	if ae.ActorID != nil {
		t.Fatalf("conflict actor_id = %v, want nil (no expense change row)", ae.ActorID)
	}
}

func TestExpenseDeleteRulesAndConflicts(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()
	created := createExpenseForTest(t, f, f.alice, f.validEqualInput())

	// Access errors collapse to 404 not_member.
	_, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.outsider, created.ID, 1)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.leftMember, created.ID, 1)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, idgen.NewUUIDv7(), 1)
	})
	_ = assertAppError(t, err, 404, "not_member")

	// base_version must be >= 1.
	for _, baseVersion := range []int{0, -1} {
		_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, f.alice, created.ID, baseVersion)
		})
		ae := assertAppError(t, err, 400, "validation_error")
		assertFieldError(t, ae, "base_version")
	}

	// Simulate version 4 changed by Bob (expense change row), then a later group
	// change by Carol so the actor query must be scoped to the expense row.
	_, err = f.pool.Exec(ctx, `UPDATE expenses SET version = 4 WHERE id = $1`, created.ID)
	requireNoError(t, err, "bump expense version fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'expense', $2, 'upsert', 4, $3)`, f.groupID, created.ID, f.bob)
	requireNoError(t, err, "insert expense change fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 3, $2)`, f.groupID, f.carol)
	requireNoError(t, err, "insert group change fixture")

	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, created.ID, 1)
	})
	ae := assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 4 {
		t.Fatalf("delete conflict current_version = %v, want 4", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil {
		t.Fatalf("delete conflict current_deleted = %v, want nil", *ae.CurrentDeleted)
	}
	if ae.ActorID == nil || *ae.ActorID != f.bob {
		t.Fatalf("delete conflict actor_id = %v, want bob %s", ae.ActorID, f.bob)
	}
	assertNoFixtureSecrets(t, "delete conflict detail", ae.Detail, "Secret Dinner", "Secret note text", "1000", f.alice.String())
	if n := countExpenseRows(t, f.pool, `SELECT count(*) FROM expenses WHERE id = $1 AND deleted_at IS NULL AND version = 4`, created.ID); n != 1 {
		t.Fatal("conflicted delete mutated the expense")
	}

	// Successful delete at version 4 -> version 5 by Bob.
	deleted, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, created.ID, 4)
	})
	requireNoError(t, err, "Delete")
	if deleted.ID != created.ID || !deleted.Deleted || deleted.Version != 5 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	if n := countExpenseRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'expense' AND entity_id = $2
		 AND op = 'delete' AND entity_version = 5 AND actor_id = $3`,
		f.groupID, created.ID, f.bob); n != 1 {
		t.Fatalf("delete change rows = %d, want 1", n)
	}
	act := latestActivity(t, f.pool, f.groupID, "expense_deleted")
	if act.ActorID != f.bob || act.ExpenseID == nil || *act.ExpenseID != created.ID {
		t.Fatalf("expense_deleted activity = %+v", act)
	}
	actSeq := activityChangeSeq(t, f.pool, act.ID)
	ob := latestOutbox(t, f.pool, f.groupID, "expense_deleted")
	if ob.ActorID != f.bob {
		t.Fatalf("expense_deleted outbox actor = %s, want %s", ob.ActorID, f.bob)
	}
	assertExpenseOutbox(t, ob.Payload, created.ID, f.groupID, "Secret Dinner", 1000, "EUR", "equal", actSeq)

	// Non-member still gets not_member on a deleted expense.
	_, err = withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.outsider, created.ID, 5)
	})
	_ = assertAppError(t, err, 404, "not_member")
}

func TestGetExpenseUnknownReturnsNotMember(t *testing.T) {
	f := newExpenseFixture(t, "EUR")
	_, err := withExpenseTx(t, context.Background(), f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return GetExpense(ctx, q, idgen.NewUUIDv7())
	})
	_ = assertAppError(t, err, 404, "not_member")
}

func TestExpenseDateAndTimestampsPreservePlainDateUTC(t *testing.T) {
	// Simulate a device far ahead of UTC running late on 2026-12-19: the
	// server receives the plain date and must never shift it.
	f := newExpenseFixture(t, "EUR")
	ctx := context.Background()
	input := f.validEqualInput()
	input.ExpenseDate = "2026-12-19"
	input.Notes = nil
	created, err := withExpenseTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Expense, error) {
		return Create(ctx, q, f.alice, input)
	})
	requireNoError(t, err, "Create date test")
	if created.ExpenseDate != "2026-12-19" {
		t.Fatalf("expense date = %q, want 2026-12-19 unchanged", created.ExpenseDate)
	}
	if created.CreatedAt.Location() != time.UTC || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}
	var storedDate string
	requireNoError(t, f.pool.QueryRow(ctx, `SELECT to_char(expense_date, 'YYYY-MM-DD') FROM expenses WHERE id = $1`, input.ID).Scan(&storedDate), "load stored expense date")
	if storedDate != "2026-12-19" {
		t.Fatalf("stored expense date = %q, want 2026-12-19", storedDate)
	}
	raw, err := json.Marshal(created)
	requireNoError(t, err, "marshal date expense")
	if !strings.Contains(string(raw), `"expense_date":"2026-12-19"`) {
		t.Fatalf("marshalled expense date = %s", raw)
	}
	if !strings.Contains(string(raw), `"created_at":"`) {
		t.Fatalf("marshalled expense missing created_at: %s", raw)
	}
	if got := created.CreatedAt.Format(time.RFC3339); !strings.HasSuffix(got, "Z") {
		t.Fatalf("created_at RFC3339 = %q, want UTC Z suffix", got)
	}
}

func TestExpenseHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}
	if _, err := expenseFromRow(store.GetExpenseWithChildrenRow{Payers: []byte("{invalid")}); err == nil {
		t.Fatal("expenseFromRow(invalid payers) error = nil")
	}
	if _, err := expenseFromRow(store.GetExpenseWithChildrenRow{Splits: []byte("{invalid")}); err == nil {
		t.Fatal("expenseFromRow(invalid splits) error = nil")
	}
	empty, err := expenseFromRow(store.GetExpenseWithChildrenRow{Payers: []byte("null"), Splits: []byte("null")})
	if err != nil || empty.Payers == nil || empty.Splits == nil {
		t.Fatalf("expenseFromRow(null children) = %+v, %v", empty, err)
	}

	active := map[uuid.UUID]struct{}{userID: {}}
	valid := ExpenseInput{
		ID: expenseID, GroupID: userID, Description: "Lunch", AmountMinor: 100,
		Category: "food_drink", ExpenseDate: "2026-12-19", SplitMode: "equal",
		Payers: []PayerInput{{UserID: userID, AmountMinor: 100}},
		Splits: []SplitInput{{UserID: userID, AmountMinor: 100}},
	}
	if _, err := validateExpense(valid, "EUR", active); err != nil {
		t.Fatalf("validateExpense(valid) error = %v", err)
	}
	if _, err := validateExpense(valid, "ZZZ", active); err == nil {
		t.Fatal("validateExpense(unsupported currency) error = nil")
	}

	if _, err := GetExpense(nilCtx, nil, expenseID); err == nil {
		t.Fatal("GetExpense(nil queries) error = nil")
	}
	if _, err := Create(nilCtx, nil, userID, valid); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, valid); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, expenseID, valid, 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, expenseID, valid, 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, expenseID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, expenseID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestExpenseDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	valid := ExpenseInput{
		ID: expenseID, GroupID: userID, Description: "Lunch", AmountMinor: 100,
		Category: "food_drink", ExpenseDate: "2026-12-19", SplitMode: "equal",
		Payers: []PayerInput{{UserID: userID, AmountMinor: 100}},
		Splits: []SplitInput{{UserID: userID, AmountMinor: 100}},
	}
	if _, err := GetExpense(ctx, q, expenseID); err == nil {
		t.Fatal("GetExpense(closed pool) error = nil")
	}
	if _, err := Create(ctx, q, userID, valid); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, expenseID, valid, 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, expenseID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
