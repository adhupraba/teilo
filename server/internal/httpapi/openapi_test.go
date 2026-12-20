package httpapi

import (
	"encoding/json"
	"net/http"
	"os"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/settlements"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
)

var expectedOperations = map[string][]string{
	"/healthz":   {"GET"},
	"/readyz":    {"GET"},
	"/metrics":   {"GET"},
	"/v1/config": {"GET"},
	"/.well-known/apple-app-site-association": {"GET"},
	"/.well-known/assetlinks.json":            {"GET"},
	"/join/{token}":                           {"GET"},
	"/api/openapi.yaml":                       {"GET"},
	"/docs":                                   {"GET"},
	"/v1/me":                                  {"GET", "PATCH", "DELETE"},
	"/v1/devices/{installationId}":            {"PUT", "DELETE"},
	"/v1/groups":                              {"POST"},
	"/v1/groups/{id}":                         {"PATCH", "DELETE"},
	"/v1/groups/{id}/members":                 {"POST"},
	"/v1/groups/{id}/members/{userId}":        {"DELETE"},
	"/v1/groups/{id}/members/me":              {"PATCH"},
	"/v1/groups/{id}/invites":                 {"GET", "POST"},
	"/v1/groups/{id}/invites/{inviteId}":      {"DELETE"},
	"/v1/invites/{token}":                     {"GET"},
	"/v1/invites/{token}/accept":              {"POST"},
	"/v1/expenses":                            {"POST"},
	"/v1/expenses/{id}":                       {"PATCH", "DELETE"},
	"/v1/settlements":                         {"POST"},
	"/v1/settlements/{id}":                    {"PATCH", "DELETE"},
	"/v1/expenses/{id}/comments":              {"POST"},
	"/v1/comments/{id}":                       {"PATCH", "DELETE"},
	"/v1/sync":                                {"GET"},
	"/v1/sync/bootstrap":                      {"GET"},
	"/v1/groups/{id}/snapshot":                {"GET"},
	"/v1/activity":                            {"GET"},
	"/v1/sync/watch":                          {"GET"},
}

var requiredComponents = []string{
	"Problem", "ErrorField", "Config", "AuthConfig", "Limits", "NotificationPrefs",
	"Profile", "PublicProfile", "Group", "GroupWithMemberships", "GroupMember",
	"Expense", "ExpensePayer", "ExpenseSplit", "Settlement", "Comment", "Activity",
	"Device", "DeletedEntity", "InvitePreview", "InviteListResponse", "InviteCreateResponse",
	"InviteAcceptResponse", "InviteCreateRequest", "UpdateMeRequest", "CreateGroupRequest",
	"UpdateGroupRequest", "CreateExpenseRequest", "UpdateExpenseRequest",
	"CreateSettlementRequest", "UpdateSettlementRequest", "CreateCommentRequest",
	"UpdateCommentRequest", "AddGroupMemberRequest", "UpdateMyMembershipRequest",
	"RegisterDeviceRequest", "SyncPullResponse", "SyncChange", "BootstrapResponse",
	"SnapshotResponse", "ActivityListResponse", "UUIDv7",
}

var requiredProblemCodes = []string{
	"validation_error", "unauthorized", "forbidden", "not_found", "not_member",
	"conflict_version", "group_currency_locked", "group_not_empty", "balance_not_zero",
	"member_limit_reached", "allocation_mismatch", "already_exists", "invite_expired",
	"invite_exhausted", "idempotency_key_reused", "cursor_expired", "rate_limited",
	"payload_too_large", "internal_error", "service_unavailable",
}

func sortedCopy(values []string) []string {
	out := append([]string(nil), values...)
	for i := 0; i < len(out); i++ {
		for j := i + 1; j < len(out); j++ {
			if out[j] < out[i] {
				out[i], out[j] = out[j], out[i]
			}
		}
	}
	return out
}

func mapKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	return sortedCopy(keys)
}

