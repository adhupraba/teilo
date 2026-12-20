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
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

type syncHTTPFixture struct {
	alice, bob, dave, carol, erin uuid.UUID

	activeGroup  uuid.UUID
	leftGroup    uuid.UUID
	deletedGroup uuid.UUID
	hiddenGroup  uuid.UUID

	activeExpense  uuid.UUID
	deletedExpense uuid.UUID
	hiddenExpense  uuid.UUID
	leftExpense    uuid.UUID

	activeSettlement  uuid.UUID
	deletedSettlement uuid.UUID

	activeComment  uuid.UUID
	deletedComment uuid.UUID

	activeActivity1    uuid.UUID
	activeActivity2    uuid.UUID
	excludedActivities []uuid.UUID
}

func insertHTTPCommentRow(t *testing.T, pool *pgxpool.Pool, id, groupID, expenseID, authorID uuid.UUID, body string, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO comments (id, group_id, expense_id, author_id, body, deleted_at)
		VALUES ($1, $2, $3, $4, $5, CASE WHEN $6 THEN now() ELSE NULL END)`,
		id, groupID, expenseID, authorID, body, deleted); err != nil {
		t.Fatalf("insert comment fixture: %v", err)
	}
}

func setupSyncHTTPFixture(t *testing.T, pool *pgxpool.Pool, handler http.Handler) syncHTTPFixture {
	t.Helper()
	createSelfProfile(t, handler)
	fx := syncHTTPFixture{
		alice: uuid.MustParse(testUUIDv7),
		bob:   uuid.MustParse(testUUIDv7Alt),
	}
	fx.dave = idgen.NewUUIDv7()
	fx.carol = idgen.NewUUIDv7()
	fx.erin = idgen.NewUUIDv7()
	insertHTTPProfile(t, pool, fx.bob, "bob@example.com", "Bob Secretname")
	insertHTTPProfile(t, pool, fx.dave, "dave@example.com", "Dave Secretname")
	insertHTTPProfile(t, pool, fx.carol, "carol@example.com", "Carol Secretname")
	insertHTTPProfile(t, pool, fx.erin, "erin@example.com", "Erin Secretname")

	fx.activeGroup = idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, fx.activeGroup, fx.alice, "Active Bootstrap Secret Group", false)
	insertHTTPMembership(t, pool, fx.activeGroup, fx.alice, "owner", false)
	insertHTTPMembership(t, pool, fx.activeGroup, fx.bob, "member", false)
	insertHTTPMembership(t, pool, fx.activeGroup, fx.dave, "member", true)

	fx.leftGroup = idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, fx.leftGroup, fx.carol, "Left Bootstrap Secret Group", false)
	insertHTTPMembership(t, pool, fx.leftGroup, fx.carol, "owner", false)
	insertHTTPMembership(t, pool, fx.leftGroup, fx.alice, "member", true)

	fx.deletedGroup = idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, fx.deletedGroup, fx.erin, "Deleted Bootstrap Secret Group", true)
	insertHTTPMembership(t, pool, fx.deletedGroup, fx.erin, "owner", false)
	insertHTTPMembership(t, pool, fx.deletedGroup, fx.alice, "owner", false)

	fx.hiddenGroup = idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, fx.hiddenGroup, fx.bob, "Hidden Bootstrap Secret Group", false)
	insertHTTPMembership(t, pool, fx.hiddenGroup, fx.bob, "owner", false)

	fx.activeExpense = idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, fx.activeExpense, fx.activeGroup, fx.alice, "Secret Bootstrap Expense", 424242, 2)
	fx.deletedExpense = idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, fx.deletedExpense, fx.activeGroup, fx.alice, "Deleted Bootstrap Expense", 515151, 1)
	if _, err := pool.Exec(context.Background(), `UPDATE expenses SET deleted_at = now() WHERE id = $1`, fx.deletedExpense); err != nil {
		t.Fatalf("soft delete expense fixture: %v", err)
	}
	fx.hiddenExpense = idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, fx.hiddenExpense, fx.hiddenGroup, fx.bob, "Hidden Bootstrap Expense", 626262, 1)
	fx.leftExpense = idgen.NewUUIDv7()
	syncInsertExpenseRow(t, pool, fx.leftExpense, fx.leftGroup, fx.carol, "Left Bootstrap Expense", 737373, 1)

	fx.activeSettlement = idgen.NewUUIDv7()
	insertHTTPSettlement(t, pool, fx.activeSettlement, fx.activeGroup, fx.bob, fx.alice, false)
	fx.deletedSettlement = idgen.NewUUIDv7()
	insertHTTPSettlement(t, pool, fx.deletedSettlement, fx.activeGroup, fx.bob, fx.alice, true)

	fx.activeComment = idgen.NewUUIDv7()
	insertHTTPCommentRow(t, pool, fx.activeComment, fx.activeGroup, fx.activeExpense, fx.bob, "Secret Bootstrap Comment", false)
	fx.deletedComment = idgen.NewUUIDv7()
	insertHTTPCommentRow(t, pool, fx.deletedComment, fx.activeGroup, fx.activeExpense, fx.bob, "Deleted Bootstrap Comment", true)

	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	fx.activeActivity1 = activityHTTPID(1)
	fx.activeActivity2 = activityHTTPID(2)
	insertHTTPActivity(t, pool, fx.activeActivity1, fx.activeGroup, "expense_added", fx.alice, &fx.activeExpense,
		map[string]any{"description": "Secret Bootstrap Expense", "amount_minor": 424242, "currency": "EUR", "split_mode": "equal"},
		base.Add(time.Second))
	// activeActivity2 shares created_at with activeActivity3? No: id DESC tie
	// is covered by activity handler tests; here timestamps order is explicit.
	insertHTTPActivity(t, pool, fx.activeActivity2, fx.activeGroup, "expense_updated", fx.alice, &fx.activeExpense,
		map[string]any{"description": "Secret Bootstrap Expense", "amount_minor": 424242, "currency": "EUR", "split_mode": "equal"},
		base.Add(2*time.Second))
	fx.excludedActivities = []uuid.UUID{activityHTTPID(3), activityHTTPID(4), activityHTTPID(5)}
	insertHTTPActivity(t, pool, fx.excludedActivities[0], fx.leftGroup, "group_created", fx.carol, nil,
		map[string]any{"name": "Left Bootstrap Secret Group"}, base.Add(3*time.Second))
	insertHTTPActivity(t, pool, fx.excludedActivities[1], fx.deletedGroup, "group_created", fx.erin, nil,
		map[string]any{"name": "Deleted Bootstrap Secret Group"}, base.Add(4*time.Second))
	insertHTTPActivity(t, pool, fx.excludedActivities[2], fx.hiddenGroup, "group_created", fx.bob, nil,
		map[string]any{"name": "Hidden Bootstrap Secret Group"}, base.Add(5*time.Second))

	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: fx.activeGroup, EntityType: "group", EntityID: fx.activeGroup, Op: "upsert", EntityVersion: 1, ActorID: fx.alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: fx.activeGroup, EntityType: "expense", EntityID: fx.activeExpense, Op: "upsert", EntityVersion: 2, ActorID: fx.alice})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: fx.activeGroup, EntityType: "profile", EntityID: fx.bob, Op: "upsert", EntityVersion: 1, ActorID: fx.bob})
	syncAppendChange(t, pool, syncpkg.ChangeParam{GroupID: fx.hiddenGroup, EntityType: "group", EntityID: fx.hiddenGroup, Op: "upsert", EntityVersion: 1, ActorID: fx.bob})
	return fx
}

func (fx syncHTTPFixture) logSecrets() []string {
	return []string{
		"Alice", "alice@example.com", "Bob Secretname", "bob@example.com", "Dave Secretname", "dave@example.com",
		"Carol Secretname", "carol@example.com", "Erin Secretname", "erin@example.com",
		"Active Bootstrap Secret Group", "Left Bootstrap Secret Group", "Deleted Bootstrap Secret Group", "Hidden Bootstrap Secret Group",
		"Secret Bootstrap Expense", "Deleted Bootstrap Expense", "Hidden Bootstrap Expense", "Left Bootstrap Expense",
		"Secret Bootstrap Comment", "Deleted Bootstrap Comment", "Secret settlement note",
		"424242", "515151", "626262", "737373", testBearer,
	}
}

func assertSyncSchema(t *testing.T, rec *httptest.ResponseRecorder, schemaName string) {
	t.Helper()
	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec: %v", err)
	}
	var instance any
	if err := json.Unmarshal(rec.Body.Bytes(), &instance); err != nil {
		t.Fatalf("decode %s response: %v; body=%s", schemaName, err, rec.Body.String())
	}
	ref := spec.Components.Schemas[schemaName]
	if ref == nil || ref.Value == nil {
		t.Fatalf("missing %s schema", schemaName)
	}
	if err := ref.Value.VisitJSON(instance, openapi3.EnableJSONSchema2020()); err != nil {
		t.Fatalf("response does not match OpenAPI %s: %v; body=%s", schemaName, err, rec.Body.String())
	}
}

func rawObjectSlice(t *testing.T, label string, raw any) []map[string]any {
	t.Helper()
	items, ok := raw.([]any)
	if !ok {
		t.Fatalf("%s = %T %v, want array", label, raw, raw)
	}
	out := make([]map[string]any, 0, len(items))
	for i, item := range items {
		obj, ok := item.(map[string]any)
		if !ok {
			t.Fatalf("%s[%d] = %T, want object", label, i, item)
		}
		out = append(out, obj)
	}
	return out
}

func assertUTCTimestampValue(t *testing.T, label string, v any) time.Time {
	t.Helper()
	raw, ok := v.(string)
	if !ok {
		t.Fatalf("%s = %T %v, want RFC3339 string", label, v, v)
	}
	if !strings.HasSuffix(raw, "Z") {
		t.Fatalf("%s = %q, want UTC timestamp ending Z", label, raw)
	}
	parsed, err := time.Parse(time.RFC3339Nano, raw)
	if err != nil {
		t.Fatalf("%s = %q, not RFC3339: %v", label, raw, err)
	}
	return parsed
}

func TestSyncBootstrapEndpointShapeVisibilityAndPrivacy(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	exporter := api.enableSpanCapture(t)
	fx := setupSyncHTTPFixture(t, pool, handler)
	currentMax := tableHTTPMaxSeq(t, pool)
	logSecrets := fx.logSecrets()

	for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong-token"}} {
		rec := doRequest(t, handler, http.MethodGet, "/v1/sync/bootstrap", "", headers)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
		assertNoSecrets(t, "unauthenticated bootstrap problem", rec.Body.String(), logSecrets...)
	}

	rec := doRequest(t, handler, http.MethodGet, "/v1/sync/bootstrap", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/sync/bootstrap status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("Content-Type = %q, want application/json", ct)
	}
	assertSyncSchema(t, rec, "BootstrapResponse")
	body := rec.Body.String()
	raw := decodeSyncRaw(t, rec)
	assertObjectKeys(t, "bootstrap response", raw, "cursor", "me", "groups", "profiles", "expenses", "settlements", "comments", "activity")
	if raw["cursor"] != float64(currentMax) {
		t.Fatalf("cursor = %v, want max seq %d", raw["cursor"], currentMax)
	}

	me := raw["me"].(map[string]any)
	assertObjectKeys(t, "bootstrap me", me,
		"id", "email", "display_name", "avatar_color", "locale", "notification_prefs", "version", "created_at", "updated_at")
	if me["id"] != fx.alice.String() || me["email"] != "alice@example.com" || me["display_name"] != "Alice" {
		t.Fatalf("me = %v", me)
	}
	prefs := me["notification_prefs"].(map[string]any)
	assertObjectKeys(t, "bootstrap me prefs", prefs,
		"expense_added", "expense_updated", "expense_deleted", "settlement_recorded", "comment_added", "member_joined")
	for key, value := range prefs {
		if value != true {
			t.Fatalf("notification pref %s = %v, want true", key, value)
		}
	}
	assertUTCTimestampValue(t, "me created_at", me["created_at"])
	assertUTCTimestampValue(t, "me updated_at", me["updated_at"])

	groups := rawObjectSlice(t, "groups", raw["groups"])
	if len(groups) != 1 {
		t.Fatalf("groups = %d (%v), want only active group", len(groups), groups)
	}
	group := groups[0]
	assertObjectKeys(t, "bootstrap group", group,
		"id", "name", "currency", "icon", "color", "simplify_debts", "created_by", "version", "created_at", "updated_at", "memberships")
	if group["id"] != fx.activeGroup.String() || group["name"] != "Active Bootstrap Secret Group" {
		t.Fatalf("group = %v", group)
	}
	assertUTCTimestampValue(t, "group created_at", group["created_at"])
	assertUTCTimestampValue(t, "group updated_at", group["updated_at"])
	memberships := rawObjectSlice(t, "memberships", group["memberships"])
	if len(memberships) != 3 {
		t.Fatalf("memberships = %d (%v), want 3", len(memberships), memberships)
	}
	membersByUser := map[string]map[string]any{}
	for _, m := range memberships {
		assertObjectKeys(t, "bootstrap membership", m,
			"group_id", "user_id", "role", "muted", "joined_at", "left_at", "version", "updated_at")
		assertUTCTimestampValue(t, "membership joined_at", m["joined_at"])
		assertUTCTimestampValue(t, "membership updated_at", m["updated_at"])
		if m["left_at"] != nil {
			assertUTCTimestampValue(t, "membership left_at", m["left_at"])
		}
		membersByUser[m["user_id"].(string)] = m
	}
	if membersByUser[fx.alice.String()]["left_at"] != nil || membersByUser[fx.alice.String()]["role"] != "owner" {
		t.Fatalf("alice membership = %v", membersByUser[fx.alice.String()])
	}
	if membersByUser[fx.bob.String()]["left_at"] != nil || membersByUser[fx.bob.String()]["role"] != "member" {
		t.Fatalf("bob membership = %v", membersByUser[fx.bob.String()])
	}
	if membersByUser[fx.dave.String()]["left_at"] == nil {
		t.Fatalf("dave membership = %v, want left_at set", membersByUser[fx.dave.String()])
	}

	profiles := rawObjectSlice(t, "profiles", raw["profiles"])
	if len(profiles) != 3 {
		t.Fatalf("profiles = %d (%v), want alice, bob, left dave", len(profiles), profiles)
	}
	profileIDs := map[string]bool{}
	for _, p := range profiles {
		assertObjectKeys(t, "bootstrap profile", p,
			"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
		assertUTCTimestampValue(t, "profile created_at", p["created_at"])
		assertUTCTimestampValue(t, "profile updated_at", p["updated_at"])
		profileIDs[p["id"].(string)] = true
	}
	if !profileIDs[fx.alice.String()] || !profileIDs[fx.bob.String()] || !profileIDs[fx.dave.String()] {
		t.Fatalf("profiles ids = %v, want alice, bob, dave", profileIDs)
	}
	if profileIDs[fx.carol.String()] || profileIDs[fx.erin.String()] {
		t.Fatalf("profiles ids = %v, leaked left-only/deleted profile", profileIDs)
	}

	expenses := rawObjectSlice(t, "expenses", raw["expenses"])
	if len(expenses) != 1 {
		t.Fatalf("expenses = %d (%v), want one active expense", len(expenses), expenses)
	}
	expense := expenses[0]
	assertObjectKeys(t, "bootstrap expense", expense,
		"id", "group_id", "description", "amount_minor", "currency", "category",
		"expense_date", "notes", "split_mode", "created_by", "version",
		"created_at", "updated_at", "payers", "splits")
	if expense["id"] != fx.activeExpense.String() || expense["description"] != "Secret Bootstrap Expense" ||
		expense["amount_minor"] != float64(424242) || expense["expense_date"] != "2026-12-19" {
		t.Fatalf("expense = %v", expense)
	}
	assertUTCTimestampValue(t, "expense created_at", expense["created_at"])
	assertUTCTimestampValue(t, "expense updated_at", expense["updated_at"])
	payers := rawObjectSlice(t, "payers", expense["payers"])
	if len(payers) != 1 {
		t.Fatalf("payers = %v, want 1", payers)
	}
	assertObjectKeys(t, "bootstrap payer", payers[0], "user_id", "amount_minor")
	splits := rawObjectSlice(t, "splits", expense["splits"])
	if len(splits) != 1 {
		t.Fatalf("splits = %v, want 1", splits)
	}
	assertObjectKeys(t, "bootstrap split", splits[0], "user_id", "amount_minor", "input_value")

	settlements := rawObjectSlice(t, "settlements", raw["settlements"])
	if len(settlements) != 1 || settlements[0]["id"] != fx.activeSettlement.String() {
		t.Fatalf("settlements = %v, want only active settlement", settlements)
	}
	assertObjectKeys(t, "bootstrap settlement", settlements[0],
		"id", "group_id", "from_user_id", "to_user_id", "amount_minor", "currency",
		"settlement_date", "note", "created_by", "version", "created_at", "updated_at")
	assertUTCTimestampValue(t, "settlement created_at", settlements[0]["created_at"])
	assertUTCTimestampValue(t, "settlement updated_at", settlements[0]["updated_at"])
	if settlements[0]["id"] == fx.deletedSettlement.String() {
		t.Fatal("bootstrap included deleted settlement")
	}

	comments := rawObjectSlice(t, "comments", raw["comments"])
	if len(comments) != 1 || comments[0]["id"] != fx.activeComment.String() {
		t.Fatalf("comments = %v, want only active comment", comments)
	}
	assertObjectKeys(t, "bootstrap comment", comments[0],
		"id", "group_id", "expense_id", "author_id", "body", "version", "created_at", "updated_at")
	assertUTCTimestampValue(t, "comment created_at", comments[0]["created_at"])
	assertUTCTimestampValue(t, "comment updated_at", comments[0]["updated_at"])
	if comments[0]["id"] == fx.deletedComment.String() {
		t.Fatal("bootstrap included deleted comment")
	}

	activity := rawObjectSlice(t, "activity", raw["activity"])
	if len(activity) != 2 {
		t.Fatalf("activity = %d (%v), want 2 active rows", len(activity), activity)
	}
	if activity[0]["id"] != fx.activeActivity2.String() || activity[1]["id"] != fx.activeActivity1.String() {
		t.Fatalf("activity order = %v, %v; want %s then %s", activity[0]["id"], activity[1]["id"], fx.activeActivity2, fx.activeActivity1)
	}
	for _, act := range activity {
		assertObjectKeys(t, "bootstrap activity", act,
			"id", "group_id", "type", "actor_id", "expense_id", "settlement_id", "comment_id", "payload", "created_at")
		assertUTCTimestampValue(t, "activity created_at", act["created_at"])
		if act["group_id"] != fx.activeGroup.String() {
			t.Fatalf("activity leaked group %v", act["group_id"])
		}
	}

	for _, secret := range []string{
		"bob@example.com", "dave@example.com", "carol@example.com", "erin@example.com",
		"Deleted Bootstrap Expense", "Hidden Bootstrap Expense", "Left Bootstrap Expense", "Deleted Bootstrap Comment",
		"515151", "626262", "737373",
		fx.leftGroup.String(), fx.deletedGroup.String(), fx.hiddenGroup.String(),
		fx.deletedExpense.String(), fx.deletedSettlement.String(), fx.deletedComment.String(),
		fx.excludedActivities[0].String(), fx.excludedActivities[1].String(), fx.excludedActivities[2].String(),
	} {
		if strings.Contains(body, secret) {
			t.Fatalf("bootstrap response leaked forbidden fixture value %q: %s", secret, body)
		}
	}

	logs := api.logs.String()
	assertNoSecrets(t, "bootstrap request logs", logs, logSecrets...)
	if !strings.Contains(logs, `"route":"/v1/sync/bootstrap"`) {
		t.Errorf("access logs missing safe route template /v1/sync/bootstrap: %s", logs)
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
	assertNoSecrets(t, "bootstrap spans", spanStr, logSecrets...)
	if !strings.Contains(spanStr, "GET /v1/sync/bootstrap") {
		t.Errorf("spans missing route-template name GET /v1/sync/bootstrap: %s", spanStr)
	}
}

func TestSyncBootstrapEndpointEmptyAccount(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	profile := createSelfProfile(t, handler)

	rec := doRequest(t, handler, http.MethodGet, "/v1/sync/bootstrap", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/sync/bootstrap status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	assertSyncSchema(t, rec, "BootstrapResponse")
	raw := decodeSyncRaw(t, rec)
	if raw["cursor"] != float64(0) {
		t.Fatalf("cursor = %v, want 0", raw["cursor"])
	}
	me := raw["me"].(map[string]any)
	if me["id"] != uuid.UUID(profile.Id).String() || me["email"] != "alice@example.com" {
		t.Fatalf("me = %v", me)
	}
	for _, key := range []string{"groups", "expenses", "settlements", "comments", "activity"} {
		items := rawObjectSlice(t, key, raw[key])
		if len(items) != 0 {
			t.Fatalf("%s = %v, want empty array", key, items)
		}
	}
	profiles := rawObjectSlice(t, "profiles", raw["profiles"])
	if len(profiles) != 1 || profiles[0]["id"] != uuid.UUID(profile.Id).String() {
		t.Fatalf("profiles = %v, want self public profile only", profiles)
	}
	assertNoSecrets(t, "empty bootstrap logs", api.logs.String(), testBearer)
}

func TestSyncGroupSnapshotEndpointShapeMembershipAndPrivacy(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	exporter := api.enableSpanCapture(t)
	fx := setupSyncHTTPFixture(t, pool, handler)
	currentMax := tableHTTPMaxSeq(t, pool)
	logSecrets := fx.logSecrets()

	for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong-token"}} {
		rec := doRequest(t, handler, http.MethodGet, "/v1/groups/"+fx.activeGroup.String()+"/snapshot", "", headers)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
		assertNoSecrets(t, "unauthenticated snapshot problem", rec.Body.String(), logSecrets...)
	}

	for _, tc := range []struct {
		name    string
		groupID uuid.UUID
	}{
		{"left-member", fx.leftGroup},
		{"deleted-group", fx.deletedGroup},
		{"missing-group", idgen.NewUUIDv7()},
	} {
		rec := doRequest(t, handler, http.MethodGet, "/v1/groups/"+tc.groupID.String()+"/snapshot", "", authHeaders(""))
		assertProblem(t, rec, http.StatusNotFound, "not_member")
		assertNoSecrets(t, "snapshot not_member problem "+tc.name, rec.Body.String(), logSecrets...)
	}

	rec := doRequest(t, handler, http.MethodGet, "/v1/groups/"+fx.activeGroup.String()+"/snapshot", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET snapshot status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
		t.Fatalf("Content-Type = %q, want application/json", ct)
	}
	assertSyncSchema(t, rec, "SnapshotResponse")
	body := rec.Body.String()
	raw := decodeSyncRaw(t, rec)
	assertObjectKeys(t, "snapshot response", raw, "cursor", "group", "profiles", "expenses", "settlements", "comments", "activity")
	if raw["cursor"] != float64(currentMax) {
		t.Fatalf("snapshot cursor = %v, want global max seq %d", raw["cursor"], currentMax)
	}

	group := raw["group"].(map[string]any)
	assertObjectKeys(t, "snapshot group", group,
		"id", "name", "currency", "icon", "color", "simplify_debts", "created_by", "version", "created_at", "updated_at", "memberships")
	if group["id"] != fx.activeGroup.String() || group["name"] != "Active Bootstrap Secret Group" {
		t.Fatalf("snapshot group = %v", group)
	}
	assertUTCTimestampValue(t, "snapshot group created_at", group["created_at"])
	memberships := rawObjectSlice(t, "memberships", group["memberships"])
	if len(memberships) != 3 {
		t.Fatalf("memberships = %d (%v), want 3 incl left member", len(memberships), memberships)
	}
	foundLeft := false
	for _, m := range memberships {
		assertObjectKeys(t, "snapshot membership", m,
			"group_id", "user_id", "role", "muted", "joined_at", "left_at", "version", "updated_at")
		if m["left_at"] != nil {
			foundLeft = true
			assertUTCTimestampValue(t, "snapshot membership left_at", m["left_at"])
		}
	}
	if !foundLeft {
		t.Fatalf("snapshot memberships missing left history: %v", memberships)
	}

	profiles := rawObjectSlice(t, "profiles", raw["profiles"])
	if len(profiles) != 3 {
		t.Fatalf("profiles = %d (%v), want all membership users + self", len(profiles), profiles)
	}
	profileIDs := map[string]bool{}
	for _, p := range profiles {
		assertObjectKeys(t, "snapshot profile", p,
			"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
		profileIDs[p["id"].(string)] = true
	}
	if !profileIDs[fx.alice.String()] || !profileIDs[fx.bob.String()] || !profileIDs[fx.dave.String()] {
		t.Fatalf("snapshot profiles ids = %v, want alice/bob/dave", profileIDs)
	}
	if profileIDs[fx.carol.String()] || profileIDs[fx.erin.String()] {
		t.Fatalf("snapshot profiles leaked non-membership user: %v", profileIDs)
	}

	expenses := rawObjectSlice(t, "expenses", raw["expenses"])
	if len(expenses) != 1 || expenses[0]["id"] != fx.activeExpense.String() {
		t.Fatalf("snapshot expenses = %v, want only active expense", expenses)
	}
	settlements := rawObjectSlice(t, "settlements", raw["settlements"])
	if len(settlements) != 1 || settlements[0]["id"] != fx.activeSettlement.String() {
		t.Fatalf("snapshot settlements = %v, want only active settlement", settlements)
	}
	comments := rawObjectSlice(t, "comments", raw["comments"])
	if len(comments) != 1 || comments[0]["id"] != fx.activeComment.String() {
		t.Fatalf("snapshot comments = %v, want only active comment", comments)
	}
	activity := rawObjectSlice(t, "activity", raw["activity"])
	if len(activity) != 2 || activity[0]["id"] != fx.activeActivity2.String() || activity[1]["id"] != fx.activeActivity1.String() {
		t.Fatalf("snapshot activity = %v, want active group latest order", activity)
	}

	for _, secret := range []string{
		"bob@example.com", "dave@example.com", "carol@example.com", "erin@example.com",
		"Deleted Bootstrap Expense", "Hidden Bootstrap Expense", "Left Bootstrap Expense", "Deleted Bootstrap Comment",
		"515151", "626262", "737373",
		fx.leftGroup.String(), fx.deletedGroup.String(), fx.hiddenGroup.String(),
		fx.deletedExpense.String(), fx.deletedSettlement.String(), fx.deletedComment.String(),
		fx.excludedActivities[0].String(), fx.excludedActivities[1].String(), fx.excludedActivities[2].String(),
	} {
		if strings.Contains(body, secret) {
			t.Fatalf("snapshot response leaked forbidden fixture value %q: %s", secret, body)
		}
	}

	// Leaving the group removes handler access to its snapshot.
	if _, err := pool.Exec(context.Background(), `UPDATE group_members SET left_at = now() WHERE group_id = $1 AND user_id = $2`, fx.activeGroup, fx.alice); err != nil {
		t.Fatalf("leave group fixture: %v", err)
	}
	leftRec := doRequest(t, handler, http.MethodGet, "/v1/groups/"+fx.activeGroup.String()+"/snapshot", "", authHeaders(""))
	assertProblem(t, leftRec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "snapshot left problem", leftRec.Body.String(), logSecrets...)

	logs := api.logs.String()
	assertNoSecrets(t, "snapshot request logs", logs, logSecrets...)
	if !strings.Contains(logs, `"route":"/v1/groups/{id}/snapshot"`) {
		t.Errorf("access logs missing safe route template /v1/groups/{id}/snapshot: %s", logs)
	}
	if strings.Contains(logs, fx.activeGroup.String()) {
		t.Errorf("access logs contain raw group id: %s", logs)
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
	assertNoSecrets(t, "snapshot spans", spanStr, logSecrets...)
	if !strings.Contains(spanStr, "GET /v1/groups/{id}/snapshot") {
		t.Errorf("spans missing route-template name GET /v1/groups/{id}/snapshot: %s", spanStr)
	}
}

func tableHTTPMaxSeq(t *testing.T, pool *pgxpool.Pool) int64 {
	t.Helper()
	var seq int64
	if err := pool.QueryRow(context.Background(), `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&seq); err != nil {
		t.Fatalf("query max seq: %v", err)
	}
	return seq
}
