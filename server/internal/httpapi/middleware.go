package httpapi

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
	"time"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/ratelimit"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/getkin/kin-openapi/openapi3filter"
	"github.com/google/uuid"
	"golang.org/x/time/rate"
)

const maxBodyBytes int64 = 1 << 20

type principalKey struct{}

type responseContextKey struct{}

type responseContext struct {
	w http.ResponseWriter
	r *http.Request
}

// responseContextMiddleware exposes the active ResponseWriter and request to
// strict-server handlers that stream responses (SSE). The generated strict
// interface only passes ctx, so the streaming watch handler retrieves these.
func (s *Server) responseContextMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rc := responseContext{w: w, r: r}
		ctx := context.WithValue(r.Context(), responseContextKey{}, rc)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func responseContextFromContext(ctx context.Context) (http.ResponseWriter, *http.Request, bool) {
	if ctx == nil {
		return nil, nil, false
	}
	rc, ok := ctx.Value(responseContextKey{}).(responseContext)
	if !ok || rc.w == nil || rc.r == nil {
		return nil, nil, false
	}
	return rc.w, rc.r, true
}

// WithPrincipal attaches the authenticated principal to ctx.
func WithPrincipal(ctx context.Context, principal auth.Principal) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	return context.WithValue(ctx, principalKey{}, principal)
}

// PrincipalFromContext returns the authenticated principal stored in ctx.
func PrincipalFromContext(ctx context.Context) (auth.Principal, bool) {
	if ctx == nil {
		return auth.Principal{}, false
	}
	p, ok := ctx.Value(principalKey{}).(auth.Principal)
	return p, ok
}

// RequestIDFromContext returns the request id attached by the request-id middleware.
func RequestIDFromContext(ctx context.Context) string {
	return obs.RequestIDFromContext(ctx)
}

func (s *Server) handlerWithRoutes() http.Handler {
	mux := http.NewServeMux()
	si := NewStrictHandlerWithOptions(s, nil, StrictHTTPServerOptions{
		RequestErrorHandlerFunc: func(w http.ResponseWriter, r *http.Request, err error) {
			WriteError(w, r, apperr.Validation("The request body could not be decoded."))
		},
		ResponseErrorHandlerFunc: func(w http.ResponseWriter, r *http.Request, err error) {
			WriteError(w, r, err)
		},
	})
	h := HandlerWithOptions(si, StdHTTPServerOptions{
		BaseRouter: mux,
		ErrorHandlerFunc: func(w http.ResponseWriter, r *http.Request, err error) {
			WriteError(w, r, apperr.Validation("The request parameters are invalid."))
		},
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		WriteError(w, r, apperr.NotFound("The requested route was not found."))
	})
	return h
}

// Handler builds the middleware chain:
// recover → request id → access log → body limit → pre-auth rate limit → auth
// → post-auth rate limit → idempotency header check → OpenAPI validation →
// strict handler.
func (s *Server) Handler() http.Handler {
	h := s.handlerWithRoutes()
	h = s.responseContextMiddleware(h)
	h = s.hooksTailMiddleware(h)
	h = s.validationMiddleware(h)
	h = s.idempotencyMiddleware(h)
	h = s.postAuthRateLimitMiddleware(h)
	h = s.authMiddleware(h)
	h = s.preAuthRateLimitMiddleware(h)
	h = s.bodyLimitMiddleware(h)
	h = s.accessLogMiddleware(h)
	h = s.requestIDMiddleware(h)
	h = s.recoverMiddleware(h)
	return h
}

func (s *Server) recoverMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				WriteError(w, r, apperr.Internal())
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func (s *Server) requestIDMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requestID := ""
		incoming := strings.TrimSpace(r.Header.Get("X-Request-Id"))
		if isCanonicalUUID(incoming) {
			if parsed, err := uuid.Parse(incoming); err == nil {
				requestID = parsed.String()
			}
		}
		if requestID == "" {
			requestID = idgen.NewUUIDv7().String()
		}
		w.Header().Set("X-Request-Id", requestID)
		ctx := obs.WithRequestID(r.Context(), requestID)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func isCanonicalUUID(value string) bool {
	if len(value) != 36 {
		return false
	}
	_, err := uuid.Parse(value)
	return err == nil
}

