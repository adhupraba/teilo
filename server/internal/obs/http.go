package obs

import (
	"context"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"time"

	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/trace"
)

type requestIDKey struct{}

// WithRequestID stores the request id in ctx for access logs and spans.
func WithRequestID(ctx context.Context, requestID string) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	return context.WithValue(ctx, requestIDKey{}, requestID)
}

// RequestIDFromContext returns the request id stored in ctx, if any.
func RequestIDFromContext(ctx context.Context) string {
	if ctx == nil {
		return ""
	}
	id, _ := ctx.Value(requestIDKey{}).(string)
	return id
}

// HTTPMiddleware instruments an HTTP handler with a safe server span, RED
// Prometheus metrics and one structured access log line. The span name and all
// attributes come from the route template, never from the raw path or query
// string. The W3C trace context is extracted from incoming headers. Request and
// response bodies and query strings are never read or recorded here.
func (t *Telemetry) HTTPMiddleware(next http.Handler, routeTemplateFn func(*http.Request) string) http.Handler {
	if next == nil {
		next = http.NotFoundHandler()
	}
	if routeTemplateFn == nil {
		routeTemplateFn = func(r *http.Request) string {
			if r == nil || r.URL == nil {
				return "/unknown"
			}
			return routeFromPattern(r.URL.Path)
		}
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		method := MethodLabel(r.Method)
		route := safeRoute(routeTemplateFn(r))
		propagator := otel.GetTextMapPropagator()
		ctx := propagator.Extract(r.Context(), propagation.HeaderCarrier(r.Header))
		tracer := otel.Tracer("github.com/adhupraba/teilo/server/internal/obs")
		spanName := method + " " + route
		ctx, span := tracer.Start(ctx, spanName, trace.WithSpanKind(trace.SpanKindServer))
		defer span.End()

		rec := &statusRecorder{ResponseWriter: w}
		r = r.WithContext(ctx)
		finished := false
		finalize := func(status int) {
			if finished {
				return
			}
			finished = true
			duration := time.Since(start)
			if r.Pattern != "" {
				route = safeRoute(r.Pattern)
			}
			finalName := method + " " + route
			if finalName != spanName {
				span.SetName(finalName)
			}
			statusText := strconv.Itoa(status)
			var spanAttrs []attribute.KeyValue
			if a := Attr("route", route); a.Key == "route" && a.Value.String() != "redacted" {
				spanAttrs = append(spanAttrs, attribute.String("route", a.Value.String()))
			}
			if a := Attr("method", method); a.Key == "method" && a.Value.String() != "redacted" {
				spanAttrs = append(spanAttrs, attribute.String("method", a.Value.String()))
			}
			if a := Attr("status", statusText); a.Key == "status" && a.Value.String() != "redacted" {
				spanAttrs = append(spanAttrs, attribute.String("status", a.Value.String()))
			}
			if a := Attr("duration_ms", strconv.FormatInt(duration.Milliseconds(), 10)); a.Key == "duration_ms" && a.Value.String() != "redacted" {
				spanAttrs = append(spanAttrs, attribute.String("duration_ms", a.Value.String()))
			}
			reqID := RequestIDFromContext(ctx)
			if reqID != "" {
				if a := Attr("request_id", reqID); a.Key == "request_id" && a.Value.String() != "redacted" {
					spanAttrs = append(spanAttrs, attribute.String("request_id", a.Value.String()))
				}
			}
			if len(spanAttrs) > 0 {
				span.SetAttributes(spanAttrs...)
			}
			if status >= http.StatusInternalServerError {
				span.SetStatus(codes.Error, "")
			}
			if t != nil && t.Metrics != nil {
				t.Metrics.ObserveHTTP(route, method, status, duration)
			}
			logger := slog.Default()
			attrFn := Attr
			if t != nil {
				if t.Logger != nil {
					logger = t.Logger
				}
				if t.Attr != nil {
					attrFn = t.Attr
				}
			}
			attrs := []any{
				attrFn("route", route),
				attrFn("method", method),
				attrFn("status", statusText),
				attrFn("duration_ms", strconv.FormatInt(duration.Milliseconds(), 10)),
			}
			if reqID != "" {
				attrs = append(attrs, attrFn("request_id", reqID))
			}
			logger.Info("http_request", attrs...)
		}

		defer func() {
			if rec := recover(); rec != nil {
				finalize(http.StatusInternalServerError)
				panic(rec)
			}
		}()

		next.ServeHTTP(rec, r)
		status := rec.status
		if status == 0 {
			status = http.StatusOK
		}
		finalize(status)
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
	bytes  int64
}

func (s *statusRecorder) WriteHeader(code int) {
	if s.status == 0 {
		s.status = code
		s.ResponseWriter.WriteHeader(code)
	}
}

func (s *statusRecorder) Write(b []byte) (int, error) {
	if s.status == 0 {
		s.status = http.StatusOK
	}
	n, err := s.ResponseWriter.Write(b)
	s.bytes += int64(n)
	return n, err
}

func (s *statusRecorder) Flush() {
	if f, ok := s.ResponseWriter.(http.Flusher); ok {
		if s.status == 0 {
			s.status = http.StatusOK
		}
		f.Flush()
	}
}

func (s *statusRecorder) Unwrap() http.ResponseWriter {
	return s.ResponseWriter
}

func safeRoute(route string) string {
	route = strings.TrimSpace(route)
	if idx := strings.IndexByte(route, ' '); idx > 0 {
		route = strings.TrimSpace(route[idx+1:])
	}
	if route == "" {
		return "/unknown"
	}
	return RouteLabel(route)
}

// routeFromPattern converts a concrete URL path into a bounded safe fallback
// route template. Secret-bearing paths become their templates and every unknown
// path collapses to /unknown so raw paths never leak into telemetry.
func routeFromPattern(path string) string {
	switch {
	case strings.HasPrefix(path, "/join/") && len(strings.Split(path, "/")) == 3:
		return "/join/{token}"
	case strings.HasPrefix(path, "/v1/invites/"):
		rest := strings.TrimPrefix(path, "/v1/invites/")
		parts := strings.Split(rest, "/")
		switch {
		case len(parts) == 1 && parts[0] != "":
			return "/v1/invites/{token}"
		case len(parts) == 2 && parts[0] != "" && parts[1] == "accept":
			return "/v1/invites/{token}/accept"
		}
	}
	if RouteLabel(path) == path {
		// A concrete path is not a route template; only return it when it is
		// already a safe static route with no parameters.
		if !strings.Contains(path, "/{") {
			return path
		}
	}
	return "/unknown"
}
