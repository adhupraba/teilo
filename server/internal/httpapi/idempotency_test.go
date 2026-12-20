package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func jsonHeaders(key string) map[string]string {
	headers := authHeaders(key)
	headers["Content-Type"] = "application/json"
	return headers
}

func mustJSON(t *testing.T, value any) string {
	t.Helper()
	data, err := json.Marshal(value)
	if err != nil {
		t.Fatalf("marshal JSON: %v", err)
	}
	return string(data)
}

func allTruePrefs() NotificationPrefs {
	return NotificationPrefs{
		ExpenseAdded:       true,
		ExpenseUpdated:     true,
		ExpenseDeleted:     true,
		SettlementRecorded: true,
		CommentAdded:       true,
		MemberJoined:       true,
	}
}

func decodeProfile(t *testing.T, rec *httptest.ResponseRecorder) Profile {
	t.Helper()
	var p Profile
	if err := json.Unmarshal(rec.Body.Bytes(), &p); err != nil {
		t.Fatalf("decode profile: %v; body=%s", err, rec.Body.String())
	}
	return p
}

func profileUpdateBody(t *testing.T, displayName string, avatar int, locale string, prefs NotificationPrefs, baseVersion int) string {
	t.Helper()
	return mustJSON(t, UpdateMeRequest{
		DisplayName:       displayName,
		AvatarColor:       avatar,
		Locale:            locale,
		NotificationPrefs: prefs,
		BaseVersion:       baseVersion,
	})
}

func createSelfProfile(t *testing.T, handler http.Handler) Profile {
	t.Helper()
	rec := doRequest(t, handler, http.MethodGet, "/v1/me", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/me status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	return decodeProfile(t, rec)
}

func TestGetMeAndUpdateMeProfileLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)

	profile := createSelfProfile(t, handler)
	if profile.Id != userID {
		t.Fatalf("profile id = %s, want %s", profile.Id, userID)
	}
	if string(profile.Email) != "alice@example.com" {
		t.Fatalf("profile email = %q, want alice@example.com", profile.Email)
	}
	if profile.DisplayName != "Alice" || profile.Locale != "en" || profile.Version != 1 {
		t.Fatalf("profile = %+v, want claims defaults", profile)
	}
	if profile.AvatarColor < 0 || profile.AvatarColor > 4 {
		t.Fatalf("avatar_color = %d, want 0..4", profile.AvatarColor)
	}
	if profile.NotificationPrefs != allTruePrefs() {
		t.Fatalf("notification_prefs = %+v, want all true", profile.NotificationPrefs)
	}
	if profile.CreatedAt.IsZero() || profile.CreatedAt.Location() != time.UTC {
		t.Fatalf("created_at not UTC: %v", profile.CreatedAt)
	}
	var profileRows int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM profiles WHERE id = $1`, userID).Scan(&profileRows); err != nil {
		t.Fatalf("count profiles: %v", err)
	}
	if profileRows != 1 {
		t.Fatalf("profile rows after first request = %d, want 1", profileRows)
	}

	prefs := allTruePrefs()
	prefs.CommentAdded = false
	updateKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Updated", 3, "fr", prefs, 1), jsonHeaders(updateKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	updated := decodeProfile(t, rec)
	if updated.DisplayName != "Alice Updated" || updated.AvatarColor != 3 || updated.Locale != "fr" || updated.Version != 2 {
		t.Fatalf("updated profile = %+v", updated)
	}
	if updated.NotificationPrefs != prefs {
		t.Fatalf("updated prefs = %+v, want %+v", updated.NotificationPrefs, prefs)
	}
	if string(updated.Email) != "alice@example.com" {
		t.Fatalf("updated email = %q, want preserved", updated.Email)
	}

	// A later GET must not have EnsureProfile overwrite the updated fields.
	after := createSelfProfile(t, handler)
	if after.DisplayName != "Alice Updated" || after.AvatarColor != 3 || after.Locale != "fr" || after.Version != 2 || after.NotificationPrefs != prefs {
		t.Fatalf("GET /v1/me after update = %+v, want updated profile preserved", after)
	}
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM profiles`).Scan(&profileRows); err != nil {
		t.Fatalf("count profiles final: %v", err)
	}
	if profileRows != 1 {
		t.Fatalf("profile rows = %d, want 1", profileRows)
	}
}

