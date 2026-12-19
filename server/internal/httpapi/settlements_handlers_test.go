package httpapi

import (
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

func decodeSettlement(t *testing.T, rec *httptest.ResponseRecorder) Settlement {
	t.Helper()
	var s Settlement
	if err := json.Unmarshal(rec.Body.Bytes(), &s); err != nil {
		t.Fatalf("decode settlement: %v; body=%s", err, rec.Body.String())
	}
	return s
}

func assertSettlementProblemKeys(t *testing.T, rec *httptest.ResponseRecorder, allowDeleted bool) {
	t.Helper()
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode problem map: %v; body=%s", err, rec.Body.String())
	}
	allowed := map[string]bool{
		"type": true, "title": true, "status": true, "code": true, "detail": true,
		"errors": true, "current_version": true, "actor_id": true,
	}
	if allowDeleted {
		allowed["current_deleted"] = true
	}
	for key := range raw {
		if !allowed[key] {
			t.Errorf("problem unexpected key %q: %s", key, rec.Body.String())
		}
	}
	if _, ok := raw["current"]; ok {
		t.Fatalf("problem contains forbidden current entity: %s", rec.Body.String())
	}
}

func settlementCreateBody(t *testing.T, id, groupID, from, to uuid.UUID, amount int64, date string, note *string) string {
	t.Helper()
	body := map[string]any{
		"id":              id.String(),
		"group_id":        groupID.String(),
		"from_user_id":    from.String(),
		"to_user_id":      to.String(),
		"amount_minor":    amount,
		"settlement_date": date,
	}
	if note != nil {
		body["note"] = *note
	} else {
		body["note"] = nil
	}
	return mustJSON(t, body)
}

func settlementUpdateBody(t *testing.T, groupID, from, to uuid.UUID, amount int64, date string, note *string, baseVersion int) string {
	t.Helper()
	body := map[string]any{
		"group_id":        groupID.String(),
		"from_user_id":    from.String(),
		"to_user_id":      to.String(),
		"amount_minor":    amount,
		"settlement_date": date,
		"base_version":    baseVersion,
	}
	if note != nil {
		body["note"] = *note
	} else {
		body["note"] = nil
	}
	return mustJSON(t, body)
}

