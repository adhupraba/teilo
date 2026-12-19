package httpapi

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

func insertHTTPInvite(t *testing.T, pool *pgxpool.Pool, id, groupID, createdBy uuid.UUID, token string, expiresAt time.Time, maxUses, uses int, revoked bool) {
	t.Helper()
	sum := sha256.Sum256([]byte(token))
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses, uses, revoked_at)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, CASE WHEN $8 THEN now() ELSE NULL END)`,
		id, groupID, sum[:], createdBy, expiresAt, maxUses, uses, revoked); err != nil {
		t.Fatalf("insert HTTP invite fixture: %v", err)
	}
}

func inviteTokenFixture(ch byte) string {
	return strings.Repeat(string(ch), 43)
}

func decodeInviteCreate(t *testing.T, rec *httptest.ResponseRecorder) InviteCreateResponse {
	t.Helper()
	var out InviteCreateResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("decode invite create: %v; body=%s", err, rec.Body.String())
	}
	return out
}

func decodeInviteList(t *testing.T, rec *httptest.ResponseRecorder) InviteListResponse {
	t.Helper()
	var out InviteListResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("decode invite list: %v; body=%s", err, rec.Body.String())
	}
	return out
}

func decodeInvitePreview(t *testing.T, rec *httptest.ResponseRecorder) InvitePreview {
	t.Helper()
	var out InvitePreview
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("decode invite preview: %v; body=%s", err, rec.Body.String())
	}
	return out
}

func decodeInviteAccept(t *testing.T, rec *httptest.ResponseRecorder) InviteAcceptResponse {
	t.Helper()
	var out InviteAcceptResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
		t.Fatalf("decode invite accept: %v; body=%s", err, rec.Body.String())
	}
	return out
}

func TestInvitesEndpointsLifecycleIdempotencyAndAuth(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")
	carol := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, carol, "carol@example.com", "Carol Secretname")

	mainGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, mainGroup, userID, "Invite Secret Group", false)
	insertHTTPMembership(t, pool, mainGroup, userID, "owner", false)

	// POST /v1/groups/{id}/invites with an omitted body uses defaults.
	createKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/invites", "", authHeaders(createKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create default invite status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("create invite Content-Type = %q, want application/json", ct)
	}
	firstCreateBody := append([]byte(nil), rec.Body.Bytes()...)
	created := decodeInviteCreate(t, rec)
	if uuid.UUID(created.Id) == uuid.Nil || len(created.Token) != 43 || created.MaxUses != 10 || created.Uses != 0 {
		t.Fatalf("created default invite = %+v", created)
	}
	if created.Url != "https://teilo.example.com/join/"+created.Token {
		t.Fatalf("created invite url = %q, want public URL + /join/ + token", created.Url)
	}
	if created.ExpiresAt.IsZero() || created.ExpiresAt.Location() != time.UTC {
		t.Fatalf("created invite expires_at not UTC: %v", created.ExpiresAt)
	}
	delta := time.Until(created.ExpiresAt)
	if delta < 6*24*time.Hour || delta > 8*24*time.Hour {
		t.Fatalf("default expiry delta = %v, want ~7 days", delta)
	}
	var storedHash []byte
	if err := pool.QueryRow(context.Background(), `SELECT token_hash FROM group_invites WHERE id = $1`, uuid.UUID(created.Id)).Scan(&storedHash); err != nil {
		t.Fatalf("load invite hash: %v", err)
	}
	sum := sha256.Sum256([]byte(created.Token))
	if string(storedHash) != string(sum[:]) || strings.Contains(string(storedHash), created.Token) {
		t.Fatalf("stored invite hash = %x, want sha256(token) only", storedHash)
	}

	// Replay returns identical bytes and writes nothing new.
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/invites", "", authHeaders(createKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstCreateBody) {
		t.Fatalf("replayed create status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE group_id = $1`, mainGroup); n != 1 {
		t.Fatalf("invite rows after replay = %d, want 1", n)
	}

	// Custom create with explicit bounds.
	customKey := idgen.NewUUIDv7().String()
	customBody := mustJSON(t, map[string]any{"expires_in_days": 2, "max_uses": 3})
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/invites", customBody, jsonHeaders(customKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("create custom invite status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	firstCustomBody := append([]byte(nil), rec.Body.Bytes()...)
	custom := decodeInviteCreate(t, rec)
	if custom.MaxUses != 3 || custom.Uses != 0 || custom.Token == created.Token {
		t.Fatalf("created custom invite = %+v", custom)
	}
	customDelta := time.Until(custom.ExpiresAt)
	if customDelta < 47*time.Hour || customDelta > 49*time.Hour {
		t.Fatalf("custom expiry delta = %v, want ~2 days", customDelta)
	}
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+mainGroup.String()+"/invites", customBody, jsonHeaders(customKey))
	if rec.Code != http.StatusCreated || string(rec.Body.Bytes()) != string(firstCustomBody) {
		t.Fatalf("replayed custom create status=%d body=%s, want identical 201", rec.Code, rec.Body.String())
	}

	// GET /v1/groups/{id}/invites returns metadata only.
	rec = doRequest(t, handler, http.MethodGet, "/v1/groups/"+mainGroup.String()+"/invites", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("list invites status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	listBody := rec.Body.String()
	list := decodeInviteList(t, rec)
	if len(list.Invites) != 2 {
		t.Fatalf("listed invites = %d, want 2", len(list.Invites))
	}
	seenIDs := map[uuid.UUID]bool{}
	for _, item := range list.Invites {
		seenIDs[uuid.UUID(item.Id)] = true
		if item.MaxUses < 1 || item.Uses < 0 || item.CreatedAt.IsZero() || item.CreatedAt.Location() != time.UTC || item.ExpiresAt.Location() != time.UTC {
			t.Fatalf("invite list item = %+v", item)
		}
	}
	if !seenIDs[uuid.UUID(created.Id)] || !seenIDs[uuid.UUID(custom.Id)] {
		t.Fatalf("listed invite ids = %v, want both created ids", seenIDs)
	}
	hashHex := hex.EncodeToString(sum[:])
	for _, secret := range []string{created.Token, custom.Token, "/join/", "https://teilo.example.com", hashHex, `"token"`, `"url"`} {
		if strings.Contains(listBody, secret) {
			t.Errorf("invite list leaked %q: %s", secret, listBody)
		}
	}

	// A distinct group where Alice is a signed-in non-member exercises preview
	// and accept.
	joinGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, joinGroup, bob, "Join Secret Group", false)
	insertHTTPMembership(t, pool, joinGroup, bob, "owner", false)
	insertHTTPMembership(t, pool, joinGroup, carol, "member", false)
	if _, err := pool.Exec(context.Background(),
		`UPDATE group_members SET joined_at = CASE WHEN user_id = $2 THEN now() - interval '2 hours' ELSE now() - interval '1 hour' END
		 WHERE group_id = $1`, joinGroup, bob); err != nil {
		t.Fatalf("set join group joined_at: %v", err)
	}
	joinToken := inviteTokenFixture('J')
	joinInviteID := idgen.NewUUIDv7()
	insertHTTPInvite(t, pool, joinInviteID, joinGroup, bob, joinToken, time.Now().UTC().Add(time.Hour), 3, 0, false)

	rec = doRequest(t, handler, http.MethodGet, "/v1/invites/"+joinToken, "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("preview invite status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	previewBody := rec.Body.String()
	preview := decodeInvitePreview(t, rec)
	if uuid.UUID(preview.GroupId) != joinGroup || preview.GroupName != "Join Secret Group" || preview.Currency != "EUR" {
		t.Fatalf("preview = %+v", preview)
	}
	if preview.MemberCount != 2 || len(preview.Members) != 2 {
		t.Fatalf("preview member_count/members = %d/%d, want 2/2", preview.MemberCount, len(preview.Members))
	}
	if uuid.UUID(preview.Inviter.Id) != bob || preview.Inviter.DisplayName != "Bob Secretname" || preview.Members[0].DisplayName != "Bob Secretname" || preview.Members[1].DisplayName != "Carol Secretname" {
		t.Fatalf("preview profiles = inviter:%+v members:%+v", preview.Inviter, preview.Members)
	}
	for _, secret := range []string{joinToken, "bob@example.com", "carol@example.com", "alice@example.com", `"email"`, "notification_prefs", "username"} {
		if strings.Contains(previewBody, secret) {
			t.Errorf("preview response leaked %q: %s", secret, previewBody)
		}
	}

	// Accept joins Alice, writes member_joined activity/outbox/change log, and
	// replays byte-identically without duplicate writes.
	acceptKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/invites/"+joinToken+"/accept", "", authHeaders(acceptKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("accept invite status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	firstAcceptBody := append([]byte(nil), rec.Body.Bytes()...)
	accepted := decodeInviteAccept(t, rec)
	if uuid.UUID(accepted.GroupId) != joinGroup || uuid.UUID(accepted.Membership.UserId) != userID || accepted.Membership.Role != Member || accepted.Membership.Muted || accepted.Membership.LeftAt != nil || accepted.Membership.Version != 1 {
		t.Fatalf("accepted invite = %+v", accepted)
	}
	if accepted.Membership.JoinedAt.Location() != time.UTC || accepted.Membership.UpdatedAt.Location() != time.UTC {
		t.Fatalf("accepted timestamps not UTC: %+v", accepted.Membership)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 1`, joinInviteID); n != 1 {
		t.Fatal("accept did not increment invite uses")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined' AND actor_id = $2`, joinGroup, userID); n != 1 {
		t.Fatalf("member_joined activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'member_joined' AND actor_id = $2`, joinGroup, userID); n != 1 {
		t.Fatalf("member_joined outbox rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'upsert' AND actor_id = $2`, joinGroup, userID); n != 1 {
		t.Fatalf("group_member change rows = %d, want 1", n)
	}
	rec = doRequest(t, handler, http.MethodPost, "/v1/invites/"+joinToken+"/accept", "", authHeaders(acceptKey))
	if rec.Code != http.StatusOK || string(rec.Body.Bytes()) != string(firstAcceptBody) {
		t.Fatalf("replayed accept status=%d body=%s, want identical 200", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined'`, joinGroup); n != 1 {
		t.Fatalf("replayed accept activity rows = %d, want 1", n)
	}

	// Already active member with a fresh key returns the existing membership
	// without incrementing uses or writing rows.
	againKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/invites/"+joinToken+"/accept", "", authHeaders(againKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("accept as existing member status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	again := decodeInviteAccept(t, rec)
	if uuid.UUID(again.Membership.UserId) != userID || again.Membership.Version != 1 || again.Membership.Role != Member {
		t.Fatalf("existing member accept = %+v", again)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 1`, joinInviteID); n != 1 {
		t.Fatal("existing member accept incremented invite uses")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined'`, joinGroup); n != 1 {
		t.Fatalf("existing member accept activity rows = %d, want 1", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'member_joined'`, joinGroup); n != 1 {
		t.Fatalf("existing member accept outbox rows = %d, want 1", n)
	}

	// DELETE revoke returns 204, replays, hides the invite from list/preview/accept.
	changesBefore := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, mainGroup)
	revokeKey := idgen.NewUUIDv7().String()
	revokePath := "/v1/groups/" + mainGroup.String() + "/invites/" + uuid.UUID(created.Id).String()
	rec = doRequest(t, handler, http.MethodDelete, revokePath, "", authHeaders(revokeKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("revoke invite status=%d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodDelete, revokePath, "", authHeaders(revokeKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("replayed revoke status=%d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodDelete, revokePath, "", authHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("second revoke fresh key status = %d, want 204; body=%s", rec.Code, rec.Body.String())
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND revoked_at IS NOT NULL AND uses = 0`, uuid.UUID(created.Id)); n != 1 {
		t.Fatal("revoked invite row missing revoked_at")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, mainGroup); n != changesBefore {
		t.Fatalf("revoke wrote change_log rows = %d, want %d", n, changesBefore)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/groups/"+mainGroup.String()+"/invites", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("list after revoke status = %d; body=%s", rec.Code, rec.Body.String())
	}
	afterList := decodeInviteList(t, rec)
	if len(afterList.Invites) != 1 || afterList.Invites[0].Id != custom.Id {
		t.Fatalf("list after revoke = %+v, want only custom invite", afterList.Invites)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/invites/"+created.Token, "", authHeaders(""))
	assertProblem(t, rec, http.StatusGone, "invite_expired")
	rejectedKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/invites/"+created.Token+"/accept", "", authHeaders(rejectedKey))
	assertProblem(t, rec, http.StatusGone, "invite_expired")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, rejectedKey); n != 0 {
		t.Fatalf("rejected accept stored idempotency rows = %d, want 0", n)
	}

	// No-secret scan over responses, problems and logs.
	secrets := []string{
		created.Token, custom.Token, joinToken, hashHex,
		"bob@example.com", "carol@example.com", "alice@example.com",
		"Bob Secretname", "Carol Secretname", "Alice",
		"Invite Secret Group", "Join Secret Group",
		testBearer,
	}
	assertNoSecrets(t, "invite logs", api.logs.String(), secrets...)
	if !strings.Contains(api.logs.String(), `"route":"/v1/invites/{token}"`) ||
		!strings.Contains(api.logs.String(), `"route":"/v1/invites/{token}/accept"`) ||
		!strings.Contains(api.logs.String(), `"route":"/v1/groups/{id}/invites"`) {
		t.Fatalf("invite logs missing safe route templates: %s", api.logs.String())
	}
}

func TestInvitesEndpointsErrorsPrivacyAndValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	userID := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	aliceGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, aliceGroup, userID, "Alice Invite Secret Group", false)
	insertHTTPMembership(t, pool, aliceGroup, userID, "owner", false)
	bobGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, bobGroup, bob, "Bob Invite Secret Group", false)
	insertHTTPMembership(t, pool, bobGroup, bob, "owner", false)

	secretToken := inviteTokenFixture('S')
	unknownToken := inviteTokenFixture('T')
	validInviteID := idgen.NewUUIDv7()
	insertHTTPInvite(t, pool, validInviteID, bobGroup, bob, secretToken, time.Now().UTC().Add(time.Hour), 5, 0, false)
	expiredToken := inviteTokenFixture('E')
	insertHTTPInvite(t, pool, idgen.NewUUIDv7(), bobGroup, bob, expiredToken, time.Now().UTC().Add(-time.Minute), 5, 0, false)
	revokedToken := inviteTokenFixture('R')
	insertHTTPInvite(t, pool, idgen.NewUUIDv7(), bobGroup, bob, revokedToken, time.Now().UTC().Add(time.Hour), 5, 0, true)
	exhaustedToken := inviteTokenFixture('X')
	insertHTTPInvite(t, pool, idgen.NewUUIDv7(), bobGroup, bob, exhaustedToken, time.Now().UTC().Add(time.Hour), 2, 2, false)
	deletedGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, deletedGroup, bob, "Deleted Invite Secret Group", true)
	insertHTTPMembership(t, pool, deletedGroup, bob, "owner", false)
	deletedToken := inviteTokenFixture('D')
	insertHTTPInvite(t, pool, idgen.NewUUIDv7(), deletedGroup, bob, deletedToken, time.Now().UTC().Add(time.Hour), 5, 0, false)

	// Auth is required on every invite operation.
	unauthenticated := []struct {
		method string
		target string
		body   string
		key    string
	}{
		{http.MethodGet, "/v1/groups/" + aliceGroup.String() + "/invites", "", ""},
		{http.MethodPost, "/v1/groups/" + aliceGroup.String() + "/invites", "{}", idgen.NewUUIDv7().String()},
		{http.MethodDelete, "/v1/groups/" + aliceGroup.String() + "/invites/" + validInviteID.String(), "", idgen.NewUUIDv7().String()},
		{http.MethodGet, "/v1/invites/" + secretToken, "", ""},
		{http.MethodPost, "/v1/invites/" + secretToken + "/accept", "", idgen.NewUUIDv7().String()},
	}
	for _, tc := range unauthenticated {
		headers := map[string]string{}
		if tc.key != "" {
			headers["Idempotency-Key"] = tc.key
		}
		if tc.body != "" {
			headers["Content-Type"] = "application/json"
		}
		rec := doRequest(t, handler, tc.method, tc.target, tc.body, headers)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
		assertNoSecrets(t, "unauthenticated invite problem", rec.Body.String(), secretToken, "Bob Invite Secret Group", "Bob Secretname", "bob@example.com")
	}

	// Missing and non-UUIDv7 idempotency keys are 400 validation_error.
	mutationCases := []struct {
		method string
		target string
		body   string
	}{
		{http.MethodPost, "/v1/groups/" + aliceGroup.String() + "/invites", "{}"},
		{http.MethodDelete, "/v1/groups/" + aliceGroup.String() + "/invites/" + validInviteID.String(), ""},
		{http.MethodPost, "/v1/invites/" + secretToken + "/accept", ""},
	}
	for _, tc := range mutationCases {
		for _, key := range []string{"", testUUIDv4} {
			headers := authHeaders(key)
			if tc.body != "" {
				headers["Content-Type"] = "application/json"
			}
			rec := doRequest(t, handler, tc.method, tc.target, tc.body, headers)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		}
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1`, userID); n != 0 {
		t.Fatalf("bad-key mutations stored idempotency rows = %d, want 0", n)
	}

	// Create body validation and rejections are not cached.
	invitesBefore := httpCountRows(t, pool, `SELECT count(*) FROM group_invites`)
	badCreateCases := []struct {
		name string
		body string
	}{
		{"days zero", `{"expires_in_days":0}`},
		{"days negative", `{"expires_in_days":-1}`},
		{"days too large", `{"expires_in_days":31}`},
		{"uses zero", `{"max_uses":0}`},
		{"uses negative", `{"max_uses":-1}`},
		{"uses too large", `{"max_uses":101}`},
		{"unknown field", `{"extra":true}`},
		{"bad json", `{"expires_in_days":`},
	}
	for _, tc := range badCreateCases {
		t.Run(tc.name, func(t *testing.T) {
			key := idgen.NewUUIDv7().String()
			rec := doRequest(t, handler, http.MethodPost, "/v1/groups/"+aliceGroup.String()+"/invites", tc.body, jsonHeaders(key))
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key); n != 0 {
				t.Fatalf("invalid create stored idempotency rows = %d, want 0", n)
			}
		})
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites`); n != invitesBefore {
		t.Fatalf("invalid creates inserted invites = %d, want unchanged %d", n, invitesBefore)
	}
	retryKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPost, "/v1/groups/"+aliceGroup.String()+"/invites", `{"expires_in_days":0}`, jsonHeaders(retryKey))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+aliceGroup.String()+"/invites", `{"expires_in_days":1,"max_uses":1}`, jsonHeaders(retryKey))
	if rec.Code != http.StatusCreated {
		t.Fatalf("retry previously rejected key status = %d, want 201; body=%s", rec.Code, rec.Body.String())
	}
	aliceCreated := decodeInviteCreate(t, rec)

	// Non-member create/list/revoke are 404 not_member without caching or mutation.
	nonMemberKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups/"+bobGroup.String()+"/invites", "{}", jsonHeaders(nonMemberKey))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE group_id = $1`, bobGroup); n != 4 {
		t.Fatalf("non-member create inserted invites = %d, want unchanged 4", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, nonMemberKey); n != 0 {
		t.Fatalf("non-member create stored idempotency rows = %d, want 0", n)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/groups/"+bobGroup.String()+"/invites", "", authHeaders(""))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+bobGroup.String()+"/invites/"+validInviteID.String(), "", authHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND revoked_at IS NULL`, validInviteID); n != 1 {
		t.Fatal("non-member revoke mutated invite")
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+aliceGroup.String()+"/invites/"+idgen.NewUUIDv7().String(), "", authHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_found")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+idgen.NewUUIDv7().String()+"/invites/"+validInviteID.String(), "", authHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")

	// Preview errors and their generic Problem bodies.
	problemSecrets := []string{secretToken, unknownToken, expiredToken, revokedToken, exhaustedToken, deletedToken, "Bob Invite Secret Group", "Deleted Invite Secret Group", "Bob Secretname", "bob@example.com", "Alice", "alice@example.com", testBearer}
	previewCases := []struct {
		name   string
		token  string
		status int
		code   string
	}{
		{"unknown", unknownToken, http.StatusNotFound, "not_found"},
		{"expired", expiredToken, http.StatusGone, "invite_expired"},
		{"revoked", revokedToken, http.StatusGone, "invite_expired"},
		{"exhausted", exhaustedToken, http.StatusGone, "invite_exhausted"},
		{"deleted group", deletedToken, http.StatusNotFound, "not_found"},
	}
	for _, tc := range previewCases {
		t.Run("preview "+tc.name, func(t *testing.T) {
			rec := doRequest(t, handler, http.MethodGet, "/v1/invites/"+tc.token, "", authHeaders(""))
			assertProblem(t, rec, tc.status, tc.code)
			assertNoSecrets(t, "preview problem body", rec.Body.String(), problemSecrets...)
		})
	}

	// Accept errors, not cached, no memberships written.
	acceptCases := []struct {
		name   string
		token  string
		status int
		code   string
	}{
		{"unknown", unknownToken, http.StatusNotFound, "not_found"},
		{"expired", expiredToken, http.StatusGone, "invite_expired"},
		{"revoked", revokedToken, http.StatusGone, "invite_expired"},
		{"exhausted", exhaustedToken, http.StatusGone, "invite_exhausted"},
		{"deleted group", deletedToken, http.StatusNotFound, "not_found"},
	}
	for _, tc := range acceptCases {
		t.Run("accept "+tc.name, func(t *testing.T) {
			key := idgen.NewUUIDv7().String()
			rec := doRequest(t, handler, http.MethodPost, "/v1/invites/"+tc.token+"/accept", "", authHeaders(key))
			assertProblem(t, rec, tc.status, tc.code)
			assertNoSecrets(t, "accept problem body", rec.Body.String(), problemSecrets...)
			if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key); n != 0 {
				t.Fatalf("rejected accept stored idempotency rows = %d, want 0", n)
			}
		})
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = ANY($1) AND user_id = $2`, []uuid.UUID{bobGroup, deletedGroup}, userID); n != 0 {
		t.Fatalf("rejected accepts created memberships = %d, want 0", n)
	}

	// Member limit 64 -> 409 member_limit_reached, no use increment and no cached key.
	limitGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, limitGroup, bob, "Limit Invite Secret Group", false)
	insertHTTPMembership(t, pool, limitGroup, bob, "owner", false)
	for i := 0; i < 63; i++ {
		filler := idgen.NewUUIDv7()
		insertHTTPProfile(t, pool, filler, fmt.Sprintf("invitefiller%d@example.com", i), "Filler")
		insertHTTPMembership(t, pool, limitGroup, filler, "member", false)
	}
	limitToken := inviteTokenFixture('L')
	limitInviteID := idgen.NewUUIDv7()
	insertHTTPInvite(t, pool, limitInviteID, limitGroup, bob, limitToken, time.Now().UTC().Add(time.Hour), 5, 0, false)
	limitKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPost, "/v1/invites/"+limitToken+"/accept", "", authHeaders(limitKey))
	assertProblem(t, rec, http.StatusConflict, "member_limit_reached")
	assertNoSecrets(t, "member limit problem", rec.Body.String(), limitToken, "Limit Invite Secret Group", "Bob Secretname", "bob@example.com")
	if n := httpCountRows(t, pool, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, limitKey); n != 0 {
		t.Fatalf("member-limit rejection stored idempotency rows = %d, want 0", n)
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 0`, limitInviteID); n != 1 {
		t.Fatal("member-limit rejection incremented invite uses")
	}
	if n := httpCountRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2`, limitGroup, userID); n != 0 {
		t.Fatal("member-limit rejection created membership")
	}

	// Revoke validates group ownership before invite lookup.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+bobGroup.String()+"/invites/"+validInviteID.String(), "", authHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, rec, http.StatusNotFound, "not_member")
	rec = doRequest(t, handler, http.MethodDelete, "/v1/groups/"+aliceGroup.String()+"/invites/"+uuid.UUID(aliceCreated.Id).String(), "", authHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("owner revoke status = %d, want 204; body=%s", rec.Code, rec.Body.String())
	}

	assertNoSecrets(t, "invite error logs", api.logs.String(), problemSecrets...)
	assertNoSecrets(t, "invite error logs limit", api.logs.String(), limitToken, "Limit Invite Secret Group", "invitefiller0@example.com")
}
