package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

func decodeGroupMember(t *testing.T, rec *httptest.ResponseRecorder) GroupMember {
	t.Helper()
	var m GroupMember
	if err := json.Unmarshal(rec.Body.Bytes(), &m); err != nil {
		t.Fatalf("decode group member: %v; body=%s", err, rec.Body.String())
	}
	return m
}

func addMemberBody(t *testing.T, userID uuid.UUID) string {
	t.Helper()
	return mustJSON(t, map[string]any{"user_id": userID.String()})
}

func muteBody(t *testing.T, muted bool) string {
	t.Helper()
	return mustJSON(t, map[string]any{"muted": muted})
}

func insertHTTPLedgerExpense(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, payers, splits map[uuid.UUID]int64) {
	t.Helper()
	var total int64
	for _, amount := range payers {
		total += amount
	}
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
		 VALUES ($1, $2, 'Secret Lunch Expense', $3, 'EUR', 'food_drink', '2026-12-19', 'exact', $4)`,
		id, groupID, total, actor); err != nil {
		t.Fatalf("insert HTTP ledger expense: %v", err)
	}
	for userID, amount := range payers {
		if _, err := pool.Exec(context.Background(),
			`INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`,
			id, userID, amount); err != nil {
			t.Fatalf("insert HTTP expense payer: %v", err)
		}
	}
	for userID, amount := range splits {
		if _, err := pool.Exec(context.Background(),
			`INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`,
			id, userID, amount); err != nil {
			t.Fatalf("insert HTTP expense split: %v", err)
		}
	}
}

func insertHTTPSettlementAmount(t *testing.T, pool *pgxpool.Pool, id, groupID, from, to uuid.UUID, amount int64) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by)
		 VALUES ($1, $2, $3, $4, $5, 'EUR', '2026-12-19', 'Secret settlement note', $3)`,
		id, groupID, from, to, amount); err != nil {
		t.Fatalf("insert HTTP ledger settlement: %v", err)
	}
}