func waitForHTTPBackendBlockedBy(t *testing.T, pool *pgxpool.Pool, blockerPID int) {
	t.Helper()
	ctx := context.Background()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		var blocked int
		if err := pool.QueryRow(ctx, `
			SELECT count(*)
			FROM pg_stat_activity
			WHERE $1 = ANY(pg_blocking_pids(pid))`, blockerPID).Scan(&blocked); err != nil {
			t.Fatalf("query blocked backend: %v", err)
		}
		if blocked > 0 {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for HTTP backend blocked by pid %d", blockerPID)
}

func TestConcurrentFirstRequestsDoNotReturn500(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	ctx := context.Background()

	// First request is represented by an uncommitted profile insert. The
	// parallel request must wait and then fall back to the committed row
	// instead of returning 500 on the CTE snapshot miss.
	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin competing insert: %v", err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx,
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'winner@example.com', 'Concurrent Winner', 2, 'fr')`,
		userID); err != nil {
		t.Fatalf("insert uncommitted profile: %v", err)
	}
	var blockerPID int
	if err := tx.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&blockerPID); err != nil {
		t.Fatalf("read blocker pid: %v", err)
	}

	recCh := make(chan *httptest.ResponseRecorder, 1)
	go func() {
		req := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
		req.Header.Set("Authorization", "Bearer "+testBearer)
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		recCh <- rec
	}()

	waitForHTTPBackendBlockedBy(t, pool, blockerPID)
	if err := tx.Commit(ctx); err != nil {
		t.Fatalf("commit competing insert: %v", err)
	}

	select {
	case rec := <-recCh:
		if rec.Code != http.StatusOK {
			t.Fatalf("concurrent first GET /v1/me status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		profile := decodeProfile(t, rec)
		if profile.Id != userID || profile.DisplayName != "Concurrent Winner" || string(profile.Email) != "winner@example.com" {
			t.Fatalf("concurrent first GET /v1/me profile = %+v, want committed profile", profile)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for concurrent GET /v1/me")
	}
}

func TestUpdateMeConflictProblemHasGenericMetadataAndNotCached(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)

	firstKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Two", 2, "en", allTruePrefs(), 1), jsonHeaders(firstKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me first status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	conflictKey := idgen.NewUUIDv7().String()
	secretBody := profileUpdateBody(t, "Secret Conflict Name", 1, "en", allTruePrefs(), 1)
	rec = doRequest(t, handler, http.MethodPatch, "/v1/me", secretBody, jsonHeaders(conflictKey))
	p := assertProblem(t, rec, http.StatusConflict, "conflict_version")
	if p.CurrentVersion == nil || *p.CurrentVersion != 2 {
		t.Fatalf("conflict current_version = %v, want 2", p.CurrentVersion)
	}
	if p.ActorId != nil || p.CurrentDeleted != nil || p.Errors != nil {
		t.Fatalf("conflict problem carries unexpected fields: %+v", p)
	}
	assertNoSecrets(t, "conflict problem body", rec.Body.String(), "Secret Conflict Name", "alice@example.com", "Alice Two", testBearer)
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode conflict map: %v", err)
	}
	allowed := map[string]bool{"type": true, "title": true, "status": true, "code": true, "detail": true, "current_version": true}
	for key := range raw {
		if !allowed[key] {
			t.Errorf("conflict problem unexpected key %q: %s", key, rec.Body.String())
		}
	}
	if _, ok := raw["current"]; ok {
		t.Fatalf("conflict problem contains forbidden current entity: %s", rec.Body.String())
	}

	// A failed transaction stores nothing under its idempotency key.
	var storedConflict int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, conflictKey).Scan(&storedConflict); err != nil {
		t.Fatalf("count conflict idempotency key: %v", err)
	}
	if storedConflict != 0 {
		t.Fatalf("failed mutation stored idempotency row = %d, want 0", storedConflict)
	}
	// A fresh key retries and succeeds.
	freshKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Three", 1, "en", allTruePrefs(), 2), jsonHeaders(freshKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me fresh key status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if got := decodeProfile(t, rec); got.Version != 3 || got.DisplayName != "Alice Three" {
		t.Fatalf("fresh-key profile = %+v, want version 3 Alice Three", got)
	}
	// The previously rejected key also executes fresh (rejections are never cached).
	rec = doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Four", 1, "en", allTruePrefs(), 3), jsonHeaders(conflictKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me reused rejected key status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if got := decodeProfile(t, rec); got.Version != 4 || got.DisplayName != "Alice Four" {
		t.Fatalf("reused-key profile = %+v, want version 4 Alice Four", got)
	}
}

func TestUpdateMeExpiredIdempotencyKeyExecutesNewMutation(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)

	key := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "First", 1, "en", allTruePrefs(), 1), jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("first PATCH status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if _, err := pool.Exec(context.Background(), `UPDATE idempotency_keys SET expires_at = now() - interval '1 minute' WHERE user_id = $1 AND key = $2`, userID, key); err != nil {
		t.Fatalf("expire idempotency key: %v", err)
	}
	rec = doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Second", 2, "fr", allTruePrefs(), 2), jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("second PATCH status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	got := decodeProfile(t, rec)
	if got.Version != 3 || got.DisplayName != "Second" || got.AvatarColor != 2 || got.Locale != "fr" {
		t.Fatalf("expired-key profile = %+v, want fresh version 3 Second", got)
	}
}

type commitCapture struct {
	mu     sync.Mutex
	calls  int
	events []CommitEvent
}

func (c *commitCapture) hook(ctx context.Context, events []CommitEvent) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.calls++
	c.events = append(c.events, events...)
}

func (c *commitCapture) snapshot() (int, []CommitEvent) {
	c.mu.Lock()
	defer c.mu.Unlock()
	out := make([]CommitEvent, len(c.events))
	copy(out, c.events)
	return c.calls, out
}

func TestDeleteMeAnonymisesReplaysAndDoesNotRerun(t *testing.T) {
	pool := testdb.NewPool(t)
	events := &commitCapture{}
	api := newTestAPI(t, testConfig(), pool, Hooks{OnCommit: events.hook})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)

	ctx := context.Background()
	groupID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`, groupID, userID); err != nil {
		t.Fatalf("insert membership: %v", err)
	}
	deviceID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', 'delete-me-token')`, deviceID, userID); err != nil {
		t.Fatalf("insert device: %v", err)
	}

	key := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(key))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("DELETE /v1/me status = %d, want 204; body=%s", rec.Code, rec.Body.String())
	}
	if rec.Body.Len() != 0 {
		t.Fatalf("DELETE /v1/me body = %q, want empty", rec.Body.String())
	}

	var displayName, email string
	var deleted bool
	var version int
	var prefsRaw []byte
	if err := pool.QueryRow(ctx, `SELECT display_name, email, deleted_at IS NOT NULL, version, notification_prefs FROM profiles WHERE id = $1`, userID).
		Scan(&displayName, &email, &deleted, &version, &prefsRaw); err != nil {
		t.Fatalf("query anonymised profile: %v", err)
	}
	if displayName != "Deleted user" || email != "" || !deleted || version != 2 {
		t.Fatalf("anonymised row = (%q,%q,deleted=%v,v%d)", displayName, email, deleted, version)
	}
	var prefs NotificationPrefs
	if err := json.Unmarshal(prefsRaw, &prefs); err != nil || prefs != allTruePrefs() {
		t.Fatalf("stored prefs = %+v err=%v, want all true", prefs, err)
	}
	var deviceCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE user_id = $1`, userID).Scan(&deviceCount); err != nil {
		t.Fatalf("count devices: %v", err)
	}
	if deviceCount != 0 {
		t.Fatalf("devices after delete = %d, want 0", deviceCount)
	}
	var jobCount, attempts int
	var completed bool
	if err := pool.QueryRow(ctx, `SELECT count(*), COALESCE(max(attempts), 0), COALESCE(bool_or(completed_at IS NOT NULL), false) FROM account_deletion_jobs WHERE user_id = $1`, userID).Scan(&jobCount, &attempts, &completed); err != nil {
		t.Fatalf("query deletion job: %v", err)
	}
	if jobCount != 1 || attempts != 0 || completed {
		t.Fatalf("deletion job = count:%d attempts:%d completed:%v, want 1/0/false", jobCount, attempts, completed)
	}
	var membershipCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM group_members WHERE user_id = $1`, userID).Scan(&membershipCount); err != nil {
		t.Fatalf("count memberships: %v", err)
	}
	if membershipCount != 1 {
		t.Fatalf("memberships after delete = %d, want 1", membershipCount)
	}

	var changeCount int
	var changeSeq int64
	if err := pool.QueryRow(ctx, `SELECT count(*), COALESCE(max(seq), 0) FROM change_log WHERE group_id = $1 AND entity_type = 'profile' AND entity_id = $2 AND op = 'upsert' AND entity_version = 2`, groupID, userID).Scan(&changeCount, &changeSeq); err != nil {
		t.Fatalf("query profile change_log: %v", err)
	}
	if changeCount != 1 || changeSeq == 0 {
		t.Fatalf("profile change_log = count:%d seq:%d, want 1/non-zero", changeCount, changeSeq)
	}
	calls, gotEvents := events.snapshot()
	if calls != 1 || len(gotEvents) != 1 || gotEvents[0].Seq != changeSeq || gotEvents[0].GroupID != groupID {
		t.Fatalf("OnCommit = calls:%d events:%+v, want one event seq=%d group=%s", calls, gotEvents, changeSeq, groupID)
	}

	// Replaying the same key returns the stored 204 without re-running side effects.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(key))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("replayed DELETE /v1/me = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	var afterVersion, afterChangeCount int
	if err := pool.QueryRow(ctx, `SELECT version FROM profiles WHERE id = $1`, userID).Scan(&afterVersion); err != nil {
		t.Fatalf("query version after replay: %v", err)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM change_log WHERE entity_type = 'profile' AND entity_id = $1`, userID).Scan(&afterChangeCount); err != nil {
		t.Fatalf("count change_log after replay: %v", err)
	}
	if afterVersion != 2 || afterChangeCount != 1 {
		t.Fatalf("replay mutated state: version=%d change_rows=%d, want 2/1", afterVersion, afterChangeCount)
	}
	calls, gotEvents = events.snapshot()
	if calls != 1 || len(gotEvents) != 1 {
		t.Fatalf("OnCommit after replay = calls:%d events:%d, want 1/1", calls, len(gotEvents))
	}
}

func TestDeleteMePurgesSensitiveIdempotencyResponsesAndReplayStillWorks(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	ctx := context.Background()
	createSelfProfile(t, handler)

	profileKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Secret PII", 1, "en", allTruePrefs(), 1), jsonHeaders(profileKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if !strings.Contains(rec.Body.String(), "alice@example.com") || !strings.Contains(rec.Body.String(), "Alice Secret PII") {
		t.Fatalf("PATCH /v1/me response = %s, want profile PII in stored response", rec.Body.String())
	}

	deviceID := idgen.NewUUIDv7()
	deviceKey := idgen.NewUUIDv7().String()
	const pushToken = "device-secret-push-token-123"
	rec = doRequest(t, handler, http.MethodPut, "/v1/devices/"+deviceID.String(),
		mustJSON(t, map[string]any{"platform": "ios", "push_token": pushToken}), jsonHeaders(deviceKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT device status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	// Another user's stored response must be untouched by this account's delete.
	otherUser := testUUIDv7Alt
	if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'bob@example.com', 'Bob', 1, 'en')`, otherUser); err != nil {
		t.Fatalf("insert other profile: %v", err)
	}
	otherKey := idgen.NewUUIDv7().String()
	if _, err := pool.Exec(ctx, `INSERT INTO idempotency_keys (user_id, key, method, path, status, body, expires_at) VALUES ($1, $2, 'PATCH', '/v1/me', 200, '{"display_name":"Bob Kept"}'::jsonb, now() + interval '24 hours')`, otherUser, otherKey); err != nil {
		t.Fatalf("insert other idempotency row: %v", err)
	}

	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("DELETE /v1/me status = %d, want 204; body=%s", rec.Code, rec.Body.String())
	}

	rows, err := pool.Query(ctx, `SELECT method, path, COALESCE(body::text, '') FROM idempotency_keys WHERE user_id = $1`, userID)
	if err != nil {
		t.Fatalf("query idempotency keys: %v", err)
	}
	defer rows.Close()
	var stored []string
	for rows.Next() {
		var method, path, body string
		if err := rows.Scan(&method, &path, &body); err != nil {
			t.Fatalf("scan idempotency key: %v", err)
		}
		stored = append(stored, method+" "+path+" "+body)
		if strings.Contains(body, "alice@example.com") || strings.Contains(body, "Alice Secret PII") || strings.Contains(body, pushToken) {
			t.Errorf("deleted account idempotency response retained PII: %s %s %s", method, path, body)
		}
		if method != http.MethodDelete || path != "/v1/me" {
			t.Errorf("deleted account retained non-delete idempotency row: %s %s", method, path)
		}
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate idempotency keys: %v", err)
	}
	if len(stored) != 1 {
		t.Fatalf("deleted account idempotency rows = %d (%v), want only the DELETE /v1/me row", len(stored), stored)
	}
	var otherCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, otherUser, otherKey).Scan(&otherCount); err != nil {
		t.Fatalf("count other idempotency rows: %v", err)
	}
	if otherCount != 1 {
		t.Fatalf("other user's idempotency row count = %d, want 1", otherCount)
	}

	// The preserved key still replays the stored 204 byte-for-byte.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("replayed DELETE /v1/me = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
}

