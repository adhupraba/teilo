// Package obs is the observability core for the Teilo server: structured
// slog logging, in-process Prometheus metrics and optional OpenTelemetry
// providers that are no-ops unless an OTLP endpoint is configured.
package obs

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"os"
	"strings"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/prometheus/client_golang/prometheus"
	"go.opentelemetry.io/contrib/bridges/otelslog"
	"go.opentelemetry.io/otel/log"
	"go.opentelemetry.io/otel/metric"
	"go.opentelemetry.io/otel/trace"
)

// logOutput is the destination for the base structured logger. It defaults
// to stderr and is overridable in package tests.
var logOutput io.Writer = os.Stderr

// Telemetry bundles the always-on logging and metrics with optional
// OpenTelemetry providers. Shutdown flushes and stops any configured
// exporters; with no OTLP endpoint it is a no-op.
type Telemetry struct {
	Logger   *slog.Logger
	Registry *prometheus.Registry
	Metrics  *Metrics
	Attr     func(key, value string) slog.Attr
	Shutdown func(context.Context) error

	tracerProvider trace.TracerProvider
	meterProvider  metric.MeterProvider
	loggerProvider log.LoggerProvider
}

// New constructs the process telemetry from cfg. Logs are JSON unless
// LogFormat is "text"; source paths are never added. OpenTelemetry providers
// are no-ops unless OTelOTLPEndpoint is non-empty, in which case OTLP/HTTP
// trace, metric and log exporters are configured with bounded async batches.
func New(cfg config.Config, version string) (*Telemetry, error) {
	level, err := parseLogLevel(cfg.LogLevel)
	if err != nil {
		return nil, err
	}
	format, err := parseLogFormat(cfg.LogFormat)
	if err != nil {
		return nil, err
	}

	providers, err := setupOTel(cfg, version)
	if err != nil {
		return nil, err
	}

	registry := prometheus.NewRegistry()
	metrics, err := NewMetrics(registry)
	if err != nil {
		cleanupCtx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = providers.shutdown(cleanupCtx)
		return nil, fmt.Errorf("register metrics: %w", err)
	}

	var logBridge log.LoggerProvider
	if providers.enabled {
		logBridge = providers.loggerProvider
	}
	logger, err := newLogger(format, level, version, logOutput, logBridge)
	if err != nil {
		cleanupCtx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = providers.shutdown(cleanupCtx)
		return nil, err
	}

	return &Telemetry{
		Logger:         logger,
		Registry:       registry,
		Metrics:        metrics,
		Attr:           Attr,
		Shutdown:       providers.shutdown,
		tracerProvider: providers.tracerProvider,
		meterProvider:  providers.meterProvider,
		loggerProvider: providers.loggerProvider,
	}, nil
}

func parseLogLevel(raw string) (slog.Level, error) {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "", "info":
		return slog.LevelInfo, nil
	case "debug":
		return slog.LevelDebug, nil
	case "warn", "warning":
		return slog.LevelWarn, nil
	case "error":
		return slog.LevelError, nil
	default:
		return 0, fmt.Errorf("invalid log level %q", raw)
	}
}

func parseLogFormat(raw string) (string, error) {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "", "json":
		return "json", nil
	case "text":
		return "text", nil
	default:
		return "", fmt.Errorf("invalid log format %q", raw)
	}
}

func newLogger(format string, level slog.Level, version string, w io.Writer, bridge log.LoggerProvider) (*slog.Logger, error) {
	opts := &slog.HandlerOptions{Level: level, AddSource: false}
	var base slog.Handler
	switch format {
	case "json":
		base = slog.NewJSONHandler(w, opts)
	case "text":
		base = slog.NewTextHandler(w, opts)
	default:
		return nil, fmt.Errorf("invalid log format %q", format)
	}

	var handler slog.Handler = base
	if bridge != nil {
		otelHandler := otelslog.NewHandler(
			"teilo",
			otelslog.WithLoggerProvider(bridge),
			otelslog.WithVersion(version),
			otelslog.WithSource(false),
		)
		handler = fanoutHandler{handlers: []slog.Handler{base, otelHandler}}
	}
	handler = sanitisingHandler{inner: handler}
	return slog.New(handler).With("service", "teilo", "version", version), nil
}

