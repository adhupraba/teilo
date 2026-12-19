package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/settlements"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func assertTypedError(t *testing.T, err error, status int, code string) {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want %d %s", status, code)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error type = %T, want *apperr.Error", err)
	}
	if ae.Status != status || ae.Code != code {
		t.Fatalf("error = %d/%s, want %d/%s", ae.Status, ae.Code, status, code)
	}
}

func TestHandlersRequirePrincipalAndBody(t *testing.T) {
	srv := New(testConfig(), nil, Dependencies{})
	unauth := []struct {
		name string
		call func(context.Context) error
	}{
		{"GetMe", func(ctx context.Context) error { _, err := srv.GetMe(ctx, GetMeRequestObject{}); return err }},
		{"UpdateMe", func(ctx context.Context) error { _, err := srv.UpdateMe(ctx, UpdateMeRequestObject{}); return err }},
		{"DeleteMe", func(ctx context.Context) error { _, err := srv.DeleteMe(ctx, DeleteMeRequestObject{}); return err }},
		{"PutDevice", func(ctx context.Context) error { _, err := srv.PutDevice(ctx, PutDeviceRequestObject{}); return err }},
		{"DeleteDevice", func(ctx context.Context) error {
			_, err := srv.DeleteDevice(ctx, DeleteDeviceRequestObject{})
			return err
		}},
		{"CreateGroup", func(ctx context.Context) error {
			_, err := srv.CreateGroup(ctx, CreateGroupRequestObject{})
			return err
		}},
		{"UpdateGroup", func(ctx context.Context) error {
			_, err := srv.UpdateGroup(ctx, UpdateGroupRequestObject{})
			return err
		}},
		{"DeleteGroup", func(ctx context.Context) error {
			_, err := srv.DeleteGroup(ctx, DeleteGroupRequestObject{})
			return err
		}},
		{"CreateComment", func(ctx context.Context) error {
			_, err := srv.CreateComment(ctx, CreateCommentRequestObject{})
			return err
		}},
		{"UpdateComment", func(ctx context.Context) error {
			_, err := srv.UpdateComment(ctx, UpdateCommentRequestObject{})
			return err
		}},
		{"DeleteComment", func(ctx context.Context) error {
			_, err := srv.DeleteComment(ctx, DeleteCommentRequestObject{})
			return err
		}},
		{"CreateExpense", func(ctx context.Context) error {
			_, err := srv.CreateExpense(ctx, CreateExpenseRequestObject{})
			return err
		}},
		{"UpdateExpense", func(ctx context.Context) error {
			_, err := srv.UpdateExpense(ctx, UpdateExpenseRequestObject{})
			return err
		}},
		{"DeleteExpense", func(ctx context.Context) error {
			_, err := srv.DeleteExpense(ctx, DeleteExpenseRequestObject{})
			return err
		}},
		{"CreateSettlement", func(ctx context.Context) error {
			_, err := srv.CreateSettlement(ctx, CreateSettlementRequestObject{})
			return err
		}},
		{"UpdateSettlement", func(ctx context.Context) error {
			_, err := srv.UpdateSettlement(ctx, UpdateSettlementRequestObject{})
			return err
		}},
		{"DeleteSettlement", func(ctx context.Context) error {
			_, err := srv.DeleteSettlement(ctx, DeleteSettlementRequestObject{})
			return err
		}},
		{"AddGroupMember", func(ctx context.Context) error {
			_, err := srv.AddGroupMember(ctx, AddGroupMemberRequestObject{})
			return err
		}},
		{"UpdateMyMembership", func(ctx context.Context) error {
			_, err := srv.UpdateMyMembership(ctx, UpdateMyMembershipRequestObject{})
			return err
		}},
		{"RemoveGroupMember", func(ctx context.Context) error {
			_, err := srv.RemoveGroupMember(ctx, RemoveGroupMemberRequestObject{})
			return err
		}},
		{"ListInvites", func(ctx context.Context) error {
			_, err := srv.ListInvites(ctx, ListInvitesRequestObject{})
			return err
		}},
		{"CreateInvite", func(ctx context.Context) error {
			_, err := srv.CreateInvite(ctx, CreateInviteRequestObject{})
			return err
		}},
		{"RevokeInvite", func(ctx context.Context) error {
			_, err := srv.RevokeInvite(ctx, RevokeInviteRequestObject{})
			return err
		}},
		{"PreviewInvite", func(ctx context.Context) error {
			_, err := srv.PreviewInvite(ctx, PreviewInviteRequestObject{})
			return err
		}},
		{"AcceptInvite", func(ctx context.Context) error {
			_, err := srv.AcceptInvite(ctx, AcceptInviteRequestObject{})
			return err
		}},
		{"ListActivity", func(ctx context.Context) error {
			_, err := srv.ListActivity(ctx, ListActivityRequestObject{})
			return err
		}},
		{"PullSync", func(ctx context.Context) error { _, err := srv.PullSync(ctx, PullSyncRequestObject{}); return err }},
		{"BootstrapSync", func(ctx context.Context) error {
			_, err := srv.BootstrapSync(ctx, BootstrapSyncRequestObject{})
			return err
		}},
		{"WatchSync", func(ctx context.Context) error { _, err := srv.WatchSync(ctx, WatchSyncRequestObject{}); return err }},
		{"GetGroupSnapshot", func(ctx context.Context) error {
			_, err := srv.GetGroupSnapshot(ctx, GetGroupSnapshotRequestObject{})
			return err
		}},
	}
	for _, tc := range unauth {
		t.Run(tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(context.Background()), http.StatusUnauthorized, "unauthorized")
		})
	}

	authCtx := WithPrincipal(context.Background(), auth.Principal{UserID: uuid.MustParse(testUUIDv7)})
	deviceID := openapi_types.UUID(uuid.MustParse(testUUIDv7))
	bodyCases := []struct {
		name string
		call func(context.Context) error
	}{
		{"UpdateMe", func(ctx context.Context) error { _, err := srv.UpdateMe(ctx, UpdateMeRequestObject{}); return err }},
		{"PutDevice", func(ctx context.Context) error {
			_, err := srv.PutDevice(ctx, PutDeviceRequestObject{InstallationId: deviceID})
			return err
		}},
		{"CreateGroup", func(ctx context.Context) error {
			_, err := srv.CreateGroup(ctx, CreateGroupRequestObject{})
			return err
		}},
		{"UpdateGroup", func(ctx context.Context) error {
			_, err := srv.UpdateGroup(ctx, UpdateGroupRequestObject{})
			return err
		}},
		{"CreateComment", func(ctx context.Context) error {
			_, err := srv.CreateComment(ctx, CreateCommentRequestObject{})
			return err
		}},
		{"UpdateComment", func(ctx context.Context) error {
			_, err := srv.UpdateComment(ctx, UpdateCommentRequestObject{})
			return err
		}},
		{"CreateExpense", func(ctx context.Context) error {
			_, err := srv.CreateExpense(ctx, CreateExpenseRequestObject{})
			return err
		}},
		{"UpdateExpense", func(ctx context.Context) error {
			_, err := srv.UpdateExpense(ctx, UpdateExpenseRequestObject{})
			return err
		}},
		{"CreateSettlement", func(ctx context.Context) error {
			_, err := srv.CreateSettlement(ctx, CreateSettlementRequestObject{})
			return err
		}},
		{"UpdateSettlement", func(ctx context.Context) error {
			_, err := srv.UpdateSettlement(ctx, UpdateSettlementRequestObject{})
			return err
		}},
		{"AddGroupMember", func(ctx context.Context) error {
			_, err := srv.AddGroupMember(ctx, AddGroupMemberRequestObject{})
			return err
		}},
		{"UpdateMyMembership", func(ctx context.Context) error {
			_, err := srv.UpdateMyMembership(ctx, UpdateMyMembershipRequestObject{})
			return err
		}},
	}
	for _, tc := range bodyCases {
		t.Run("body-"+tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(authCtx), http.StatusBadRequest, "validation_error")
		})
	}

	invalidID := openapi_types.UUID(uuid.Nil)
	assertTypedError(t, func() error {
		_, err := srv.PutDevice(authCtx, PutDeviceRequestObject{InstallationId: invalidID})
		return err
	}(), http.StatusBadRequest, "validation_error")
	assertTypedError(t, func() error {
		_, err := srv.DeleteDevice(authCtx, DeleteDeviceRequestObject{InstallationId: invalidID})
		return err
	}(), http.StatusBadRequest, "validation_error")

	poolNilCases := []struct {
		name string
		call func(context.Context) error
	}{
		{"GetMe", func(ctx context.Context) error { _, err := srv.GetMe(ctx, GetMeRequestObject{}); return err }},
		{"ListInvites", func(ctx context.Context) error {
			_, err := srv.ListInvites(ctx, ListInvitesRequestObject{})
			return err
		}},
		{"PreviewInvite", func(ctx context.Context) error {
			_, err := srv.PreviewInvite(ctx, PreviewInviteRequestObject{})
			return err
		}},
		{"ListActivity", func(ctx context.Context) error {
			_, err := srv.ListActivity(ctx, ListActivityRequestObject{})
			return err
		}},
		{"PullSync", func(ctx context.Context) error { _, err := srv.PullSync(ctx, PullSyncRequestObject{}); return err }},
		{"BootstrapSync", func(ctx context.Context) error {
			_, err := srv.BootstrapSync(ctx, BootstrapSyncRequestObject{})
			return err
		}},
		{"GetGroupSnapshot", func(ctx context.Context) error {
			_, err := srv.GetGroupSnapshot(ctx, GetGroupSnapshotRequestObject{})
			return err
		}},
	}
	for _, tc := range poolNilCases {
		t.Run("pool-"+tc.name, func(t *testing.T) {
			assertTypedError(t, tc.call(authCtx), http.StatusInternalServerError, "internal_error")
		})
	}

	noTelemetry := &Server{}
	assertTypedError(t, func() error {
		_, err := noTelemetry.GetMetrics(context.Background(), GetMetricsRequestObject{})
		return err
	}(), http.StatusInternalServerError, "internal_error")
	resp, err := srv.GetReadyz(authCtx, GetReadyzRequestObject{})
	if err != nil {
		t.Fatalf("GetReadyz(nil pool) error = %v", err)
	}
	rec := httptest.NewRecorder()
	if err := resp.VisitGetReadyzResponse(rec); err != nil {
		t.Fatalf("visit readyz response: %v", err)
	}
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("GetReadyz(nil pool) status = %d, want 503", rec.Code)
	}
}

func TestHandlerPaginationValidationBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	srv := New(testConfig(), pool, Dependencies{
		Verifier: fakeVerifier{},
	})
	authCtx := WithPrincipal(context.Background(), auth.Principal{UserID: uuid.MustParse(testUUIDv7)})

	negCursor := int64(-1)
	badLimit := 0
	_, err := srv.PullSync(authCtx, PullSyncRequestObject{Params: PullSyncParams{Cursor: &negCursor}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
	_, err = srv.PullSync(authCtx, PullSyncRequestObject{Params: PullSyncParams{Limit: &badLimit}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")

	activityLimit := 0
	_, err = srv.ListActivity(authCtx, ListActivityRequestObject{Params: ListActivityParams{Limit: &activityLimit}})
	assertTypedError(t, err, http.StatusBadRequest, "validation_error")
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

func TestProblemMappingAndWriteProblemEdgeCases(t *testing.T) {
	p := ProblemFromError(nil)
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" {
		t.Fatalf("ProblemFromError(nil) = %+v", p)
	}
	p = ProblemFromError(errors.New("private detail"))
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" || strings.Contains(p.Title, "private") {
		t.Fatalf("ProblemFromError(unknown) = %+v", p)
	}
	p = ProblemFromError(&apperr.Error{})
	if p.Status != http.StatusInternalServerError || string(p.Code) != "internal_error" {
		t.Fatalf("ProblemFromError(empty apperr) = %+v", p)
	}
	p = ProblemFromError(&apperr.Error{Code: "odd", Status: 99})
	if p.Status != http.StatusInternalServerError || string(p.Code) != "odd" {
		t.Fatalf("ProblemFromError(invalid status) = %+v", p)
	}
	if got := problemFor("code", 999, ""); got.Title != "Error" {
		t.Fatalf("problemFor unknown status title = %q, want Error", got.Title)
	}

	rec := httptest.NewRecorder()
	WriteProblem(rec, nil, Problem{Status: 999, Code: "", Type: "", Title: ""})
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("WriteProblem invalid status code = %d, want 500", rec.Code)
	}
	var decoded Problem
	if err := json.Unmarshal(rec.Body.Bytes(), &decoded); err != nil {
		t.Fatalf("decode problem: %v", err)
	}
	if decoded.Code != "internal_error" || decoded.Title != "Internal Server Error" || decoded.Type != "https://teilo.app/problems/internal_error" {
		t.Fatalf("decoded problem = %+v", decoded)
	}
}

func TestRouteHelpersEdgeCases(t *testing.T) {
	for _, tc := range []struct{ path, want string }{
		{"", "/unknown"},
		{"/join/", "/unknown"},
		{"/join/a/b", "/unknown"},
		{"/join/token", "/join/{token}"},
		{"/v1/invites/", "/unknown"},
		{"/v1/invites/token", "/v1/invites/{token}"},
		{"/v1/invites/token/accept", "/v1/invites/{token}/accept"},
		{"/v1/invites/token/other", "/unknown"},
		{"/healthz", "/healthz"},
		{"/v1/unknown", "/unknown"},
	} {
		if got := routeFromPattern(tc.path); got != tc.want {
			t.Errorf("routeFromPattern(%q) = %q, want %q", tc.path, got, tc.want)
		}
	}
	for _, tc := range []struct{ pattern, want string }{
		{"", "/unknown"},
		{"/", "/unknown"},
		{"GET /v1/groups/{id}", "/v1/groups/{id}"},
		{"GET /v1/groups/{id}/{$}", "/v1/groups/{id}/"},
		{"GET /{$}", "/"},
	} {
		if got := patternToRoute(tc.pattern); got != tc.want {
			t.Errorf("patternToRoute(%q) = %q, want %q", tc.pattern, got, tc.want)
		}
	}
	if html := buildDocsHTML(nil); !strings.Contains(html, "Teilo API") {
		t.Fatalf("buildDocsHTML(nil) missing title: %s", html)
	}
	spec := &openapi3.T{Paths: openapi3.NewPaths()}
	if html := buildDocsHTML(spec); !strings.Contains(html, "<tbody>") {
		t.Fatalf("buildDocsHTML(empty) = %s", html)
	}
	for _, tag := range []string{"abc", "$1$", "$tag"} {
		if _, ok := dollarQuoteTag(tag); ok {
			t.Errorf("dollarQuoteTag(%q) = true, want false", tag)
		}
	}
}

func TestMiddlewareEdgeCases(t *testing.T) {
	var nilCtx context.Context
	if w, r, ok := responseContextFromContext(nilCtx); ok || w != nil || r != nil {
		t.Fatal("responseContextFromContext(nil) = non-zero")
	}
	if _, _, ok := responseContextFromContext(context.Background()); ok {
		t.Fatal("responseContextFromContext(missing) ok = true")
	}
	rec := httptest.NewRecorder()
	if _, _, ok := responseContextFromContext(context.WithValue(context.Background(), responseContextKey{}, responseContext{w: rec})); ok {
		t.Fatal("responseContextFromContext(partial) ok = true")
	}
	if RequestIDFromContext(nilCtx) != "" {
		t.Fatal("RequestIDFromContext(nil) != empty")
	}
	if p, ok := PrincipalFromContext(nilCtx); ok || p.UserID != uuid.Nil {
		t.Fatal("PrincipalFromContext(nil) ok = true")
	}
	ctx := WithPrincipal(nilCtx, auth.Principal{UserID: uuid.MustParse(testUUIDv7)})
	if p, ok := PrincipalFromContext(ctx); !ok || p.UserID.String() != testUUIDv7 {
		t.Fatalf("WithPrincipal(nil) principal = %+v, %v", p, ok)
	}

	srv := New(testConfig(), nil, Dependencies{})
	root := srv.handlerWithRoutes()
	rec = doRequest(t, root, http.MethodGet, "/no-such-route", "", nil)
	assertProblem(t, rec, http.StatusNotFound, "not_found")

	if srv.routeTemplate(nil) != "/unknown" {
		t.Fatal("routeTemplate(nil) != /unknown")
	}
	if got := (&Server{}).routeTemplate(&http.Request{Method: http.MethodGet}); got != "/unknown" {
		t.Fatalf("routeTemplate(no URL) = %q, want /unknown", got)
	}
	if got := srv.routeTemplate(httptest.NewRequest(http.MethodGet, "/v1/unknown", nil)); got != "/unknown" {
		t.Fatalf("routeTemplate(unknown) = %q, want /unknown", got)
	}
	if isPublicPath(nil) || isPublicPath(&http.Request{Method: http.MethodGet}) {
		t.Fatal("isPublicPath(nil/URL nil) = true")
	}
	if requiresAuth(nil) || requiresAuth(&http.Request{Method: http.MethodGet}) {
		t.Fatal("requiresAuth(nil/URL nil) = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{}}); ok {
		t.Fatal("bearerToken(empty) ok = true")
	}
	if _, ok := bearerToken(httptest.NewRequest(http.MethodGet, "/", nil)); ok {
		t.Fatal("bearerToken(missing) ok = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{"Authorization": []string{"Basic abc"}}}); ok {
		t.Fatal("bearerToken(non-bearer) ok = true")
	}
	if _, ok := bearerToken(&http.Request{Header: http.Header{"Authorization": []string{"Bearer "}}}); ok {
		t.Fatal("bearerToken(empty token) ok = true")
	}
	if effectiveRateLimit(0, 5) != 5 || effectiveRateLimit(3, 5) != 3 {
		t.Fatal("effectiveRateLimit fallback logic broken")
	}
	if ClientIPWithHops(nil, false, 1) != "unknown" {
		t.Fatal("ClientIPWithHops(nil) != unknown")
	}
	reqNoXFF := httptest.NewRequest(http.MethodGet, "/", nil)
	reqNoXFF.RemoteAddr = "192.0.2.10:1234"
	if got := forwardedClientIP(reqNoXFF, 1); got != "" {
		t.Fatalf("forwardedClientIP(no XFF) = %q, want empty", got)
	}

	// Body limit: ContentLength over limit, read error, and oversized stream.
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusNoContent) })
	bodyLimit := srv.bodyLimitMiddleware(next)
	bigReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", strings.NewReader("{}"))
	bigReq.ContentLength = maxBodyBytes + 1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, bigReq)
	assertProblem(t, rec, http.StatusRequestEntityTooLarge, "payload_too_large")

	errReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", nil)
	errReq.Body = &errReadCloser{}
	errReq.ContentLength = 1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, errReq)
	assertProblem(t, rec, http.StatusBadRequest, "validation_error")

	streamReq := httptest.NewRequest(http.MethodPost, "/v1/expenses", io.NopCloser(strings.NewReader(strings.Repeat("a", int(maxBodyBytes)+1))))
	streamReq.ContentLength = -1
	rec = httptest.NewRecorder()
	bodyLimit.ServeHTTP(rec, streamReq)
	assertProblem(t, rec, http.StatusRequestEntityTooLarge, "payload_too_large")

	// Pre/post auth hook rejection returns without calling next.
	preReject := New(testConfig(), nil, Dependencies{Hooks: Hooks{
		PreAuthRateLimit: func(w http.ResponseWriter, r *http.Request) bool {
			w.WriteHeader(http.StatusTooManyRequests)
			return false
		},
		PostAuthRateLimit: func(w http.ResponseWriter, r *http.Request, p auth.Principal) bool {
			w.WriteHeader(http.StatusTooManyRequests)
			return false
		},
	}})
	called := false
	inner := http.HandlerFunc(func(http.ResponseWriter, *http.Request) { called = true })
	rec = httptest.NewRecorder()
	preReject.preAuthRateLimitMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/config", nil))
	if called || rec.Code != http.StatusTooManyRequests {
		t.Fatalf("preAuth reject called=%v code=%d", called, rec.Code)
	}
	called = false
	rec = httptest.NewRecorder()
	preReject.postAuthRateLimitMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if called || rec.Code != http.StatusTooManyRequests {
		t.Fatalf("postAuth reject called=%v code=%d", called, rec.Code)
	}

	// Nil router causes validationMiddleware to return 500.
	noRouter := &Server{}
	rec = httptest.NewRecorder()
	noRouter.validationMiddleware(inner).ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("validationMiddleware nil router status = %d, want 500", rec.Code)
	}

	// authMiddleware rejects when no verifier is configured.
	noVerifier := New(testConfig(), nil, Dependencies{})
	noVerifierReq := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	noVerifierReq.Header.Set("Authorization", "Bearer "+testBearer)
	rec = httptest.NewRecorder()
	noVerifier.authMiddleware(inner).ServeHTTP(rec, noVerifierReq)
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

	// notifyCommit with no events returns without touching hooks.
	notifyCalled := false
	notifySrv := New(testConfig(), nil, Dependencies{Hooks: Hooks{OnCommit: func(context.Context, []CommitEvent) { notifyCalled = true }}})
	notifySrv.notifyCommit(context.Background(), nil)
	if notifyCalled {
		t.Fatal("notifyCommit(empty) invoked OnCommit")
	}
}

