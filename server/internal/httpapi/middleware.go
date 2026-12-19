package httpapi

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net/http"
	"strings"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/getkin/kin-openapi/openapi3filter"
	"github.com/google/uuid"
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
	var h http.Handler = s.handlerWithRoutes()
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
			if _, err := accounts.EnsureProfile(r.Context(), store.New(s.pool), claims); err != nil {
				WriteError(w, r, apperr.Internal())
				return
			}
		}
		principal := auth.Principal{
			UserID:      claims.UserID,
			Email:       claims.Email,
			DisplayName: claims.DisplayName,
			Locale:      claims.Locale,
			Role:        claims.Role,
		}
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