func TestMembersEndpointsLifecycleIdempotencyAndPaths(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	mainGroup := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, mainGroup, "Members Secret Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create main group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	// Bob and Alice share a second active group so Bob is a known connection.
	sharedGroup := idgen.NewUUIDv7()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, sharedGroup, "Shared Secret Group", "EUR", "home", 2, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create shared group status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	insertHTTPMembership(t, pool, sharedGroup, bob, "member", false)

	// POST /v1/groups/{id}/members adds Bob and records member_joined.
	addKey := idgen.NewUUIDv7().String()
	addBody := addMemberBody(t, bob)
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/members", addBody, jsonHeaders(addKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("add member status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("add member Content-Type = %q, want application/json", ct)
	}
	firstAddBody := append([]byte(nil), rec.Body.Bytes()...)
	member := decodeGroupMember(t, rec)
	if uuid.UUID(member.GroupId) != mainGroup || uuid.UUID(member.UserId) != bob || member.Role != Member || member.Muted || member.LeftAt != nil || member.Version != 1 {
		t.Fatalf("added member = %+v", member)
	}
	if member.JoinedAt.IsZero() || member.JoinedAt.Location() != time.UTC || member.UpdatedAt.IsZero() || member.UpdatedAt.Location() != time.UTC {
		t.Fatalf("member timestamps not UTC: %v / %v", member.JoinedAt, member.UpdatedAt)
	}
	assertNoSecrets(t, "add member response", rec.Body.String(), "Bob Secretname", "bob@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined'`, mainGroup); n != 1 {
		t.Fatalf("member_joined activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'member_joined'`, mainGroup); n != 1 {
		t.Fatalf("member_joined outbox rows = %d, want 1", n)
	}
	var outboxActor uuid.UUID
	if err := pool.QueryRow(context.Background(),
		`SELECT actor_id FROM notification_outbox WHERE group_id = $1 AND type = 'member_joined'`, mainGroup).Scan(&outboxActor); err != nil {
		t.Fatalf("load outbox actor: %v", err)
	}
	if outboxActor != bob {
		t.Fatalf("outbox actor = %s, want joined user %s", outboxActor, bob)
	}

	// Replay with the same key returns byte-identical content and no new rows.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/members", addBody, jsonHeaders(addKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstAddBody) {
		t.Fatalf("replayed add status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined'`, mainGroup); n != 1 {
		t.Fatalf("replayed add member_joined rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, mainGroup); n != 1 {
		t.Fatalf("replayed add outbox rows = %d, want 1", n)
	}

	// PATCH /v1/groups/{id}/members/me updates only the caller's mute flag.
	muteKey := idgen.NewUUIDv7().String()
	muteBodyJSON := muteBody(t, true)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+mainGroup.String()+"/members/me", muteBodyJSON, jsonHeaders(muteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("patch my membership status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	firstMuteBody := append([]byte(nil), rec.Body.Bytes()...)
	muted := decodeGroupMember(t, rec)
	if uuid.UUID(muted.GroupId) != mainGroup || uuid.UUID(muted.UserId) != userID || muted.Role != Owner || !muted.Muted || muted.Version != 2 {
		t.Fatalf("muted membership = %+v", muted)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+mainGroup.String()+"/members/me", muteBodyJSON, jsonHeaders(muteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstMuteBody) {
		t.Fatalf("replayed mute status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2 AND muted = true AND version = 2`, mainGroup, userID); n != 1 {
		t.Fatal("replayed mute bumped version or lost flag")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_left'`, mainGroup); n != 0 {
		t.Fatalf("mute wrote member_left rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, mainGroup); n != 1 {
		t.Fatalf("mute wrote outbox rows = %d, want still 1", n)
	}

	// DELETE /v1/groups/{id}/members/{userId} removes zero-balance Bob.
	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+bob.String(), "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("delete member status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	firstDeleteBody := append([]byte(nil), rec.Body.Bytes()...)
	deleted := decodeDeletedEntity(t, rec)
	if uuid.UUID(deleted.Id) != bob || !bool(deleted.Deleted) || deleted.Version != 2 {
		t.Fatalf("removed member = %+v", deleted)
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+bob.String(), "", jsonHeaders(deleteKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstDeleteBody) {
		t.Fatalf("replayed delete status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2 AND left_at IS NOT NULL AND version = 2`, mainGroup, bob); n != 1 {
		t.Fatal("member not marked left/version bumped")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_left'`, mainGroup); n != 1 {
		t.Fatalf("member_left activity rows = %d, want 1", n)
	}

	// Left target is hidden and cannot be removed again.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+bob.String(), "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "left target problem", rec.Body.String(), "Members Secret Group", "Bob Secretname", "bob@example.com")

	// Self leave is allowed for the owner and transfers ownership when others
	// remain; here Alice is the last active member and leaves cleanly.
	leaveKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+userID.String(), "", jsonHeaders(leaveKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("self leave status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	left := decodeDeletedEntity(t, rec)
	if uuid.UUID(left.Id) != userID || !bool(left.Deleted) || left.Version != 3 {
		t.Fatalf("self leave = %+v", left)
	}
	// After leaving, all member operations return 404 not_member.
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+mainGroup.String()+"/members/me", muteBody(t, false), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+userID.String(), "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	assertNoSecrets(t, "members request logs", api.logs.String(), "Members Secret Group", "Shared Secret Group", "Bob Secretname", "bob@example.com", testBearer)
}

func TestMembersEndpointsErrorsPrivacyAndRejectedKeys(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	mainGroup := idgen.NewUUIDv7()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, mainGroup, "Main Members Secret Group", "EUR", "plane", 1, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create main group status = %d; body=%s", rec.Code, rec.Body.String())
	}

	// Add target that shares no active group with caller -> 404 not_found.
	addKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/members", addMemberBody(t, bob), jsonHeaders(addKey))
	assertProblem(t, rec, http.StatusNotFound, "not_found")
	assertNoSecrets(t, "unknown target problem", rec.Body.String(), "Bob Secretname", "bob@example.com", "Main Members Secret Group")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, addKey); n != 0 {
		t.Fatalf("rejected add stored idempotency rows = %d, want 0", n)
	}

	// Nonexistent group and non-member caller collapse to not_member.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+idgen.NewUUIDv7().String()+"/members", addMemberBody(t, bob), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	hiddenGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, hiddenGroup, bob, "Hidden Bob Secret Group", false)
	insertHTTPMembership(t, pool, hiddenGroup, bob, "owner", false)
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+hiddenGroup.String()+"/members", addMemberBody(t, bob), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "non-member add problem", rec.Body.String(), "Hidden Bob Secret Group", "Bob Secretname", "bob@example.com")

	// Member limit reached -> 409 member_limit_reached with no cached key.
	limitKey := idgen.NewUUIDv7().String()
	limitGroup := idgen.NewUUIDv7()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups",
		createGroupBody(t, limitGroup, "Limit Secret Group", "EUR", "home", 0, true),
		jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create limit group status = %d; body=%s", rec.Code, rec.Body.String())
	}
	for i := 0; i < 63; i++ {
		filler := idgen.NewUUIDv7()
		insertHTTPProfile(t, pool, filler, "filler@example.com", "Filler")
		insertHTTPMembership(t, pool, limitGroup, filler, "member", false)
	}
	sharedGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, sharedGroup, userID, "Limit Shared Group", false)
	insertHTTPMembership(t, pool, sharedGroup, userID, "owner", false)
	insertHTTPMembership(t, pool, sharedGroup, bob, "member", false)
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+limitGroup.String()+"/members", addMemberBody(t, bob), jsonHeaders(limitKey))
	assertProblem(t, rec, http.StatusConflict, "member_limit_reached")
	assertNoSecrets(t, "member limit problem", rec.Body.String(), "Limit Secret Group", "Bob Secretname", "bob@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, limitKey); n != 0 {
		t.Fatalf("member limit rejection stored idempotency rows = %d, want 0", n)
	}

	// Non-owner member cannot remove another member -> 403 forbidden.
	ownerGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, ownerGroup, bob, "Owner Bob Secret Group", false)
	insertHTTPMembership(t, pool, ownerGroup, bob, "owner", false)
	insertHTTPMembership(t, pool, ownerGroup, userID, "member", false)
	carol := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, carol, "carol@example.com", "Carol Secretname")
	insertHTTPMembership(t, pool, ownerGroup, carol, "member", false)
	forbiddenKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+ownerGroup.String()+"/members/"+carol.String(), "", jsonHeaders(forbiddenKey))
	assertProblem(t, rec, http.StatusForbidden, "forbidden")
	assertNoSecrets(t, "forbidden remove problem", rec.Body.String(), "Owner Bob Secret Group", "Bob Secretname", "Carol Secretname", "bob@example.com", "carol@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2 AND left_at IS NULL AND version = 1`, ownerGroup, carol); n != 1 {
		t.Fatal("forbidden remove mutated target membership")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, forbiddenKey); n != 0 {
		t.Fatalf("forbidden rejection stored idempotency rows = %d, want 0", n)
	}

	// Non-zero balance blocks leave -> 409 balance_not_zero; key not cached
	// and succeeds once the balance is settled.
	balanceGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, balanceGroup, bob, "Balance Secret Group", false)
	insertHTTPMembership(t, pool, balanceGroup, bob, "owner", false)
	insertHTTPMembership(t, pool, balanceGroup, userID, "member", false)
	insertHTTPLedgerExpense(t, pool, idgen.NewUUIDv7(), balanceGroup, bob,
		map[uuid.UUID]int64{bob: 1000}, map[uuid.UUID]int64{userID: 1000})
	balanceKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+balanceGroup.String()+"/members/"+userID.String(), "", jsonHeaders(balanceKey))
	assertProblem(t, rec, http.StatusConflict, "balance_not_zero")
	assertNoSecrets(t, "balance not zero problem", rec.Body.String(),
		"Balance Secret Group", "Secret Lunch Expense", "Secret settlement note", "1000", "Bob Secretname", "bob@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, balanceKey); n != 0 {
		t.Fatalf("balance rejection stored idempotency rows = %d, want 0", n)
	}
	insertHTTPSettlementAmount(t, pool, idgen.NewUUIDv7(), balanceGroup, userID, bob, 1000)
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+balanceGroup.String()+"/members/"+userID.String(), "", jsonHeaders(balanceKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("retried leave after settlement status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	left := decodeDeletedEntity(t, rec)
	if uuid.UUID(left.Id) != userID || !bool(left.Deleted) || left.Version != 2 {
		t.Fatalf("retried leave after settlement = %+v", left)
	}

	// Removing a non-member target by the owner is 404 not_member.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+mainGroup.String()+"/members/"+idgen.NewUUIDv7().String(), "", jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	// Missing/bad idempotency keys and bad bodies are 400 validation_error.
	for _, key := range []string{"", testUUIDv4} {
		for _, req := range []struct {
			method string
			target string
			body   string
		}{
			{http.MethodPost, "/v1/groups/" + mainGroup.String() + "/members", addMemberBody(t, bob)},
			{http.MethodPatch, "/v1/groups/" + mainGroup.String() + "/members/me", muteBody(t, true)},
			{http.MethodDelete, "/v1/groups/" + mainGroup.String() + "/members/" + bob.String(), ""},
		} {
			headers := authHeaders(key)
			if req.body != "" {
				headers["Content-Type"] = "application/json"
			}
			rec = doRequest(t, handler, req.method, req.target, req.body, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		}
	}
	badBodyCases := []struct {
		name string
		body string
	}{
		{name: "missing user_id", body: `{}`},
		{name: "unknown field", body: `{"user_id":"` + bob.String() + `","extra":true}`},
		{name: "bad user_id", body: `{"user_id":"not-a-uuid"}`},
	}
	for _, tc := range badBodyCases {
		t.Run(tc.name, func(t *testing.T) {
			key := idgen.NewUUIDv7().String()
			rec := doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/members", tc.body, jsonHeaders(key))
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key); n != 0 {
				t.Fatalf("invalid body stored idempotency rows = %d, want 0", n)
			}
		})
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/groups/"+mainGroup.String()+"/members/me", `{}`, jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")

	// Unauthenticated mutation is rejected.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/members", addMemberBody(t, bob),
		map[string]string{"Content-Type": "application/json", "Idempotency-Key": idgen.NewUUIDv7().String()})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// Unrelated stubs remain 501.
	rec = doRequest(t, handler, http.MethodGet, "/v1/groups/"+mainGroup.String()+"/snapshot", "", authHeaders(""))
	assertProblem(t, rec, http.StatusNotImplemented, "not_implemented")

	assertNoSecrets(t, "members error logs", api.logs.String(),
		"Main Members Secret Group", "Hidden Bob Secret Group", "Limit Secret Group", "Owner Bob Secret Group",
		"Balance Secret Group", "Secret Lunch Expense", "Secret settlement note", "Bob Secretname", "Carol Secretname",
		"bob@example.com", "carol@example.com", testBearer)
}
