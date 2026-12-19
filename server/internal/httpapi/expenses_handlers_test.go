package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sort"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
)

func compactJSON(t *testing.T, body string) string {
	t.Helper()
	var out bytes.Buffer
	if err := json.Compact(&out, []byte(body)); err != nil {
		t.Fatalf("compact JSON: %v; body=%s", err, body)
	}
	return out.String()
}

func decodeExpense(t *testing.T, rec *httptest.ResponseRecorder) Expense {
	t.Helper()
	var e Expense
	if err := json.Unmarshal(rec.Body.Bytes(), &e); err != nil {
		t.Fatalf("decode expense: %v; body=%s", err, rec.Body.String())
	}
	return e
}

func assertExpenseProblemKeys(t *testing.T, rec *httptest.ResponseRecorder, allowDeleted bool) {
	t.Helper()
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode problem map: %v; body=%s", err, rec.Body.String())
	}
	allowed := map[string]bool{
		"type": true, "title": true, "status": true, "code": true, "detail": true,
		"current_version": true, "actor_id": true,
	}
	if allowDeleted {
		allowed["current_deleted"] = true
	}
	for key := range raw {
		if !allowed[key] {
			t.Errorf("conflict problem unexpected key %q: %s", key, rec.Body.String())
		}
	}
	if _, ok := raw["current"]; ok {
		t.Fatalf("conflict problem contains forbidden current entity: %s", rec.Body.String())
	}
}

func expenseCreateBody(t *testing.T, id, groupID uuid.UUID, description string, amount int64, category, date, notes, splitMode string, payers, splits []map[string]any) string {
	t.Helper()
	body := map[string]any{
		"id":           id.String(),
		"group_id":     groupID.String(),
		"description":  description,
		"amount_minor": amount,
		"category":     category,
		"expense_date": date,
		"split_mode":   splitMode,
		"payers":       payers,
		"splits":       splits,
	}
	if notes != "" {
		body["notes"] = notes
	} else {
		body["notes"] = nil
	}
	return mustJSON(t, body)
}

func expenseUpdateBody(t *testing.T, groupID uuid.UUID, description string, amount int64, category, date, notes, splitMode string, payers, splits []map[string]any, baseVersion int) string {
	t.Helper()
	body := map[string]any{
		"group_id":     groupID.String(),
		"description":  description,
		"amount_minor": amount,
		"category":     category,
		"expense_date": date,
		"split_mode":   splitMode,
		"payers":       payers,
		"splits":       splits,
		"base_version": baseVersion,
	}
	if notes != "" {
		body["notes"] = notes
	} else {
		body["notes"] = nil
	}
	return mustJSON(t, body)
}

func payerInput(userID uuid.UUID, amount int64) map[string]any {
	return map[string]any{"user_id": userID.String(), "amount_minor": amount}
}

func splitInput(userID uuid.UUID, amount int64, inputValue *int64) map[string]any {
	out := map[string]any{"user_id": userID.String(), "amount_minor": amount}
	if inputValue != nil {
		out["input_value"] = *inputValue
	}
	return out
}