func TestAuthMiddlewareEnsureProfileFailureIs500(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	req := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	req.Header.Set("Authorization", "Bearer "+testBearer)
	rec := httptest.NewRecorder()
	api.srv.authMiddleware(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {})).
		ServeHTTP(rec, req)
	assertProblem(t, rec, http.StatusInternalServerError, "internal_error")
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

func TestAdminHandlerAndAppHelpers(t *testing.T) {
	var nilCtx context.Context
	admin := newAdminHandler()
	rec := httptest.NewRecorder()
	admin.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/debug/pprof", nil))
	if rec.Code != http.StatusMovedPermanently || rec.Header().Get("Location") != "/debug/pprof/" {
		t.Fatalf("admin redirect = %d %q", rec.Code, rec.Header().Get("Location"))
	}
	if contextOrBackground(nilCtx) == nil {
		t.Fatal("contextOrBackground(nil) = nil")
	}
	if got := newDefaultTelemetry(config.Config{LogFormat: "bogus"}); got == nil || got.Metrics == nil {
		t.Fatal("newDefaultTelemetry with invalid format did not fall back")
	}
	if got := newDefaultTelemetry(config.Config{OTelOTLPEndpoint: "ftp://invalid"}); got == nil || got.Metrics == nil {
		t.Fatal("newDefaultTelemetry with invalid OTel endpoint did not fall back")
	}

	var nilServer *Server
	nilServer.SetDraining()
	if nilServer.Draining() {
		t.Fatal("nil server Draining() = true")
	}
	draining := New(testConfig(), nil, Dependencies{})
	draining.SetDraining()
	if !draining.Draining() {
		t.Fatal("draining server Draining() = false")
	}
	resp, err := draining.GetReadyz(context.Background(), GetReadyzRequestObject{})
	if err != nil {
		t.Fatalf("draining readyz error = %v", err)
	}
	rec = httptest.NewRecorder()
	if err := resp.VisitGetReadyzResponse(rec); err != nil {
		t.Fatalf("visit draining readyz: %v", err)
	}
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("draining readyz status = %d, want 503", rec.Code)
	}

	// Invalid config closes supplied listeners.
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	adminLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("admin listen: %v", err)
	}
	err = serve(context.Background(), config.Config{}, "test", serveOptions{listener: ln, adminListener: adminLn})
	if err == nil {
		t.Fatal("serve(invalid config) error = nil")
	}
	if _, acceptErr := ln.Accept(); acceptErr == nil {
		t.Fatal("supplied listener was not closed on newApp failure")
	}
	if _, acceptErr := adminLn.Accept(); acceptErr == nil {
		t.Fatal("supplied admin listener was not closed on newApp failure")
	}

	// Canceled context before listen closes resources and returns nil.
	if err := (&App{}).run(cancelledContext(), serveOptions{}); err != nil {
		t.Fatalf("run(canceled) error = %v", err)
	}
	// Invalid listen address returns a wrapped error.
	badAddr := &App{cfg: config.Config{Addr: "not-an-address"}}
	if err := badAddr.run(context.Background(), serveOptions{}); err == nil {
		t.Fatal("run(invalid addr) error = nil")
	}
	// Invalid admin address returns an error after main listener setup.
	mainLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("main listen: %v", err)
	}
	badAdmin := &App{
		cfg:         config.Config{AdminAddr: "not-an-address"},
		listener:    mainLn,
		adminServer: &http.Server{Handler: http.NotFoundHandler()},
	}
	if err := badAdmin.run(context.Background(), serveOptions{}); err == nil {
		t.Fatal("run(invalid admin addr) error = nil")
	}
}