func equalStringSlices(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	a = sortedCopy(a)
	b = sortedCopy(b)
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func TestOpenAPIContract(t *testing.T) {
	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec() error = %v", err)
	}
	if !strings.HasPrefix(spec.OpenAPI, "3.1.") {
		t.Fatalf("OpenAPI version = %q, want 3.1.x", spec.OpenAPI)
	}
	if spec.Paths == nil {
		t.Fatal("spec has no paths")
	}
	actualPaths := mapKeys(spec.Paths.Map())
	if !equalStringSlices(actualPaths, mapKeys(expectedOperations)) {
		t.Fatalf("paths = %v, want %v", actualPaths, mapKeys(expectedOperations))
	}

	seenOperationIDs := map[string]string{}
	for path, wantMethods := range expectedOperations {
		item := spec.Paths.Find(path)
		if item == nil {
			t.Fatalf("missing path %s", path)
		}
		ops := item.Operations()
		gotMethods := mapKeys(ops)
		if !equalStringSlices(gotMethods, wantMethods) {
			t.Fatalf("methods for %s = %v, want %v", path, gotMethods, wantMethods)
		}
		for method, op := range ops {
			if op.OperationID == "" {
				t.Errorf("%s %s missing operationId", method, path)
			} else if prev, dup := seenOperationIDs[op.OperationID]; dup {
				t.Errorf("duplicate operationId %s on %s %s and %s", op.OperationID, method, path, prev)
			} else {
				seenOperationIDs[op.OperationID] = method + " " + path
			}
			if len(op.Responses.Map()) == 0 {
				t.Errorf("%s %s has no responses", method, path)
			}
			public := op.Security != nil && len(*op.Security) == 0
			isPublic := path == "/healthz" || path == "/readyz" || path == "/metrics" ||
				path == "/v1/config" || path == "/docs" || path == "/api/openapi.yaml" ||
				strings.HasPrefix(path, "/.well-known/") || strings.HasPrefix(path, "/join/")
			if isPublic != public {
				t.Errorf("%s %s public security = %v, want %v", method, path, public, isPublic)
			}
			if !public {
				if op.Responses.Value("401") == nil {
					t.Errorf("%s %s missing 401 Problem response", method, path)
				}
			}
			hasProblemResponse := false
			for _, resp := range op.Responses.Map() {
				if resp == nil || resp.Value == nil {
					continue
				}
				if resp.Value.Content.Get("application/problem+json") != nil {
					hasProblemResponse = true
					break
				}
			}
			if !hasProblemResponse {
				t.Errorf("%s %s has no application/problem+json error response", method, path)
			}
			if op.Responses.Value("501") != nil {
				t.Errorf("%s %s advertises stale 501 response", method, path)
			}
			isMutation := method == http.MethodPost || method == http.MethodPut ||
				method == http.MethodPatch || method == http.MethodDelete
			if isMutation {
				r422 := op.Responses.Value("422")
				if r422 == nil || r422.Value == nil || r422.Value.Content.Get("application/problem+json") == nil {
					t.Errorf("%s %s mutation missing 422 Problem response", method, path)
				}
			}
			if path == "/v1/me" && method == http.MethodGet && op.Responses.Value("404") == nil {
				t.Error("GET /v1/me missing 404 Problem response")
			}
			hasIdempotency := false
			for _, paramRef := range op.Parameters {
				if paramRef == nil || paramRef.Value == nil {
					continue
				}
				p := paramRef.Value
				if p.In == "header" && p.Name == "Idempotency-Key" && p.Required {
					hasIdempotency = true
				}
			}
			if isMutation && !hasIdempotency {
				t.Errorf("%s %s mutation missing required Idempotency-Key header", method, path)
			}
			if !isMutation && hasIdempotency {
				t.Errorf("%s %s non-mutation should not require Idempotency-Key", method, path)
			}
		}
	}

	if spec.Components == nil || spec.Components.Schemas == nil {
		t.Fatal("spec has no component schemas")
	}
	for _, name := range requiredComponents {
		if spec.Components.Schemas[name] == nil {
			t.Errorf("missing component schema %s", name)
		}
	}
	for name := range map[string]any{"BadRequest": nil, "Unauthorized": nil, "NotFound": nil, "Conflict": nil, "InternalError": nil, "RateLimited": nil, "Gone": nil, "PayloadTooLarge": nil, "UnprocessableEntity": nil, "Forbidden": nil, "ServiceUnavailable": nil} {
		if spec.Components.Responses[name] == nil {
			t.Errorf("missing component response %s", name)
		}
	}
	if spec.Components.Parameters["IdempotencyKey"] == nil {
		t.Error("missing IdempotencyKey component parameter")
	}
	if spec.Components.Responses["NotImplemented"] != nil {
		t.Error("stale NotImplemented component response remains")
	}

	problem := spec.Components.Schemas["Problem"].Value
	if problem == nil {
		t.Fatal("Problem schema nil")
	}
	if _, ok := problem.Properties["current"]; ok {
		t.Fatal("Problem must not carry a current entity property")
	}
	for _, forbidden := range []string{"email", "display_name", "description", "notes", "amount_minor", "token"} {
		if _, ok := problem.Properties[forbidden]; ok {
			t.Errorf("Problem must not carry resource field %q", forbidden)
		}
	}
	codeProp := problem.Properties["code"]
	if codeProp == nil || codeProp.Value == nil {
		t.Fatal("Problem.code missing")
	}
	gotCodes := make([]string, 0)
	for _, enumVal := range codeProp.Value.Enum {
		if s, ok := enumVal.(string); ok {
			gotCodes = append(gotCodes, s)
		}
	}
	for _, want := range requiredProblemCodes {
		found := false
		for _, got := range gotCodes {
			if got == want {
				found = true
				break
			}
		}
		if !found {
			t.Errorf("Problem.code enum missing %q", want)
		}
	}
	for _, got := range gotCodes {
		if got == "not_implemented" {
			t.Error("Problem.code enum still advertises stale not_implemented code")
		}
	}

	publicProfile := spec.Components.Schemas["PublicProfile"].Value
	if _, ok := publicProfile.Properties["email"]; ok {
		t.Fatal("PublicProfile must not include email")
	}
	if _, ok := publicProfile.Properties["notification_prefs"]; ok {
		t.Fatal("PublicProfile must not include notification_prefs")
	}
	profile := spec.Components.Schemas["Profile"].Value
	if _, ok := profile.Properties["email"]; !ok {
		t.Fatal("Profile must include email")
	}
	if _, ok := profile.Properties["notification_prefs"]; !ok {
		t.Fatal("Profile must include notification_prefs")
	}

	invitePreview := spec.Components.Schemas["InvitePreview"].Value
	members := invitePreview.Properties["members"]
	if members == nil || members.Value == nil || members.Value.MaxItems == nil || *members.Value.MaxItems != 8 {
		t.Fatalf("InvitePreview.members must cap at 8 PublicProfiles: %+v", members)
	}
	if members.Value.Items == nil || members.Value.Items.Ref != "#/components/schemas/PublicProfile" {
		t.Fatalf("InvitePreview.members items = %+v, want PublicProfile ref", members.Value.Items)
	}
	if invitePreview.Properties["member_count"] == nil {
		t.Fatal("InvitePreview missing member_count")
	}

	inviteList := spec.Components.Schemas["InviteListResponse"].Value
	inviteListJSON, err := json.Marshal(inviteList)
	if err != nil {
		t.Fatalf("marshal InviteListResponse: %v", err)
	}
	if strings.Contains(string(inviteListJSON), `"token"`) || strings.Contains(string(inviteListJSON), `"url"`) {
		t.Fatalf("InviteListResponse must not include token/url: %s", inviteListJSON)
	}
	inviteItem := spec.Components.Schemas["InviteListItem"].Value
	for _, field := range []string{"id", "expires_at", "max_uses", "uses", "created_at"} {
		if inviteItem.Properties[field] == nil {
			t.Errorf("InviteListItem missing %s", field)
		}
	}
	for _, forbidden := range []string{"token", "token_hash", "url"} {
		if inviteItem.Properties[forbidden] != nil {
			t.Errorf("InviteListItem must not contain %s", forbidden)
		}
	}

	// Every mutation operation in the spec (including future ones) carries
	// Idempotency-Key: assert directly against the embedded document.
	for path, pathItem := range spec.Paths.Map() {
		for method, op := range pathItem.Operations() {
			if method != http.MethodPost && method != http.MethodPut && method != http.MethodPatch && method != http.MethodDelete {
				continue
			}
			found := false
			for _, p := range op.Parameters {
				if p != nil && p.Value != nil && p.Value.In == "header" && p.Value.Name == "Idempotency-Key" && p.Value.Required {
					found = true
				}
			}
			if !found {
				t.Errorf("%s %s missing Idempotency-Key", method, path)
			}
		}
	}
}