func TestDeletedAccountTokenIsRejectedExceptDeleteMeReplay(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)
	ctx := context.Background()

	groupID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Deleted Secret Group', 'EUR', '', 0, true, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`, groupID, userID); err != nil {
		t.Fatalf("insert membership: %v", err)
	}

	deleteKey := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("DELETE /v1/me status = %d, want 204; body=%s", rec.Code, rec.Body.String())
	}

	secrets := []string{"Deleted Secret Group", "alice@example.com", "Alice", testBearer, "Secret Mutated Group"}
	blocked := []struct {
		name    string
		method  string
		path    string
		body    string
		headers map[string]string
	}{
		{name: "get me", method: http.MethodGet, path: "/v1/me", headers: authHeaders("")},
		{name: "sync pull", method: http.MethodGet, path: "/v1/sync", headers: authHeaders("")},
		{name: "sync bootstrap", method: http.MethodGet, path: "/v1/sync/bootstrap", headers: authHeaders("")},
		{name: "sync watch", method: http.MethodGet, path: "/v1/sync/watch", headers: authHeaders("")},
		{name: "group snapshot", method: http.MethodGet, path: "/v1/groups/" + groupID.String() + "/snapshot", headers: authHeaders("")},
		{
			name:   "create group mutation",
			method: http.MethodPost,
			path:   "/v1/groups",
			body: mustJSON(t, CreateGroupRequest{
				Id:            openapi_types.UUID(idgen.NewUUIDv7()),
				Name:          "Secret Mutated Group",
				Currency:      "EUR",
				Icon:          CreateGroupRequestIconPlane,
				Color:         1,
				SimplifyDebts: true,
			}),
			headers: jsonHeaders(idgen.NewUUIDv7().String()),
		},
		{
			name:    "update me mutation",
			method:  http.MethodPatch,
			path:    "/v1/me",
			body:    profileUpdateBody(t, "Secret Mutated Name", 1, "en", allTruePrefs(), 2),
			headers: jsonHeaders(idgen.NewUUIDv7().String()),
		},
		{
			name:    "put device mutation",
			method:  http.MethodPut,
			path:    "/v1/devices/" + idgen.NewUUIDv7().String(),
			body:    mustJSON(t, map[string]any{"platform": "ios", "push_token": "deleted-account-secret-token"}),
			headers: jsonHeaders(idgen.NewUUIDv7().String()),
		},
	}
	for _, tc := range blocked {
		t.Run(tc.name, func(t *testing.T) {
			rec := doRequest(t, handler, tc.method, tc.path, tc.body, tc.headers)
			assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
			assertNoSecrets(t, tc.name+" problem", rec.Body.String(), append(secrets, "deleted-account-secret-token")...)
		})
	}

	var groupCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM groups`).Scan(&groupCount); err != nil {
		t.Fatalf("count groups: %v", err)
	}
	if groupCount != 1 {
		t.Fatalf("groups after blocked mutation = %d, want 1", groupCount)
	}
	var displayName string
	var version int
	if err := pool.QueryRow(ctx, `SELECT display_name, version FROM profiles WHERE id = $1`, userID).Scan(&displayName, &version); err != nil {
		t.Fatalf("query profile: %v", err)
	}
	if displayName != "Deleted user" || version != 2 {
		t.Fatalf("blocked requests mutated deleted profile: display=%q version=%d", displayName, version)
	}

	// Idempotent DELETE /v1/me replay remains available for deleted profiles.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("replayed DELETE /v1/me = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	// A fresh delete key is also a safe no-op returning 204 without leaking data.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("fresh DELETE /v1/me on deleted account = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
}

func TestIdempotencyKeyReuseAcrossRoutesReturns422(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)

	key := idgen.NewUUIDv7().String()
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Alice Two", 2, "en", allTruePrefs(), 1), jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("PATCH /v1/me status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	deviceID := idgen.NewUUIDv7()
	devBody := mustJSON(t, map[string]any{"platform": "ios", "push_token": "reuse-token-secret"})
	rec = doRequest(t, handler, http.MethodPut, "/v1/devices/"+deviceID.String(), devBody, jsonHeaders(key))
	assertProblem(t, rec, http.StatusUnprocessableEntity, "idempotency_key_reused")
	assertNoSecrets(t, "reused key problem", rec.Body.String(), "reuse-token-secret", testBearer, "Alice Two")
	var devices int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM devices WHERE user_id = $1`, uuid.MustParse(testUUIDv7)).Scan(&devices); err != nil {
		t.Fatalf("count devices: %v", err)
	}
	if devices != 0 {
		t.Fatalf("rejected cross-route mutation created %d devices, want 0", devices)
	}

	// Same key on another method/route is also rejected and does not delete.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/me", "", authHeaders(key))
	assertProblem(t, rec, http.StatusUnprocessableEntity, "idempotency_key_reused")
	var deleted bool
	if err := pool.QueryRow(context.Background(), `SELECT deleted_at IS NOT NULL FROM profiles WHERE id = $1`, uuid.MustParse(testUUIDv7)).Scan(&deleted); err != nil {
		t.Fatalf("query profile deleted: %v", err)
	}
	if deleted {
		t.Fatal("cross-route DeleteMe executed despite idempotency key reuse")
	}
}