func TestAppRunServerFailureReturnsError(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	cfg := lifecycleConfig(dsn, "127.0.0.1:0")
	err := serve(context.Background(), cfg, "test", serveOptions{
		listener: &failingListener{err: errors.New("accept failed")},
	})
	if err == nil || !strings.Contains(err.Error(), "http server") {
		t.Fatalf("serve(failing listener) error = %v, want http server error", err)
	}

	mainLn, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("main listen: %v", err)
	}
	adminCfg := lifecycleConfig(dsn, mainLn.Addr().String())
	adminCfg.AdminAddr = "127.0.0.1:0"
	err = serve(context.Background(), adminCfg, "test", serveOptions{
		listener:      mainLn,
		adminListener: &failingListener{err: errors.New("admin accept failed")},
	})
	if err == nil || !strings.Contains(err.Error(), "admin server") {
		t.Fatalf("serve(failing admin listener) error = %v, want admin server error", err)
	}
}

type errReadCloser struct{}

func (errReadCloser) Read([]byte) (int, error) { return 0, errors.New("read failed") }
func (errReadCloser) Close() error             { return nil }

type failingListener struct {
	err error
}

func (l *failingListener) Accept() (net.Conn, error) { return nil, l.err }
func (l *failingListener) Close() error              { return nil }
func (l *failingListener) Addr() net.Addr            { return &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)} }

func cancelledContext() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