func TestResponseSchemaInstancesValidate(t *testing.T) {
	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec() error = %v", err)
	}
	const ts = "2026-12-19T12:00:00Z"
	prefs := map[string]any{
		"expense_added": true, "expense_updated": true, "expense_deleted": true,
		"settlement_recorded": true, "comment_added": true, "member_joined": true,
	}
	publicProfile := map[string]any{
		"id": testUUIDv7Alt, "display_name": "Bob", "avatar_color": 1, "locale": "en",
		"version": 1, "created_at": ts, "updated_at": ts,
	}
	profile := map[string]any{
		"id": testUUIDv7, "email": "alice@example.com", "display_name": "Alice",
		"avatar_color": 0, "locale": "en", "notification_prefs": prefs,
		"version": 1, "created_at": ts, "updated_at": ts,
	}
	membership := map[string]any{
		"group_id": testUUIDv7Alt, "user_id": testUUIDv7, "role": "owner", "muted": false,
		"joined_at": ts, "left_at": nil, "version": 1, "updated_at": ts,
	}
	group := map[string]any{
		"id": testUUIDv7Alt, "name": "Trip", "currency": "EUR", "icon": "",
		"color": 2, "simplify_debts": true, "created_by": testUUIDv7,
		"version": 1, "created_at": ts, "updated_at": ts,
	}
	groupWithMemberships := make(map[string]any, len(group)+1)
	for k, v := range group {
		groupWithMemberships[k] = v
	}
	groupWithMemberships["memberships"] = []any{membership}
	payer := map[string]any{"user_id": testUUIDv7, "amount_minor": 4500}
	split := map[string]any{"user_id": testUUIDv7, "amount_minor": 4500, "input_value": nil}
	expense := map[string]any{
		"id": testUUIDv7, "group_id": testUUIDv7Alt, "description": "Dinner",
		"amount_minor": 4500, "currency": "EUR", "category": "food_drink",
		"expense_date": "2026-12-19", "notes": nil, "split_mode": "equal",
		"created_by": testUUIDv7, "version": 1, "created_at": ts, "updated_at": ts,
		"payers": []any{payer}, "splits": []any{split},
	}
	settlement := map[string]any{
		"id": testUUIDv7, "group_id": testUUIDv7Alt, "from_user_id": testUUIDv7Alt,
		"to_user_id": testUUIDv7, "amount_minor": 1200, "currency": "EUR",
		"settlement_date": "2026-12-19", "note": nil, "created_by": testUUIDv7Alt,
		"version": 1, "created_at": ts, "updated_at": ts,
	}
	comment := map[string]any{
		"id": testUUIDv7, "group_id": testUUIDv7Alt, "expense_id": testUUIDv7,
		"author_id": testUUIDv7Alt, "body": "Thanks", "version": 1,
		"created_at": ts, "updated_at": ts,
	}
	activity := map[string]any{
		"id": testUUIDv7, "group_id": testUUIDv7Alt, "type": "expense_added",
		"actor_id": testUUIDv7, "expense_id": testUUIDv7, "settlement_id": nil,
		"comment_id": nil, "payload": map[string]any{"description": "Dinner"},
		"created_at": ts,
	}
	inviteItem := map[string]any{
		"id": testUUIDv7, "expires_at": ts, "max_uses": 10, "uses": 0, "created_at": ts,
	}
	change := map[string]any{
		"seq": 1, "type": "expense", "id": testUUIDv7, "group_id": testUUIDv7Alt,
		"op": "upsert", "version": 1, "data": map[string]any{"id": testUUIDv7},
	}
	config := map[string]any{
		"api_version": "v1",
		"auth": map[string]any{
			"provider": "supabase", "url": "https://auth.example.com",
			"publishable_key": "sb_publishable_placeholder",
		},
		"limits": map[string]any{
			"max_group_members": 64, "max_name_length": 80, "max_description_length": 200,
			"max_notes_length": 2000, "max_comment_length": 2000,
			"max_settlement_note_length": 200, "max_expense_amount_minor": 999999999999,
			"invite_default_expiry_days": 7, "invite_max_uses": 10,
		},
	}
	cases := []struct {
		name     string
		instance any
	}{
		{"HealthStatus", map[string]any{"status": "ok"}},
		{"ReadyStatus", map[string]any{"status": "ready"}},
		{"Problem", map[string]any{"type": "https://teilo.app/problems/validation_error", "title": "Bad Request", "status": 400, "code": "validation_error"}},
		{"Config", config},
		{"NotificationPrefs", prefs},
		{"Profile", profile},
		{"PublicProfile", publicProfile},
		{"Group", group},
		{"GroupMember", membership},
		{"GroupWithMemberships", groupWithMemberships},
		{"ExpensePayer", payer},
		{"ExpenseSplit", split},
		{"Expense", expense},
		{"Settlement", settlement},
		{"Comment", comment},
		{"Activity", activity},
		{"Device", map[string]any{
			"id": testUUIDv7, "user_id": testUUIDv7, "platform": "android",
			"push_token": "push-token", "created_at": ts, "updated_at": ts,
		}},
		{"DeletedEntity", map[string]any{"id": testUUIDv7, "deleted": true, "version": 2}},
		{"InvitePreview", map[string]any{
			"group_id": testUUIDv7Alt, "group_name": "Trip", "inviter": publicProfile,
			"members": []any{publicProfile}, "member_count": 2, "currency": "EUR",
		}},
		{"InviteListResponse", map[string]any{"invites": []any{inviteItem}}},
		{"InviteCreateResponse", map[string]any{
			"id": testUUIDv7, "token": "token-value", "url": "https://teilo.example.com/join/token-value",
			"expires_at": ts, "max_uses": 10, "uses": 0,
		}},
		{"InviteAcceptResponse", map[string]any{"group_id": testUUIDv7Alt, "membership": membership}},
		{"SyncChange", change},
		{"SyncPullResponse", map[string]any{"cursor": 1, "has_more": false, "changes": []any{change}}},
		{"BootstrapResponse", map[string]any{
			"cursor": 1, "me": profile, "groups": []any{groupWithMemberships},
			"profiles": []any{publicProfile}, "expenses": []any{expense},
			"settlements": []any{settlement}, "comments": []any{comment},
			"activity": []any{activity},
		}},
		{"SnapshotResponse", map[string]any{
			"cursor": 1, "group": groupWithMemberships, "profiles": []any{publicProfile},
			"expenses": []any{expense}, "settlements": []any{settlement},
			"comments": []any{comment}, "activity": []any{activity},
		}},
		{"ActivityListResponse", map[string]any{"items": []any{activity}, "next_before": nil}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			ref := spec.Components.Schemas[tc.name]
			if ref == nil || ref.Value == nil {
				t.Fatalf("missing schema %s", tc.name)
			}
			if err := ref.Value.VisitJSON(tc.instance, openapi3.EnableJSONSchema2020()); err != nil {
				t.Fatalf("%s instance failed schema validation: %v", tc.name, err)
			}
		})
	}

	// GroupWithMemberships must still reject unknown fields and missing memberships.
	ref := spec.Components.Schemas["GroupWithMemberships"]
	if err := ref.Value.VisitJSON(map[string]any{"id": testUUIDv7Alt}, openapi3.EnableJSONSchema2020()); err == nil {
		t.Fatal("GroupWithMemberships accepted missing required fields")
	}
	badGroup := make(map[string]any, len(groupWithMemberships)+1)
	for k, v := range groupWithMemberships {
		badGroup[k] = v
	}
	badGroup["unexpected"] = true
	if err := ref.Value.VisitJSON(badGroup, openapi3.EnableJSONSchema2020()); err == nil {
		t.Fatal("GroupWithMemberships accepted an unknown field")
	}
}

