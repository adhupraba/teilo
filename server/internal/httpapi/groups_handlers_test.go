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
	"github.com/jackc/pgx/v5/pgxpool"
)

func createGroupBody(t *testing.T, id uuid.UUID, name, currency, icon string, color int, simplify bool) string {
	t.Helper()
	return mustJSON(t, map[string]any{
		"id":             id.String(),
		"name":           name,
		"currency":       currency,
		"icon":           icon,
		"color":          color,
		"simplify_debts": simplify,
	})
}

func updateGroupBody(t *testing.T, name, currency, icon string, color int, simplify bool, baseVersion int) string {
	t.Helper()
	return mustJSON(t, map[string]any{
		"name":           name,
		"currency":       currency,
		"icon":           icon,
		"color":          color,
		"simplify_debts": simplify,
		"base_version":   baseVersion,
	})
}

func decodeGroup(t *testing.T, rec *httptest.ResponseRecorder) Group {
	t.Helper()
	var g Group
	if err := json.Unmarshal(rec.Body.Bytes(), &g); err != nil {
		t.Fatalf("decode group: %v; body=%s", err, rec.Body.String())
	}
	return g
}

func decodeDeletedEntity(t *testing.T, rec *httptest.ResponseRecorder) DeletedEntity {
	t.Helper()
	var d DeletedEntity
	if err := json.Unmarshal(rec.Body.Bytes(), &d); err != nil {
		t.Fatalf("decode deleted entity: %v; body=%s", err, rec.Body.String())
	}
	return d
}

func httpCountRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int64 {
	t.Helper()
	var n int64
	if err := pool.QueryRow(context.Background(), query, args...).Scan(&n); err != nil {
		t.Fatalf("count rows: %v", err)
	}
	return n
}

func insertHTTPProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, displayName string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 2, 'en')`,
		id, email, displayName); err != nil {
		t.Fatalf("insert profile fixture: %v", err)
	}
}

func insertHTTPGroup(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name string, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		 VALUES ($1, $2, 'EUR', 'plane', 1, true, $3, CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, name, owner, deleted); err != nil {
		t.Fatalf("insert group fixture: %v", err)
	}
}

func insertHTTPMembership(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left); err != nil {
		t.Fatalf("insert membership fixture: %v", err)
	}
}

func insertHTTPExpense(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by, deleted_at)
		 VALUES ($1, $2, 'Secret Lunch Expense', 4200, 'EUR', 'food_drink', '2026-12-19', 'equal', $3,
		         CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, groupID, actor, deleted); err != nil {
		t.Fatalf("insert expense fixture: %v", err)
	}
}

func insertHTTPSettlement(t *testing.T, pool *pgxpool.Pool, id, groupID, from, to uuid.UUID, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by, deleted_at)
		 VALUES ($1, $2, $3, $4, 5000, 'EUR', '2026-12-19', 'Secret settlement note', $3,
		         CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, groupID, from, to, deleted); err != nil {
		t.Fatalf("insert settlement fixture: %v", err)
	}
}

func assertAllowedConflictProblem(t *testing.T, rec *httptest.ResponseRecorder) {
	t.Helper()
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode conflict map: %v; body=%s", err, rec.Body.String())
	}
	allowed := map[string]bool{
		"type": true, "title": true, "status": true, "code": true, "detail": true,
		"current_version": true, "actor_id": true,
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

func TestCreateGroupEndpointIdempotencyAndValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	groupID := idgen.NewUUIDv7()

	key := idgen.NewUUIDv7().String()
	body := createGroupBody(t, groupID, "Lisbon Secret Trip", "EUR", "plane", 2, true)
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups", body, jsonHeaders(key))
	if rec.Code != http.StatusCreated {
		t.Fatalf("POST /v1/groups status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("Content-Type = %q, want application/json", ct)
	}
	firstBody := append([]byte(nil), rec.Body.Bytes()...)
	got := decodeGroup(t, rec)
	if uuid.UUID(got.Id) != groupID || got.Name != "Lisbon Secret Trip" || got.Currency != "EUR" || got.Icon != "plane" || got.Color != 2 || !got.SimplifyDebts {
		t.Fatalf("created group = %+v", got)
	}
	if uuid.UUID(got.CreatedBy) != userID || got.Version != 1 {
		t.Fatalf("created group created_by/version = %s/%d, want %s/1", got.CreatedBy, got.Version, userID)
	}
	if got.CreatedAt.IsZero() || got.CreatedAt.Location() != time.UTC || got.UpdatedAt.IsZero() || got.UpdatedAt.Location() != time.UTC {
		t.Fatalf("created timestamps not UTC: %v / %v", got.CreatedAt, got.UpdatedAt)
	}

	// Replay with the same key returns the exact stored bytes and writes nothing new.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", body, jsonHeaders(key))
	if rec.Code != http.StatusCreated {
		t.Fatalf("replayed POST status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if string(rec.Body.Bytes()) != string(firstBody) {
		t.Fatalf("replayed body differs:\nfirst=%s\nreplay=%s", firstBody, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups`); n != 1 {
		t.Fatalf("group rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity`); n != 1 {
		t.Fatalf("activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("notification_outbox rows = %d, want 0", n)
	}

	// Same client id with a different key is already_exists and never exposes the group name.
	dupKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", body, jsonHeaders(dupKey))
	assertProblem(t, rec, http.StatusConflict, "already_exists")
	assertNoSecrets(t, "duplicate problem", rec.Body.String(), "Lisbon Secret Trip", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, dupKey); n != 0 {
		t.Fatalf("rejected duplicate stored idempotency rows = %d, want 0", n)
	}

	// Missing or malformed Idempotency-Key is a 400 validation_error.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", createGroupBody(t, idgen.NewUUIDv7(), "No Key", "EUR", "home", 0, true), authHeaders(""))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", createGroupBody(t, idgen.NewUUIDv7(), "Bad Key", "EUR", "home", 0, true), authHeaders(testUUIDv4))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", createGroupBody(t, idgen.NewUUIDv7(), "Bad Key", "EUR", "home", 0, true), jsonHeaders("not-a-uuid"))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	// Unauthenticated mutation is rejected.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", createGroupBody(t, idgen.NewUUIDv7(), "No Auth", "EUR", "home", 0, true), map[string]string{"Content-Type": "application/json", "Idempotency-Key": idgen.NewUUIDv7().String()})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	validationCases := []struct {
		name  string
		body  string
		field string
	}{
		{name: "unknown currency", body: createGroupBody(t, idgen.NewUUIDv7(), "Validation Secret", "ZZZ", "home", 0, true), field: "currency"},
		{name: "whitespace name", body: createGroupBody(t, idgen.NewUUIDv7(), "   ", "EUR", "home", 0, true), field: "name"},
		{name: "invalid icon", body: createGroupBody(t, idgen.NewUUIDv7(), "Validation Secret", "EUR", "rocket", 0, true)},
		{name: "color out of range", body: createGroupBody(t, idgen.NewUUIDv7(), "Validation Secret", "EUR", "home", 5, true)},
		{name: "name too long", body: createGroupBody(t, idgen.NewUUIDv7(), strings.Repeat("a", 81), "EUR", "home", 0, true)},
		{name: "uuid v4 id", body: createGroupBody(t, uuid.MustParse(testUUIDv4), "Validation Secret", "EUR", "home", 0, true)},
	}
	for _, tc := range validationCases {
		t.Run(tc.name, func(t *testing.T) {
			key := idgen.NewUUIDv7().String()
			rec := doRequest(t, handler, http.MethodPost, "/v1/groups", tc.body, jsonHeaders(key))
			p := assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "validation problem", rec.Body.String(), "Validation Secret", "alice@example.com", testBearer)
			if tc.field != "" {
				if p.Errors == nil {
					t.Fatalf("validation problem missing errors: %s", rec.Body.String())
				}
				found := false
				for _, fe := range *p.Errors {
					if fe.Field == tc.field {
						found = true
					}
				}
				if !found {
					t.Fatalf("validation errors = %+v, want field %q", *p.Errors, tc.field)
				}
			}
			if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key); n != 0 {
				t.Fatalf("rejected validation stored idempotency rows = %d, want 0", n)
			}
		})
	}
}