func TestDevicesEndpointsUpsertReplayDeleteAndValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)

	deviceID := idgen.NewUUIDv7()
	path := "/v1/devices/" + deviceID.String()
	key := idgen.NewUUIDv7().String()
	body := mustJSON(t, map[string]any{"platform": "ios", "push_token": "push-token-secret-1"})
	rec := doRequest(t, handler, http.MethodPut, path, body, jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT device status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	var device Device
	if err := json.Unmarshal(rec.Body.Bytes(), &device); err != nil {
		t.Fatalf("decode device: %v; body=%s", err, rec.Body.String())
	}
	if device.Id != deviceID || device.UserId != userID || device.Platform != DevicePlatformIos || device.PushToken != "push-token-secret-1" {
		t.Fatalf("device = %+v", device)
	}
	if device.CreatedAt.IsZero() || device.CreatedAt.Location() != time.UTC || device.UpdatedAt.IsZero() || device.UpdatedAt.Location() != time.UTC {
		t.Fatalf("device timestamps not UTC: %+v", device)
	}
	firstBody := rec.Body.String()

	// Replay with the same key returns the exact stored body/status and does
	// not bump updated_at again.
	time.Sleep(10 * time.Millisecond)
	rec = doRequest(t, handler, http.MethodPut, path, body, jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("replayed PUT device status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if rec.Body.String() != firstBody {
		t.Fatalf("replayed PUT body = %s, want exact %s", rec.Body.String(), firstBody)
	}
	var storedDevice Device
	if err := json.Unmarshal(rec.Body.Bytes(), &storedDevice); err != nil {
		t.Fatalf("decode replayed device: %v", err)
	}
	if !storedDevice.UpdatedAt.Equal(device.UpdatedAt) {
		t.Fatalf("replay bumped updated_at: %v -> %v", device.UpdatedAt, storedDevice.UpdatedAt)
	}
	var changeRows int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM change_log`).Scan(&changeRows); err != nil {
		t.Fatalf("count change_log: %v", err)
	}
	if changeRows != 0 {
		t.Fatalf("device endpoints wrote %d change_log rows, want 0", changeRows)
	}

	// Updating the same installation with a fresh key changes platform/token.
	updateKey := idgen.NewUUIDv7().String()
	updateBody := mustJSON(t, map[string]any{"platform": "android", "push_token": "push-token-secret-2"})
	rec = doRequest(t, handler, http.MethodPut, path, updateBody, jsonHeaders(updateKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT device update status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	var updated Device
	if err := json.Unmarshal(rec.Body.Bytes(), &updated); err != nil {
		t.Fatalf("decode updated device: %v", err)
	}
	if updated.Platform != DevicePlatformAndroid || updated.PushToken != "push-token-secret-2" || updated.UserId != userID {
		t.Fatalf("updated device = %+v", updated)
	}
	if !updated.CreatedAt.Equal(device.CreatedAt) {
		t.Fatalf("created_at changed: %v -> %v", device.CreatedAt, updated.CreatedAt)
	}
	if !updated.UpdatedAt.After(device.UpdatedAt) {
		t.Fatalf("updated_at = %v, want after %v", updated.UpdatedAt, device.UpdatedAt)
	}

	// A token registered on another device row is moved to this installation.
	otherDevice := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(), `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', 'collision-token')`, otherDevice, userID); err != nil {
		t.Fatalf("insert collision device: %v", err)
	}
	collideKey := idgen.NewUUIDv7().String()
	collideBody := mustJSON(t, map[string]any{"platform": "ios", "push_token": "collision-token"})
	rec = doRequest(t, handler, http.MethodPut, path, collideBody, jsonHeaders(collideKey))
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT device collision status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	var otherCount, tokenCount int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM devices WHERE id = $1`, otherDevice).Scan(&otherCount); err != nil {
		t.Fatalf("count collided device: %v", err)
	}
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM devices WHERE push_token = 'collision-token'`).Scan(&tokenCount); err != nil {
		t.Fatalf("count collision token: %v", err)
	}
	if otherCount != 0 || tokenCount != 1 {
		t.Fatalf("token collision cleanup = other:%d token:%d, want 0/1", otherCount, tokenCount)
	}

	// Validation errors are generic problems and never echo push tokens.
	secretToken := "validation-push-token-secret"
	badRec := doRequest(t, handler, http.MethodPut, path,
		mustJSON(t, map[string]any{"platform": "windows", "push_token": secretToken}), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, badRec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "invalid platform problem", badRec.Body.String(), secretToken, testBearer)
	badRec = doRequest(t, handler, http.MethodPut, "/v1/devices/"+testUUIDv4,
		mustJSON(t, map[string]any{"platform": "ios", "push_token": secretToken}), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, badRec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "non-v7 installation id problem", badRec.Body.String(), secretToken, testUUIDv4)

	// Delete own device; replay and absent no-op are both 204.
	deleteKey := idgen.NewUUIDv7().String()
	rec = doRequest(t, handler, http.MethodDelete, path, "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("DELETE device = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodDelete, path, "", authHeaders(deleteKey))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("replayed DELETE device = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodDelete, path, "", authHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusNoContent || rec.Body.Len() != 0 {
		t.Fatalf("DELETE absent device = %d body=%q, want 204 empty", rec.Code, rec.Body.String())
	}
	var remaining int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM devices WHERE id = $1`, deviceID).Scan(&remaining); err != nil {
		t.Fatalf("count remaining device: %v", err)
	}
	if remaining != 0 {
		t.Fatalf("remaining device rows = %d, want 0", remaining)
	}

	// Other user's device is not deleted by the caller.
	otherUser := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(), `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'bob@example.com', 'Bob', 1, 'en')`, otherUser); err != nil {
		t.Fatalf("insert other user: %v", err)
	}
	foreignDevice := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(), `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', 'foreign-token')`, foreignDevice, otherUser); err != nil {
		t.Fatalf("insert foreign device: %v", err)
	}
	rec = doRequest(t, handler, http.MethodDelete, "/v1/devices/"+foreignDevice.String(), "", authHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("DELETE foreign device status = %d, want 204", rec.Code)
	}
	var foreignCount int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM devices WHERE id = $1`, foreignDevice).Scan(&foreignCount); err != nil {
		t.Fatalf("count foreign device: %v", err)
	}
	if foreignCount != 1 {
		t.Fatalf("foreign device rows = %d, want 1", foreignCount)
	}
}

func TestAccountMutationsRejectMissingInvalidAndNonV7IdempotencyKeys(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	handler := api.srv.Handler()
	paths := []struct {
		method string
		path   string
	}{
		{http.MethodPatch, "/v1/me"},
		{http.MethodDelete, "/v1/me"},
		{http.MethodPut, "/v1/devices/" + testUUIDv7},
		{http.MethodDelete, "/v1/devices/" + testUUIDv7},
	}
	for _, ep := range paths {
		t.Run(ep.method+" "+ep.path, func(t *testing.T) {
			for _, tc := range []struct {
				name string
				key  string
			}{
				{"missing", ""},
				{"malformed", "not-a-uuid-secret-value"},
				{"non-v7", testUUIDv4},
			} {
				headers := map[string]string{"Authorization": "Bearer " + testBearer}
				if tc.key != "" {
					headers["Idempotency-Key"] = tc.key
				}
				rec := doRequest(t, handler, ep.method, ep.path, "", headers)
				assertProblem(t, rec, http.StatusBadRequest, "validation_error")
				assertNoSecrets(t, ep.method+" "+tc.name, rec.Body.String(), "not-a-uuid-secret-value", testUUIDv4, testBearer)
			}
		})
	}
}

func TestEnsureProfileOnlyRunsForAuthenticatedRoutes(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	ctx := context.Background()
	countProfiles := func() int {
		t.Helper()
		var count int
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM profiles`).Scan(&count); err != nil {
			t.Fatalf("count profiles: %v", err)
		}
		return count
	}

	rec := doRequest(t, handler, http.MethodGet, "/v1/config", "", map[string]string{"Authorization": "Bearer " + testBearer})
	if rec.Code != http.StatusOK {
		t.Fatalf("public /v1/config status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if got := countProfiles(); got != 0 {
		t.Fatalf("profiles after public route = %d, want 0", got)
	}

	rec = doRequest(t, handler, http.MethodGet, "/v1/me", "", map[string]string{"Authorization": "Bearer wrong-token"})
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
	if got := countProfiles(); got != 0 {
		t.Fatalf("profiles after failed auth = %d, want 0", got)
	}

	createSelfProfile(t, handler)
	if got := countProfiles(); got != 1 {
		t.Fatalf("profiles after authenticated route = %d, want 1", got)
	}
}

