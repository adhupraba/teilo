// Package httpapi contains the generated OpenAPI contract server, the thin
// middleware chain, request validation and problem+json error mapping.
package httpapi

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/getkin/kin-openapi/openapi3"
	"github.com/getkin/kin-openapi/routers"
	"github.com/getkin/kin-openapi/routers/gorillamux"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
	"go.yaml.in/yaml/v3"
)

// CommitEvent identifies one committed change-log row for post-commit hooks.
type CommitEvent struct {
	Seq     int64
	GroupID uuid.UUID
}

// Hooks are optional callbacks wired by later tasks. A nil callback is a safe
// no-op, which keeps middleware tests and incremental wiring simple.
type Hooks struct {
	// PreAuthRateLimit runs before authentication on every request. It returns
	// true to continue; false means the hook already wrote the rejection response.
	PreAuthRateLimit func(w http.ResponseWriter, r *http.Request) bool
	// PostAuthRateLimit runs after authentication with the resolved principal
	// (zero value for public routes). It returns true to continue; false means
	// the hook already wrote the rejection response.
	PostAuthRateLimit func(w http.ResponseWriter, r *http.Request, principal auth.Principal) bool
	// OnRequestWake is called after a request handler completes so a lazy
	// listener/worker can re-arm.
	OnRequestWake func(ctx context.Context)
	// OnSweep is called after a request handler completes for opportunistic
	// maintenance sweeps.
	OnSweep func(ctx context.Context)
	// OnCommit is called by mutation handlers after a transaction commits.
	OnCommit func(ctx context.Context, events []CommitEvent)
}

// Dependencies are the collaborators injected into the HTTP server.
type Dependencies struct {
	Telemetry *obs.Telemetry
	Verifier  auth.Verifier
	Admin     *auth.AdminClient
	Hooks     Hooks
}

// Server implements the generated StrictServerInterface and owns the HTTP
// middleware chain.
type Server struct {
	cfg         config.Config
	pool        *pgxpool.Pool
	deps        Dependencies
	telemetry   *obs.Telemetry
	router      routers.Router
	swagger     *openapi3.T
	docsHTML    string
	openAPISpec []byte
}

// New constructs the HTTP API server. Telemetry defaults to a fresh local
// logger/registry when nil, and all hooks are nil-safe.
func New(cfg config.Config, pool *pgxpool.Pool, deps Dependencies) *Server {
	telemetry := deps.Telemetry
	if telemetry == nil {
		telemetry = newDefaultTelemetry(cfg)
	}
	deps.Telemetry = telemetry

	spec, err := GetSpec()
	if err != nil {
		panic("httpapi: embedded OpenAPI spec failed to load")
	}
	router, err := gorillamux.NewRouter(spec)
	if err != nil {
		panic("httpapi: embedded OpenAPI spec failed to build router")
	}
	specJSON, err := GetSpecJSON()
	if err != nil {
		panic("httpapi: embedded OpenAPI spec failed to decode")
	}
	yamlBytes := specJSON
	var doc any
	if err := yaml.Unmarshal(specJSON, &doc); err == nil {
		if out, err := yaml.Marshal(doc); err == nil {
			yamlBytes = out
		}
	}
	return &Server{
		cfg:         cfg,
		pool:        pool,
		deps:        deps,
		telemetry:   telemetry,
		router:      router,
		swagger:     spec,
		docsHTML:    buildDocsHTML(spec),
		openAPISpec: yamlBytes,
	}
}

func newDefaultTelemetry(cfg config.Config) *obs.Telemetry {
	logLevel := cfg.LogLevel
	if logLevel == "" {
		logLevel = "info"
	}
	logFormat := cfg.LogFormat
	if logFormat == "" {
		logFormat = "json"
	}
	tel, err := obs.New(config.Config{LogLevel: logLevel, LogFormat: logFormat}, "0.1.0")
	if err == nil && tel != nil {
		return tel
	}
	tel, err = obs.New(config.Config{LogLevel: "info", LogFormat: "json"}, "0.1.0")
	if err == nil && tel != nil {
		return tel
	}
	registry := prometheus.NewRegistry()
	metrics, _ := obs.NewMetrics(registry)
	return &obs.Telemetry{
		Logger:   slog.New(slog.NewJSONHandler(io.Discard, nil)),
		Registry: registry,
		Metrics:  metrics,
		Attr:     obs.Attr,
		Shutdown: func(context.Context) error { return nil },
	}
}

