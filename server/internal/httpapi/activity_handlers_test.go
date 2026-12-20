package httpapi

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

func activityHTTPID(n int) uuid.UUID {
	return uuid.MustParse(fmt.Sprintf("0190f5e0-7a3b-7c4d-8e5f-%012x", n))
}

func insertHTTPActivity(t *testing.T, pool *pgxpool.Pool, id, groupID uuid.UUID, typ string, actorID uuid.UUID, expenseID *uuid.UUID, payload any, createdAt time.Time) {
	t.Helper()
	data, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal activity payload: %v", err)
	}
	var exp any
	if expenseID != nil {
		exp = *expenseID
	}
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO activity (id, group_id, type, actor_id, expense_id, payload, created_at)
		VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7)`,
		id, groupID, typ, actorID, exp, string(data), createdAt); err != nil {
		t.Fatalf("insert activity fixture: %v", err)
	}
}

func decodeActivityList(t *testing.T, rec *httptest.ResponseRecorder) ActivityListResponse {
	t.Helper()
	var page ActivityListResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &page); err != nil {
		t.Fatalf("decode activity list: %v; body=%s", err, rec.Body.String())
	}
	return page
}

func assertActivityResponseSchema(t *testing.T, rec *httptest.ResponseRecorder) {
	t.Helper()
	spec, err := GetSpec()
	if err != nil {
		t.Fatalf("GetSpec: %v", err)
	}
	var instance any
	if err := json.Unmarshal(rec.Body.Bytes(), &instance); err != nil {
		t.Fatalf("decode activity response: %v; body=%s", err, rec.Body.String())
	}
	ref := spec.Components.Schemas["ActivityListResponse"]
	if ref == nil || ref.Value == nil {
		t.Fatal("missing ActivityListResponse schema")
	}
	if err := ref.Value.VisitJSON(instance, openapi3.EnableJSONSchema2020()); err != nil {
		t.Fatalf("activity response does not match OpenAPI ActivityListResponse: %v; body=%s", err, rec.Body.String())
	}
}

func assertObjectKeys(t *testing.T, label string, raw map[string]any, want ...string) {
	t.Helper()
	if len(raw) != len(want) {
		t.Fatalf("%s keys = %d (%v), want %d (%v)", label, len(raw), raw, len(want), want)
	}
	for _, key := range want {
		if _, ok := raw[key]; !ok {
			t.Fatalf("%s missing key %q in %v", label, key, raw)
		}
	}
}

func activityIDStrings(page ActivityListResponse) []string {
	out := make([]string, 0, len(page.Items))
	for _, item := range page.Items {
		out = append(out, item.Id.String())
	}
	return out
}

func assertActivityPageIDs(t *testing.T, page ActivityListResponse, want ...string) {
	t.Helper()
	got := activityIDStrings(page)
	if len(got) != len(want) {
		t.Fatalf("activity ids = %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("activity[%d] = %s, want %s (all=%v)", i, got[i], want[i], got)
		}
	}
}

func TestActivityEndpointFiltersPaginationShapeAndErrors(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	g1 := idgen.NewUUIDv7()
	g2 := idgen.NewUUIDv7()
	gLeft := idgen.NewUUIDv7()
	gHidden := idgen.NewUUIDv7()
	gDeleted := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, g1, alice, "Secret Activity Group One", false)
	insertHTTPMembership(t, pool, g1, alice, "owner", false)
	insertHTTPMembership(t, pool, g1, bob, "member", false)
	insertHTTPGroup(t, pool, g2, alice, "Secret Activity Group Two", false)
	insertHTTPMembership(t, pool, g2, alice, "owner", false)
	insertHTTPGroup(t, pool, gLeft, alice, "Secret Activity Left Group", false)
	insertHTTPMembership(t, pool, gLeft, alice, "owner", true)
	insertHTTPGroup(t, pool, gHidden, bob, "Hidden Activity Group", false)
	insertHTTPMembership(t, pool, gHidden, bob, "owner", false)
	insertHTTPGroup(t, pool, gDeleted, alice, "Secret Activity Deleted Group", true)
	insertHTTPMembership(t, pool, gDeleted, alice, "owner", false)

	e1 := idgen.NewUUIDv7()
	e2 := idgen.NewUUIDv7()
	eHidden := idgen.NewUUIDv7()
	eLeft := idgen.NewUUIDv7()
	eDeleted := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, e1, g1, alice, false)
	insertHTTPExpense(t, pool, e2, g1, alice, false)
	insertHTTPExpense(t, pool, eHidden, gHidden, bob, false)
	insertHTTPExpense(t, pool, eLeft, gLeft, alice, false)
	insertHTTPExpense(t, pool, eDeleted, gDeleted, alice, false)

	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	a1 := activityHTTPID(1)
	a2 := activityHTTPID(2)
	a3 := activityHTTPID(3)
	a4 := activityHTTPID(4)
	a5 := activityHTTPID(5)
	aHidden := activityHTTPID(6)
	aLeft := activityHTTPID(7)
	aDeleted := activityHTTPID(8)

	expensePayload1 := map[string]any{
		"description":  "Secret Activity Expense",
		"amount_minor": 987654321,
		"currency":     "EUR",
		"split_mode":   "equal",
	}
	insertHTTPActivity(t, pool, a1, g1, "group_created", alice, nil,
		map[string]any{"name": "Secret Activity Group One", "currency": "EUR"}, base.Add(time.Second))
	// a2 and a3 intentionally share created_at so id DESC breaks the tie.
	insertHTTPActivity(t, pool, a2, g1, "expense_added", alice, &e1, expensePayload1, base.Add(2*time.Second))
	insertHTTPActivity(t, pool, a3, g1, "expense_updated", alice, &e1, expensePayload1, base.Add(2*time.Second))
	insertHTTPActivity(t, pool, a4, g1, "expense_added", alice, &e2, map[string]any{
		"description": "Secret Taxi Expense", "amount_minor": 13579, "currency": "EUR", "split_mode": "equal",
	}, base.Add(4*time.Second))
	insertHTTPActivity(t, pool, a5, g2, "group_created", alice, nil,
		map[string]any{"name": "Secret Activity Group Two", "currency": "EUR"}, base.Add(5*time.Second))
	insertHTTPActivity(t, pool, aHidden, gHidden, "comment_added", bob, &eHidden,
		map[string]any{"expense_id": eHidden.String(), "body": "Hidden Activity Body"}, base.Add(6*time.Second))
	insertHTTPActivity(t, pool, aLeft, gLeft, "group_created", alice, nil,
		map[string]any{"name": "Secret Activity Left Group", "currency": "EUR"}, base.Add(7*time.Second))
	insertHTTPActivity(t, pool, aDeleted, gDeleted, "group_created", alice, nil,
		map[string]any{"name": "Secret Activity Deleted Group", "currency": "EUR"}, base.Add(8*time.Second))

	get := func(target string) *httptest.ResponseRecorder {
		t.Helper()
		return doRequest(t, handler, http.MethodGet, target, "", authHeaders(""))
	}

	t.Run("unauthenticated request is 401", func(t *testing.T) {
		for _, headers := range []map[string]string{nil, {"Authorization": "Bearer wrong-token"}} {
			rec := doRequest(t, handler, http.MethodGet, "/v1/activity", "", headers)
			assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
			assertNoSecrets(t, "unauthorized activity problem", rec.Body.String(), testBearer)
		}
	})

	t.Run("unfiltered list shape order and timestamps", func(t *testing.T) {
		rec := get("/v1/activity")
		if rec.Code != http.StatusOK {
			t.Fatalf("GET /v1/activity status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
			t.Fatalf("Content-Type = %q, want application/json", ct)
		}
		assertActivityResponseSchema(t, rec)

		var raw map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
			t.Fatalf("decode raw response: %v", err)
		}
		assertObjectKeys(t, "list response", raw, "items", "next_before")
		if raw["next_before"] != nil {
			t.Fatalf("next_before = %v, want null", raw["next_before"])
		}
		rawItems, ok := raw["items"].([]any)
		if !ok {
			t.Fatalf("items is %T, want array", raw["items"])
		}
		for i, itemAny := range rawItems {
			item, ok := itemAny.(map[string]any)
			if !ok {
				t.Fatalf("item[%d] is %T, want object", i, itemAny)
			}
			assertObjectKeys(t, "activity item", item,
				"id", "group_id", "type", "actor_id", "expense_id", "settlement_id", "comment_id", "payload", "created_at")
			createdAt, ok := item["created_at"].(string)
			if !ok || !strings.HasSuffix(createdAt, "Z") {
				t.Fatalf("item[%d] created_at = %v, want UTC RFC3339 ending Z", i, item["created_at"])
			}
			if _, err := time.Parse(time.RFC3339Nano, createdAt); err != nil {
				t.Fatalf("item[%d] created_at is not RFC3339: %v", i, err)
			}
		}

		page := decodeActivityList(t, rec)
		assertActivityPageIDs(t, page, a5.String(), a4.String(), a3.String(), a2.String(), a1.String())
		if page.NextBefore != nil {
			t.Fatalf("NextBefore = %s, want nil", *page.NextBefore)
		}
		for i, item := range page.Items {
			if item.CreatedAt.IsZero() || item.CreatedAt.Location() != time.UTC {
				t.Fatalf("item[%d] CreatedAt not UTC: %v", i, item.CreatedAt)
			}
		}
		expenseItem := page.Items[3]
		if expenseItem.Id != a2 || expenseItem.GroupId != g1 || expenseItem.Type != ActivityType("expense_added") ||
			expenseItem.ActorId != alice || expenseItem.ExpenseId == nil || *expenseItem.ExpenseId != e1 ||
			expenseItem.SettlementId != nil || expenseItem.CommentId != nil {
			t.Fatalf("a2 item = %+v", expenseItem)
		}
		wantPayload := map[string]any{
			"description": "Secret Activity Expense", "amount_minor": float64(987654321),
			"currency": "EUR", "split_mode": "equal",
		}
		gotPayload, _ := json.Marshal(expenseItem.Payload)
		wantBytes, _ := json.Marshal(wantPayload)
		var gotVal, wantVal any
		_ = json.Unmarshal(gotPayload, &gotVal)
		_ = json.Unmarshal(wantBytes, &wantVal)
		if fmt.Sprint(gotVal) != fmt.Sprint(wantVal) {
			t.Fatalf("a2 payload = %s, want %s", gotPayload, wantBytes)
		}
	})

	t.Run("group and expense filters", func(t *testing.T) {
		cases := []struct {
			name string
			path string
			want []string
		}{
			{"group one", "/v1/activity?group_id=" + g1.String(), []string{a4.String(), a3.String(), a2.String(), a1.String()}},
			{"group two", "/v1/activity?group_id=" + g2.String(), []string{a5.String()}},
			{"expense one", "/v1/activity?expense_id=" + e1.String(), []string{a3.String(), a2.String()}},
			{"expense two", "/v1/activity?expense_id=" + e2.String(), []string{a4.String()}},
			{"group and expense", "/v1/activity?group_id=" + g1.String() + "&expense_id=" + e1.String(), []string{a3.String(), a2.String()}},
		}
		for _, tc := range cases {
			t.Run(tc.name, func(t *testing.T) {
				rec := get(tc.path)
				if rec.Code != http.StatusOK {
					t.Fatalf("status = %d, want 200; body=%s", rec.Code, rec.Body.String())
				}
				assertActivityResponseSchema(t, rec)
				assertActivityPageIDs(t, decodeActivityList(t, rec), tc.want...)
			})
		}
	})

	t.Run("inaccessible group and expense filters are 404 not_member", func(t *testing.T) {
		secrets := []string{"Hidden Activity Group", "Secret Activity Left Group", "Secret Activity Deleted Group",
			"Hidden Activity Body", "Secret Activity Expense", "bob@example.com", "Bob Secretname", testBearer}
		for name, target := range map[string]string{
			"left group":                        "/v1/activity?group_id=" + gLeft.String(),
			"hidden group":                      "/v1/activity?group_id=" + gHidden.String(),
			"deleted group":                     "/v1/activity?group_id=" + gDeleted.String(),
			"unknown group":                     "/v1/activity?group_id=" + idgen.NewUUIDv7().String(),
			"left expense":                      "/v1/activity?expense_id=" + eLeft.String(),
			"hidden expense":                    "/v1/activity?expense_id=" + eHidden.String(),
			"deleted expense":                   "/v1/activity?expense_id=" + eDeleted.String(),
			"unknown expense":                   "/v1/activity?expense_id=" + idgen.NewUUIDv7().String(),
			"mismatched group":                  "/v1/activity?group_id=" + g2.String() + "&expense_id=" + e1.String(),
			"hidden group with visible expense": "/v1/activity?group_id=" + gHidden.String() + "&expense_id=" + e1.String(),
			"visible group with hidden expense": "/v1/activity?group_id=" + g1.String() + "&expense_id=" + eHidden.String(),
		} {
			t.Run(name, func(t *testing.T) {
				rec := get(target)
				assertProblem(t, rec, http.StatusNotFound, "not_member")
				assertNoSecrets(t, "not_member problem", rec.Body.String(), secrets...)
			})
		}
	})

	t.Run("pagination walks without duplicates or gaps", func(t *testing.T) {
		wantAll := []string{a5.String(), a4.String(), a3.String(), a2.String(), a1.String()}
		var seen []string
		before := ""
		wantNext := []string{a4.String(), a2.String(), ""}
		pageSizes := []int{2, 2, 1}
		for i := 0; i < 3; i++ {
			target := "/v1/activity?limit=2"
			if before != "" {
				target += "&before=" + before
			}
			rec := get(target)
			if rec.Code != http.StatusOK {
				t.Fatalf("page %d status = %d, want 200; body=%s", i, rec.Code, rec.Body.String())
			}
			assertActivityResponseSchema(t, rec)
			page := decodeActivityList(t, rec)
			if len(page.Items) != pageSizes[i] {
				t.Fatalf("page %d items = %d, want %d", i, len(page.Items), pageSizes[i])
			}
			seen = append(seen, activityIDStrings(page)...)
			if wantNext[i] == "" {
				if page.NextBefore != nil {
					t.Fatalf("page %d next_before = %s, want nil", i, *page.NextBefore)
				}
				break
			}
			if page.NextBefore == nil || page.NextBefore.String() != wantNext[i] {
				t.Fatalf("page %d next_before = %v, want last returned id %s", i, page.NextBefore, wantNext[i])
			}
			// Cursor is the last returned item, never the limit+1 probe row.
			if page.NextBefore.String() != page.Items[len(page.Items)-1].Id.String() {
				t.Fatalf("page %d next_before %s != last returned %s", i, page.NextBefore, page.Items[len(page.Items)-1].Id)
			}
			before = page.NextBefore.String()
		}
		if strings.Join(seen, ",") != strings.Join(wantAll, ",") {
			t.Fatalf("paged ids = %v, want %v", seen, wantAll)
		}
	})

	t.Run("limit validation and bounds", func(t *testing.T) {
		for _, query := range []string{"limit=0", "limit=-1", "limit=201", "limit=1000", "limit=abc", "limit=1.5"} {
			rec := get("/v1/activity?" + query)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "limit problem", rec.Body.String(), "Secret Activity Expense", "Secret Activity Group One", testBearer)
		}
		for _, query := range []string{"limit=1", "limit=200"} {
			rec := get("/v1/activity?" + query)
			if rec.Code != http.StatusOK {
				t.Fatalf("%s status = %d, want 200; body=%s", query, rec.Code, rec.Body.String())
			}
			assertActivityResponseSchema(t, rec)
		}
	})

	t.Run("query parameter format validation", func(t *testing.T) {
		for _, query := range []string{
			"group_id=not-a-uuid-secret",
			"expense_id=not-a-uuid-secret",
			"before=not-a-uuid-secret",
		} {
			rec := get("/v1/activity?" + query)
			assertProblem(t, rec, http.StatusBadRequest, "validation_error")
			assertNoSecrets(t, "query format problem", rec.Body.String(), "not-a-uuid-secret", testBearer)
		}
	})

	t.Run("before cursor validation and visible-only lookup", func(t *testing.T) {
		v4 := "550e8400-e29b-41d4-a716-446655440000"
		for name, target := range map[string]string{
			"v4":             "/v1/activity?before=" + v4,
			"unknown v7":     "/v1/activity?before=" + idgen.NewUUIDv7().String(),
			"hidden cursor":  "/v1/activity?before=" + aHidden.String(),
			"left cursor":    "/v1/activity?before=" + aLeft.String(),
			"deleted cursor": "/v1/activity?before=" + aDeleted.String(),
		} {
			t.Run(name, func(t *testing.T) {
				rec := get(target)
				assertProblem(t, rec, http.StatusUnprocessableEntity, "validation_error")
				assertNoSecrets(t, "before problem", rec.Body.String(),
					"Hidden Activity Group", "Hidden Activity Body", "Secret Activity Left Group",
					"Secret Activity Deleted Group", v4, testBearer)
			})
		}

		for _, tc := range []struct {
			name   string
			before string
			want   []string
		}{
			{"before a3 tie break", a3.String(), []string{a2.String(), a1.String()}},
			{"before a2", a2.String(), []string{a1.String()}},
			{"before oldest", a1.String(), nil},
		} {
			t.Run(tc.name, func(t *testing.T) {
				rec := get("/v1/activity?group_id=" + g1.String() + "&before=" + tc.before)
				if rec.Code != http.StatusOK {
					t.Fatalf("status = %d, want 200; body=%s", rec.Code, rec.Body.String())
				}
				assertActivityResponseSchema(t, rec)
				page := decodeActivityList(t, rec)
				if len(tc.want) == 0 {
					if page.Items == nil || len(page.Items) != 0 {
						t.Fatalf("items = %#v, want empty array", page.Items)
					}
					var raw map[string]any
					if err := json.Unmarshal(rec.Body.Bytes(), &raw); err != nil {
						t.Fatalf("decode raw: %v", err)
					}
					items, ok := raw["items"].([]any)
					if !ok || len(items) != 0 {
						t.Fatalf("raw items = %#v, want []", raw["items"])
					}
				} else {
					assertActivityPageIDs(t, page, tc.want...)
				}
				if page.NextBefore != nil {
					t.Fatalf("NextBefore = %s, want nil", *page.NextBefore)
				}
			})
		}
	})
}

func TestActivityEndpointLogsSpansAndProblemsContainNoSecrets(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	handler := api.srv.Handler()
	exporter := api.enableSpanCapture(t)
	createSelfProfile(t, handler)
	alice := uuid.MustParse(testUUIDv7)
	bob := uuid.MustParse(testUUIDv7Alt)
	insertHTTPProfile(t, pool, bob, "bob@example.com", "Bob Secretname")

	groupID := idgen.NewUUIDv7()
	hiddenGroupID := idgen.NewUUIDv7()
	insertHTTPGroup(t, pool, groupID, alice, "Secret Activity Group One", false)
	insertHTTPMembership(t, pool, groupID, alice, "owner", false)
	insertHTTPGroup(t, pool, hiddenGroupID, bob, "Hidden Activity Group", false)
	insertHTTPMembership(t, pool, hiddenGroupID, bob, "owner", false)
	expenseID := idgen.NewUUIDv7()
	insertHTTPExpense(t, pool, expenseID, groupID, alice, false)
	insertHTTPActivity(t, pool, activityHTTPID(1), groupID, "comment_added", alice, &expenseID,
		map[string]any{"expense_id": expenseID.String(), "body": "Secret Activity Comment Body"},
		time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC))
	insertHTTPActivity(t, pool, activityHTTPID(2), hiddenGroupID, "expense_added", bob, nil,
		map[string]any{
			"description": "Hidden Activity Expense Secret", "amount_minor": 987654321,
			"currency": "EUR", "split_mode": "equal",
		},
		time.Date(2026, 12, 19, 10, 1, 0, 0, time.UTC))

	secrets := []string{
		"Secret Activity Group One", "Hidden Activity Group", "Secret Activity Comment Body",
		"Secret Activity Expense", "Hidden Activity Expense Secret", "Secret Lunch Expense",
		"987654321", "bob@example.com", "Bob Secretname", testBearer, "secret-query-token",
	}

	// Authorized response may contain activity payloads; Problems, logs and
	// spans must never contain them.
	rec := doRequest(t, handler, http.MethodGet, "/v1/activity?group_id="+groupID.String()+"&limit=1", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET activity status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/activity?group_id="+hiddenGroupID.String(), "", authHeaders(""))
	p := assertProblem(t, rec, http.StatusNotFound, "not_member")
	assertNoSecrets(t, "hidden group problem", rec.Body.String(), secrets...)
	if p.Detail != nil && strings.Contains(*p.Detail, "Hidden") {
		t.Fatalf("problem detail leaked resource data: %q", *p.Detail)
	}
	rec = doRequest(t, handler, http.MethodGet, "/v1/activity?before="+testUUIDv4, "", authHeaders(""))
	assertProblem(t, rec, http.StatusUnprocessableEntity, "validation_error")
	assertNoSecrets(t, "before problem", rec.Body.String(), append(secrets, testUUIDv4)...)
	rec = doRequest(t, handler, http.MethodGet, "/v1/activity?limit=201", "", authHeaders(""))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "limit problem", rec.Body.String(), secrets...)
	rec = doRequest(t, handler, http.MethodGet, "/v1/activity?group_id=secret-query-token", "", authHeaders(""))
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")
	assertNoSecrets(t, "query problem", rec.Body.String(), secrets...)
	rec = doRequest(t, handler, http.MethodGet, "/v1/activity", "", nil)
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
	assertNoSecrets(t, "unauthorized problem", rec.Body.String(), secrets...)

	logs := api.logs.String()
	assertNoSecrets(t, "activity request logs", logs, secrets...)
	if !strings.Contains(logs, `"route":"/v1/activity"`) {
		t.Errorf("access logs missing safe route template /v1/activity: %s", logs)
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
	assertNoSecrets(t, "activity spans", spanStr, secrets...)
	if !strings.Contains(spanStr, "GET /v1/activity") {
		t.Errorf("spans missing route-template name GET /v1/activity: %s", spanStr)
	}
}