func TestSettlementsEndpointsLifecycleIdempotencyAndPrivacy(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Settlement Secret Group", "EUR", "plane", 1, true),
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
	settlementID := idgen.NewUUIDv7()
	body := settlementCreateBody(t, settlementID, groupID, userID, bob, createAmount, "2026-12-19", strPtr("Secret Settlement Note"))
	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("POST /v1/settlements status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("created settlement Content-Type = %q, want application/json", ct)
	}
	if !strings.Contains(compactJSON(t, rec.Body.String()), `"settlement_date":"2026-12-19"`) {
		t.Fatalf("created settlement body missing plain settlement_date: %s", rec.Body.String())
	}
	firstCreateBody := append([]byte(nil), rec.Body.Bytes()...)
	created := decodeSettlement(t, rec)
	if uuid.UUID(created.Id) != settlementID || uuid.UUID(created.GroupId) != groupID ||
		uuid.UUID(created.FromUserId) != userID || uuid.UUID(created.ToUserId) != bob ||
		created.AmountMinor != createAmount || created.Currency != "EUR" ||
		created.SettlementDate.String() != "2026-12-19" || created.Note == nil || *created.Note != "Secret Settlement Note" ||
		uuid.UUID(created.CreatedBy) != userID || created.Version != 1 {
		t.Fatalf("created settlement = %+v", created)
	}
	if created.CreatedAt.IsZero() || created.CreatedAt.Location() != time.UTC || created.UpdatedAt.IsZero() || created.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created settlement timestamps not UTC: %v / %v", created.CreatedAt, created.UpdatedAt)
	}

	// Replay same key returns identical stored bytes and writes nothing new.
	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements", body, jsonHeaders(createKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstCreateBody) {
		t.Fatalf("replayed create status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("settlement rows after replay = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'settlement' AND entity_id = $2 AND op = 'upsert' AND entity_version = 1`,
		groupID, settlementID); n != 1 {
		t.Fatalf("create settlement change rows = %d, want 1", n)
	}

	// Same client id with a different key is already_exists and leaks nothing.
	dupKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements", body, jsonHeaders(dupKey))
	assertProblem(t, rec, http.StatusConflict, "already_exists")
	assertNoSecrets(t, "duplicate settlement problem", rec.Body.String(),
		"Secret Settlement Note", "246813580", "Settlement Secret Group", "alice@example.com", "bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, dupKey); n != 0 {
		t.Fatalf("rejected duplicate settlement stored idempotency rows = %d, want 0", n)
	}

	// PATCH full replacement, replay, and contract/version validation.
	patchKey := idgen.NewUUIDv7().String()
	patchBody := settlementUpdateBody(t, groupID, bob, userID, updateAmount, "2026-12-20", nil, 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/settlements/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("updated settlement Content-Type = %q, want application/json", ct)
	}
	firstPatchBody := append([]byte(nil), rec.Body.Bytes()...)
	updated := decodeSettlement(t, rec)
	if updated.Version != 2 || uuid.UUID(updated.FromUserId) != bob || uuid.UUID(updated.ToUserId) != userID ||
		updated.AmountMinor != updateAmount || updated.SettlementDate.String() != "2026-12-20" ||
		updated.Note != nil || uuid.UUID(updated.CreatedBy) != userID || updated.Currency != "EUR" {
		t.Fatalf("updated settlement = %+v", updated)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstPatchBody) {
		t.Fatalf("replayed PATCH status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE id = $1 AND version = 2 AND amount_minor = $2 AND note IS NULL`, settlementID, updateAmount); n != 1 {
		t.Fatal("replayed PATCH bumped version or changed settlement")
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'settlement' AND entity_id = $1 AND op = 'upsert' AND entity_version = 2`,
		settlementID); n != 1 {
		t.Fatalf("update settlement change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded activity rows after update = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded outbox rows after update = %d, want 1", n)
	}

	// PATCH missing or zero base_version is validation_error and not cached.
	missingVersionKey := idgen.NewUUIDv7().String()
	missingVersionBody := mustJSON(t, map[string]any{
		"group_id": groupID.String(), "from_user_id": userID.String(), "to_user_id": bob.String(),
		"amount_minor": updateAmount, "settlement_date": "2026-12-20", "note": nil,
	})
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), missingVersionBody, jsonHeaders(missingVersionKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "missing base_version problem", rec.Body.String(), "975318642", "Secret Settlement Note", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, missingVersionKey); n != 0 {
		t.Fatalf("missing base_version stored idempotency rows = %d, want 0", n)
	}
	zeroVersionKey := idgen.NewUUIDv7().String()
	zeroVersionBody := strings.Replace(missingVersionBody, `"group_id":`, `"base_version":0,"group_id":`, 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), zeroVersionBody, jsonHeaders(zeroVersionKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, zeroVersionKey); n != 0 {
		t.Fatalf("zero base_version stored idempotency rows = %d, want 0", n)
	}

	// from == to is rejected by the service with a generic Problem.
	sameUserKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements",
		settlementCreateBody(t, idgen.NewUUIDv7(), groupID, userID, userID, 123456789, "2026-12-19", strPtr("Same User Secret Note")),
		jsonHeaders(sameUserKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "same user settlement problem", rec.Body.String(), "Same User Secret Note", "123456789", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, sameUserKey); n != 0 {
		t.Fatalf("same-user rejection stored idempotency rows = %d, want 0", n)
	}

	// Simulate Bob changing the settlement to version 4, then a later group
	// change by Alice: conflict actor must come from the latest settlement
	// change row, and the Problem must contain no resource data.
	if _, err := pool.Exec(context.Background(), `UPDATE settlements SET version = 4 WHERE id = $1`, settlementID); err != nil {
		t.Fatalf("bump settlement version fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'settlement', $2, 'upsert', 4, $3)`, groupID, settlementID, bob); err != nil {
		t.Fatalf("insert settlement change fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 2, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group change fixture: %v", err)
	}
	conflictKey := idgen.NewUUIDv7().String()
	conflictBody := settlementUpdateBody(t, groupID, userID, bob, 333333333, "2026-12-20", strPtr("Secret Conflict Note"), 2)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), conflictBody, jsonHeaders(conflictKey))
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
	assertSettlementProblemKeys(t, rec, false)
	assertNoSecrets(t, "settlement conflict problem", rec.Body.String(),
		"Secret Conflict Note", "Secret Settlement Note", "333333333", "975318642", "Settlement Secret Group",
		"bob@example.com", "Bob Secretname", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictKey); n != 0 {
		t.Fatalf("conflict stored idempotency rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE id = $1 AND version = 4 AND amount_minor = $2`, settlementID, updateAmount); n != 1 {
		t.Fatal("conflicted PATCH mutated the settlement")
	}

	// Rejected key executes fresh when retried with current version.
	retryKey := conflictKey
	retryBody := settlementUpdateBody(t, groupID, userID, bob, retryAmount, "2026-12-21", nil, 4)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), retryBody, jsonHeaders(retryKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("retried PATCH status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	retried := decodeSettlement(t, rec)
	if retried.Version != 5 || retried.AmountMinor != retryAmount || retried.SettlementDate.String() != "2026-12-21" || retried.Note != nil {
		t.Fatalf("retried settlement = %+v", retried)
	}

	// DELETE with stale version returns conflict_version metadata only.
	conflictDeleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+settlementID.String()+"?base_version=4", "", jsonHeaders(conflictDeleteKey))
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
	assertNoSecrets(t, "delete conflict problem", rec.Body.String(),
		"Settlement Secret Group", "864209753", "bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictDeleteKey); n != 0 {
		t.Fatalf("delete conflict stored idempotency rows = %d, want 0", n)
	}

	// DELETE succeeds, replays identically, and writes change_log only.
	activityBeforeDelete := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBeforeDelete := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+settlementID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE /v1/settlements/{id} status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("deleted settlement Content-Type = %q, want application/json", ct)
	}
	firstDeleteBody := append([]byte(nil), rec.Body.Bytes()...)
	deleted := decodeDeletedEntity(t, rec)
	if uuid.UUID(deleted.Id) != settlementID || !bool(deleted.Deleted) || deleted.Version != 6 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+settlementID.String()+"?base_version=5", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstDeleteBody) {
		t.Fatalf("replayed DELETE status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE id = $1 AND version = 6 AND deleted_at IS NOT NULL`, settlementID); n != 1 {
		t.Fatal("settlement not soft deleted with version 6")
	}
	if n := httpCountRows(t, pool,
		`SELECT count(*) FROM change_log WHERE entity_type = 'settlement' AND entity_id = $1 AND op = 'delete' AND entity_version = 6`,
		settlementID); n != 1 {
		t.Fatalf("delete settlement change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBeforeDelete {
		t.Fatalf("delete settlement wrote activity rows: %d -> %d", activityBeforeDelete, n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != outboxBeforeDelete {
		t.Fatalf("delete settlement wrote outbox rows: %d -> %d", outboxBeforeDelete, n)
	}

	// Deleting an already-deleted settlement succeeds with the current version
	// and no new entity change/activity/outbox rows, even with stale base_version.
	beforeChanges := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID)
	beforeActivity := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	beforeOutbox := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	againKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+settlementID.String()+"?base_version=1", "", jsonHeaders(againKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE already deleted status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	again := decodeDeletedEntity(t, rec)
	if uuid.UUID(again.Id) != settlementID || !bool(again.Deleted) || again.Version != 6 {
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

	// Updating a deleted settlement returns conflict_version with
	// current_deleted, current_version and actor_id only, and leaks no data.
	deletedUpdateKey := idgen.NewUUIDv7().String()
	deletedUpdateBody := settlementUpdateBody(t, groupID, userID, bob, 444444444, "2026-12-22", strPtr("Secret Deleted Update Note"), 6)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), deletedUpdateBody, jsonHeaders(deletedUpdateKey))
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
	assertNoSecrets(t, "deleted update conflict problem", rec.Body.String(),
		"Secret Deleted Update Note", "444444444", "Settlement Secret Group",
		"bob@example.com", "Bob Secretname", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, deletedUpdateKey); n != 0 {
		t.Fatalf("deleted update conflict stored idempotency rows = %d, want 0", n)
	}
	if got := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); got != beforeChanges {
		t.Fatalf("deleted update conflict wrote change rows: %d -> %d", beforeChanges, got)
	}

	// Non-member and nonexistent resource access collapses to 404 not_member.
	hiddenGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, hiddenGroup, bob, "Hidden Settlement Secret Group", false)
	insertHTTPMembership(t, pool, hiddenGroup, bob, "owner", false)
	hiddenSettlement := idgen.NewUUIDv7()
	insertHTTPSettlement(t, pool, hiddenSettlement, hiddenGroup, bob, userID, false)

	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements",
		settlementCreateBody(t, idgen.NewUUIDv7(), hiddenGroup, bob, userID, 123456789, "2026-12-19", strPtr("Hidden Secret Note")),
		jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden create problem", rec.Body.String(), "Hidden Settlement Secret Group", "Hidden Secret Note", "123456789", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+hiddenSettlement.String(),
		settlementUpdateBody(t, hiddenGroup, bob, userID, 123456789, "2026-12-19", strPtr("Hidden Secret Update Note"), 1),
		jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden update problem", rec.Body.String(), "Hidden Settlement Secret Group", "Hidden Secret Update Note", "123456789", "Secret settlement note", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+hiddenSettlement.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden delete problem", rec.Body.String(), "Hidden Settlement Secret Group", "Secret settlement note", "Bob Secretname", "bob@example.com")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+idgen.NewUUIDv7().String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE group_id = $1`, hiddenGroup); n != 1 {
		t.Fatalf("hidden group settlement rows = %d, want 1 unchanged", n)
	}

	// Missing/malformed/non-v7 Idempotency-Key is 400 validation_error.
	validCreateBody := settlementCreateBody(t, idgen.NewUUIDv7(), groupID, userID, bob, 123456789, "2026-12-19", nil)
	validPatchBody := settlementUpdateBody(t, groupID, userID, bob, 123456789, "2026-12-19", nil, 1)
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
			rec := doRequest(t, handler, http.MethodPost, "/v1/settlements", validCreateBody, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "idempotency key problem", rec.Body.String(), "123456789", testBearer)
			rec = doRequest(t, handler, http.MethodPatch, "/v1/settlements/"+settlementID.String(), validPatchBody, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			rec = doRequest(t, handler, http.MethodDelete, "/v1/settlements/"+settlementID.String()+"?base_version=6", "", headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		})
	}
	// Unauthenticated mutation is rejected.
	rec = doRequest(t, handler, http.MethodPost, "/v1/settlements", validCreateBody,
		map[string]string{"Content-Type": "application/json", "Idempotency-Key": idgen.NewUUIDv7().String()})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// Notes, amounts, group names, emails/display names and bearer tokens never
	// appear in request logs.
	assertNoSecrets(t, "settlement request logs", api.logs.String(),
		"Secret Settlement Note", "Secret Conflict Note", "Secret Deleted Update Note", "Hidden Secret Note",
		"Hidden Secret Update Note", "Same User Secret Note", "Settlement Secret Group",
		"Hidden Settlement Secret Group", "Secret settlement note",
		"246813580", "975318642", "864209753", "333333333", "444444444", "123456789",
		"alice@example.com", "bob@example.com", "Bob Secretname", testBearer)
}

func strPtr(s string) *string { return &s }

func TestSettlementsEndpointsConcurrentSameClientIDDifferentKeys(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Concurrent Settlement Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPMembership(t, pool, groupID, bob, "member", false)

	settlementID := idgen.NewUUIDv7()
	body := settlementCreateBody(t, settlementID, groupID, userID, bob, 1000, "2026-12-19", nil)
	keys := []string{idgen.NewUUIDv7().String(), idgen.NewUUIDv7().String()}
	recs := make([]*httptest.ResponseRecorder, 2)
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range keys {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			<-start
			recs[i] = doRequest(t, handler, http.MethodPost, "/v1/settlements", body, jsonHeaders(keys[i]))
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
			assertNoSecrets(t, "concurrent settlement conflict", rec.Body.String(),
				"Concurrent Settlement Group", "alice@example.com", "bob@example.com", testBearer)
		}
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM settlements WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("settlement rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'settlement_recorded'`, groupID); n != 1 {
		t.Fatalf("settlement_recorded outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE key IN ($1, $2)`, keys[0], keys[1]); n != 1 {
		t.Fatalf("settlement idempotency rows = %d, want 1 (failed request rolled back)", n)
	}
}