func TestPublicEndpointsDocsAndAssociationFiles(t *testing.T) {
	cfg := testConfig()
	api := newTestAPI(t, cfg, nil, Hooks{})
	handler := api.srv.Handler()

	// GET /healthz
	rec := doRequest(t, handler, http.MethodGet, "/healthz", "", nil)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
		t.Fatalf("healthz = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
	}
	var health map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &health); err != nil || health["status"] != "ok" || len(health) != 1 {
		t.Fatalf("healthz body = %s (err %v), want {\"status\":\"ok\"}", rec.Body.String(), err)
	}

	// GET /readyz with no database fails closed as 503 problem+json.
	rec = doRequest(t, handler, http.MethodGet, "/readyz", "", nil)
	assertProblem(t, rec, http.StatusServiceUnavailable, "service_unavailable")

	// GET /v1/config public and exact shape.
	rec = doRequest(t, handler, http.MethodGet, "/v1/config", "", nil)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
		t.Fatalf("config = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
	}
	var cfgBody map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &cfgBody); err != nil {
		t.Fatalf("decode config: %v", err)
	}
	if len(cfgBody) != 3 || cfgBody["api_version"] != "v1" {
		t.Fatalf("config top-level = %v, want api_version/v1 auth limits", cfgBody)
	}
	authMap, ok := cfgBody["auth"].(map[string]any)
	if !ok || len(authMap) != 3 || authMap["provider"] != "supabase" || authMap["url"] != cfg.SupabaseURL || authMap["publishable_key"] != cfg.SupabasePublishableKey {
		t.Fatalf("config auth = %v", cfgBody["auth"])
	}
	limitsMap, ok := cfgBody["limits"].(map[string]any)
	if !ok || len(limitsMap) != 9 {
		t.Fatalf("config limits = %v, want 9 limit keys", cfgBody["limits"])
	}
	expectedLimits := map[string]float64{
		"max_group_members": 64, "max_name_length": 80, "max_description_length": 200,
		"max_notes_length": 2000, "max_comment_length": 2000, "max_settlement_note_length": 200,
		"max_expense_amount_minor": 999999999999, "invite_default_expiry_days": 7, "invite_max_uses": 10,
	}
	for key, want := range expectedLimits {
		if got, ok := limitsMap[key].(float64); !ok || got != want {
			t.Errorf("limits.%s = %v, want %v", key, limitsMap[key], want)
		}
	}

	// GET /metrics Prometheus text with a RED series after healthz.
	rec = doRequest(t, handler, http.MethodGet, "/metrics", "", nil)
	if rec.Code != http.StatusOK || !strings.HasPrefix(rec.Header().Get("Content-Type"), "text/plain") {
		t.Fatalf("metrics = %d ct=%q", rec.Code, rec.Header().Get("Content-Type"))
	}
	metricsBody := rec.Body.String()
	if !strings.Contains(metricsBody, "teilo_http_requests_total") || !strings.Contains(metricsBody, `route="/healthz"`) {
		t.Fatalf("metrics body missing RED series: %s", metricsBody)
	}

	// GET /api/openapi.yaml public embedded spec.
	rec = doRequest(t, handler, http.MethodGet, "/api/openapi.yaml", "", nil)
	if rec.Code != http.StatusOK || !strings.HasPrefix(rec.Header().Get("Content-Type"), "application/yaml") {
		t.Fatalf("openapi spec = %d ct=%q", rec.Code, rec.Header().Get("Content-Type"))
	}
	specBody := rec.Body.String()
	if !strings.Contains(specBody, "openapi: 3.1.0") {
		t.Fatalf("embedded spec is not YAML OpenAPI 3.1: %s", specBody[:min(len(specBody), 200)])
	}
	loaded, err := openapi3.NewLoader().LoadFromData([]byte(specBody))
	if err != nil || loaded.Paths.Find("/v1/me") == nil {
		t.Fatalf("served spec failed to parse: %v", err)
	}

	// GET /docs public static HTML listing endpoints without external assets.
	rec = doRequest(t, handler, http.MethodGet, "/docs", "", nil)
	if rec.Code != http.StatusOK || !strings.HasPrefix(rec.Header().Get("Content-Type"), "text/html") {
		t.Fatalf("docs = %d ct=%q", rec.Code, rec.Header().Get("Content-Type"))
	}
	docsBody := rec.Body.String()
	for path := range expectedOperations {
		if !strings.Contains(docsBody, path) {
			t.Errorf("/docs missing endpoint path %s", path)
		}
	}
	for _, forbidden := range []string{"http://", "https://", "<script", `src="`, `href="//`} {
		if strings.Contains(docsBody, forbidden) {
			t.Errorf("/docs contains external asset or script fragment %q", forbidden)
		}
	}

	// Public config and docs ignore an invalid bearer token.
	rec = doRequest(t, handler, http.MethodGet, "/v1/config", "", map[string]string{"Authorization": "Bearer bogus"})
	if rec.Code != http.StatusOK {
		t.Fatalf("public config with bogus bearer = %d, want 200", rec.Code)
	}
	rec = doRequest(t, handler, http.MethodGet, "/docs", "", map[string]string{"Authorization": "Bearer bogus"})
	if rec.Code != http.StatusOK {
		t.Fatalf("public docs with bogus bearer = %d, want 200", rec.Code)
	}

	// Well-known files are public and 404 without configured association values.
	rec = doRequest(t, handler, http.MethodGet, "/.well-known/apple-app-site-association", "", nil)
	assertProblem(t, rec, http.StatusNotFound, "not_found")
	rec = doRequest(t, handler, http.MethodGet, "/.well-known/assetlinks.json", "", nil)
	assertProblem(t, rec, http.StatusNotFound, "not_found")

	configuredCfg := cfg
	configuredCfg.IOSTeamID = "TEAM123456"
	configuredCfg.IOSBundleID = "app.teilo.example"
	configuredCfg.AndroidPackageName = "app.teilo.example"
	configuredCfg.AndroidSHA256CertFingerprint = strings.Repeat("AB", 32)
	configuredAPI := newTestAPI(t, configuredCfg, nil, Hooks{})
	configuredHandler := configuredAPI.srv.Handler()
	rec = doRequest(t, configuredHandler, http.MethodGet, "/.well-known/apple-app-site-association", "", nil)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
		t.Fatalf("apple association = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
	}
	var appleDoc map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &appleDoc); err != nil {
		t.Fatalf("decode apple association: %v", err)
	}
	appleJSON := rec.Body.String()
	if !strings.Contains(appleJSON, `"TEAM123456.app.teilo.example"`) || !strings.Contains(appleJSON, `"/join/*"`) || !strings.Contains(appleJSON, `"/invite/*"`) {
		t.Fatalf("apple association body = %s", appleJSON)
	}
	rec = doRequest(t, configuredHandler, http.MethodGet, "/.well-known/assetlinks.json", "", nil)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
		t.Fatalf("assetlinks = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
	}
	var links []map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &links); err != nil || len(links) != 1 {
		t.Fatalf("decode assetlinks: %v %s", err, rec.Body.String())
	}
	linkJSON := rec.Body.String()
	if !strings.Contains(linkJSON, `"android_app"`) || !strings.Contains(linkJSON, `"app.teilo.example"`) || !strings.Contains(linkJSON, strings.Repeat("AB", 32)) {
		t.Fatalf("assetlinks body = %s", linkJSON)
	}
}

