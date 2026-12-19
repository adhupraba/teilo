package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
)

func decodeComment(t *testing.T, rec *httptest.ResponseRecorder) Comment {
	t.Helper()
	var c Comment
	if err := json.Unmarshal(rec.Body.Bytes(), &c); err != nil {
		t.Fatalf("decode comment: %v; body=%s", err, rec.Body.String())
	}
	return c
}

func commentCreateBody(id uuid.UUID, body string) string {
	return mustJSONForComment(map[string]any{"id": id.String(), "body": body})
}

func commentUpdateBody(body string, baseVersion int) string {
	return mustJSONForComment(map[string]any{"body": body, "base_version": baseVersion})
}

func mustJSONForComment(value any) string {
	data, err := json.Marshal(value)
	if err != nil {
		panic(err)
	}
	return string(data)
}

func assertProblemHasField(t *testing.T, p Problem, field string) {
	t.Helper()
	if p.Errors == nil {
		t.Fatalf("problem has no errors; want field %q", field)
	}
	for _, fe := range *p.Errors {
		if fe.Field == field {
			return
		}
	}
	t.Fatalf("problem errors = %+v, want field %q", *p.Errors, field)
}

func TestCommentsEndpointsLifecycleIdempotencyAndPrivacy(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Comment Secret Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPMembership(t, pool, groupID, bob, "member", false)
	expenseID := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, expenseID, groupID, userID, false)
	deletedExpenseID := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, deletedExpenseID, groupID, userID, true)

	createKey := idgen.NewUUIDv7().String()
	commentID := idgen.NewUUIDv7()
	body := commentCreateBody(commentID, "Secret Comment Body")
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("POST comment status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("created comment Content-Type = %q, want application/json", ct)
	}
	firstCreateBody := append([]byte(nil), rec.Body.Bytes()...)
	created := decodeComment(t, rec)
	if uuid.UUID(created.Id) != commentID || uuid.UUID(created.GroupId) != groupID ||
		uuid.UUID(created.ExpenseId) != expenseID || uuid.UUID(created.AuthorId) != userID ||
		created.Body != "Secret Comment Body" || created.Version != 1 {
		t.Fatalf("created comment = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created comment timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}

	// Replay same key returns identical stored bytes and writes nothing new.
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstCreateBody) {
		t.Fatalf("replayed comment create status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("comment rows after replay = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'comment_added'`, groupID); n != 1 {
		t.Fatalf("comment_added activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'comment_added'`, groupID); n != 1 {
		t.Fatalf("comment_added outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'comment' AND entity_id = $2 AND op = 'upsert' AND entity_version = 1`,
		groupID, commentID); n != 1 {
		t.Fatalf("create comment change rows = %d, want 1", n)
	}

	// Same client id with a different key is already_exists and leaks nothing.
	dupKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments", body, jsonHeaders(dupKey))
	assertProblem(t, rec, http.StatusConflict, "already_exists")
	assertNoSecrets(t, "duplicate comment problem", rec.Body.String(),
		"Secret Comment Body", "Secret Lunch Expense", "Comment Secret Group", "alice@example.com", "bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, dupKey); n != 0 {
		t.Fatalf("rejected duplicate comment stored idempotency rows = %d, want 0", n)
	}

	// PATCH body replacement, replay, and validation.
	patchKey := idgen.NewUUIDv7().String()
	patchBody := commentUpdateBody("Updated Secret Comment Body", 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/comments/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("updated comment Content-Type = %q, want application/json", ct)
	}
	firstPatchBody := append([]byte(nil), rec.Body.Bytes()...)
	updated := decodeComment(t, rec)
	if updated.Version != 2 || updated.Body != "Updated Secret Comment Body" || uuid.UUID(updated.AuthorId) != userID {
		t.Fatalf("updated comment = %+v", updated)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstPatchBody) {
		t.Fatalf("replayed PATCH status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 2 AND body = 'Updated Secret Comment Body'`, commentID); n != 1 {
		t.Fatal("replayed PATCH bumped version or changed comment")
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'comment' AND entity_id = $1 AND op = 'upsert' AND entity_version = 2`,
		commentID); n != 1 {
		t.Fatalf("update comment change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'comment_added'`, groupID); n != 1 {
		t.Fatalf("comment_added activity rows after update = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'comment_added'`, groupID); n != 1 {
		t.Fatalf("comment_added outbox rows after update = %d, want 1", n)
	}

	// Missing base_version and whitespace-only body are validation_error and not cached.
	missingBaseKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(),
		mustJSON(t, map[string]any{"body": "Missing Base Secret Body"}), jsonHeaders(missingBaseKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "missing base_version problem", rec.Body.String(), "Missing Base Secret Body", "Secret Comment Body", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, missingBaseKey); n != 0 {
		t.Fatalf("missing base_version stored idempotency rows = %d, want 0", n)
	}
	blankKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(),
		commentUpdateBody("   \n\t  ", 2), jsonHeaders(blankKey))
	p := assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertProblemHasField(t, p, "body")
	assertNoSecrets(t, "whitespace body problem", rec.Body.String(), "Secret Comment Body", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, blankKey); n != 0 {
		t.Fatalf("whitespace body stored idempotency rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 2`, commentID); n != 1 {
		t.Fatal("rejected PATCH mutated the comment")
	}

	overLimitKey := idgen.NewUUIDv7().String()
	overLimitBody := "OverLimitSecret" + strings.Repeat("c", 2000)
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments",
		commentCreateBody(idgen.NewUUIDv7(), overLimitBody), jsonHeaders(overLimitKey))
	p = assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "over-limit comment problem", rec.Body.String(), "OverLimitSecret", "Secret Lunch Expense", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, overLimitKey); n != 0 {
		t.Fatalf("over-limit comment stored idempotency rows = %d, want 0", n)
	}

	// Simulate Bob changing the comment to version 4, then a later group change
	// by Alice: conflict actor must come from the latest comment change row, and
	// the Problem must contain no resource data.
	if _, err := pool.Exec(context.Background(), `UPDATE comments SET version = 4 WHERE id = $1`, commentID); err != nil {
		t.Fatalf("bump comment version fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'comment', $2, 'upsert', 4, $3)`, groupID, commentID, bob); err != nil {
		t.Fatalf("insert comment change fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group change fixture: %v", err)
	}
	conflictKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(),
		commentUpdateBody("Secret Conflict Comment Body", 2), jsonHeaders(conflictKey))
	p = assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 4 {
		t.Fatalf("update conflict current_version = %v, want 4", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != bob {
		t.Fatalf("update conflict actor_id = %v, want bob %s", p.ActorId, bob)
	}
	if p.CurrentDeleted != nil || p.Errors != nil {
		t.Fatalf("update conflict unexpected fields: %+v", p)
	}
	assertSettlementProblemKeys(t, rec, false)
	assertNoSecrets(t, "comment conflict problem", rec.Body.String(),
		"Secret Conflict Comment Body", "Updated Secret Comment Body", "Secret Lunch Expense",
		"Comment Secret Group", "bob@example.com", "Bob Secretname", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictKey); n != 0 {
		t.Fatalf("conflict stored idempotency rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 4 AND body = 'Updated Secret Comment Body'`, commentID); n != 1 {
		t.Fatal("conflicted PATCH mutated the comment")
	}

	// Rejected key executes fresh when retried with current version.
	retryKey := conflictKey
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(),
		commentUpdateBody("Retried Secret Comment Body", 4), jsonHeaders(retryKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("retried PATCH status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	retried := decodeComment(t, rec)
	if retried.Version != 5 || retried.Body != "Retried Secret Comment Body" {
		t.Fatalf("retried comment = %+v", retried)
	}

	// DELETE with stale version returns conflict_version metadata only.
	conflictDeleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+commentID.String()+"?base_version=4", "", jsonHeaders(conflictDeleteKey))
	p = assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 5 {
		t.Fatalf("delete conflict current_version = %v, want 5", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != userID {
		t.Fatalf("delete conflict actor_id = %v, want alice %s", p.ActorId, userID)
	}
	if p.CurrentDeleted != nil || p.Errors != nil {
		t.Fatalf("delete conflict unexpected fields: %+v", p)
	}
	assertSettlementProblemKeys(t, rec, false)
	assertNoSecrets(t, "comment delete conflict problem", rec.Body.String(),
		"Retried Secret Comment Body", "Secret Lunch Expense", "Comment Secret Group",
		"bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictDeleteKey); n != 0 {
		t.Fatalf("delete conflict stored idempotency rows = %d, want 0", n)
	}

	// DELETE succeeds, replays identically, and writes change_log only.
	activityBeforeDelete := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBeforeDelete := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+commentID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE /v1/comments/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("deleted comment Content-Type = %q, want application/json", ct)
	}
	firstDeleteBody := append([]byte(nil), rec.Body.Bytes()...)
	deleted := decodeDeletedEntity(t, rec)
	if uuid.UUID(deleted.Id) != commentID || !bool(deleted.Deleted) || deleted.Version != 6 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+commentID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstDeleteBody) {
		t.Fatalf("replayed DELETE status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 6 AND deleted_at IS NOT NULL`, commentID); n != 1 {
		t.Fatal("comment not soft deleted with version 6")
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'comment' AND entity_id = $1 AND op = 'delete' AND entity_version = 6`,
		commentID); n != 1 {
		t.Fatalf("delete comment change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBeforeDelete {
		t.Fatalf("delete comment wrote activity rows: %d -> %d", activityBeforeDelete, n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != outboxBeforeDelete {
		t.Fatalf("delete comment wrote outbox rows: %d -> %d", outboxBeforeDelete, n)
	}

	// Deleting an already-deleted comment succeeds with the current version and
	// no new rows, even with stale base_version.
	beforeChanges := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID)
	beforeActivity := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	beforeOutbox := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+commentID.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE already deleted status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	again := decodeDeletedEntity(t, rec)
	if uuid.UUID(again.Id) != commentID || !bool(again.Deleted) || again.Version != 6 {
		t.Fatalf("already deleted comment entity = %+v", again)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != beforeChanges {
		t.Fatalf("already-deleted comment delete added change rows: %d -> %d", beforeChanges, got)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); got != beforeActivity {
		t.Fatalf("already-deleted comment delete added activity rows: %d -> %d", beforeActivity, got)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); got != beforeOutbox {
		t.Fatalf("already-deleted comment delete added outbox rows: %d -> %d", beforeOutbox, got)
	}

	// Updating a deleted comment returns conflict_version with
	// current_deleted, current_version and actor_id only, and leaks no data.
	deletedUpdateKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(),
		commentUpdateBody("Deleted Secret Update Body", 6), jsonHeaders(deletedUpdateKey))
	p = assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentDeleted == nil || !*p.CurrentDeleted {
		t.Fatalf("deleted update current_deleted = %v, want true", p.CurrentDeleted)
	}
	if p.CurrentVersion == nil || *p.CurrentVersion != 6 {
		t.Fatalf("deleted update current_version = %v, want 6", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != userID {
		t.Fatalf("deleted update actor_id = %v, want alice %s", p.ActorId, userID)
	}
	if p.Errors != nil {
		t.Fatalf("deleted update unexpected errors: %+v", p.Errors)
	}
	assertSettlementProblemKeys(t, rec, true)
	assertNoSecrets(t, "deleted update comment problem", rec.Body.String(),
		"Deleted Secret Update Body", "Retried Secret Comment Body", "Secret Lunch Expense",
		"Comment Secret Group", "bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, deletedUpdateKey); n != 0 {
		t.Fatalf("deleted update conflict stored idempotency rows = %d, want 0", n)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != beforeChanges {
		t.Fatalf("deleted update conflict wrote change rows: %d -> %d", beforeChanges, got)
	}

	// Author-only: a comment authored by Bob cannot be edited or deleted by
	// Alice even though she is an active member of the group.
	bobCommentID := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO comments (id, group_id, expense_id, author_id, body)
		 VALUES ($1, $2, $3, $4, 'Bob Secret Comment Body')`,
		bobCommentID, groupID, expenseID, bob); err != nil {
		t.Fatalf("insert bob comment fixture: %v", err)
	}
	forbiddenChanges := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+bobCommentID.String(),
		commentUpdateBody("Alice Forbidden Secret Edit", 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusForbidden, "forbidden")
	assertNoSecrets(t, "forbidden comment edit problem", rec.Body.String(),
		"Bob Secret Comment Body", "Alice Forbidden Secret Edit", "bob@example.com", "Bob Secretname", testBearer)
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+bobCommentID.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusForbidden, "forbidden")
	assertNoSecrets(t, "forbidden comment delete problem", rec.Body.String(),
		"Bob Secret Comment Body", "bob@example.com", "Bob Secretname", testBearer)
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != forbiddenChanges {
		t.Fatalf("forbidden comment mutations wrote change rows: %d -> %d", forbiddenChanges, got)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE id = $1 AND version = 1 AND deleted_at IS NULL AND body = 'Bob Secret Comment Body'`, bobCommentID); n != 1 {
		t.Fatal("forbidden comment mutations changed the comment")
	}

	// Comment creation on a soft-deleted expense is rejected with not_member.
	beforeComments := httpCountRows(t, pool, `SELECT count(*) FROM comments`)
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+deletedExpenseID.String()+"/comments",
		commentCreateBody(idgen.NewUUIDv7(), "Deleted Expense Secret Body"), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "deleted expense comment problem", rec.Body.String(),
		"Deleted Expense Secret Body", "Deleted Secret Expense", "Comment Secret Group", testBearer)
	if got := httpCountRows(t, pool, `SELECT count(*) FROM comments`); got != beforeComments {
		t.Fatalf("rejected deleted-expense comment wrote rows: %d -> %d", beforeComments, got)
	}

	// Non-member and nonexistent resource access collapses to 404 not_member.
	hiddenGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, hiddenGroup, bob, "Hidden Comment Secret Group", false)
	insertHTTPMembership(t, pool, hiddenGroup, bob, "owner", false)
	hiddenExpense := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, hiddenExpense, hiddenGroup, bob, false)
	hiddenComment := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO comments (id, group_id, expense_id, author_id, body)
		 VALUES ($1, $2, $3, $4, 'Hidden Secret Comment Body')`,
		hiddenComment, hiddenGroup, hiddenExpense, bob); err != nil {
		t.Fatalf("insert hidden comment fixture: %v", err)
	}

	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+hiddenExpense.String()+"/comments",
		commentCreateBody(idgen.NewUUIDv7(), "Hidden Create Secret Body"), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden comment create problem", rec.Body.String(), "Hidden Create Secret Body", "Hidden Secret Expense", "Hidden Comment Secret Group", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+hiddenComment.String(),
		commentUpdateBody("Hidden Update Secret Body", 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden comment update problem", rec.Body.String(), "Hidden Update Secret Body", "Hidden Secret Comment Body", "Hidden Comment Secret Group", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+hiddenComment.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden comment delete problem", rec.Body.String(), "Hidden Secret Comment Body", "Hidden Comment Secret Group", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+idgen.NewUUIDv7().String()+"/comments",
		commentCreateBody(idgen.NewUUIDv7(), "Unknown Expense Secret Body"), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+idgen.NewUUIDv7().String(),
		commentUpdateBody("Unknown Comment Secret Body", 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+idgen.NewUUIDv7().String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM comments WHERE group_id = $1`, hiddenGroup); n != 1 {
		t.Fatalf("hidden group comment rows = %d, want 1 unchanged", n)
	}

	// Missing/malformed/non-v7 Idempotency-Key is 400 validation_error.
	validCreateBody := commentCreateBody(idgen.NewUUIDv7(), "Key Validation Comment Secret")
	validPatchBody := commentUpdateBody("Key Patch Comment Secret", 1)
	keyCases := []struct {
		name    string
		headers map[string]string
	}{
		{name: "missing", headers: authHeaders("")},
		{name: "malformed", headers: authHeaders("not-a-uuid")},
		{name: "non-v7", headers: authHeaders(testUUIDv4)},
	}
	for _, kc := range keyCases {
		t.Run("idempotency key "+kc.name, func(t *testing.T) {
			headers := map[string]string{"Content-Type": "application/json"}
			for k, v := range kc.headers {
				headers[k] = v
			}
			rec := doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments", validCreateBody, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "idempotency key comment problem", rec.Body.String(), "Key Validation Comment Secret", testBearer)
			rec = doRequest(t, handler, http.MethodPatch, "/v1/comments/"+commentID.String(), validPatchBody, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+commentID.String()+"?base_version=6", "", headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		})
	}
	// Unauthenticated mutation is rejected.
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses/"+expenseID.String()+"/comments", validCreateBody,
		map[string]string{"Content-Type": "application/json", "Idempotency-Key": idgen.NewUUIDv7().String()})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// Comment bodies, expense description, group names, emails/display names
	// and bearer tokens never appear in request logs.
	assertNoSecrets(t, "comment request logs", api.logs.String(),
		"Secret Comment Body", "Updated Secret Comment Body", "Secret Conflict Comment Body",
		"Retried Secret Comment Body", "Deleted Secret Update Body", "Missing Base Secret Body",
		"OverLimitSecret", "Bob Secret Comment Body", "Alice Forbidden Secret Edit",
		"Deleted Expense Secret Body", "Hidden Create Secret Body", "Hidden Update Secret Body",
		"Hidden Secret Comment Body", "Unknown Expense Secret Body", "Unknown Comment Secret Body",
		"Key Validation Comment Secret", "Key Patch Comment Secret",
		"Secret Lunch Expense", "Comment Secret Group", "Hidden Comment Secret Group",
		"alice@example.com", "bob@example.com", "Bob Secretname", testBearer)
}