func TestAccountsLogsSpansAndProblemsContainNoPII(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	exporter := api.enableSpanCapture(t)
	handler := api.srv.Handler()
	createSelfProfile(t, handler)

	// Conflict problem: body carries a display name and email claim, but the
	// problem response must not echo any resource or PII values.
	conflictRec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Secret Display Name", 1, "en", allTruePrefs(), 99), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, conflictRec, http.StatusConflict, "conflict_version")

	// Validation problem: push token in a rejected device body must never leak.
	pushSecret := "push-token-secret-pii"
	badDeviceRec := doRequest(t, handler, http.MethodPut, "/v1/devices/"+testUUIDv7,
		mustJSON(t, map[string]any{"platform": "windows", "push_token": pushSecret}), jsonHeaders(idgen.NewUUIDv7().String()))
	assertProblem(t, badDeviceRec, http.StatusBadRequest, "validation_error")

	// Successful device registration still logs only the route template.
	deviceID := idgen.NewUUIDv7()
	goodBody := mustJSON(t, map[string]any{"platform": "ios", "push_token": "push-token-valid-secret"})
	rec := doRequest(t, handler, http.MethodPut, "/v1/devices/"+deviceID.String(), goodBody, jsonHeaders(idgen.NewUUIDv7().String()))
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT device status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	secrets := []string{
		"alice@example.com",
		"Secret Display Name",
		pushSecret,
		"push-token-valid-secret",
		testBearer,
		deviceID.String(),
	}
	assertNoSecrets(t, "conflict problem", conflictRec.Body.String(), secrets...)
	assertNoSecrets(t, "validation problem", badDeviceRec.Body.String(), secrets...)
	logs := api.logs.String()
	assertNoSecrets(t, "access logs", logs, secrets...)
	for _, route := range []string{`"route":"/v1/me"`, `"route":"/v1/devices/{installationId}"`} {
		if !strings.Contains(logs, route) {
			t.Errorf("access logs missing safe route template %s: %s", route, logs)
		}
	}
	var raw map[string]any
	if err := json.Unmarshal(conflictRec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode conflict problem: %v", err)
	}
	if _, ok := raw["current"]; ok {
		t.Fatalf("problem contains forbidden current entity: %s", conflictRec.Body.String())
	}

	spanText := strings.Builder{}
	for _, span := range exporter.GetSpans() {
		spanText.WriteString(span.Name)
		spanText.WriteByte(' ')
		for _, attr := range span.Attributes {
			spanText.WriteString(string(attr.Key))
			spanText.WriteByte('=')
			spanText.WriteString(attr.Value.String())
			spanText.WriteByte(' ')
		}
		spanText.WriteByte('\n')
	}
	spanStr := spanText.String()
	assertNoSecrets(t, "spans", spanStr, secrets...)
	for _, wantName := range []string{"GET /v1/me", "PATCH /v1/me", "PUT /v1/devices/{installationId}"} {
		if !strings.Contains(spanStr, wantName) {
			t.Errorf("spans missing route-template name %q: %s", wantName, spanStr)
		}
	}
}

