package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func syncAppendChange(t *testing.T, pool *pgxpool.Pool, p syncpkg.ChangeParam) int64 {
	t.Helper()
	var seq int64
	if err := store.WithTx(context.Background(), pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		seq, err = syncpkg.AppendChange(context.Background(), q, p)
		return err
	}); err != nil {
		t.Fatalf("append change %s/%s: %v", p.EntityType, p.EntityID, err)
	}
	return seq
}

func syncInsertExpenseRow(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, description string, amount int64, version int) {
	t.Helper()
	ctx := context.Background()
	if _, err := pool.Exec(ctx, `
		INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by, version)
		VALUES ($1, $2, $3, $4, 'EUR', 'general', '2026-12-19', 'equal', $5, $6)`,
		id, groupID, description, amount, actor, version); err != nil {
		t.Fatalf("insert expense fixture: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`, id, actor, amount); err != nil {
		t.Fatalf("insert expense payer fixture: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`, id, actor, amount); err != nil {
		t.Fatalf("insert expense split fixture: %v", err)
	}
}

func assertSyncPullResponseSchema(t *testing.T, rec *httptest.ResponseRecorder) {
	t.Helper()
	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec: %v", err)
	}
	var instance any
	if err := json.Unmarshal(rec.Body.Bytes(), &instance); err != nil {
		t.Fatalf("decode sync response: %v; body=%s", err, rec.Body.String())
	}
	ref := spec.Components.Schemas["SyncPullResponse"]
	if ref == nil || ref.Value == nil {
		t.Fatal("missing SyncPullResponse schema")
	}
	if err := ref.Value.VisitJSON(instance, openapi3.EnableJSONSchema2020()); err != nil {
		t.Fatalf("sync response does not match OpenAPI SyncPullResponse: %v; body=%s", err, rec.Body.String())
	}
}

func decodeSyncRaw(t *testing.T, rec *httptest.ResponseRecorder) map[string]any {
	t.Helper()
	var raw map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
		t.Fatalf("decode sync response: %v; body=%s", err, rec.Body.String())
	}
	return raw
}

func rawChanges(t *testing.T, raw map[string]any) []map[string]any {
	t.Helper()
	items, ok := raw["changes"].([]any)
	if !ok {
		t.Fatalf("changes = %T, want array", raw["changes"])
	}
	out := make([]map[string]any, 0, len(items))
	for i, item := range items {
		obj, ok := item.(map[string]any)
		if !ok {
			t.Fatalf("changes[%d] = %T, want object", i, item)
		}
		out = append(out, obj)
	}
	return out
}

func findRawChange(changes []map[string]any, typ, id string) (map[string]any, int) {
	var found map[string]any
	count := 0
	for _, c := range changes {
		if c["type"] == typ && c["id"] == id {
			found = c
			count++
		}
	}
	return found, count
}

func TestSyncPullEndpointShapePaginationAndValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	bob := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Syncname")

	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Secret Sync Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)
	insertHTTPMembership(t, pool, groupID, bob, "member", false)
	expenseID := idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, expenseID, groupID, alice, "Secret Sync Expense", 424242, 2)

	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "group", EntityID: groupID, Op: "upsert", EntityVersion: 1, ActorID: alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "group_member", EntityID: alice, Op: "upsert", EntityVersion: 1, ActorID: alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "group_member", EntityID: bob, Op: "upsert", EntityVersion: 1, ActorID: alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "profile", EntityID: bob, Op: "upsert", EntityVersion: 1, ActorID: bob})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "expense", EntityID: expenseID, Op: "upsert", EntityVersion: 1, ActorID: alice})
	latestExpenseSeq := syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "expense", EntityID: expenseID, Op: "upsert", EntityVersion: 2, ActorID: alice})
	var currentMax int64
	if err := pool.QueryRow(context.Background(), `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&currentMax); err != nil {
		t.Fatalf("query max seq: %v", err)
	}
	if currentMax != latestExpenseSeq {
		t.Fatalf("current max seq = %d, want latest expense seq %d", currentMax, latestExpenseSeq)
	}
	secrets := []string{"Secret Sync Group", "Secret Sync Expense", "424242", "bob@example.com", "Bob Syncname", testBearer}

	t.Run("authentication", func(t *testing.T) {
		for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong-token"}} {
			rec := doRequest(t, handler, http.MethodGet, "/v1/sync", "", headers)
			assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
			assertNoSecrets(t, "unauthorized sync problem", rec.Body.String(), testBearer)
		}
	})

	t.Run("response shape coalescing and OpenAPI", func(t *testing.T) {
		rec := doRequest(t, handler, http.MethodGet, "/v1/sync", "", authHeaders(""))
		if rec.Code != http.StatusOK {
			t.Fatalf("GET /v1/sync status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
			t.Fatalf("Content-Type = %q, want application/json", ct)
		}
		assertSyncPullResponseSchema(t, rec)
		raw := decodeSyncRaw(t, rec)
		assertObjectKeys(t, "sync response", raw, "cursor", "has_more", "changes")
		if raw["has_more"] != false {
			t.Fatalf("has_more = %v, want false", raw["has_more"])
		}
		if raw["cursor"] != float64(currentMax) {
			t.Fatalf("cursor = %v, want %d", raw["cursor"], currentMax)
		}
		changes := rawChanges(t, raw)
		if len(changes) != 5 {
			t.Fatalf("changes = %d (%v), want 5 coalesced changes", len(changes), changes)
		}
		for i, c := range changes {
			assertObjectKeys(t, "sync change", c, "seq", "type", "id", "group_id", "op", "version", "data")
			if i > 0 && c["seq"].(float64) <= changes[i-1]["seq"].(float64) {
				t.Fatalf("changes not ordered by seq at %d: %v <= %v", i, c["seq"], changes[i-1]["seq"])
			}
		}

		groupChange, count := findRawChange(changes, "group", groupID.String())
		if count != 1 {
			t.Fatalf("group change count = %d, want 1", count)
		}
		assertObjectKeys(t, "group change data", groupChange["data"].(map[string]any),
			"id", "name", "currency", "icon", "color", "simplify_debts", "created_by",
			"version", "created_at", "updated_at")
		if groupChange["group_id"] != groupID.String() || groupChange["op"] != "upsert" || groupChange["version"] != float64(1) {
			t.Fatalf("group change = %v", groupChange)
		}
		if groupChange["data"].(map[string]any)["name"] != "Secret Sync Group" {
			t.Fatalf("group change data = %v", groupChange["data"])
		}

		memberChange, count := findRawChange(changes, "group_member", alice.String())
		if count != 1 {
			t.Fatalf("alice group_member change count = %d, want 1", count)
		}
		assertObjectKeys(t, "group_member change data", memberChange["data"].(map[string]any),
			"group_id", "user_id", "role", "muted", "joined_at", "left_at", "version", "updated_at")
		if memberChange["data"].(map[string]any)["user_id"] != alice.String() {
			t.Fatalf("group_member data entity id = %v, want user id %s", memberChange["data"], alice)
		}

		profileChange, count := findRawChange(changes, "profile", bob.String())
		if count != 1 {
			t.Fatalf("profile change count = %d, want 1", count)
		}
		profileData := profileChange["data"].(map[string]any)
		assertObjectKeys(t, "profile change data", profileData,
			"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
		if _, ok := profileData["email"]; ok {
			t.Fatal("profile change data contains email")
		}
		if profileData["display_name"] != "Bob Syncname" {
			t.Fatalf("profile change display_name = %v", profileData["display_name"])
		}
		if strings.Contains(rec.Body.String(), "bob@example.com") || strings.Contains(rec.Body.String(), `"email"`) {
			t.Fatalf("sync response leaked email: %s", rec.Body.String())
		}

		expenseChange, count := findRawChange(changes, "expense", expenseID.String())
		if count != 1 {
			t.Fatalf("expense change count = %d, want 1 coalesced change", count)
		}
		if expenseChange["seq"] != float64(latestExpenseSeq) || expenseChange["version"] != float64(2) || expenseChange["op"] != "upsert" {
			t.Fatalf("expense change = %v, want latest seq %d version 2", expenseChange, latestExpenseSeq)
		}
		expenseData := expenseChange["data"].(map[string]any)
		assertObjectKeys(t, "expense change data", expenseData,
			"id", "group_id", "description", "amount_minor", "currency", "category",
			"expense_date", "notes", "split_mode", "created_by", "version",
			"created_at", "updated_at", "payers", "splits")
		if expenseData["description"] != "Secret Sync Expense" || expenseData["amount_minor"] != float64(424242) || expenseData["version"] != float64(2) {
			t.Fatalf("expense data = %v", expenseData)
		}
	})

	t.Run("pagination walks without duplicates or gaps", func(t *testing.T) {
		fullRec := doRequest(t, handler, http.MethodGet, "/v1/sync?cursor=0&limit=1000", "", authHeaders(""))
		if fullRec.Code != http.StatusOK {
			t.Fatalf("full pull status = %d, want 200; body=%s", fullRec.Code, fullRec.Body.String())
		}
		full := rawChanges(t, decodeSyncRaw(t, fullRec))
		var fullSeqs []float64
		for _, c := range full {
			fullSeqs = append(fullSeqs, c["seq"].(float64))
		}

		var seen []float64
		cursor := int64(0)
		for page := 0; ; page++ {
			if page > 20 {
				t.Fatal("pagination did not terminate")
			}
			rec := doRequest(t, handler, http.MethodGet,
				"/v1/sync?limit=2&cursor="+strconv.FormatInt(cursor, 10), "", authHeaders(""))
			if rec.Code != http.StatusOK {
				t.Fatalf("page %d status = %d, want 200; body=%s", page, rec.Code, rec.Body.String())
			}
			assertSyncPullResponseSchema(t, rec)
			raw := decodeSyncRaw(t, rec)
			changes := rawChanges(t, raw)
			if len(changes) > 2 {
				t.Fatalf("page %d changes = %d, want <= 2", page, len(changes))
			}
			for _, c := range changes {
				seen = append(seen, c["seq"].(float64))
			}
			cursorVal := int64(raw["cursor"].(float64))
			hasMore := raw["has_more"].(bool)
			if hasMore {
				if len(changes) != 2 {
					t.Fatalf("page %d has_more with %d changes", page, len(changes))
				}
				if cursorVal != int64(changes[len(changes)-1]["seq"].(float64)) {
					t.Fatalf("page %d cursor = %d, want last returned seq", page, cursorVal)
				}
			} else if cursorVal != currentMax {
				t.Fatalf("final cursor = %d, want %d", cursorVal, currentMax)
			}
			cursor = cursorVal
			if !hasMore {
				break
			}
		}
		if len(seen) != len(fullSeqs) {
			t.Fatalf("paged seqs = %v, want %v", seen, fullSeqs)
		}
		for i := range fullSeqs {
			if seen[i] != fullSeqs[i] {
				t.Fatalf("paged seqs = %v, want %v", seen, fullSeqs)
			}
		}
	})

	t.Run("cursor beyond max returns empty and advances", func(t *testing.T) {
		beyond := currentMax + 100
		rec := doRequest(t, handler, http.MethodGet,
			"/v1/sync?cursor="+strconv.FormatInt(beyond, 10), "", authHeaders(""))
		if rec.Code != http.StatusOK {
			t.Fatalf("status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		assertSyncPullResponseSchema(t, rec)
		raw := decodeSyncRaw(t, rec)
		assertObjectKeys(t, "beyond sync response", raw, "cursor", "has_more", "changes")
		if raw["cursor"] != float64(beyond) || raw["has_more"] != false {
			t.Fatalf("beyond response = %v, want cursor %d has_more false", raw, beyond)
		}
		items, ok := raw["changes"].([]any)
		if !ok || len(items) != 0 {
			t.Fatalf("beyond changes = %#v, want []", raw["changes"])
		}
	})

	t.Run("query validation", func(t *testing.T) {
		for _, query := range []string{
			"cursor=-1", "limit=0", "limit=-1", "limit=1001", "limit=abc", "cursor=abc", "cursor=1.5",
		} {
			rec := doRequest(t, handler, http.MethodGet, "/v1/sync?"+query, "", authHeaders(""))
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "sync validation problem", rec.Body.String(), secrets...)
		}
		for _, query := range []string{"cursor=0", "limit=1", "limit=1000", "cursor=0&limit=1"} {
			rec := doRequest(t, handler, http.MethodGet, "/v1/sync?"+query, "", authHeaders(""))
			if rec.Code != http.StatusOK {
				t.Fatalf("query %s status = %d, want 200; body=%s", query, rec.Code, rec.Body.String())
			}
			assertSyncPullResponseSchema(t, rec)
		}
	})
}

func TestSyncPullEndpointCursorExpiredAndLeftUserVisibility(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	bob := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Hiddenname")

	hiddenGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, hiddenGroup, bob, "Hidden Sync Group", false)
	insertHTTPMembership(t, pool, hiddenGroup, bob, "owner", false)
	hiddenExpense := idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, hiddenExpense, hiddenGroup, bob, "Hidden Sync Expense", 1111, 1)
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: hiddenGroup, EntityType: "group", EntityID: hiddenGroup, Op: "upsert", EntityVersion: 1, ActorID: bob})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: hiddenGroup, EntityType: "expense", EntityID: hiddenExpense, Op: "upsert", EntityVersion: 1, ActorID: bob})

	leftGroup := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, leftGroup, bob, "Left Sync Group", false)
	insertHTTPMembership(t, pool, leftGroup, bob, "owner", false)
	insertHTTPMembership(t, pool, leftGroup, alice, "member", true)
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: leftGroup, EntityType: "group_member", EntityID: alice, Op: "delete", EntityVersion: 2, ActorID: bob})
	leftExpense := idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, leftExpense, leftGroup, bob, "Left Sync Expense", 2222, 1)
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: leftGroup, EntityType: "expense", EntityID: leftExpense, Op: "upsert", EntityVersion: 1, ActorID: bob})

	var currentMax int64
	if err := pool.QueryRow(context.Background(), `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&currentMax); err != nil {
		t.Fatalf("query max seq: %v", err)
	}
	secrets := []string{
		"Hidden Sync Group", "Hidden Sync Expense", "Left Sync Group", "Left Sync Expense",
		"1111", "2222", "bob@example.com", "Bob Hiddenname", testBearer,
	}

	rec := doRequest(t, handler, http.MethodGet, "/v1/sync?cursor=0&limit=100", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/sync status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	assertSyncPullResponseSchema(t, rec)
	raw := decodeSyncRaw(t, rec)
	changes := rawChanges(t, raw)
	if len(changes) != 1 {
		t.Fatalf("left user changes = %d (%v), want exactly one own group_member delete", len(changes), changes)
	}
	got := changes[0]
	assertObjectKeys(t, "left sync change", got, "seq", "type", "id", "group_id", "op", "version", "data")
	if got["type"] != "group_member" || got["id"] != alice.String() || got["group_id"] != leftGroup.String() ||
		got["op"] != "delete" || got["version"] != float64(2) {
		t.Fatalf("left user change = %v, want own group_member delete version 2", got)
	}
	data := got["data"].(map[string]any)
	assertObjectKeys(t, "group_member delete data", data, "deleted", "version")
	if data["deleted"] != true || data["version"] != float64(2) {
		t.Fatalf("group_member delete data = %v, want deleted true version 2", data)
	}
	if raw["has_more"] != false || raw["cursor"] != float64(currentMax) {
		t.Fatalf("left user cursor/has_more = %v/%v, want %d/false", raw["cursor"], raw["has_more"], currentMax)
	}
	assertNoSecrets(t, "left user sync response", rec.Body.String(), "Hidden Sync Group", "Hidden Sync Expense", "Left Sync Expense", "1111", "2222", "bob@example.com", "Bob Hiddenname")

	again := doRequest(t, handler, http.MethodGet, "/v1/sync?cursor="+strconv.FormatInt(currentMax, 10), "", authHeaders(""))
	if again.Code != http.StatusOK {
		t.Fatalf("second GET status = %d, want 200; body=%s", again.Code, again.Body.String())
	}
	againRaw := decodeSyncRaw(t, again)
	if len(rawChanges(t, againRaw)) != 0 || againRaw["cursor"] != float64(currentMax) || againRaw["has_more"] != false {
		t.Fatalf("second GET = %v, want empty cursor %d", againRaw, currentMax)
	}

	// Moving the prune watermark past the cursor turns the next pull into a
	// generic 410 cursor_expired Problem with no resource data.
	if _, err := pool.Exec(context.Background(), `UPDATE sync_meta SET pruned_before_seq = $1 WHERE id = true`, currentMax+1); err != nil {
		t.Fatalf("advance prune watermark: %v", err)
	}
	expired := doRequest(t, handler, http.MethodGet, "/v1/sync?cursor=0&limit=100", "", authHeaders(""))
	assertProblem(t, expired, http.StatusGone, "cursor_expired")
	assertNoSecrets(t, "cursor expired problem", expired.Body.String(), secrets...)
	if strings.Contains(expired.Body.String(), "cursor") && !strings.Contains(expired.Body.String(), `"code":"cursor_expired"`) {
		t.Fatalf("cursor expired problem body = %s", expired.Body.String())
	}
}