func (s *Server) accessLogMiddleware(next http.Handler) http.Handler {
	if s.telemetry == nil {
		return next
	}
	return s.telemetry.HTTPMiddleware(next, s.routeTemplate)
}

func (s *Server) routeTemplate(r *http.Request) string {
	if r == nil {
		return "/unknown"
	}
	if r.Pattern != "" {
		return patternToRoute(r.Pattern)
	}
	if s.router != nil {
		if route, _, err := s.router.FindRoute(r); err == nil && route != nil {
			return route.Path
		}
	}
	if r.URL != nil {
		return routeFromPattern(r.URL.Path)
	}
	return "/unknown"
}

func (s *Server) bodyLimitMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Body == nil || r.Body == http.NoBody {
			next.ServeHTTP(w, r)
			return
		}
		if r.ContentLength > maxBodyBytes {
			WriteError(w, r, apperr.PayloadTooLarge())
			return
		}
		data, err := io.ReadAll(io.LimitReader(r.Body, maxBodyBytes+1))
		_ = r.Body.Close()
		if err != nil {
			WriteError(w, r, apperr.BadRequest("The request body could not be read."))
			return
		}
		if int64(len(data)) > maxBodyBytes {
			WriteError(w, r, apperr.PayloadTooLarge())
			return
		}
		r.Body = io.NopCloser(bytes.NewReader(data))
		r.ContentLength = int64(len(data))
		r.GetBody = func() (io.ReadCloser, error) {
			return io.NopCloser(bytes.NewReader(data)), nil
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) preAuthRateLimitMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s.deps.Hooks.PreAuthRateLimit != nil {
			if ok := s.deps.Hooks.PreAuthRateLimit(w, r); !ok {
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) authMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if isPublicPath(r) || !requiresAuth(r) {
			next.ServeHTTP(w, r)
			return
		}
		rawToken, ok := bearerToken(r)
		if !ok {
			WriteError(w, r, apperr.Unauthorized())
			return
		}
		if s.deps.Verifier == nil {
			WriteError(w, r, apperr.Unauthorized())
			return
		}
		claims, err := s.deps.Verifier.Verify(r.Context(), rawToken)
		if err != nil {
			WriteError(w, r, apperr.Unauthorized())
			return
		}
		if s.pool != nil {
			profile, err := accounts.EnsureProfile(r.Context(), store.New(s.pool), claims)
			if err != nil {
				WriteError(w, r, apperr.Internal())
				return
			}
			// A deleted account loses access immediately even if its bearer
			// token is still valid. DELETE /v1/me remains reachable so the
			// client can replay its stored 204 idempotent response.
			if profile.DeletedAt != nil && !isDeleteMeRequest(r) {
				WriteError(w, r, apperr.Unauthorized())
				return
			}
		}
		principal := auth.Principal(claims)
		next.ServeHTTP(w, r.WithContext(WithPrincipal(r.Context(), principal)))
	})
}

func isPublicPath(r *http.Request) bool {
	if r == nil || r.URL == nil {
		return false
	}
	path := r.URL.Path
	switch path {
	case "/healthz", "/readyz", "/metrics", "/v1/config", "/api/openapi.yaml", "/docs":
		return true
	}
	if strings.HasPrefix(path, "/.well-known/") {
		return true
	}
	if strings.HasPrefix(path, "/join/") {
		return true
	}
	return false
}

func requiresAuth(r *http.Request) bool {
	if r == nil || r.URL == nil {
		return false
	}
	path := r.URL.Path
	if path == "/v1" || strings.HasPrefix(path, "/v1/") {
		return !isPublicPath(r)
	}
	return false
}

func isDeleteMeRequest(r *http.Request) bool {
	return r != nil && r.Method == http.MethodDelete && r.URL != nil && r.URL.Path == "/v1/me"
}

func bearerToken(r *http.Request) (string, bool) {
	header := strings.TrimSpace(r.Header.Get("Authorization"))
	if header == "" {
		return "", false
	}
	parts := strings.Fields(header)
	if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") {
		return "", false
	}
	token := strings.TrimSpace(parts[1])
	if token == "" {
		return "", false
	}
	return token, true
}