func TestDeleteDeviceAndUpdateMeResponsesHaveStableBodiesAcrossReplay(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)

	key := idgen.NewUUIDv7().String()
	body := profileUpdateBody(t, "Replay Name", 4, "pt", allTruePrefs(), 1)
	first := doRequest(t, handler, http.MethodPatch, "/v1/me", body, jsonHeaders(key))
	if first.Code != http.StatusOK {
		t.Fatalf("first PATCH status = %d, want 200; body=%s", first.Code, first.Body.String())
	}
	replay := doRequest(t, handler, http.MethodPatch, "/v1/me", body, jsonHeaders(key))
	if replay.Code != first.Code || !bytes.Equal(replay.Body.Bytes(), first.Body.Bytes()) {
		t.Fatalf("PATCH replay = %d %s, want exact %d %s", replay.Code, replay.Body.String(), first.Code, first.Body.String())
	}
	if got := replay.Header().Get("Content-Type"); got != "application/json" {
		t.Fatalf("PATCH replay Content-Type = %q, want application/json", got)
	}
	// Sanity that body is valid JSON with expected values.
	var profile Profile
	if err := json.Unmarshal(replay.Body.Bytes(), &profile); err != nil {
		t.Fatalf("unmarshal replay profile: %v", err)
	}
	if profile.DisplayName != "Replay Name" || profile.Version != 2 {
		t.Fatalf("replay profile = %+v", profile)
	}

	deviceID := idgen.NewUUIDv7()
	delKey := idgen.NewUUIDv7().String()
	deviceBody := `{"platform":"ios","push_token":"stable-token"}`
	putFirst := doRequest(t, handler, http.MethodPut, "/v1/devices/"+deviceID.String(), deviceBody, jsonHeaders(idgen.NewUUIDv7().String()))
	if putFirst.Code != http.StatusOK {
		t.Fatalf("PUT device status = %d, want 200; body=%s", putFirst.Code, putFirst.Body.String())
	}
	delFirst := doRequest(t, handler, http.MethodDelete, "/v1/devices/"+deviceID.String(), "", authHeaders(delKey))
	if delFirst.Code != http.StatusNoContent || delFirst.Body.Len() != 0 {
		t.Fatalf("DELETE device = %d body=%q, want 204 empty", delFirst.Code, delFirst.Body.String())
	}
	delReplay := doRequest(t, handler, http.MethodDelete, "/v1/devices/"+deviceID.String(), "", authHeaders(delKey))
	if delReplay.Code != http.StatusNoContent || delReplay.Body.Len() != 0 {
		t.Fatalf("replayed DELETE device = %d body=%q, want 204 empty", delReplay.Code, delReplay.Body.String())
	}
	if delReplay.Header().Get("Content-Type") != "" {
		t.Fatalf("204 replay Content-Type = %q, want empty", delReplay.Header().Get("Content-Type"))
	}
	_ = pool
}