// sanitisingHandler enforces the attribute allowlist on every slog record and
// pre-bound attribute, including raw key/value arguments that bypass obs.Attr.
// Internal service/version metadata is permitted with bounded values.
type sanitisingHandler struct {
	inner slog.Handler
}

func (h sanitisingHandler) Enabled(ctx context.Context, level slog.Level) bool {
	return h.inner.Enabled(ctx, level)
}

func (h sanitisingHandler) Handle(ctx context.Context, record slog.Record) error {
	sanitised := slog.NewRecord(record.Time, record.Level, record.Message, record.PC)
	record.Attrs(func(attr slog.Attr) bool {
		sanitised.AddAttrs(sanitiseAttr(attr))
		return true
	})
	return h.inner.Handle(ctx, sanitised)
}

func (h sanitisingHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	safe := make([]slog.Attr, len(attrs))
	for i, attr := range attrs {
		safe[i] = sanitiseAttr(attr)
	}
	return sanitisingHandler{inner: h.inner.WithAttrs(safe)}
}

func (h sanitisingHandler) WithGroup(name string) slog.Handler {
	if name == "" {
		return h
	}
	if !safeGroupName(name) {
		name = "redacted"
	}
	return sanitisingHandler{inner: h.inner.WithGroup(name)}
}

func sanitiseAttr(attr slog.Attr) slog.Attr {
	attr.Value = attr.Value.Resolve()
	if attr.Value.Kind() == slog.KindGroup {
		if !safeGroupName(attr.Key) {
			return slog.String("redacted", "redacted")
		}
		children := attr.Value.Group()
		safe := make([]slog.Attr, len(children))
		for i, child := range children {
			safe[i] = sanitiseAttr(child)
		}
		return slog.Attr{Key: attr.Key, Value: slog.GroupValue(safe...)}
	}
	value := attr.Value.String()
	switch attr.Key {
	case "service", "version":
		if !validAttrValue(value) {
			return slog.String("redacted", "redacted")
		}
		return slog.String(attr.Key, value)
	default:
		return Attr(attr.Key, value)
	}
}

func safeGroupName(name string) bool {
	if name == "" || len(name) > 64 {
		return false
	}
	for _, r := range name {
		switch {
		case r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9', r == '_', r == '.', r == '-':
		default:
			return false
		}
	}
	return true
}

// fanoutHandler writes a record to each configured handler; exporter-side
// errors are collected but never propagated into request handling.
type fanoutHandler struct {
	handlers []slog.Handler
}

func (h fanoutHandler) Enabled(ctx context.Context, level slog.Level) bool {
	for _, handler := range h.handlers {
		if handler.Enabled(ctx, level) {
			return true
		}
	}
	return false
}

func (h fanoutHandler) Handle(ctx context.Context, record slog.Record) error {
	var firstErr error
	for _, handler := range h.handlers {
		if !handler.Enabled(ctx, record.Level) {
			continue
		}
		if err := handler.Handle(ctx, record.Clone()); err != nil && firstErr == nil {
			firstErr = err
		}
	}
	return firstErr
}

func (h fanoutHandler) WithAttrs(attrs []slog.Attr) slog.Handler {
	next := make([]slog.Handler, len(h.handlers))
	for i, handler := range h.handlers {
		next[i] = handler.WithAttrs(attrs)
	}
	return fanoutHandler{handlers: next}
}

func (h fanoutHandler) WithGroup(name string) slog.Handler {
	next := make([]slog.Handler, len(h.handlers))
	for i, handler := range h.handlers {
		next[i] = handler.WithGroup(name)
	}
	return fanoutHandler{handlers: next}
}