func TestReadyzWithDatabase(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/readyz", "", nil)
	if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "application/json" {
		t.Fatalf("readyz = %d ct=%q body=%s", rec.Code, rec.Header().Get("Content-Type"), rec.Body.String())
	}
	var body map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil || body["status"] != "ready" || len(body) != 1 {
		t.Fatalf("readyz body = %s, want {\"status\":\"ready\"}", rec.Body.String())
	}
}

func TestAuthAndIdempotencyHeaders(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	handler := api.srv.Handler()

	// Missing/invalid bearer on /v1/me.
	for _, headers := range []map[string]string{
		nil,
		{"Authorization": "Bearer wrong-token"},
		{"Authorization": "Basic abc"},
		{"Authorization": "Bearer"},
	} {
		rec := doRequest(t, handler, http.MethodGet, "/v1/me", "", headers)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
		assertNoSecrets(t, "unauthorized body", rec.Body.String(), testBearer, testAuthSecret)
	}
	// Valid bearer reaches an authenticated handler.
	rec := doRequest(t, handler, http.MethodGet, "/v1/me", "", authHeaders(""))
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")

	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec: %v", err)
	}
	// Every mutation operation rejects missing, malformed and non-v7 keys with
	// a problem+json validation_error before body validation or handler code.
	for path, pathItem := range spec.Paths.Map() {
		for method := range pathItem.Operations() {
			if method != http.MethodPost && method != http.MethodPut && method != http.MethodPatch && method != http.MethodDelete {
				continue
			}
			target := concretePath(path)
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
				rec := doRequest(t, handler, method, target, "", headers)
				assertProblem(t, rec, http.StatusBadRequest, "validation_error")
				assertNoSecrets(t, method+" "+path+" idempotency body", rec.Body.String(), "not-a-uuid-secret-value", testBearer)
			}
		}
	}

	// A valid UUIDv7 key passes the idempotency check and reaches the handler;
	// with no database pool configured the mutation fails closed as internal.
	rec = doRequest(t, handler, http.MethodDelete, "/v1/comments/"+testUUIDv7+"?base_version=1", "", authHeaders(testUUIDv7Alt))
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
}