func TestUpdateMeRejectedValidationIsNotCachedAndLeaksNoValues(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	userID := uuid.MustParse(testUUIDv7)
	createSelfProfile(t, handler)

	key := idgen.NewUUIDv7().String()
	secretName := "   "
	// Whitespace-only names pass JSON Schema minLength but fail the domain
	// validator; the rejection is generic and stores no idempotency row.
	rec := doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, secretName, 0, "en", allTruePrefs(), 1), jsonHeaders(key))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "validation problem body", rec.Body.String(), "alice@example.com", testBearer)
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode validation problem: %v", err)
	}
	if _, ok := raw["current"]; ok {
		t.Fatalf("validation problem contains current entity: %s", rec.Body.String())
	}
	var stored int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key).Scan(&stored); err != nil {
		t.Fatalf("count idempotency keys: %v", err)
	}
	if stored != 0 {
		t.Fatalf("rejected validation stored %d idempotency rows, want 0", stored)
	}

	// The same key executes fresh once the payload is valid.
	rec = doRequest(t, handler, http.MethodPatch, "/v1/me",
		profileUpdateBody(t, "Valid Name", 0, "en", allTruePrefs(), 1), jsonHeaders(key))
	if rec.Code != http.StatusOK {
		t.Fatalf("valid PATCH after rejection = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if got := decodeProfile(t, rec); got.Version != 2 || got.DisplayName != "Valid Name" {
		t.Fatalf("valid profile = %+v, want version 2 Valid Name", got)
	}
}