func notImplementedProblem() Problem {
	return ProblemFromError(apperr.NotImplemented())
}

// GetHealthz implements GET /healthz.
func (s *Server) GetHealthz(ctx context.Context, request GetHealthzRequestObject) (GetHealthzResponseObject, error) {
	return GetHealthz200JSONResponse(HealthStatus{Status: Ok}), nil
}

// GetReadyz implements GET /readyz.
func (s *Server) GetReadyz(ctx context.Context, request GetReadyzRequestObject) (GetReadyzResponseObject, error) {
	if s.pool == nil {
		return readyzUnavailable(), nil
	}
	pingCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	if err := s.pool.Ping(pingCtx); err != nil {
		return readyzUnavailable(), nil
	}
	return GetReadyz200JSONResponse(ReadyStatus{Status: Ready}), nil
}

func readyzUnavailable() GetReadyzResponseObject {
	return GetReadyz503ApplicationProblemPlusJSONResponse{
		ServiceUnavailableApplicationProblemPlusJSONResponse: ServiceUnavailableApplicationProblemPlusJSONResponse(
			ProblemFromError(apperr.ServiceUnavailable()),
		),
	}
}

type metricsResponse struct {
	handler http.Handler
}

func (r metricsResponse) VisitGetMetricsResponse(w http.ResponseWriter) error {
	req, err := http.NewRequest(http.MethodGet, "/metrics", nil)
	if err != nil {
		return err
	}
	r.handler.ServeHTTP(w, req)
	return nil
}

// GetMetrics implements GET /metrics.
func (s *Server) GetMetrics(ctx context.Context, request GetMetricsRequestObject) (GetMetricsResponseObject, error) {
	if s.telemetry == nil || s.telemetry.Registry == nil {
		return nil, apperr.Internal()
	}
	return metricsResponse{handler: promhttp.HandlerFor(s.telemetry.Registry, promhttp.HandlerOpts{})}, nil
}

// GetConfig implements GET /v1/config.
func (s *Server) GetConfig(ctx context.Context, request GetConfigRequestObject) (GetConfigResponseObject, error) {
	cfg := Config{
		ApiVersion: ConfigApiVersion("v1"),
		Auth: AuthConfig{
			Provider:       AuthConfigProvider("supabase"),
			Url:            s.cfg.SupabaseURL,
			PublishableKey: s.cfg.SupabasePublishableKey,
		},
		Limits: Limits{
			MaxGroupMembers:         LimitsMaxGroupMembers(64),
			MaxNameLength:           LimitsMaxNameLength(80),
			MaxDescriptionLength:    LimitsMaxDescriptionLength(200),
			MaxNotesLength:          LimitsMaxNotesLength(2000),
			MaxCommentLength:        LimitsMaxCommentLength(2000),
			MaxSettlementNoteLength: LimitsMaxSettlementNoteLength(200),
			MaxExpenseAmountMinor:   LimitsMaxExpenseAmountMinor(999999999999),
			InviteDefaultExpiryDays: LimitsInviteDefaultExpiryDays(7),
			InviteMaxUses:           LimitsInviteMaxUses(10),
		},
	}
	return GetConfig200JSONResponse(cfg), nil
}