func concretePath(path string) string {
	for {
		start := strings.IndexByte(path, '{')
		if start == -1 {
			return path
		}
		end := strings.IndexByte(path[start:], '}')
		if end == -1 {
			return path
		}
		path = path[:start] + testUUIDv7 + path[start+end+1:]
	}
}

func TestValidationErrorsReturnProblem(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	handler := api.srv.Handler()
	prefs := `{"expense_added":true,"expense_updated":true,"expense_deleted":true,"settlement_recorded":true,"comment_added":true,"member_joined":true}`
	cases := []struct {
		name   string
		method string
		path   string
		body   string
		secret string
	}{
		{
			name:   "invalid json",
			method: http.MethodPost,
			path:   "/v1/groups",
			body:   `{"id":`,
		},
		{
			name:   "unknown field",
			method: http.MethodPost,
			path:   "/v1/groups",
			body:   `{"id":"` + testUUIDv7 + `","name":"Trip","currency":"EUR","icon":"","color":0,"simplify_debts":true,"extra":"alice@example.com"}`,
			secret: "alice@example.com",
		},
		{
			name:   "bad enum icon",
			method: http.MethodPost,
			path:   "/v1/groups",
			body:   `{"id":"` + testUUIDv7 + `","name":"Trip","currency":"EUR","icon":"rocket","color":0,"simplify_debts":true}`,
			secret: "rocket",
		},
		{
			name:   "bounds color",
			method: http.MethodPost,
			path:   "/v1/groups",
			body:   `{"id":"` + testUUIDv7 + `","name":"Trip","currency":"EUR","icon":"","color":99,"simplify_debts":true}`,
			secret: "99",
		},
		{
			name:   "bad platform enum",
			method: http.MethodPut,
			path:   "/v1/devices/" + testUUIDv7,
			body:   `{"platform":"windows","push_token":"push-token-secret"}`,
			secret: "push-token-secret",
		},
		{
			name:   "base_version bounds",
			method: http.MethodPatch,
			path:   "/v1/me",
			body:   `{"display_name":"Alice","avatar_color":0,"locale":"en","notification_prefs":` + prefs + `,"base_version":0}`,
			secret: "Alice",
		},
		{
			name:   "missing required expense fields",
			method: http.MethodPost,
			path:   "/v1/expenses",
			body:   `{"description":"Dinner at Time Out Market","amount_minor":4500}`,
			secret: "Dinner at Time Out Market",
		},
		{
			name:   "query base_version bounds",
			method: http.MethodDelete,
			path:   "/v1/expenses/" + testUUIDv7 + "?base_version=0",
			secret: "base_version=0",
		},
		{
			name:   "invalid create expense enum",
			method: http.MethodPost,
			path:   "/v1/expenses",
			body:   `{"id":"` + testUUIDv7 + `","group_id":"` + testUUIDv7Alt + `","description":"Dinner at Time Out Market","amount_minor":4500,"category":"bogus","expense_date":"2026-12-19","split_mode":"equal","payers":[{"user_id":"` + testUUIDv7Alt + `","amount_minor":4500}],"splits":[{"user_id":"` + testUUIDv7Alt + `","amount_minor":4500}]}`,
			secret: "bogus",
		},
	}
	allowedProblemKeys := map[string]bool{
		"type": true, "title": true, "status": true, "code": true, "detail": true,
		"errors": true, "actor_id": true, "current_version": true, "current_deleted": true,
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			rec := doRequest(t, handler, tc.method, tc.path, tc.body, authHeaders(testUUIDv7Alt))
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, tc.name+" problem body", rec.Body.String(), tc.secret, testBearer, testAuthSecret, "Dinner at Time Out Market", "4500")
			var raw map[string]any
			if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
				t.Fatalf("decode problem map: %v", err)
			}
			for key := range raw {
				if !allowedProblemKeys[key] {
					t.Errorf("problem contains unexpected key %q: %s", key, rec.Body.String())
				}
			}
			if _, ok := raw["current"]; ok {
				t.Fatalf("problem contains forbidden current entity: %s", rec.Body.String())
			}
		})
	}
}

