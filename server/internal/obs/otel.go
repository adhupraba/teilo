package obs

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/attribute"
	"go.opentelemetry.io/otel/exporters/otlp/otlplog/otlploghttp"
	"go.opentelemetry.io/otel/exporters/otlp/otlpmetric/otlpmetrichttp"
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracehttp"
	otellog "go.opentelemetry.io/otel/log"
	nooplog "go.opentelemetry.io/otel/log/noop"
	"go.opentelemetry.io/otel/metric"
	noopmetric "go.opentelemetry.io/otel/metric/noop"
	"go.opentelemetry.io/otel/propagation"
	sdklog "go.opentelemetry.io/otel/sdk/log"
	sdkmetric "go.opentelemetry.io/otel/sdk/metric"
	"go.opentelemetry.io/otel/sdk/resource"
	sdktrace "go.opentelemetry.io/otel/sdk/trace"
	"go.opentelemetry.io/otel/trace"
	nooptrace "go.opentelemetry.io/otel/trace/noop"
)

const (
	otelMaxQueueSize      = 2048
	otelMaxExportBatch    = 512
	otelExportTimeout     = 2 * time.Second
	otelBatchInterval     = 2 * time.Second
	otelMetricInterval    = 15 * time.Second
	otelExporterSetupWait = 5 * time.Second
)

type providerSet struct {
	tracerProvider trace.TracerProvider
	meterProvider  metric.MeterProvider
	loggerProvider otellog.LoggerProvider
	shutdown       func(context.Context) error
	enabled        bool
	exporters      int
}