func TestMutationBoundariesAndWriteErrors(t *testing.T) {
	var nilCtx context.Context
	if err := (MutationResult{Status: 99}).write(httptest.NewRecorder()); err == nil {
		t.Fatal("MutationResult.write invalid status error = nil")
	}
	rec := httptest.NewRecorder()
	if err := (MutationResult{Status: http.StatusOK, Body: []byte(`{"ok":true}`)}).write(rec); err != nil {
		t.Fatalf("MutationResult.write 200 error = %v", err)
	}
	if rec.Header().Get("Content-Type") != "application/json" || rec.Code != http.StatusOK {
		t.Fatalf("write 200 = %d %q", rec.Code, rec.Header().Get("Content-Type"))
	}
	rec = httptest.NewRecorder()
	if err := (MutationResult{Status: http.StatusNoContent}).write(rec); err != nil {
		t.Fatalf("MutationResult.write 204 error = %v", err)
	}
	if rec.Header().Get("Content-Type") != "" {
		t.Fatal("204 mutation response set Content-Type")
	}

	key := uuid.MustParse(testUUIDv7).String()
	srv := New(testConfig(), nil, Dependencies{})
	_, err := Mutation[struct{}](nilCtx, srv, MutationSpec{Key: key}, nil)
	assertTypedError(t, err, http.StatusUnauthorized, "unauthorized")
	_, err = Mutation[struct{}](context.Background(), nil, MutationSpec{Key: key}, nil)
	assertTypedError(t, err, http.StatusInternalServerError, "internal_error")
	_, err = Mutation[struct{}](context.Background(), srv, MutationSpec{}, nil)
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
	_, err = Mutation[struct{}](context.Background(), srv, MutationSpec{Key: "not-v7"}, nil)
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
	_, err = Mutation[struct{}](context.Background(), srv, MutationSpec{Key: key}, nil)
	assertTypedError(t, err, http.StatusUnauthorized, "unauthorized")
	authCtx := WithPrincipal(context.Background(), auth.Principal{UserID: uuid.MustParse(testUUIDv7)})
	_, err = Mutation[struct{}](authCtx, srv, MutationSpec{Key: key}, nil)
	assertTypedError(t, err, http.StatusInternalServerError, "internal_error")

	pool := testdb.NewPool(t)
	liveSrv := New(testConfig(), pool, Dependencies{})
	_, err = Mutation[struct{}](authCtx, liveSrv, MutationSpec{Key: key, Method: http.MethodPost, RouteTemplate: "/v1/test"}, func(context.Context, pgx.Tx, *store.Queries) (MutationOutcome[struct{}], error) {
		return MutationOutcome[struct{}]{Status: http.StatusInternalServerError}, nil
	})
	if err == nil {
		t.Fatal("Mutation with non-2xx outcome error = nil")
	}
	_, err = Mutation[chan int](authCtx, liveSrv, MutationSpec{Key: key, Method: http.MethodPost, RouteTemplate: "/v1/test"}, func(context.Context, pgx.Tx, *store.Queries) (MutationOutcome[chan int], error) {
		return MutationOutcome[chan int]{Status: http.StatusOK, Payload: make(chan int)}, nil
	})
	if err == nil {
		t.Fatal("Mutation with unmarshalable payload error = nil")
	}
}