func TestCreateGroupConcurrentSameClientIDDifferentKeys(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)

	groupID := idgen.NewUUIDv7()
	body := createGroupBody(t, groupID, "Concurrent Secret Trip", "EUR", "plane", 1, true)
	keys := []string{idgen.NewUUIDv7().String(), idgen.NewUUIDv7().String()}
	recs := make([]*httptest.ResponseRecorder, 2)
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range keys {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			<-start
			recs[i] = doRequest(t, handler, http.MethodPost, "/v1/groups", body, jsonHeaders(keys[i]))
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
			p := assertProblem(t, rec, http.StatusConflict, "already_exists")
			_ = p
			assertNoSecrets(t, "concurrent conflict", rec.Body.String(), "Concurrent Secret Trip", "alice@example.com")
		}
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups`); n != 1 {
		t.Fatalf("group rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members`); n != 1 {
		t.Fatalf("member rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity`); n != 1 {
		t.Fatalf("activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys`); n != 1 {
		t.Fatalf("idempotency rows = %d, want 1 (failed request rolled back)", n)
	}
}

func TestUpdateGroupEndpointReplayConflictAndAccess(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Lisbon Secret Trip", "EUR", "plane", 1, true), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}

	patchKey := idgen.NewUUIDv7().String()
	patchBody := updateGroupBody(t, "Porto Secret Trip", "EUR", "home", 2, true, 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH group status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	firstPatchBody := append([]byte(nil), rec.Body.Bytes()...)
	got := decodeGroup(t, rec)
	if uuid.UUID(got.Id) != groupID || got.Version != 2 || got.Name != "Porto Secret Trip" || got.Icon != "home" || got.Color != 2 {
		t.Fatalf("updated group = %+v", got)
	}
	// Replay with the same key returns byte-identical content and does not bump again.
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(), patchBody, jsonHeaders(patchKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstPatchBody) {
		t.Fatalf("PATCH replay status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND version = 2`, groupID); n != 1 {
		t.Fatalf("replayed PATCH bumped version")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group'`, groupID); n != 2 {
		t.Fatalf("group change_log rows = %d, want 2", n)
	}

	// Simulate another actor changing the group to version 3.
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")
	if _, err := pool.Exec(context.Background(),
		`UPDATE groups SET name = 'Bob Private Group', version = 3 WHERE id = $1`, groupID); err != nil {
		t.Fatalf("update group fixture: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id)
		 VALUES ($1, 'group', $1, 'upsert', 3, $2)`, groupID, bob); err != nil {
		t.Fatalf("insert conflict change_log fixture: %v", err)
	}

	conflictKey := idgen.NewUUIDv7().String()
	conflictBody := updateGroupBody(t, "Alice Rejected Secret", "EUR", "home", 2, true, 2)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(), conflictBody, jsonHeaders(conflictKey))
	p := assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 3 {
		t.Fatalf("conflict current_version = %v, want 3", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != bob {
		t.Fatalf("conflict actor_id = %v, want %s", p.ActorId, bob)
	}
	if p.CurrentDeleted != nil || p.Errors != nil {
		t.Fatalf("conflict problem unexpected fields: %+v", p)
	}
	assertAllowedConflictProblem(t, rec)
	assertNoSecrets(t, "group conflict problem", rec.Body.String(),
		"Bob Private Group", "Bob Secretname", "bob@example.com",
		"Lisbon Secret Trip", "Porto Secret Trip", "Alice Rejected Secret", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictKey); n != 0 {
		t.Fatalf("conflict stored idempotency rows = %d, want 0", n)
	}
	// The rejected key was not cached: it executes when retried with the current version.
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		updateGroupBody(t, "Final Name", "EUR", "home", 2, true, 3), jsonHeaders(conflictKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("reused rejected PATCH key status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if final := decodeGroup(t, rec); final.Version != 4 || final.Name != "Final Name" {
		t.Fatalf("final group = %+v", final)
	}

	// Non-member, left member, deleted group and nonexistent group all return 404 not_member.
	otherGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, otherGroup, bob, "Other Secret Group", false)
	insertHTTPMembership(t, pool, otherGroup, bob, "owner", false)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+otherGroup.String(),
		updateGroupBody(t, "Hijack", "EUR", "home", 2, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "non-member problem", rec.Body.String(), "Other Secret Group", "Hijack")

	leftGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, leftGroup, bob, "Left Secret Group", false)
	insertHTTPMembership(t, pool, leftGroup, userID, "member", true)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+leftGroup.String(),
		updateGroupBody(t, "Hijack", "EUR", "home", 2, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "left member problem", rec.Body.String(), "Left Secret Group", "Hijack")

	deletedGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, deletedGroup, userID, "Deleted Secret Group", true)
	insertHTTPMembership(t, pool, deletedGroup, userID, "owner", false)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+deletedGroup.String(),
		updateGroupBody(t, "Hijack", "EUR", "home", 2, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "deleted group problem", rec.Body.String(), "Deleted Secret Group", "Hijack")

	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+idgen.NewUUIDv7().String(),
		updateGroupBody(t, "Hijack", "EUR", "home", 2, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	// Contract validation and Idempotency-Key failures are 400 validation_error.
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		mustJSON(t, map[string]any{"name": "No Version", "currency": "EUR", "icon": "home", "color": 2, "simplify_debts": true}),
		jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		updateGroupBody(t, "Bad Version", "EUR", "home", 2, true, 0), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		updateGroupBody(t, "Bad Icon", "EUR", "rocket", 2, true, 4), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		updateGroupBody(t, "No Key", "EUR", "home", 2, true, 4), authHeaders(""))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+groupID.String(),
		updateGroupBody(t, "Bad Key", "EUR", "home", 2, true, 4), authHeaders(testUUIDv4))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")

	// Locked currency after a soft-deleted expense returns 422 and no PII.
	lockedGroup := idgen.NewUUIDv7()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, lockedGroup, "Locked Secret Group", "EUR", "home", 0, true), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create locked group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPExpense(t, pool, idgen.NewUUIDv7(), lockedGroup, userID, true)
	lockKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+lockedGroup.String(),
		updateGroupBody(t, "Locked Secret Group", "USD", "home", 0, true, 1), jsonHeaders(lockKey))
	assertProblem(t, rec, http.StatusUnprocessableEntity, "group_currency_locked")
	assertNoSecrets(t, "locked currency problem", rec.Body.String(), "Locked Secret Group", "Secret Lunch Expense", "4200", "alice@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, lockKey); n != 0 {
		t.Fatalf("locked rejection stored idempotency rows = %d, want 0", n)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+lockedGroup.String(),
		updateGroupBody(t, "Locked Renamed", "EUR", "home", 0, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusOK {
		t.Fatalf("same-currency update status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
}

func TestDeleteGroupEndpointOwnerAndErrors(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, groupID, "Delete Secret Group", "EUR", "plane", 1, true), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPMembership(t, pool, groupID, bob, "member", false)

	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=1", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("DELETE group status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	firstBody := append([]byte(nil), rec.Body.Bytes()...)
	deleted := decodeDeletedEntity(t, rec)
	if uuid.UUID(deleted.Id) != groupID || !bool(deleted.Deleted) || deleted.Version != 2 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	// Replay returns identical content and does not write new rows.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=1", "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstBody) {
		t.Fatalf("DELETE replay status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND version = 2 AND deleted_at IS NOT NULL`, groupID); n != 1 {
		t.Fatalf("group not soft deleted/version bumped")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group' AND op = 'delete'`, groupID); n != 1 {
		t.Fatalf("group delete change rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type <> 'group_created'`, groupID); n != 0 {
		t.Fatalf("unexpected activity rows after delete = %d", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("notification_outbox rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NOT NULL`, groupID); n != 2 {
		t.Fatalf("left membership rows = %d, want 2", n)
	}

	// Already deleted: not_member.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=2", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	// Missing/invalid base_version and missing/bad idempotency key.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String(), "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=0", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=2", "", authHeaders(""))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+groupID.String()+"?base_version=2", "", authHeaders(testUUIDv4))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")

	// Active non-owner member is forbidden.
	memberGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, memberGroup, bob, "Owner Bob Secret Group", false)
	insertHTTPMembership(t, pool, memberGroup, bob, "owner", false)
	insertHTTPMembership(t, pool, memberGroup, userID, "member", false)
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+memberGroup.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusForbidden, "forbidden")
	assertNoSecrets(t, "forbidden problem", rec.Body.String(), "Owner Bob Secret Group", "Bob Secretname", "bob@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND deleted_at IS NULL`, memberGroup); n != 1 {
		t.Fatal("forbidden delete still deleted the group")
	}

	// Non-member and nonexistent group are not_member.
	nonMemberGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, nonMemberGroup, bob, "Hidden Bob Group", false)
	insertHTTPMembership(t, pool, nonMemberGroup, bob, "owner", false)
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+nonMemberGroup.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "non-member delete problem", rec.Body.String(), "Hidden Bob Group")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+idgen.NewUUIDv7().String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	// Non-empty groups (soft-deleted expense, settlement, soft-deleted settlement) return 409 group_not_empty.
	nonEmpty := []struct {
		name   string
		settle bool
		gone   bool
	}{
		{name: "soft-deleted expense", gone: true},
		{name: "active settlement", settle: true},
		{name: "soft-deleted settlement", settle: true, gone: true},
	}
	for _, tc := range nonEmpty {
		t.Run(tc.name, func(t *testing.T) {
			gid := idgen.NewUUIDv7()
			rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
				createGroupBody(t, gid, "NonEmpty Secret Group", "EUR", "home", 0, true), jsonHeaders(idgen.NewUUIDv7().String()))
			if rec.Code != http.StatusCreated {
				t.Fatalf("create non-empty group status = %d; body=%s", rec.Code, rec.Body.String())
			}
			if tc.settle {
				insertHTTPSettlement(t, pool, idgen.NewUUIDv7(), gid, userID, bob, tc.gone)
			} else {
				insertHTTPExpense(t, pool, idgen.NewUUIDv7(), gid, userID, tc.gone)
			}
			key := idgen.NewUUIDv7().String()
			rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+gid.String()+"?base_version=1", "", jsonHeaders(key))
			assertProblem(t, rec, http.StatusConflict, "group_not_empty")
			assertNoSecrets(t, "non-empty problem", rec.Body.String(), "NonEmpty Secret Group", "Secret Lunch Expense", "Secret settlement note", "4200", "5000")
			if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key); n != 0 {
				t.Fatalf("non-empty rejection stored idempotency rows = %d, want 0", n)
			}
		})
	}

	// Version conflict on delete returns conflict_version metadata only.
	conflictGroup := idgen.NewUUIDv7()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, conflictGroup, "Conflict Delete Secret", "EUR", "home", 0, true), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create conflict group status = %d; body=%s", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+conflictGroup.String(),
		updateGroupBody(t, "Conflict Delete Renamed", "EUR", "home", 0, true, 1), jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusOK {
		t.Fatalf("patch conflict group status = %d; body=%s", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+conflictGroup.String()+"?base_version=1", "", jsonHeaders(idgen.NewUUIDv7().String()))
	p := assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 2 {
		t.Fatalf("delete conflict current_version = %v, want 2", p.CurrentVersion)
	}
	if p.ActorId == nil || uuid.UUID(*p.ActorId) != userID {
		t.Fatalf("delete conflict actor_id = %v, want %s", p.ActorId, userID)
	}
	assertAllowedConflictProblem(t, rec)
	assertNoSecrets(t, "delete conflict problem", rec.Body.String(),
		"Conflict Delete Secret", "Conflict Delete Renamed", "alice@example.com", testBearer)
	if n := httpCountRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND deleted_at IS NULL AND version = 2`, conflictGroup); n != 1 {
		t.Fatal("conflicted delete mutated the group")
	}
}