func TestExpensesEndpointsLifecycleIdempotencyAndPrivacy(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Expense Secret Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPMembership(t, pool, groupID, bob, "member", false)

	const (
		createAmount = int64(246813580)
		updateAmount = int64(975318642)
		retryAmount  = int64(864209753)
	)
	createKey := idgen.NewUUIDv7().String()
	expenseID := idgen.NewUUIDv7()
	body := expenseCreateBody(t, expenseID, groupID, "Secret Dinner Expense", createAmount, "food_drink", "2026-12-19", "Secret Dinner Notes", "equal",
		[]map[string]any{payerInput(userID, createAmount)},
		[]map[string]any{
			splitInput(userID, createAmount/2, nil),
			splitInput(bob, createAmount-createAmount/2, nil),
		})
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("POST /v1/expenses status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("created expense Content-Type = %q, want application/json", ct)
	}
	if !strings.Contains(compactJSON(t, rec.Body.String()), `"expense_date":"2026-12-19"`) {
		t.Fatalf("created expense body missing plain expense_date: %s", rec.Body.String())
	}
	if !strings.Contains(compactJSON(t, rec.Body.String()), `"input_value":null`) {
		t.Fatalf("created equal expense missing null input_value: %s", rec.Body.String())
	}
	firstCreateBody := append([]byte(nil), rec.Body.Bytes()...)
	created := decodeExpense(t, rec)
	if uuid.UUID(created.Id) != expenseID || uuid.UUID(created.GroupId) != groupID ||
		created.Description != "Secret Dinner Expense" || created.AmountMinor != createAmount ||
		created.Currency != "EUR" || created.Category != ExpenseCategoryFoodDrink ||
		created.ExpenseDate.String() != "2026-12-19" || created.Notes == nil || *created.Notes != "Secret Dinner Notes" ||
		created.SplitMode != ExpenseSplitModeEqual || uuid.UUID(created.CreatedBy) != userID || created.Version != 1 {
		t.Fatalf("created expense = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created expense timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}
	if len(created.Payers) != 1 || uuid.UUID(created.Payers[0].UserId) != userID || created.Payers[0].AmountMinor != createAmount {
		t.Fatalf("created payers = %+v", created.Payers)
	}
	if len(created.Splits) != 2 {
		t.Fatalf("created splits = %+v", created.Splits)
	}
	for _, s := range created.Splits {
		if s.InputValue != nil {
			t.Fatalf("equal split input_value = %v, want nil", *s.InputValue)
		}
	}

	// Replay same key returns identical stored bytes and writes nothing new.
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstCreateBody) {
		t.Fatalf("replayed create status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("expense rows after replay = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, expenseID); n != 1 {
		t.Fatalf("payer rows after replay = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, expenseID); n != 2 {
		t.Fatalf("split rows after replay = %d, want 2", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'expense_added'`, groupID); n != 1 {
		t.Fatalf("expense_added activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'expense_added'`, groupID); n != 1 {
		t.Fatalf("expense_added outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'expense' AND entity_id = $2 AND op = 'upsert' AND entity_version = 1`,
		groupID, expenseID); n != 1 {
		t.Fatalf("create expense change rows = %d, want 1", n)
	}

	// Same client id with a different key is already_exists and leaks nothing.
	dupKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", body, jsonHeaders(dupKey))
	assertProblem(t, rec, http.StatusConflict, "already_exists")
	assertNoSecrets(t, "duplicate expense problem", rec.Body.String(),
		"Secret Dinner Expense", "Secret Dinner Notes", "246813579", "alice@example.com", "bob@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, dupKey); n != 0 {
		t.Fatalf("rejected duplicate expense stored idempotency rows = %d, want 0", n)
	}

	// PATCH full replacement, replay, and contract/version validation.
	patchKey := idgen.NewUUIDv7().String()
	patchBody := expenseUpdateBody(t, groupID, "Updated Secret Expense", updateAmount, "travel", "2026-12-20", "Updated Secret Notes", "exact",
		[]map[string]any{
			payerInput(userID, updateAmount-200000000),
			payerInput(bob, 200000000),
		},
		[]map[string]any{
			splitInput(userID, updateAmount-300000001, nil),
			splitInput(bob, 300000001, nil),
		}, 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/expenses/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("updated expense Content-Type = %q, want application/json", ct)
	}
	firstPatchBody := append([]byte(nil), rec.Body.Bytes()...)
	updated := decodeExpense(t, rec)
	if updated.Version != 2 || updated.Description != "Updated Secret Expense" || updated.AmountMinor != updateAmount ||
		updated.Category != ExpenseCategoryTravel || updated.ExpenseDate.String() != "2026-12-20" ||
		updated.Notes == nil || *updated.Notes != "Updated Secret Notes" || updated.SplitMode != ExpenseSplitModeExact ||
		uuid.UUID(updated.CreatedBy) != userID || updated.Currency != "EUR" {
		t.Fatalf("updated expense = %+v", updated)
	}
	if len(updated.Payers) != 2 || len(updated.Splits) != 2 {
		t.Fatalf("updated children payers=%+v splits=%+v", updated.Payers, updated.Splits)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstPatchBody) {
		t.Fatalf("replayed PATCH status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE id = $1 AND version = 2 AND description = 'Updated Secret Expense'`, expenseID); n != 1 {
		t.Fatal("replayed PATCH bumped version or changed expense")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, expenseID); n != 2 {
		t.Fatalf("updated payer rows = %d, want 2", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, expenseID); n != 2 {
		t.Fatalf("updated split rows = %d, want 2", n)
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'expense' AND entity_id = $1 AND op = 'upsert' AND entity_version = 2`,
		expenseID); n != 1 {
		t.Fatalf("update expense change rows = %d, want 1", n)
	}

	// PATCH missing or zero base_version is validation_error and not cached.
	missingVersionKey := idgen.NewUUIDv7().String()
	missingVersionBody := mustJSON(t, map[string]any{
		"group_id": groupID.String(), "description": "No Version Secret", "amount_minor": updateAmount,
		"category": "travel", "expense_date": "2026-12-20", "notes": nil, "split_mode": "exact",
		"payers": []map[string]any{payerInput(userID, updateAmount)},
		"splits": []map[string]any{splitInput(userID, updateAmount, nil)},
	})
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), missingVersionBody, jsonHeaders(missingVersionKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "missing base_version problem", rec.Body.String(), "No Version Secret", "975318642", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, missingVersionKey); n != 0 {
		t.Fatalf("missing base_version stored idempotency rows = %d, want 0", n)
	}
	zeroVersionKey := idgen.NewUUIDv7().String()
	zeroVersionBody := strings.Replace(missingVersionBody, `"category":`, `"base_version":0,"category":`, 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), zeroVersionBody, jsonHeaders(zeroVersionKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, zeroVersionKey); n != 0 {
		t.Fatalf("zero base_version stored idempotency rows = %d, want 0", n)
	}

	// Simulate Bob changing the expense to version 4, then a later group change
	// by Alice: conflict actor must come from the latest expense change row.
	if _, err := pool.Exec(context.Background(), `UPDATE expenses SET version = 4 WHERE id = $1`, expenseID); err != nil {
		t.Fatalf("bump expense version fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'expense', $2, 'upsert', 4, $3)`, groupID, expenseID, bob); err != nil {
		t.Fatalf("insert expense change fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group change fixture: %v", err)
	}
	conflictKey := idgen.NewUUIDv7().String()
	conflictBody := expenseUpdateBody(t, groupID, "Secret Conflict Description", 333333333, "travel", "2026-12-20", "Secret Conflict Notes", "exact",
		[]map[string]any{payerInput(userID, 333333333)},
		[]map[string]any{splitInput(userID, 333333333, nil)}, 2)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), conflictBody, jsonHeaders(conflictKey))
	p := assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 4 {
		t.Fatalf("conflict current_version = %v, want 4", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != bob {
		t.Fatalf("conflict actor_id = %v, want bob %s", p.ActorId, bob)
	}
	if p.CurrentDeleted != nil || p.Errors != nil {
		t.Fatalf("conflict problem unexpected fields: %+v", p)
	}
	assertExpenseProblemKeys(t, rec, false)
	assertNoSecrets(t, "expense conflict problem", rec.Body.String(),
		"Secret Conflict Description", "Secret Conflict Notes", "333333333", "Updated Secret Expense", "Updated Secret Notes",
		"bob@example.com", "Bob Secretname", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictKey); n != 0 {
		t.Fatalf("conflict stored idempotency rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE id = $1 AND version = 4 AND description = 'Updated Secret Expense'`, expenseID); n != 1 {
		t.Fatal("conflicted PATCH mutated the expense")
	}

	// Rejected key executes fresh when retried with current version.
	retryKey := conflictKey
	retryBody := expenseUpdateBody(t, groupID, "Retry Updated Secret Expense", retryAmount, "food_drink", "2026-12-21", "", "exact",
		[]map[string]any{
			payerInput(userID, retryAmount-100000000),
			payerInput(bob, 100000000),
		},
		[]map[string]any{
			splitInput(userID, retryAmount-250000001, nil),
			splitInput(bob, 250000001, nil),
		}, 4)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), retryBody, jsonHeaders(retryKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("retried PATCH status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	retried := decodeExpense(t, rec)
	if retried.Version != 5 || retried.Description != "Retry Updated Secret Expense" || retried.AmountMinor != retryAmount || retried.Notes != nil {
		t.Fatalf("retried expense = %+v", retried)
	}

	// DELETE with stale version returns conflict_version metadata only.
	conflictDeleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+expenseID.String()+"?base_version=4", "", jsonHeaders(conflictDeleteKey))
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
	assertExpenseProblemKeys(t, rec, false)
	assertNoSecrets(t, "delete conflict problem", rec.Body.String(),
		"Retry Updated Secret Expense", "864209753", "bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictDeleteKey); n != 0 {
		t.Fatalf("delete conflict stored idempotency rows = %d, want 0", n)
	}

	// DELETE succeeds, replays identically, retains children for history, and
	// writes change_log/activity/outbox rows.
	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+expenseID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE /v1/expenses/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("deleted expense Content-Type = %q, want application/json", ct)
	}
	firstDeleteBody := append([]byte(nil), rec.Body.Bytes()...)
	deleted := decodeDeletedEntity(t, rec)
	if uuid.UUID(deleted.Id) != expenseID || !bool(deleted.Deleted) || deleted.Version != 6 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+expenseID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstDeleteBody) {
		t.Fatalf("replayed DELETE status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE id = $1 AND version = 6 AND deleted_at IS NOT NULL`, expenseID); n != 1 {
		t.Fatal("expense not soft deleted with version 6")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, expenseID); n != 2 {
		t.Fatalf("history payer rows after delete = %d, want 2", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, expenseID); n != 2 {
		t.Fatalf("history split rows after delete = %d, want 2", n)
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'expense' AND entity_id = $1 AND op = 'delete' AND entity_version = 6`,
		expenseID); n != 1 {
		t.Fatalf("delete expense change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'expense_deleted'`, groupID); n != 1 {
		t.Fatalf("expense_deleted activity rows = %d, want 1", n)
	}
	var outboxRaw []byte
	if err := pool.QueryRow(context.Background(),
		`SELECT payload FROM notification_outbox WHERE group_id = $1 AND type = 'expense_deleted' ORDER BY id DESC LIMIT 1`,
		groupID).Scan(&outboxRaw); err != nil {
		t.Fatalf("load expense_deleted outbox: %v", err)
	}
	var outbox map[string]any
	if err := json.Unmarshal(outboxRaw, &outbox); err != nil {
		t.Fatalf("decode expense_deleted outbox: %v", err)
	}
	if len(outbox) != 7 || outbox["expense_id"] != expenseID.String() || outbox["group_id"] != groupID.String() ||
		outbox["description"] != "Retry Updated Secret Expense" || outbox["amount_minor"] != float64(retryAmount) ||
		outbox["currency"] != "EUR" || outbox["split_mode"] != "exact" {
		t.Fatalf("expense_deleted outbox = %v", outbox)
	}
	seqVal, ok := outbox["seq"].(float64)
	if !ok || seqVal <= 0 {
		t.Fatalf("expense_deleted outbox seq = %v, want positive number", outbox["seq"])
	}
	var activitySeq int64
	if err := pool.QueryRow(context.Background(),
		`SELECT cl.seq FROM change_log cl JOIN activity a ON a.id = cl.entity_id
		 WHERE cl.entity_type = 'activity' AND a.group_id = $1 AND a.type = 'expense_deleted'
		 ORDER BY cl.seq DESC LIMIT 1`, groupID).Scan(&activitySeq); err != nil {
		t.Fatalf("load expense_deleted activity change seq: %v", err)
	}
	if int64(seqVal) != activitySeq {
		t.Fatalf("outbox seq = %v, want activity change seq %d", outbox["seq"], activitySeq)
	}

	// Deleting an already-deleted expense succeeds with current version and no
	// new entity change/activity/outbox rows, even with a stale base_version.
	beforeChanges := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID)
	beforeActivity := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	beforeOutbox := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	againKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+expenseID.String()+"?base_version=1", "", jsonHeaders(againKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE already deleted status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	again := decodeDeletedEntity(t, rec)
	if uuid.UUID(again.Id) != expenseID || !bool(again.Deleted) || again.Version != 6 {
		t.Fatalf("already deleted entity = %+v", again)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != beforeChanges {
		t.Fatalf("already-deleted delete added change rows: %d -> %d", beforeChanges, got)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); got != beforeActivity {
		t.Fatalf("already-deleted delete added activity rows: %d -> %d", beforeActivity, got)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); got != beforeOutbox {
		t.Fatalf("already-deleted delete added outbox rows: %d -> %d", beforeOutbox, got)
	}

	// Updating a deleted expense returns conflict_version with current_deleted,
	// current_version and actor_id only, and leaks no entity data.
	deletedUpdateKey := idgen.NewUUIDv7().String()
	deletedUpdateBody := expenseUpdateBody(t, groupID, "Secret Deleted Update", 444444444, "travel", "2026-12-22", "Secret Deleted Notes", "exact",
		[]map[string]any{payerInput(userID, 444444444)},
		[]map[string]any{splitInput(userID, 444444444, nil)}, 6)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+expenseID.String(), deletedUpdateBody, jsonHeaders(deletedUpdateKey))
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
	assertExpenseProblemKeys(t, rec, true)
	assertNoSecrets(t, "deleted update conflict problem", rec.Body.String(),
		"Secret Deleted Update", "Secret Deleted Notes", "444444444", "Retry Updated Secret Expense",
		"bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, deletedUpdateKey); n != 0 {
		t.Fatalf("deleted update conflict stored idempotency rows = %d, want 0", n)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != beforeChanges {
		t.Fatalf("deleted update conflict wrote change rows: %d -> %d", beforeChanges, got)
	}

	// Non-member and nonexistent resource access collapses to 404 not_member.
	hiddenGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, hiddenGroup, bob, "Hidden Expense Group", false)
	insertHTTPMembership(t, pool, hiddenGroup, bob, "owner", false)
	hiddenExpense := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, hiddenExpense, hiddenGroup, bob, false)

	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses",
		expenseCreateBody(t, idgen.NewUUIDv7(), hiddenGroup, "Hidden Secret Create", 123456789, "general", "2026-12-19", "Hidden Secret Notes", "equal",
			[]map[string]any{payerInput(bob, 123456789)}, []map[string]any{splitInput(bob, 123456789, nil)}),
		jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden create problem", rec.Body.String(), "Hidden Expense Group", "Hidden Secret Create", "Hidden Secret Notes", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/expenses/"+hiddenExpense.String(),
		expenseUpdateBody(t, hiddenGroup, "Hidden Secret Update", 123456789, "general", "2026-12-19", "Hidden Secret Notes", "equal",
			[]map[string]any{payerInput(bob, 123456789)}, []map[string]any{splitInput(bob, 123456789, nil)}, 1),
		jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden update problem", rec.Body.String(), "Hidden Expense Group", "Hidden Secret Update", "Hidden Secret Notes", "Secret Lunch Expense", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+hiddenExpense.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden delete problem", rec.Body.String(), "Hidden Expense Group", "Secret Lunch Expense", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+idgen.NewUUIDv7().String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE group_id = $1`, hiddenGroup); n != 1 {
		t.Fatalf("hidden group expense rows = %d, want 1 unchanged", n)
	}

	// Missing/malformed/non-v7 Idempotency-Key is 400 validation_error.
	validCreateBody := expenseCreateBody(t, idgen.NewUUIDv7(), groupID, "Key Validation Secret", 123456789, "general", "2026-12-19", "", "equal",
		[]map[string]any{payerInput(userID, 123456789)}, []map[string]any{splitInput(userID, 123456789, nil)})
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
			rec := doRequest(t, handler, http.MethodPost, "/v1/expenses", validCreateBody, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "idempotency key problem", rec.Body.String(), "Key Validation Secret", "123456789", testBearer)
			rec = doRequest(t, handler, http.MethodDelete, "/v1/expenses/"+expenseID.String()+"?base_version=6", "", headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		})
	}
	// Unauthenticated mutation is rejected.
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", validCreateBody,
		map[string]string{"Content-Type": "application/json", "Idempotency-Key": idgen.NewUUIDv7().String()})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// Allocation mismatch is 422 with a generic Problem and no cached key.
	allocKey := idgen.NewUUIDv7().String()
	allocBody := expenseCreateBody(t, idgen.NewUUIDv7(), groupID, "Secret Allocation Description", 987654321, "general", "2026-12-19", "Secret Allocation Notes", "equal",
		[]map[string]any{payerInput(userID, 987654321)},
		[]map[string]any{
			splitInput(userID, 400000000, nil),
			splitInput(bob, 500000000, nil),
		})
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", allocBody, jsonHeaders(allocKey))
	p = assertProblem(t, rec, http.StatusUnprocessableEntity, "allocation_mismatch")
	if p.Errors != nil {
		t.Fatalf("allocation_mismatch errors = %+v, want nil", p.Errors)
	}
	assertNoSecrets(t, "allocation mismatch problem", rec.Body.String(),
		"Secret Allocation Description", "Secret Allocation Notes", "987654321", "400000000", "500000000",
		userID.String(), bob.String(), "alice@example.com", "bob@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, allocKey); n != 0 {
		t.Fatalf("allocation mismatch stored idempotency rows = %d, want 0", n)
	}

	// Percent splits preserve numeric input_value including zero (and exact
	// splits preserve SQL NULL as JSON null).
	percentKey := idgen.NewUUIDv7().String()
	percentBody := expenseCreateBody(t, idgen.NewUUIDv7(), groupID, "Percent Zero Secret", 1000, "general", "2026-12-19", "", "percent",
		[]map[string]any{payerInput(userID, 1000)},
		[]map[string]any{
			splitInput(userID, 1000, int64PtrValue(10000)),
			splitInput(bob, 0, int64PtrValue(0)),
		})
	rec = doRequest(t, handler, http.MethodPost, "/v1/expenses", percentBody, jsonHeaders(percentKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create percent expense status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	percentExpense := decodeExpense(t, rec)
	if len(percentExpense.Splits) != 2 {
		t.Fatalf("percent splits = %+v", percentExpense.Splits)
	}
	seen := map[uuid.UUID]*int64{}
	for _, s := range percentExpense.Splits {
		seen[uuid.UUID(s.UserId)] = s.InputValue
	}
	if seen[userID] == nil || *seen[userID] != 10000 {
		t.Fatalf("percent alice input_value = %v, want 10000", seen[userID])
	}
	if seen[bob] == nil || *seen[bob] != 0 {
		t.Fatalf("percent bob input_value = %v, want non-nil 0", seen[bob])
	}
	if !strings.Contains(compactJSON(t, rec.Body.String()), `"input_value":0`) {
		t.Fatalf("percent response missing numeric zero input_value: %s", rec.Body.String())
	}

	// Description, notes, amounts, emails/display names and bearer tokens never
	// appear in request logs.
	assertNoSecrets(t, "expense request logs", api.logs.String(),
		"Secret Dinner Expense", "Secret Dinner Notes", "Updated Secret Expense", "Updated Secret Notes",
		"Retry Updated Secret Expense", "Secret Conflict Description", "Secret Conflict Notes",
		"Secret Deleted Update", "Secret Deleted Notes", "Secret Allocation Description", "Secret Allocation Notes",
		"Hidden Secret Create", "Hidden Secret Update", "Hidden Expense Group",
		"246813580", "975318642", "864209753", "333333333", "444444444", "987654321", "123456789",
		"alice@example.com", "bob@example.com", "Bob Secretname", testBearer)
}

func int64PtrValue(v int64) *int64 { return &v }

func TestExpensesEndpointsConcurrentSameClientIDDifferentKeys(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Concurrent Expense Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}

	expenseID := idgen.NewUUIDv7()
	body := expenseCreateBody(t, expenseID, groupID, "Concurrent Secret Expense", 1000, "general", "2026-12-19", "", "equal",
		[]map[string]any{payerInput(userID, 1000)},
		[]map[string]any{splitInput(userID, 1000, nil)})
	keys := []string{idgen.NewUUIDv7().String(), idgen.NewUUIDv7().String()}
	recs := make([]*httptest.ResponseRecorder, 2)
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range keys {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			<-start
			recs[i] = doRequest(t, handler, http.MethodPost, "/v1/expenses", body, jsonHeaders(keys[i]))
		}(i)
	}
	close(start)
	wg.Wait()

	codes := []int{recs[0].Code, recs[1].Code}
	sort.Ints(codes)
	if codes[0] != http.StatusCreated || codes[1] != http.StatusConflict {
		t.Fatalf("concurrent statuses = %v, want [201 409]; bodies=%s | %s", codes, recs[0].Body.String(), recs[1].Body.String())
	}
	for _, rec := range recs {
		if rec.Code == http.StatusConflict {
			assertProblem(t, rec, http.StatusConflict, "already_exists")
			assertNoSecrets(t, "concurrent expense conflict", rec.Body.String(),
				"Concurrent Secret Expense", "alice@example.com", testBearer)
		}
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expenses WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("expense rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, expenseID); n != 1 {
		t.Fatalf("payer rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, expenseID); n != 1 {
		t.Fatalf("split rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'expense_added'`, groupID); n != 1 {
		t.Fatalf("expense_added activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'expense_added'`, groupID); n != 1 {
		t.Fatalf("expense_added outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE key IN ($1, $2)`, keys[0], keys[1]); n != 1 {
		t.Fatalf("expense idempotency rows = %d, want 1 (failed request rolled back)", n)
	}
}