func TestUnknownRouteAndOversizedBody(t *testing.T) {
	api := newTestAPI(t, testConfig(), nil, Hooks{})
	handler := api.srv.Handler()

	rec := doRequest(t, handler, http.MethodGet, "/does-not-exist", "", nil)
	assertProblem(t, rec, http.StatusNotFound, "not_found")

	rec = doRequest(t, handler, http.MethodGet, "/v1/does-not-exist", "", authHeaders(""))
	assertProblem(t, rec, http.StatusNotFound, "not_found")

	// Oversized body > 1 MiB returns 413 payload_too_large and is never logged.
	marker := strings.Repeat("Z", 1<<20+32)
	bigBody := `{"name":"` + marker + `"}`
	rec = doRequest(t, handler, http.MethodPost, "/v1/groups", bigBody, authHeaders(testUUIDv7Alt))
	assertProblem(t, rec, http.StatusRequestEntityTooLarge, "payload_too_large")
	assertNoSecrets(t, "oversized response", rec.Body.String(), marker[:64])
	assertNoSecrets(t, "oversized access log", api.logs.String(), marker[:64])
}

func TestOpenAPIGeneratedDrift(t *testing.T) {
	// Full byte-for-byte drift check in CI:
	//   make api-generate && git diff --exit-code
	generated, err := os.ReadFile("openapi.gen.go")
	if err != nil {
		t.Fatalf("read openapi.gen.go: %v", err)
	}
	if !strings.Contains(string(generated), "Code generated by github.com/oapi-codegen/oapi-codegen/v2 version v2.9.0 DO NOT EDIT.") {
		t.Fatal("openapi.gen.go does not carry the pinned oapi-codegen v2.9.0 generated header")
	}
	makefile, err := os.ReadFile("../../../Makefile")
	if err != nil {
		t.Fatalf("read Makefile: %v", err)
	}
	if !strings.Contains(string(makefile), "github.com/oapi-codegen/oapi-codegen/v2/cmd/oapi-codegen@v2.9.0 -config api/oapi-codegen.yaml api/openapi.yaml") {
		t.Fatal("Makefile api-generate target is not pinned to oapi-codegen v2.9.0 with the config")
	}
	configBytes, err := os.ReadFile("../../../api/oapi-codegen.yaml")
	if err != nil {
		t.Fatalf("read api/oapi-codegen.yaml: %v", err)
	}
	for _, want := range []string{"package: httpapi", "output: server/internal/httpapi/openapi.gen.go", "std-http-server: true", "strict-server: true", "models: true", "embedded-spec: true"} {
		if !strings.Contains(string(configBytes), want) {
			t.Errorf("api/oapi-codegen.yaml missing %q", want)
		}
	}

	source, err := openapi3.NewLoader().LoadFromFile("../../../api/openapi.yaml")
	if err != nil {
		t.Fatalf("load source api/openapi.yaml: %v", err)
	}
	embedded, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec: %v", err)
	}
	if source.OpenAPI != embedded.OpenAPI {
		t.Fatalf("source OpenAPI %q != embedded %q", source.OpenAPI, embedded.OpenAPI)
	}
	if !equalStringSlices(mapKeys(source.Paths.Map()), mapKeys(embedded.Paths.Map())) {
		t.Fatalf("source paths != embedded paths\nsource: %v\nembedded: %v", mapKeys(source.Paths.Map()), mapKeys(embedded.Paths.Map()))
	}
	for path, srcItem := range source.Paths.Map() {
		embItem := embedded.Paths.Find(path)
		if embItem == nil {
			t.Fatalf("embedded spec missing path %s", path)
		}
		srcOps := srcItem.Operations()
		embOps := embItem.Operations()
		if !equalStringSlices(mapKeys(srcOps), mapKeys(embOps)) {
			t.Fatalf("methods for %s differ", path)
		}
		for method, op := range srcOps {
			wantID := op.OperationID
			if len(wantID) > 0 {
				wantID = strings.ToUpper(wantID[:1]) + wantID[1:]
			}
			if embOps[method] == nil || embOps[method].OperationID != wantID {
				t.Fatalf("operationId mismatch at %s %s: got %+v want %q", method, path, embOps[method], wantID)
			}
		}
	}
	if !equalStringSlices(mapKeys(source.Components.Schemas), mapKeys(embedded.Components.Schemas)) {
		t.Fatal("source component schemas differ from embedded spec")
	}
	if !equalStringSlices(mapKeys(source.Components.Responses), mapKeys(embedded.Components.Responses)) {
		t.Fatal("source component responses differ from embedded spec")
	}
	if !equalStringSlices(mapKeys(source.Components.Parameters), mapKeys(embedded.Components.Parameters)) {
		t.Fatal("source component parameters differ from embedded spec")
	}
}

