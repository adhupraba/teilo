package comments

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

type commentFixture struct {
	pool           *pgxpool.Pool
	alice          uuid.UUID
	bob            uuid.UUID
	carol          uuid.UUID
	leftMember     uuid.UUID
	outsider       uuid.UUID
	groupID        uuid.UUID
	otherGroupID   uuid.UUID
	deletedGroupID uuid.UUID
	expenseID      uuid.UUID
	deletedExpense uuid.UUID
	otherExpenseID uuid.UUID
	deletedGroupEx uuid.UUID
}

func requireNoCommentError(t *testing.T, err error, what string) {
	t.Helper()
	if err != nil {
		t.Fatalf("%s: %v", what, err)
	}
}

func assertCommentAppError(t *testing.T, err error, status int, code string) *apperr.Error {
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

func assertCommentFieldError(t *testing.T, ae *apperr.Error, field string) {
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

func assertNoCommentSecrets(t *testing.T, label, text string, secrets ...string) {
	t.Helper()
	for _, secret := range secrets {
		if secret != "" && strings.Contains(text, secret) {
			t.Errorf("%s leaked fixture value %q: %s", label, secret, text)
		}
	}
}

func withCommentTx[T any](t *testing.T, ctx context.Context, pool *pgxpool.Pool, fn func(ctx context.Context, q *store.Queries) (T, error)) (T, error) {
	t.Helper()
	var out T
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		out, err = fn(ctx, q)
		return err
	})
	return out, err
}

func insertCommentProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, name string) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`,
		id, email, name)
	requireNoCommentError(t, err, "insert profile fixture")
}

func insertCommentGroup(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name string, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		 VALUES ($1, $2, 'EUR', 'plane', 1, true, $3, CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, name, owner, deleted)
	requireNoCommentError(t, err, "insert group fixture")
}

func insertCommentMembership(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left)
	requireNoCommentError(t, err, "insert membership fixture")
}

func insertCommentExpenseFixture(t *testing.T, pool *pgxpool.Pool, id, groupID, creator uuid.UUID, description string, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by, deleted_at)
		 VALUES ($1, $2, $3, 4200, 'EUR', 'food_drink', '2026-12-19', 'equal', $4,
		         CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, groupID, description, creator, deleted)
	requireNoCommentError(t, err, "insert expense fixture")
}

func newCommentFixture(t *testing.T) commentFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	f := commentFixture{
		pool:           pool,
		alice:          idgen.NewUUIDv7(),
		bob:            idgen.NewUUIDv7(),
		carol:          idgen.NewUUIDv7(),
		leftMember:     idgen.NewUUIDv7(),
		outsider:       idgen.NewUUIDv7(),
		groupID:        idgen.NewUUIDv7(),
		otherGroupID:   idgen.NewUUIDv7(),
		deletedGroupID: idgen.NewUUIDv7(),
		expenseID:      idgen.NewUUIDv7(),
		deletedExpense: idgen.NewUUIDv7(),
		otherExpenseID: idgen.NewUUIDv7(),
		deletedGroupEx: idgen.NewUUIDv7(),
	}
	insertCommentProfile(t, pool, f.alice, "alice@example.com", "Alice Fixture")
	insertCommentProfile(t, pool, f.bob, "bob@example.com", "Bob Fixture")
	insertCommentProfile(t, pool, f.carol, "carol@example.com", "Carol Fixture")
	insertCommentProfile(t, pool, f.leftMember, "left@example.com", "Left Fixture")
	insertCommentProfile(t, pool, f.outsider, "outsider@example.com", "Outsider Fixture")

	insertCommentGroup(t, pool, f.groupID, f.alice, "Secret Comment Group", false)
	insertCommentMembership(t, pool, f.groupID, f.alice, "owner", false)
	insertCommentMembership(t, pool, f.groupID, f.bob, "member", false)
	insertCommentMembership(t, pool, f.groupID, f.carol, "member", false)
	insertCommentMembership(t, pool, f.groupID, f.leftMember, "member", true)
	insertCommentExpenseFixture(t, pool, f.expenseID, f.groupID, f.alice, "Secret Commented Expense", false)
	insertCommentExpenseFixture(t, pool, f.deletedExpense, f.groupID, f.alice, "Deleted Secret Expense", true)

	insertCommentGroup(t, pool, f.otherGroupID, f.bob, "Other Secret Comment Group", false)
	insertCommentMembership(t, pool, f.otherGroupID, f.bob, "owner", false)
	insertCommentExpenseFixture(t, pool, f.otherExpenseID, f.otherGroupID, f.bob, "Other Secret Expense", false)

	insertCommentGroup(t, pool, f.deletedGroupID, f.alice, "Deleted Secret Comment Group", true)
	insertCommentMembership(t, pool, f.deletedGroupID, f.alice, "owner", false)
	insertCommentExpenseFixture(t, pool, f.deletedGroupEx, f.deletedGroupID, f.alice, "Deleted Group Expense", false)
	return f
}

func createCommentForTest(t *testing.T, f commentFixture, actor, expenseID uuid.UUID, body string) Comment {
	t.Helper()
	created, err := withCommentTx(t, context.Background(), f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, actor, expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: body})
	})
	requireNoCommentError(t, err, "create comment fixture")
	return created
}

func countCommentRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int64 {
	t.Helper()
	var n int64
	requireNoCommentError(t, pool.QueryRow(context.Background(), query, args...).Scan(&n), "count rows")
	return n
}

type commentActivityRow struct {
	ID        uuid.UUID
	Type      string
	ActorID   uuid.UUID
	ExpenseID *uuid.UUID
	CommentID *uuid.UUID
	Payload   map[string]any
}

func latestCommentActivity(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) commentActivityRow {
	t.Helper()
	var row commentActivityRow
	var raw []byte
	requireNoCommentError(t, pool.QueryRow(context.Background(),
		`SELECT id, type, actor_id, expense_id, comment_id, payload FROM activity
		 WHERE group_id = $1 AND type = $2 ORDER BY created_at DESC, id DESC LIMIT 1`,
		groupID, typ).Scan(&row.ID, &row.Type, &row.ActorID, &row.ExpenseID, &row.CommentID, &raw), "load latest activity")
	requireNoCommentError(t, json.Unmarshal(raw, &row.Payload), "decode activity payload")
	return row
}

type commentOutboxRow struct {
	Type    string
	ActorID uuid.UUID
	Payload map[string]any
}

func latestCommentOutbox(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) commentOutboxRow {
	t.Helper()
	var row commentOutboxRow
	var raw []byte
	requireNoCommentError(t, pool.QueryRow(context.Background(),
		`SELECT type, actor_id, payload FROM notification_outbox
		 WHERE group_id = $1 AND type = $2 ORDER BY id DESC LIMIT 1`,
		groupID, typ).Scan(&row.Type, &row.ActorID, &raw), "load latest outbox")
	requireNoCommentError(t, json.Unmarshal(raw, &row.Payload), "decode outbox payload")
	return row
}

func commentActivityChangeSeq(t *testing.T, pool *pgxpool.Pool, activityID uuid.UUID) int64 {
	t.Helper()
	var seq int64
	requireNoCommentError(t, pool.QueryRow(context.Background(),
		`SELECT seq FROM change_log WHERE entity_type = 'activity' AND entity_id = $1 ORDER BY seq DESC LIMIT 1`,
		activityID).Scan(&seq), "load activity change seq")
	return seq
}

func assertCommentActivityPayload(t *testing.T, payload map[string]any, expenseID uuid.UUID, body string) {
	t.Helper()
	if len(payload) != 2 {
		t.Fatalf("activity payload keys = %v, want 2 keys", payload)
	}
	if payload["expense_id"] != expenseID.String() || payload["body"] != body {
		t.Fatalf("activity payload = %v, want expense_id=%s body=%q", payload, expenseID, body)
	}
}

func assertCommentOutbox(t *testing.T, payload map[string]any, commentID, expenseID, groupID uuid.UUID, description string, seq int64) {
	t.Helper()
	if len(payload) != 5 {
		t.Fatalf("outbox payload keys = %v, want 5 keys", payload)
	}
	if payload["comment_id"] != commentID.String() || payload["expense_id"] != expenseID.String() ||
		payload["group_id"] != groupID.String() || payload["expense_description"] != description ||
		payload["seq"] != float64(seq) {
		t.Fatalf("outbox payload = %v, want comment=%s expense=%s group=%s description=%q seq=%d",
			payload, commentID, expenseID, groupID, description, seq)
	}
}

func TestCommentCreateUpdateDeleteLifecycleAndEffects(t *testing.T) {
	f := newCommentFixture(t)
	ctx := context.Background()

	input := CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Secret comment body"}
	created, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.bob, f.expenseID, input)
	})
	requireNoCommentError(t, err, "Create")
	if created.ID != input.ID || created.GroupID != f.groupID || created.ExpenseID != f.expenseID ||
		created.AuthorID != f.bob || created.Body != "Secret comment body" || created.Version != 1 {
		t.Fatalf("created comment = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}

	// Stored row, change_log, activity, and outbox on create.
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 1`, input.ID); n != 1 {
		t.Fatalf("stored comment rows = %d, want 1", n)
	}
	if n := countCommentRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'comment' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 1 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("create comment change rows = %d, want 1", n)
	}
	act := latestCommentActivity(t, f.pool, f.groupID, "comment_added")
	if act.ActorID != f.bob || act.ExpenseID == nil || *act.ExpenseID != f.expenseID ||
		act.CommentID == nil || *act.CommentID != input.ID {
		t.Fatalf("comment_added activity = %+v", act)
	}
	assertCommentActivityPayload(t, act.Payload, f.expenseID, "Secret comment body")
	actSeq := commentActivityChangeSeq(t, f.pool, act.ID)
	ob := latestCommentOutbox(t, f.pool, f.groupID, "comment_added")
	if ob.ActorID != f.bob {
		t.Fatalf("comment_added outbox actor = %s, want %s", ob.ActorID, f.bob)
	}
	assertCommentOutbox(t, ob.Payload, input.ID, f.expenseID, f.groupID, "Secret Commented Expense", actSeq)

	// Update by the author is a full replacement and writes only change_log
	// (no activity and no notification outbox).
	activityBefore := countCommentRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID)
	outboxBefore := countCommentRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID)
	updated, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, input.ID, "Updated Secret comment body", 1)
	})
	requireNoCommentError(t, err, "Update")
	if updated.ID != input.ID || updated.GroupID != f.groupID || updated.ExpenseID != f.expenseID ||
		updated.AuthorID != f.bob || updated.Body != "Updated Secret comment body" || updated.Version != 2 {
		t.Fatalf("updated comment = %+v", updated)
	}
	if !updated.CreatedAt.Equal(created.CreatedAt) || updated.UpdatedAt.Before(created.UpdatedAt) {
		t.Fatalf("updated timestamps created=%v/%v updated=%v/%v", created.CreatedAt, updated.CreatedAt, created.UpdatedAt, updated.UpdatedAt)
	}
	if n := countCommentRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'comment' AND entity_id = $2
		 AND op = 'upsert' AND entity_version = 2 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("update comment change rows = %d, want 1", n)
	}
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != activityBefore {
		t.Fatalf("update comment wrote activity rows: %d -> %d", activityBefore, got)
	}
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != outboxBefore {
		t.Fatalf("update comment wrote outbox rows: %d -> %d", outboxBefore, got)
	}

	// A non-author active member cannot update or delete the comment.
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.alice, input.ID, "Non-author Secret body", 2)
	})
	ae := assertCommentAppError(t, err, 403, "forbidden")
	assertNoCommentSecrets(t, "forbidden update detail", ae.Detail, "Secret comment body", "Non-author Secret body", f.bob.String())
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.alice, input.ID, 2)
	})
	ae = assertCommentAppError(t, err, 403, "forbidden")
	assertNoCommentSecrets(t, "forbidden delete detail", ae.Detail, "Secret comment body", "Updated Secret comment body", f.bob.String())
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 2 AND deleted_at IS NULL`, input.ID); n != 1 {
		t.Fatal("forbidden update/delete mutated the comment")
	}

	// Delete by the author soft-deletes, bumps version, writes change_log delete
	// only, and records no activity or push.
	deleted, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, input.ID, 2)
	})
	requireNoCommentError(t, err, "Delete")
	if deleted.ID != input.ID || !deleted.Deleted || deleted.Version != 3 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 3 AND deleted_at IS NOT NULL`, input.ID); n != 1 {
		t.Fatal("comment not soft deleted with version 3")
	}
	if n := countCommentRows(t, f.pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'comment' AND entity_id = $2
		 AND op = 'delete' AND entity_version = 3 AND actor_id = $3`,
		f.groupID, input.ID, f.bob); n != 1 {
		t.Fatalf("delete comment change rows = %d, want 1", n)
	}
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM activity WHERE group_id = $1`, f.groupID); got != activityBefore {
		t.Fatalf("delete comment wrote activity rows: %d -> %d", activityBefore, got)
	}
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, f.groupID); got != outboxBefore {
		t.Fatalf("delete comment wrote outbox rows: %d -> %d", outboxBefore, got)
	}

	// Deleting an already-deleted comment succeeds with the current version
	// and writes nothing new, even with a stale base_version.
	beforeChanges := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID)
	again, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, input.ID, 1)
	})
	requireNoCommentError(t, err, "Delete already deleted")
	if again.ID != input.ID || !again.Deleted || again.Version != 3 {
		t.Fatalf("already deleted result = %+v", again)
	}
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("already-deleted delete added change rows: %d -> %d", beforeChanges, got)
	}

	// Updating a soft-deleted comment returns conflict_version with
	// current_deleted=true, current_version and the latest comment-change actor
	// (bob from the delete), with no entity data and no writes.
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, input.ID, "Deleted Secret update", 3)
	})
	ae = assertCommentAppError(t, err, 409, "conflict_version")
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
	assertNoCommentSecrets(t, "conflict detail", ae.Detail, "Deleted Secret update", "Updated Secret comment body", f.bob.String())
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("deleted-update conflict added change rows: %d -> %d", beforeChanges, got)
	}
}