// setupOTel configures the OpenTelemetry providers. With no endpoint it
// installs no-op providers and never constructs an exporter or opens an
// outbound connection. With an endpoint it validates the URL and creates
// OTLP/HTTP exporters for traces, metrics and logs with bounded async
// batches; exports never sit on the request path.
func setupOTel(cfg config.Config, version string) (providerSet, error) {
	// W3C trace context is propagated in and out even when exporters are
	// disabled. Baggage is deliberately not propagated: it is caller-supplied
	// free-form data and could carry PII to logs, spans or outbound calls.
	otel.SetTextMapPropagator(propagation.TraceContext{})
	endpoint := strings.TrimSpace(cfg.OTelOTLPEndpoint)
	if endpoint == "" {
		return noopProviders(), nil
	}

	parsed, err := url.Parse(endpoint)
	if err != nil {
		return providerSet{}, fmt.Errorf("invalid OTel OTLP endpoint: %w", err)
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return providerSet{}, fmt.Errorf("invalid OTel OTLP endpoint: scheme must be http or https")
	}
	if parsed.Host == "" {
		return providerSet{}, fmt.Errorf("invalid OTel OTLP endpoint: host is required")
	}
	if parsed.RawQuery != "" || parsed.Fragment != "" {
		return providerSet{}, fmt.Errorf("invalid OTel OTLP endpoint: query and fragment are not supported")
	}

	ctx, cancel := context.WithTimeout(context.Background(), otelExporterSetupWait)
	defer cancel()

	traceOpts := []otlptracehttp.Option{
		otlptracehttp.WithEndpointURL(signalEndpointURL(parsed, "/v1/traces")),
		otlptracehttp.WithTimeout(otelExportTimeout),
		otlptracehttp.WithRetry(otlptracehttp.RetryConfig{Enabled: false}),
	}
	traceExporter, err := otlptracehttp.New(ctx, traceOpts...)
	if err != nil {
		return providerSet{}, fmt.Errorf("create OTLP trace exporter: %w", err)
	}

	metricOpts := []otlpmetrichttp.Option{
		otlpmetrichttp.WithEndpointURL(signalEndpointURL(parsed, "/v1/metrics")),
		otlpmetrichttp.WithTimeout(otelExportTimeout),
		otlpmetrichttp.WithRetry(otlpmetrichttp.RetryConfig{Enabled: false}),
	}
	metricExporter, err := otlpmetrichttp.New(ctx, metricOpts...)
	if err != nil {
		_ = traceExporter.Shutdown(ctx)
		return providerSet{}, fmt.Errorf("create OTLP metric exporter: %w", err)
	}

	logOpts := []otlploghttp.Option{
		otlploghttp.WithEndpointURL(signalEndpointURL(parsed, "/v1/logs")),
		otlploghttp.WithTimeout(otelExportTimeout),
		otlploghttp.WithRetry(otlploghttp.RetryConfig{Enabled: false}),
	}
	logExporter, err := otlploghttp.New(ctx, logOpts...)
	if err != nil {
		_ = metricExporter.Shutdown(ctx)
		_ = traceExporter.Shutdown(ctx)
		return providerSet{}, fmt.Errorf("create OTLP log exporter: %w", err)
	}

	res := resource.NewSchemaless(
		attribute.String("service.name", "teilo"),
		attribute.String("service.version", version),
	)

	tracerProvider := sdktrace.NewTracerProvider(
		sdktrace.WithResource(res),
		sdktrace.WithBatcher(traceExporter,
			sdktrace.WithMaxQueueSize(otelMaxQueueSize),
			sdktrace.WithMaxExportBatchSize(otelMaxExportBatch),
			sdktrace.WithBatchTimeout(otelBatchInterval),
			sdktrace.WithExportTimeout(otelExportTimeout),
		),
	)
	meterProvider := sdkmetric.NewMeterProvider(
		sdkmetric.WithResource(res),
		sdkmetric.WithReader(sdkmetric.NewPeriodicReader(metricExporter,
			sdkmetric.WithInterval(otelMetricInterval),
			sdkmetric.WithTimeout(otelExportTimeout),
		)),
	)
	loggerProvider := sdklog.NewLoggerProvider(
		sdklog.WithResource(res),
		sdklog.WithProcessor(sdklog.NewBatchProcessor(logExporter,
			sdklog.WithMaxQueueSize(otelMaxQueueSize),
			sdklog.WithExportMaxBatchSize(otelMaxExportBatch),
			sdklog.WithExportInterval(otelBatchInterval),
			sdklog.WithExportTimeout(otelExportTimeout),
		)),
	)

	// Exporter failures are reported through the global OTel error handler;
	// swallow them so they can never surface on a request path.
	otel.SetErrorHandler(otel.ErrorHandlerFunc(func(error) {}))
	otel.SetTracerProvider(tracerProvider)
	otel.SetMeterProvider(meterProvider)
	otel.SetLoggerProvider(loggerProvider)

	shutdown := func(ctx context.Context) error {
		var errs []error
		if err := tracerProvider.Shutdown(ctx); err != nil {
			errs = append(errs, fmt.Errorf("shutdown tracer provider: %w", err))
		}
		if err := meterProvider.Shutdown(ctx); err != nil {
			errs = append(errs, fmt.Errorf("shutdown meter provider: %w", err))
		}
		if err := loggerProvider.Shutdown(ctx); err != nil {
			errs = append(errs, fmt.Errorf("shutdown logger provider: %w", err))
		}
		return errors.Join(errs...)
	}

	return providerSet{
		tracerProvider: tracerProvider,
		meterProvider:  meterProvider,
		loggerProvider: loggerProvider,
		shutdown:       shutdown,
		enabled:        true,
		exporters:      3,
	}, nil
}

// signalEndpointURL builds the full per-signal OTLP/HTTP endpoint URL. The
// configured endpoint is treated as a base URL: its path is preserved and the
// signal suffix (for example /v1/traces) is appended, matching the OTLP
// exporter environment-variable semantics. WithEndpointURL preserves both the
// scheme (including http/insecure handling) and the full path.
func signalEndpointURL(base *url.URL, signalPath string) string {
	u := *base
	suffix := signalPath
	if strings.HasSuffix(u.Path, "/") {
		suffix = strings.TrimPrefix(suffix, "/")
	}
	u.Path = u.Path + suffix
	if u.RawPath != "" {
		u.RawPath = u.RawPath + suffix
	}
	return u.String()
}

func noopProviders() providerSet {
	tracerProvider := nooptrace.NewTracerProvider()
	meterProvider := noopmetric.NewMeterProvider()
	loggerProvider := nooplog.NewLoggerProvider()
	otel.SetTracerProvider(tracerProvider)
	otel.SetMeterProvider(meterProvider)
	otel.SetLoggerProvider(loggerProvider)
	return providerSet{
		tracerProvider: tracerProvider,
		meterProvider:  meterProvider,
		loggerProvider: loggerProvider,
		shutdown: func(context.Context) error {
			return nil
		},
		enabled:   false,
		exporters: 0,
	}
}