func (s *Server) postAuthRateLimitMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s.deps.Hooks.PostAuthRateLimit != nil {
			principal, _ := PrincipalFromContext(r.Context())
			if ok := s.deps.Hooks.PostAuthRateLimit(w, r, principal); !ok {
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

func isMutationMethod(method string) bool {
	switch method {
	case http.MethodPost, http.MethodPut, http.MethodPatch, http.MethodDelete:
		return true
	default:
		return false
	}
}

func (s *Server) idempotencyMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if isMutationMethod(r.Method) {
			key := strings.TrimSpace(r.Header.Get("Idempotency-Key"))
			if key == "" {
				WriteError(w, r, apperr.Validation("Idempotency-Key header is required.",
					apperr.FieldError{Field: "Idempotency-Key", Message: "required"}))
				return
			}
			if _, err := idgen.ParseUUIDv7(key); err != nil {
				WriteError(w, r, apperr.Validation("Idempotency-Key must be a UUIDv7.",
					apperr.FieldError{Field: "Idempotency-Key", Message: "must be a UUIDv7"}))
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) validationMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s.router == nil {
			WriteError(w, r, apperr.Internal())
			return
		}
		route, pathParams, err := s.router.FindRoute(r)
		if err != nil {
			WriteError(w, r, apperr.NotFound("The requested route was not found."))
			return
		}
		input := &openapi3filter.RequestValidationInput{
			Request:    r,
			PathParams: pathParams,
			Route:      route,
			Options: &openapi3filter.Options{
				AuthenticationFunc:                openapi3filter.NoopAuthenticationFunc,
				RejectWhenRequestBodyNotSpecified: true,
			},
		}
		if err := openapi3filter.ValidateRequest(r.Context(), input); err != nil {
			var maxErr *http.MaxBytesError
			if errors.As(err, &maxErr) {
				WriteError(w, r, apperr.PayloadTooLarge())
				return
			}
			WriteError(w, r, apperr.Validation("The request does not match the API contract."))
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) hooksTailMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		next.ServeHTTP(w, r)
		ctx := r.Context()
		if s.deps.Hooks.OnRequestWake != nil {
			s.deps.Hooks.OnRequestWake(ctx)
		}
		if s.deps.Hooks.OnSweep != nil {
			s.deps.Hooks.OnSweep(ctx)
		}
	})
}

func (s *Server) notifyCommit(ctx context.Context, events []CommitEvent) {
	if len(events) == 0 {
		return
	}
	if hub := s.deps.Hub; hub != nil {
		order := make([]int64, 0, len(events))
		groupsBySeq := make(map[int64][]uuid.UUID, len(events))
		for _, ev := range events {
			if _, ok := groupsBySeq[ev.Seq]; !ok {
				order = append(order, ev.Seq)
			}
			groupsBySeq[ev.Seq] = append(groupsBySeq[ev.Seq], ev.GroupID)
		}
		for _, seq := range order {
			hub.PublishLocal(seq, groupsBySeq[seq])
		}
	}
	if s.deps.Hooks.OnCommit != nil {
		s.deps.Hooks.OnCommit(ctx, events)
	}
}

// DefaultTrustedProxyHops is how many trusted reverse-proxy hops are walked
// from the right of X-Forwarded-For when TRUSTED_PROXY_HEADERS is enabled.
const DefaultTrustedProxyHops = 1

const (
	defaultRateLimitDefault      = 600
	defaultRateLimitMutations    = 120
	defaultRateLimitInviteAccept = 20
	defaultRateLimitConfig       = 120
)

const (
	rateLimitBucketConfig       = "config"
	rateLimitBucketPublic       = "public"
	rateLimitBucketDefault      = "default"
	rateLimitBucketMutations    = "mutations"
	rateLimitBucketInviteAccept = "invite_accept"
)

// RateLimitOptions configures optional rate-limit middleware behavior.
type RateLimitOptions struct {
	// TrustedProxyHops is the number of trusted proxy hops to walk from the
	// right of X-Forwarded-For when cfg.TrustedProxyHeaders is true. Values <= 0
	// default to DefaultTrustedProxyHops.
	TrustedProxyHops int
}