func TestCommentCreateRulesAndRejections(t *testing.T) {
	f := newCommentFixture(t)
	ctx := context.Background()

	// Non-member and left member cannot comment even on a real expense.
	_, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.outsider, f.expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Outsider Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.leftMember, f.expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Left Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")

	// Unknown expense, deleted expense, expense in another group, and expense
	// in a deleted group are all not_member.
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, idgen.NewUUIDv7(), CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Unknown Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.deletedExpense, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Deleted Expense Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.otherExpenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Other Group Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.deletedGroupEx, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Deleted Group Secret body"})
	})
	_ = assertCommentAppError(t, err, 404, "not_member")

	// Validation: actor, id, blank/whitespace-only, over-limit body.
	validID := idgen.NewUUIDv7()
	cases := []struct {
		name    string
		actor   uuid.UUID
		expense uuid.UUID
		input   CreateCommentInput
		status  int
		code    string
		field   string
	}{
		{
			name: "nil actor", actor: uuid.Nil, expense: f.expenseID,
			input:  CreateCommentInput{ID: validID, Body: "Secret body"},
			status: 400, code: "validation_error", field: "actor_id",
		},
		{
			name: "uuid v4 comment id", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: uuid.MustParse("550e8400-e29b-41d4-a716-446655440000"), Body: "Secret body"},
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "nil comment id", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: uuid.Nil, Body: "Secret body"},
			status: 400, code: "validation_error", field: "id",
		},
		{
			name: "empty body", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: validID, Body: ""},
			status: 400, code: "validation_error", field: "body",
		},
		{
			name: "whitespace-only body", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: validID, Body: " \t\n\r "},
			status: 400, code: "validation_error", field: "body",
		},
		{
			name: "unicode whitespace-only body", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: validID, Body: "\u00a0\u2003"},
			status: 400, code: "validation_error", field: "body",
		},
		{
			name: "body over limit", actor: f.alice, expense: f.expenseID,
			input:  CreateCommentInput{ID: validID, Body: strings.Repeat("c", 2001)},
			status: 400, code: "validation_error", field: "body",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
				return Create(ctx, q, tc.actor, tc.expense, tc.input)
			})
			ae := assertCommentAppError(t, err, tc.status, tc.code)
			if tc.field != "" {
				assertCommentFieldError(t, ae, tc.field)
			}
			assertNoCommentSecrets(t, "validation error detail", ae.Detail,
				"Secret body", "Deleted Expense Secret body", "Secret Comment Group", "Secret Commented Expense",
				"alice@example.com", "bob@example.com", f.alice.String())
		})
	}

	// Rejected creates wrote no comments, change rows, activity or outbox rows.
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments`); n != 0 {
		t.Fatalf("rejected creates wrote %d comment rows", n)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log`); n != 0 {
		t.Fatalf("rejected creates wrote %d change_log rows", n)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM activity`); n != 0 {
		t.Fatalf("rejected creates wrote %d activity rows", n)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("rejected creates wrote %d outbox rows", n)
	}

	// Boundary body lengths: exactly 1 and 2000 runes are accepted, and bodies
	// are preserved verbatim (not trimmed).
	one, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "x"})
	})
	requireNoCommentError(t, err, "Create one-char body")
	if one.Body != "x" || one.Version != 1 {
		t.Fatalf("one-char comment = %+v", one)
	}
	maxBody := strings.Repeat("é", 2000)
	maxComment, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: maxBody})
	})
	requireNoCommentError(t, err, "Create max body")
	if maxComment.Body != maxBody || maxComment.Version != 1 {
		t.Fatalf("max-body comment len=%d version=%d, want 2000/1", len(maxComment.Body), maxComment.Version)
	}
	spaced, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.expenseID, CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "  padded body  "})
	})
	requireNoCommentError(t, err, "Create padded body")
	if spaced.Body != "  padded body  " {
		t.Fatalf("padded body = %q, want preserved spacing", spaced.Body)
	}
}

func TestCommentDuplicateIDReturnsAlreadyExists(t *testing.T) {
	f := newCommentFixture(t)
	ctx := context.Background()
	input := CreateCommentInput{ID: idgen.NewUUIDv7(), Body: "Secret duplicate body"}
	_, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.alice, f.expenseID, input)
	})
	requireNoCommentError(t, err, "first Create")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Create(ctx, q, f.bob, f.expenseID, CreateCommentInput{ID: input.ID, Body: "Different Secret body"})
	})
	ae := assertCommentAppError(t, err, 409, "already_exists")
	assertNoCommentSecrets(t, "already exists detail", ae.Detail,
		"Secret duplicate body", "Different Secret body", "Secret Commented Expense", f.alice.String(), f.bob.String())
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments`); n != 1 {
		t.Fatalf("duplicate create left %d comment rows, want 1", n)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM activity WHERE type = 'comment_added'`); n != 1 {
		t.Fatalf("duplicate create left %d comment_added activities, want 1", n)
	}
}

func TestCommentUpdateAndDeleteAccessAndConflicts(t *testing.T) {
	f := newCommentFixture(t)
	ctx := context.Background()
	created := createCommentForTest(t, f, f.bob, f.expenseID, "Secret original body")

	// Unknown comment, outsider and left-member authored comment collapse to 404.
	_, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, idgen.NewUUIDv7(), "Secret update body", 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, idgen.NewUUIDv7(), 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.outsider, created.ID, "Secret update body", 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.outsider, created.ID, 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")

	// A comment authored by a member who has since left is not accessible to them.
	leftCommentID := idgen.NewUUIDv7()
	_, err = f.pool.Exec(ctx,
		`INSERT INTO comments (id, group_id, expense_id, author_id, body)
		 VALUES ($1, $2, $3, $4, 'Left Secret body')`,
		leftCommentID, f.groupID, f.expenseID, f.leftMember)
	requireNoCommentError(t, err, "insert left-member comment fixture")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.leftMember, leftCommentID, "Left Secret update", 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.leftMember, leftCommentID, 1)
	})
	_ = assertCommentAppError(t, err, 404, "not_member")

	// Invalid path ids and base_version bounds are validation errors.
	for _, id := range []uuid.UUID{uuid.MustParse("550e8400-e29b-41d4-a716-446655440000")} {
		_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
			return Update(ctx, q, f.bob, id, "Secret update body", 1)
		})
		ae := assertCommentAppError(t, err, 400, "validation_error")
		assertCommentFieldError(t, ae, "id")
		_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, f.bob, id, 1)
		})
		ae = assertCommentAppError(t, err, 400, "validation_error")
		assertCommentFieldError(t, ae, "id")
	}
	for _, baseVersion := range []int{0, -1} {
		_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
			return Update(ctx, q, f.bob, created.ID, "Secret update body", baseVersion)
		})
		ae := assertCommentAppError(t, err, 400, "validation_error")
		assertCommentFieldError(t, ae, "base_version")
		_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, f.bob, created.ID, baseVersion)
		})
		ae = assertCommentAppError(t, err, 400, "validation_error")
		assertCommentFieldError(t, ae, "base_version")
	}

	// Update validates body like create.
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, created.ID, "   \n\t", 1)
	})
	ae := assertCommentAppError(t, err, 400, "validation_error")
	assertCommentFieldError(t, ae, "body")
	assertNoCommentSecrets(t, "update validation detail", ae.Detail, "Secret original body", "Secret Commented Expense")

	// Simulate a concurrent change by Carol: bump the row and append a comment
	// change row, then a later unrelated group change by Alice. The conflict
	// actor must come from the latest comment change row only.
	_, err = f.pool.Exec(ctx, `UPDATE comments SET version = 5 WHERE id = $1`, created.ID)
	requireNoCommentError(t, err, "bump comment version fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'comment', $2, 'upsert', 5, $3)`, f.groupID, created.ID, f.carol)
	requireNoCommentError(t, err, "insert comment change fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.alice)
	requireNoCommentError(t, err, "insert group change fixture")

	beforeChanges := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID)
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, created.ID, "Conflict Secret update", 1)
	})
	ae = assertCommentAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 5 {
		t.Fatalf("update conflict current_version = %v, want 5", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil {
		t.Fatalf("active conflict current_deleted = %v, want nil", *ae.CurrentDeleted)
	}
	if ae.ActorID == nil || *ae.ActorID != f.carol {
		t.Fatalf("update conflict actor_id = %v, want carol %s", ae.ActorID, f.carol)
	}
	if len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict field errors = %+v, want none", ae.FieldErrors)
	}
	assertNoCommentSecrets(t, "update conflict detail", ae.Detail,
		"Conflict Secret update", "Secret original body", "Secret Commented Expense", f.bob.String())

	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, created.ID, 1)
	})
	ae = assertCommentAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 5 {
		t.Fatalf("delete conflict current_version = %v, want 5", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil {
		t.Fatalf("delete conflict current_deleted = %v, want nil", *ae.CurrentDeleted)
	}
	if ae.ActorID == nil || *ae.ActorID != f.carol {
		t.Fatalf("delete conflict actor_id = %v, want carol %s", ae.ActorID, f.carol)
	}
	assertNoCommentSecrets(t, "delete conflict detail", ae.Detail,
		"Secret original body", "Secret Commented Expense", f.bob.String())
	if got := countCommentRows(t, f.pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, f.groupID); got != beforeChanges {
		t.Fatalf("conflicts added change rows: %d -> %d", beforeChanges, got)
	}
	if n := countCommentRows(t, f.pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 5 AND deleted_at IS NULL`, created.ID); n != 1 {
		t.Fatal("conflicted update/delete mutated the comment")
	}

	// Successful update at version 5 -> 6 by the author, then delete 6 -> 7.
	updated, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, created.ID, "Resolved Secret body", 5)
	})
	requireNoCommentError(t, err, "Update after conflict")
	if updated.Version != 6 || updated.AuthorID != f.bob || updated.Body != "Resolved Secret body" {
		t.Fatalf("updated comment = %+v", updated)
	}
	deleted, err := withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Delete(ctx, q, f.bob, created.ID, 6)
	})
	requireNoCommentError(t, err, "Delete")
	if deleted.ID != created.ID || !deleted.Deleted || deleted.Version != 7 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
}

func TestCommentConflictWithoutCommentChangeRowOmitsActor(t *testing.T) {
	f := newCommentFixture(t)
	ctx := context.Background()
	commentID := idgen.NewUUIDv7()
	_, err := f.pool.Exec(ctx,
		`INSERT INTO comments (id, group_id, expense_id, author_id, body)
		 VALUES ($1, $2, $3, $4, 'Fixture body')`,
		commentID, f.groupID, f.expenseID, f.bob)
	requireNoCommentError(t, err, "insert comment fixture")
	_, err = f.pool.Exec(ctx,
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, f.groupID, f.alice)
	requireNoCommentError(t, err, "insert group change fixture")
	_, err = withCommentTx(t, ctx, f.pool, func(ctx context.Context, q *store.Queries) (Comment, error) {
		return Update(ctx, q, f.bob, commentID, "Updated Fixture body", 99)
	})
	ae := assertCommentAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 1 {
		t.Fatalf("conflict current_version = %v, want 1", ae.CurrentVersion)
	}
	if ae.ActorID != nil {
		t.Fatalf("conflict actor_id = %v, want nil (no comment change row)", ae.ActorID)
	}
}

func TestCommentHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}

	if _, err := Create(nilCtx, nil, userID, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, commentID, "updated", 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, commentID, "updated", 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, commentID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, commentID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestCommentDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	if _, err := Create(ctx, q, userID, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, commentID, "updated", 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, commentID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