func TestConversionHelpersEdgeCases(t *testing.T) {
	change := toAPISyncChange(syncpkg.Change{
		Seq: 1, Type: "expense", ID: uuid.MustParse(testUUIDv7),
		GroupID: uuid.MustParse(testUUIDv7Alt), Op: "upsert", Version: 1,
	})
	if change.Data == nil {
		t.Fatal("nil sync data did not become empty map")
	}

	activityWithPayload := func(payload string) activity.Activity {
		return activity.Activity{
			ID: uuid.MustParse(testUUIDv7), GroupID: uuid.MustParse(testUUIDv7Alt),
			Type: "group_created", ActorID: uuid.MustParse(testUUIDv7),
			Payload: json.RawMessage(payload),
		}
	}
	syncActivityWithPayload := func(payload string) syncpkg.Activity {
		return syncpkg.Activity{
			ID: uuid.MustParse(testUUIDv7), GroupID: uuid.MustParse(testUUIDv7Alt),
			Type: "group_created", ActorID: uuid.MustParse(testUUIDv7),
			Payload: json.RawMessage(payload),
		}
	}
	_, err := toAPIActivity(activityWithPayload("{invalid"))
	assertTypedError(t, err, http.StatusInternalServerError, "internal_error")
	if item, err := toAPIActivity(activityWithPayload("")); err != nil || item.Payload == nil {
		t.Fatalf("toAPIActivity(empty) = %v, %v; want empty map", item, err)
	}
	if item, err := toAPIActivity(activityWithPayload("null")); err != nil || item.Payload == nil {
		t.Fatalf("toAPIActivity(null) = %v, %v; want empty map", item, err)
	}

	if _, err := toAPIActivityFromSync(syncActivityWithPayload("{invalid")); err == nil {
		t.Fatal("toAPIActivityFromSync(invalid) error = nil, want error")
	}
	if item, err := toAPIActivityFromSync(syncActivityWithPayload("null")); err != nil || item.Payload == nil {
		t.Fatalf("toAPIActivityFromSync(null) = %v, %v; want empty map", item, err)
	}
	badActivity := syncActivityWithPayload("{invalid")
	if _, err := toAPIBootstrapResponseFromSync(syncpkg.BootstrapResponse{Activity: []syncpkg.Activity{badActivity}}); err == nil {
		t.Fatal("toAPIBootstrapResponseFromSync(invalid activity) error = nil")
	}
	if _, err := toAPISnapshotResponseFromSync(syncpkg.SnapshotResponse{Activity: []syncpkg.Activity{badActivity}}); err == nil {
		t.Fatal("toAPISnapshotResponseFromSync(invalid activity) error = nil")
	}

	inputValue := int64(500)
	expense := toAPIExpenseFromSync(syncpkg.Expense{
		ExpenseDate: "invalid-date",
		Splits: []syncpkg.ExpenseSplit{{
			UserID: uuid.MustParse(testUUIDv7), AmountMinor: 100, InputValue: &inputValue,
		}},
	})
	if !expense.ExpenseDate.IsZero() {
		t.Fatal("invalid expense date did not map to zero date")
	}
	if len(expense.Splits) != 1 || expense.Splits[0].InputValue == nil || *expense.Splits[0].InputValue != 500 {
		t.Fatalf("expense splits = %+v", expense.Splits)
	}
	settlement := toAPISettlementFromSync(syncpkg.Settlement{SettlementDate: "not-a-date"})
	if !settlement.SettlementDate.IsZero() {
		t.Fatal("invalid settlement date did not map to zero date")
	}
	apiExpense := toAPIExpense(expenses.Expense{ExpenseDate: "invalid-date"})
	if !apiExpense.ExpenseDate.IsZero() {
		t.Fatal("toAPIExpense invalid date did not map to zero date")
	}
	apiSettlement := toAPISettlement(settlements.Settlement{SettlementDate: "invalid-date"})
	if !apiSettlement.SettlementDate.IsZero() {
		t.Fatal("toAPISettlement invalid date did not map to zero date")
	}
}