type rateLimitMiddleware struct {
	cfg              config.Config
	limiter          *ratelimit.Limiter
	telemetry        *obs.Telemetry
	trustedProxyHops int
}

// NewRateLimitHooks builds the pre-auth public per-IP and post-auth per-user
// Hooks for a Server. Task 20 wires the returned callbacks into
// Dependencies.Hooks; tests may pass narrower options. The limiter and
// telemetry are nil-safe: a nil limiter defaults to time.Now and a nil
// telemetry skips metric updates.
func NewRateLimitHooks(cfg config.Config, limiter *ratelimit.Limiter, telemetry *obs.Telemetry, opts ...RateLimitOptions) Hooks {
	hops := DefaultTrustedProxyHops
	if len(opts) > 0 && opts[0].TrustedProxyHops > 0 {
		hops = opts[0].TrustedProxyHops
	}
	if limiter == nil {
		limiter = ratelimit.New(time.Now)
	}
	mw := &rateLimitMiddleware{
		cfg:              cfg,
		limiter:          limiter,
		telemetry:        telemetry,
		trustedProxyHops: hops,
	}
	return Hooks{
		PreAuthRateLimit:  mw.PreAuthRateLimit,
		PostAuthRateLimit: mw.PostAuthRateLimit,
	}
}

// PreAuthRateLimit applies a per-IP token bucket to public routes before
// authentication. /v1/config uses the config bucket; other public routes use
// the public bucket, both at RateLimitConfig per minute. Health and docs
// routes are exempt. The key is an opaque hash of the normalized client IP,
// never the raw address.
func (m *rateLimitMiddleware) PreAuthRateLimit(w http.ResponseWriter, r *http.Request) bool {
	if m == nil || m.limiter == nil || r == nil || r.URL == nil {
		return true
	}
	if !isPublicPath(r) || isRateLimitExemptPath(r.URL.Path) {
		return true
	}
	bucket := rateLimitBucketPublic
	limit := effectiveRateLimit(m.cfg.RateLimitConfig, defaultRateLimitConfig)
	if r.URL.Path == "/v1/config" {
		bucket = rateLimitBucketConfig
	}
	ip := ClientIPWithHops(r, m.cfg.TrustedProxyHeaders, m.trustedProxyHops)
	key := opaqueKey("pre", bucket, ip)
	return m.enforce(w, r, key, bucket, limit)
}

// PostAuthRateLimit applies per-user token buckets after authentication.
// Invite acceptance uses RateLimitInviteAccept, other mutations use
// RateLimitMutations, and remaining authenticated requests use
// RateLimitDefault. Public routes and requests without a principal are never
// charged to a user bucket.
func (m *rateLimitMiddleware) PostAuthRateLimit(w http.ResponseWriter, r *http.Request, principal auth.Principal) bool {
	if m == nil || m.limiter == nil || r == nil || r.URL == nil {
		return true
	}
	if isPublicPath(r) || principal.UserID == uuid.Nil {
		return true
	}
	bucket := rateLimitBucketDefault
	limit := effectiveRateLimit(m.cfg.RateLimitDefault, defaultRateLimitDefault)
	keyParts := []string{"post", bucket, principal.UserID.String()}
	switch {
	case isInviteAcceptRequest(r):
		bucket = rateLimitBucketInviteAccept
		limit = effectiveRateLimit(m.cfg.RateLimitInviteAccept, defaultRateLimitInviteAccept)
		keyParts[1] = bucket
		ip := ClientIPWithHops(r, m.cfg.TrustedProxyHeaders, m.trustedProxyHops)
		keyParts = append(keyParts, ip)
	case isMutationMethod(r.Method):
		bucket = rateLimitBucketMutations
		limit = effectiveRateLimit(m.cfg.RateLimitMutations, defaultRateLimitMutations)
		keyParts[1] = bucket
	}
	key := opaqueKey(keyParts...)
	return m.enforce(w, r, key, bucket, limit)
}