// GetAppleAppSiteAssociation implements GET /.well-known/apple-app-site-association.
func (s *Server) GetAppleAppSiteAssociation(ctx context.Context, request GetAppleAppSiteAssociationRequestObject) (GetAppleAppSiteAssociationResponseObject, error) {
	if s.cfg.IOSTeamID == "" || s.cfg.IOSBundleID == "" {
		return GetAppleAppSiteAssociation404ApplicationProblemPlusJSONResponse{
			NotFoundApplicationProblemPlusJSONResponse: NotFoundApplicationProblemPlusJSONResponse(
				ProblemFromError(apperr.NotFound("")),
			),
		}, nil
	}
	doc := map[string]any{
		"applinks": map[string]any{
			"details": []any{
				map[string]any{
					"appIDs": []string{s.cfg.IOSTeamID + "." + s.cfg.IOSBundleID},
					"components": []any{
						map[string]any{"/": "/invite/*"},
						map[string]any{"/": "/join/*"},
					},
				},
			},
		},
	}
	return GetAppleAppSiteAssociation200JSONResponse(doc), nil
}

// GetAssetLinks implements GET /.well-known/assetlinks.json.
func (s *Server) GetAssetLinks(ctx context.Context, request GetAssetLinksRequestObject) (GetAssetLinksResponseObject, error) {
	if s.cfg.AndroidPackageName == "" || s.cfg.AndroidSHA256CertFingerprint == "" {
		return GetAssetLinks404ApplicationProblemPlusJSONResponse{
			NotFoundApplicationProblemPlusJSONResponse: NotFoundApplicationProblemPlusJSONResponse(
				ProblemFromError(apperr.NotFound("")),
			),
		}, nil
	}
	doc := []map[string]any{
		{
			"relation": []string{"delegate_permission/common.handle_all_urls"},
			"target": map[string]any{
				"namespace":                "android_app",
				"package_name":             s.cfg.AndroidPackageName,
				"sha256_cert_fingerprints": []string{s.cfg.AndroidSHA256CertFingerprint},
			},
		},
	}
	return GetAssetLinks200JSONResponse(doc), nil
}

type joinFallbackResponse struct{}

func (joinFallbackResponse) VisitGetJoinFallbackResponse(w http.ResponseWriter) error {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, err := io.WriteString(w, joinFallbackHTML)
	return err
}

// GetJoinFallback implements GET /join/{token}.
func (s *Server) GetJoinFallback(ctx context.Context, request GetJoinFallbackRequestObject) (GetJoinFallbackResponseObject, error) {
	return joinFallbackResponse{}, nil
}

type openAPISpecResponse struct {
	body []byte
}