func TestSyncPullEndpointLogsSpansAndProblemsContainNoSecrets(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	exporter := api.enableSpanCapture(t)
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	bob := idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Span Secretname")

	groupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Secret Span Group", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)
	insertHTTPMembership(t, pool, groupID, bob, "member", false)
	expenseID := idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, expenseID, groupID, alice, "Secret Span Expense", 987654321, 1)
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "group", EntityID: groupID, Op: "upsert", EntityVersion: 1, ActorID: alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "profile", EntityID: bob, Op: "upsert", EntityVersion: 1, ActorID: bob})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: groupID, EntityType: "expense", EntityID: expenseID, Op: "upsert", EntityVersion: 1, ActorID: alice})

	secrets := []string{
		"Secret Span Group", "Secret Span Expense", "987654321", "bob@example.com",
		"Bob Span Secretname", testBearer, "secret-query-token",
	}

	rec := doRequest(t, handler, http.MethodGet, "/v1/sync?cursor=0&limit=10", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/sync status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	assertSyncPullResponseSchema(t, rec)
	if strings.Contains(rec.Body.String(), "bob@example.com") {
		t.Fatalf("authorized sync response leaked profile email: %s", rec.Body.String())
	}

	for _, target := range []string{
		"/v1/sync?cursor=secret-query-token",
		"/v1/sync?limit=1001&cursor=secret-query-token",
	} {
		rec = doRequest(t, handler, http.MethodGet, target, "", authHeaders(""))
		assertProblem(t, rec, http.StatusBadRequest, "validation_error")
		assertNoSecrets(t, "sync query problem", rec.Body.String(), secrets...)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/sync", "", nil)
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
	assertNoSecrets(t, "sync unauthorized problem", rec.Body.String(), secrets...)

	if _, err := pool.Exec(context.Background(), `UPDATE sync_meta SET pruned_before_seq = 1000 WHERE id = true`); err != nil {
		t.Fatalf("advance prune watermark: %v", err)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/sync?cursor=0", "", authHeaders(""))
	assertProblem(t, rec, http.StatusGone, "cursor_expired")
	assertNoSecrets(t, "sync cursor expired problem", rec.Body.String(), secrets...)

	logs := api.logs.String()
	assertNoSecrets(t, "sync request logs", logs, secrets...)
	if !strings.Contains(logs, `"route":"/v1/sync"`) {
		t.Errorf("access logs missing safe route template /v1/sync: %s", logs)
	}
	if strings.Contains(logs, "?") || strings.Contains(logs, groupID.String()) {
		t.Errorf("access logs contain raw query or group id: %s", logs)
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
	assertNoSecrets(t, "sync spans", spanStr, secrets...)
	if !strings.Contains(spanStr, "GET /v1/sync") {
		t.Errorf("spans missing route-template name GET /v1/sync: %s", spanStr)
	}
}