func (m *rateLimitMiddleware) enforce(w http.ResponseWriter, r *http.Request, key, bucket string, perMinute int) bool {
	rps := rate.Limit(float64(perMinute) / 60.0)
	allowed, retryAfter := m.limiter.Allow(key, rps, perMinute)
	if allowed {
		return true
	}
	if m.telemetry != nil && m.telemetry.Metrics != nil {
		m.telemetry.Metrics.IncRateLimitHit(bucket)
	}
	w.Header().Set("Retry-After", strconv.FormatInt(retryAfterSeconds(retryAfter), 10))
	WriteError(w, r, apperr.RateLimited())
	return false
}

func effectiveRateLimit(configured, fallback int) int {
	if configured <= 0 {
		return fallback
	}
	return configured
}

func isRateLimitExemptPath(path string) bool {
	switch path {
	case "/healthz", "/readyz", "/docs", "/api/openapi.yaml":
		return true
	default:
		return false
	}
}

func isInviteAcceptRequest(r *http.Request) bool {
	if r == nil || r.URL == nil || r.Method != http.MethodPost {
		return false
	}
	const prefix = "/v1/invites/"
	if !strings.HasPrefix(r.URL.Path, prefix) {
		return false
	}
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, prefix), "/")
	return len(parts) == 2 && parts[0] != "" && parts[1] == "accept"
}

func retryAfterSeconds(d time.Duration) int64 {
	if d <= 0 {
		return 1
	}
	seconds := int64(d / time.Second)
	if d%time.Second != 0 {
		seconds++
	}
	if seconds < 1 {
		return 1
	}
	return seconds
}

// opaqueKey returns a deterministic SHA-256 hash of the supplied components.
// It is used for limiter bucket keys so raw client IPs are never stored.
func opaqueKey(parts ...string) string {
	h := sha256.New()
	for _, part := range parts {
		_, _ = h.Write([]byte(part))
		_, _ = h.Write([]byte{0})
	}
	return hex.EncodeToString(h.Sum(nil))
}

// ClientIP returns the normalized client IP using the default trusted proxy
// hop count. Raw IPs are kept in memory only for rate-limit key hashing and
// must never be logged or stored as visible keys.
func ClientIP(r *http.Request, trustedProxyHeaders bool) string {
	return ClientIPWithHops(r, trustedProxyHeaders, DefaultTrustedProxyHops)
}

// ClientIPWithHops resolves the client IP from RemoteAddr, or from the
// X-Forwarded-For entry appended by the trusted proxy when
// trustedProxyHeaders is true. Walking from the right by trustedHops ignores
// attacker-supplied leftmost entries. Ports and brackets are stripped, IPv6 is
// canonicalized, and malformed input falls back safely (selected malformed XFF
// entries fall back to RemoteAddr rather than to untrusted XFF entries).
func ClientIPWithHops(r *http.Request, trustedProxyHeaders bool, trustedHops int) string {
	if r == nil {
		return "unknown"
	}
	if trustedProxyHeaders {
		if ip := forwardedClientIP(r, trustedHops); ip != "" {
			return ip
		}
	}
	if ip := normalizeIP(r.RemoteAddr); ip != "" {
		return ip
	}
	return "unknown"
}

func forwardedClientIP(r *http.Request, trustedHops int) string {
	values := r.Header.Values("X-Forwarded-For")
	if len(values) == 0 {
		return ""
	}
	var entries []string
	for _, value := range values {
		for _, part := range strings.Split(value, ",") {
			entries = append(entries, strings.TrimSpace(part))
		}
	}
	if len(entries) == 0 {
		return ""
	}
	if trustedHops <= 0 {
		trustedHops = DefaultTrustedProxyHops
	}
	index := len(entries) - trustedHops
	if index < 0 {
		index = 0
	}
	return normalizeIP(entries[index])
}

func normalizeIP(raw string) string {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return ""
	}
	if addr, err := netip.ParseAddr(raw); err == nil {
		return addr.Unmap().String()
	}
	if host, _, err := net.SplitHostPort(raw); err == nil {
		host = strings.TrimSpace(host)
		if addr, err := netip.ParseAddr(host); err == nil {
			return addr.Unmap().String()
		}
	}
	if strings.HasPrefix(raw, "[") && strings.HasSuffix(raw, "]") {
		if addr, err := netip.ParseAddr(raw[1 : len(raw)-1]); err == nil {
			return addr.Unmap().String()
		}
	}
	return ""
}
