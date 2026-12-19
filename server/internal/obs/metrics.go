package obs

import (
	"errors"
	"time"

	"github.com/prometheus/client_golang/prometheus"
)

// Metrics holds the always-on in-process Prometheus collectors. All labels are
// bounded enums or route templates so cardinality stays finite.
type Metrics struct {
	HTTPRequests        *prometheus.CounterVec
	HTTPRequestDuration *prometheus.HistogramVec
	SyncPullDuration    prometheus.Histogram
	SyncPullBatchSize   prometheus.Histogram
	ChangeLogLag        prometheus.Gauge
	OutboxAge           prometheus.Gauge
	OutboxFailures      prometheus.Counter
	DBPoolUsage         *prometheus.GaugeVec
	RateLimitHits       *prometheus.CounterVec
	SSEConnections      prometheus.Gauge
}

// MetricSet is an alias for Metrics, matching the terminology used in the
// design documents.
type MetricSet = Metrics

var (
	httpDurationBuckets = []float64{0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10}
	syncPullBuckets     = []float64{0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10}
	batchSizeBuckets    = []float64{1, 5, 10, 25, 50, 100, 200, 500, 1000, 5000}
)

// NewMetrics constructs the Teilo metric collectors and registers them with
// reg. The registry is supplied by the caller (Telemetry creates a private
// registry per process).
func NewMetrics(reg prometheus.Registerer) (*Metrics, error) {
	m := &Metrics{
		HTTPRequests: prometheus.NewCounterVec(prometheus.CounterOpts{
			Name: "teilo_http_requests_total",
			Help: "Total HTTP requests by route template, method and status code.",
		}, []string{"route", "method", "status"}),
		HTTPRequestDuration: prometheus.NewHistogramVec(prometheus.HistogramOpts{
			Name:    "teilo_http_request_duration_seconds",
			Help:    "HTTP request latency in seconds by route template, method and status code.",
			Buckets: httpDurationBuckets,
		}, []string{"route", "method", "status"}),
		SyncPullDuration: prometheus.NewHistogram(prometheus.HistogramOpts{
			Name:    "teilo_sync_pull_duration_seconds",
			Help:    "Duration of sync pull handling in seconds.",
			Buckets: syncPullBuckets,
		}),
		SyncPullBatchSize: prometheus.NewHistogram(prometheus.HistogramOpts{
			Name:    "teilo_sync_pull_batch_size",
			Help:    "Number of change rows returned by sync pulls.",
			Buckets: batchSizeBuckets,
		}),
		ChangeLogLag: prometheus.NewGauge(prometheus.GaugeOpts{
			Name: "teilo_change_log_lag_seconds",
			Help: "Lag between now and the newest committed change-log entry, in seconds.",
		}),
		OutboxAge: prometheus.NewGauge(prometheus.GaugeOpts{
			Name: "teilo_outbox_age_seconds",
			Help: "Age of the oldest unprocessed notification outbox row, in seconds.",
		}),
		OutboxFailures: prometheus.NewCounter(prometheus.CounterOpts{
			Name: "teilo_outbox_failures_total",
			Help: "Total notification outbox processing failures.",
		}),
		DBPoolUsage: prometheus.NewGaugeVec(prometheus.GaugeOpts{
			Name: "teilo_db_pool_usage",
			Help: "Database connection pool usage by state.",
		}, []string{"state"}),
		RateLimitHits: prometheus.NewCounterVec(prometheus.CounterOpts{
			Name: "teilo_rate_limit_hits_total",
			Help: "Total rate limit rejections by bucket.",
		}, []string{"bucket"}),
		SSEConnections: prometheus.NewGauge(prometheus.GaugeOpts{
			Name: "teilo_sse_connections",
			Help: "Current number of active SSE sync stream connections.",
		}),
	}

	collectors := []prometheus.Collector{
		m.HTTPRequests,
		m.HTTPRequestDuration,
		m.SyncPullDuration,
		m.SyncPullBatchSize,
		m.ChangeLogLag,
		m.OutboxAge,
		m.OutboxFailures,
		m.DBPoolUsage,
		m.RateLimitHits,
		m.SSEConnections,
	}
	var errs []error
	for _, collector := range collectors {
		if err := reg.Register(collector); err != nil {
			errs = append(errs, err)
		}
	}
	if len(errs) > 0 {
		return nil, errors.Join(errs...)
	}
	return m, nil
}

// ObserveHTTP records one completed HTTP request with bounded route, method
// and status labels. Invalid or concrete route paths become "/unknown".
func (m *Metrics) ObserveHTTP(route, method string, status int, duration time.Duration) {
	if m == nil {
		return
	}
	if duration < 0 {
		duration = 0
	}
	labels := prometheus.Labels{
		"route":  RouteLabel(route),
		"method": MethodLabel(method),
		"status": StatusLabel(status),
	}
	m.HTTPRequests.With(labels).Inc()
	m.HTTPRequestDuration.With(labels).Observe(duration.Seconds())
}

// ObserveSyncPull records sync pull latency and the returned batch size.
func (m *Metrics) ObserveSyncPull(duration time.Duration, batchSize int) {
	if m == nil {
		return
	}
	if duration < 0 {
		duration = 0
	}
	if batchSize < 0 {
		batchSize = 0
	}
	m.SyncPullDuration.Observe(duration.Seconds())
	m.SyncPullBatchSize.Observe(float64(batchSize))
}

// SetChangeLogLag records the current change-log lag in seconds.
func (m *Metrics) SetChangeLogLag(d time.Duration) {
	if m == nil {
		return
	}
	if d < 0 {
		d = 0
	}
	m.ChangeLogLag.Set(d.Seconds())
}

// SetOutboxAge records the age of the oldest pending outbox row in seconds.
func (m *Metrics) SetOutboxAge(d time.Duration) {
	if m == nil {
		return
	}
	if d < 0 {
		d = 0
	}
	m.OutboxAge.Set(d.Seconds())
}

// IncOutboxFailure increments the outbox failure counter.
func (m *Metrics) IncOutboxFailure() {
	if m == nil {
		return
	}
	m.OutboxFailures.Inc()
}

// SetDBPoolUsage records a DB pool statistic for a bounded state label.
func (m *Metrics) SetDBPoolUsage(state string, value float64) {
	if m == nil {
		return
	}
	if value < 0 {
		value = 0
	}
	m.DBPoolUsage.WithLabelValues(DBPoolStateLabel(state)).Set(value)
}

// IncRateLimitHit increments the rejection counter for a bounded bucket.
func (m *Metrics) IncRateLimitHit(bucket string) {
	if m == nil {
		return
	}
	m.RateLimitHits.WithLabelValues(RateLimitBucketLabel(bucket)).Inc()
}

// AddSSEConnections adjusts the active SSE connection count by delta.
func (m *Metrics) AddSSEConnections(delta int) {
	if m == nil {
		return
	}
	m.SSEConnections.Add(float64(delta))
}

// SetSSEConnections sets the active SSE connection count.
func (m *Metrics) SetSSEConnections(count int) {
	if m == nil {
		return
	}
	if count < 0 {
		count = 0
	}
	m.SSEConnections.Set(float64(count))
}