func (r openAPISpecResponse) VisitGetOpenAPISpecResponse(w http.ResponseWriter) error {
	w.Header().Set("Content-Type", "application/yaml; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, err := w.Write(r.body)
	return err
}

// GetOpenAPISpec implements GET /api/openapi.yaml.
func (s *Server) GetOpenAPISpec(ctx context.Context, request GetOpenAPISpecRequestObject) (GetOpenAPISpecResponseObject, error) {
	return openAPISpecResponse{body: s.openAPISpec}, nil
}

type docsResponse struct {
	body string
}

func (r docsResponse) VisitGetDocsResponse(w http.ResponseWriter) error {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, err := io.WriteString(w, r.body)
	return err
}

// GetDocs implements GET /docs.
func (s *Server) GetDocs(ctx context.Context, request GetDocsRequestObject) (GetDocsResponseObject, error) {
	return docsResponse{body: s.docsHTML}, nil
}

// --- Stubs for operations implemented in later tasks. ---

func (s *Server) ListActivity(ctx context.Context, request ListActivityRequestObject) (ListActivityResponseObject, error) {
	return ListActivity501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteComment(ctx context.Context, request DeleteCommentRequestObject) (DeleteCommentResponseObject, error) {
	return DeleteComment501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateComment(ctx context.Context, request UpdateCommentRequestObject) (UpdateCommentResponseObject, error) {
	return UpdateComment501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteDevice(ctx context.Context, request DeleteDeviceRequestObject) (DeleteDeviceResponseObject, error) {
	return DeleteDevice501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) PutDevice(ctx context.Context, request PutDeviceRequestObject) (PutDeviceResponseObject, error) {
	return PutDevice501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) CreateExpense(ctx context.Context, request CreateExpenseRequestObject) (CreateExpenseResponseObject, error) {
	return CreateExpense501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteExpense(ctx context.Context, request DeleteExpenseRequestObject) (DeleteExpenseResponseObject, error) {
	return DeleteExpense501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateExpense(ctx context.Context, request UpdateExpenseRequestObject) (UpdateExpenseResponseObject, error) {
	return UpdateExpense501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) CreateComment(ctx context.Context, request CreateCommentRequestObject) (CreateCommentResponseObject, error) {
	return CreateComment501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) CreateGroup(ctx context.Context, request CreateGroupRequestObject) (CreateGroupResponseObject, error) {
	return CreateGroup501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteGroup(ctx context.Context, request DeleteGroupRequestObject) (DeleteGroupResponseObject, error) {
	return DeleteGroup501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateGroup(ctx context.Context, request UpdateGroupRequestObject) (UpdateGroupResponseObject, error) {
	return UpdateGroup501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) ListInvites(ctx context.Context, request ListInvitesRequestObject) (ListInvitesResponseObject, error) {
	return ListInvites501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) CreateInvite(ctx context.Context, request CreateInviteRequestObject) (CreateInviteResponseObject, error) {
	return CreateInvite501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) RevokeInvite(ctx context.Context, request RevokeInviteRequestObject) (RevokeInviteResponseObject, error) {
	return RevokeInvite501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) AddGroupMember(ctx context.Context, request AddGroupMemberRequestObject) (AddGroupMemberResponseObject, error) {
	return AddGroupMember501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateMyMembership(ctx context.Context, request UpdateMyMembershipRequestObject) (UpdateMyMembershipResponseObject, error) {
	return UpdateMyMembership501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) RemoveGroupMember(ctx context.Context, request RemoveGroupMemberRequestObject) (RemoveGroupMemberResponseObject, error) {
	return RemoveGroupMember501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) GetGroupSnapshot(ctx context.Context, request GetGroupSnapshotRequestObject) (GetGroupSnapshotResponseObject, error) {
	return GetGroupSnapshot501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) PreviewInvite(ctx context.Context, request PreviewInviteRequestObject) (PreviewInviteResponseObject, error) {
	return PreviewInvite501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) AcceptInvite(ctx context.Context, request AcceptInviteRequestObject) (AcceptInviteResponseObject, error) {
	return AcceptInvite501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteMe(ctx context.Context, request DeleteMeRequestObject) (DeleteMeResponseObject, error) {
	return DeleteMe501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) GetMe(ctx context.Context, request GetMeRequestObject) (GetMeResponseObject, error) {
	return GetMe501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateMe(ctx context.Context, request UpdateMeRequestObject) (UpdateMeResponseObject, error) {
	return UpdateMe501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) CreateSettlement(ctx context.Context, request CreateSettlementRequestObject) (CreateSettlementResponseObject, error) {
	return CreateSettlement501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) DeleteSettlement(ctx context.Context, request DeleteSettlementRequestObject) (DeleteSettlementResponseObject, error) {
	return DeleteSettlement501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) UpdateSettlement(ctx context.Context, request UpdateSettlementRequestObject) (UpdateSettlementResponseObject, error) {
	return UpdateSettlement501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) PullSync(ctx context.Context, request PullSyncRequestObject) (PullSyncResponseObject, error) {
	return PullSync501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) BootstrapSync(ctx context.Context, request BootstrapSyncRequestObject) (BootstrapSyncResponseObject, error) {
	return BootstrapSync501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}

func (s *Server) WatchSync(ctx context.Context, request WatchSyncRequestObject) (WatchSyncResponseObject, error) {
	return WatchSync501ApplicationProblemPlusJSONResponse{NotImplementedApplicationProblemPlusJSONResponse: NotImplementedApplicationProblemPlusJSONResponse(notImplementedProblem())}, nil
}
