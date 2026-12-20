package httpapi

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/pprof"
	"regexp"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/maintenance"
	"github.com/adhupraba/teilo/server/internal/notifications"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/ratelimit"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/exaring/otelpgx"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/trace"
)

const (
	readHeaderTimeout       = 10 * time.Second
	idleTimeout             = 120 * time.Second
	nonStreamWriteTimeout   = 30 * time.Second
	adminWriteTimeout       = 60 * time.Second
	shutdownTimeout         = 10 * time.Second
	adminShutdownTimeout    = 10 * time.Second
	telemetryShutdownWindow = 5 * time.Second

	poolConnectTimeout    = 5 * time.Second
	poolPingTimeout       = 5 * time.Second
	poolMaxConns          = 10
	poolMaxConnLifetime   = 30 * time.Minute
	poolMaxConnIdleTime   = 5 * time.Minute
	poolHealthCheckPeriod = time.Minute

	outboundHTTPTimeout    = 10 * time.Second
	outboundDialTimeout    = 5 * time.Second
	outboundTLSHandshake   = 5 * time.Second
	outboundResponseHeader = 10 * time.Second

	changeLogLagInterval = 15 * time.Second
)

// serveOptions carries private lifecycle hooks used by tests to bind ephemeral
// listeners and observe the drain window. Zero values mean normal production
// behavior.
type serveOptions struct {
	listener      net.Listener
	adminListener net.Listener
	onDrain       func()
	onReady       func(*App)
}

// App owns the composed Teilo server process: database pool, background
// listeners and worker, HTTP servers and telemetry. It is built by newApp and
// driven by serve; callers never need to construct it directly.
type App struct {
	cfg     config.Config
	version string

	telemetry *obs.Telemetry
	pool      *pgxpool.Pool
	server    *Server

	listener      net.Listener
	adminListener net.Listener
	httpServer    *http.Server
	adminServer   *http.Server

	hub             *syncpkg.Hub
	changesListener *syncpkg.ChangesListener
	worker          *notifications.Worker
	workerDone      chan struct{}
	sweeper         *maintenance.Sweeper
	limiter         *ratelimit.Limiter

	verifierHTTPClient *http.Client
	adminHTTPClient    *http.Client

	lagMu     sync.Mutex
	lastLagAt time.Time

	closeOnce sync.Once
}

// Serve composes and runs the complete Teilo server using cfg until ctx is
// cancelled or a listener fails. Graceful shutdown flips /readyz to 503 and
// drains the HTTP server for up to 10 seconds before releasing listeners, the
// worker, database pool and telemetry.
func Serve(ctx context.Context, cfg config.Config, version string) error {
	return serve(ctx, cfg, version, serveOptions{})
}

func serve(ctx context.Context, cfg config.Config, version string, opts serveOptions) error {
	app, err := newApp(cfg, version, opts)
	if err != nil {
		if opts.listener != nil {
			_ = opts.listener.Close()
		}
		if opts.adminListener != nil {
			_ = opts.adminListener.Close()
		}
		return err
	}
	return app.run(ctx, opts)
}

func newApp(cfg config.Config, version string, opts serveOptions) (*App, error) {
	if err := config.Validate(cfg); err != nil {
		return nil, err
	}

	app := &App{
		cfg:           cfg,
		version:       version,
		listener:      opts.listener,
		adminListener: opts.adminListener,
	}
	success := false
	defer func() {
		if !success {
			app.closeResources()
		}
	}()

	tel, err := obs.New(cfg, version)
	if err != nil {
		return nil, fmt.Errorf("configure telemetry: %w", err)
	}
	app.telemetry = tel

	poolCfg, err := pgxpool.ParseConfig(cfg.DatabaseURL)
	if err != nil {
		// pgconn.ParseConfigError includes the raw connection string (and best
		// effort password redaction can still be ambiguous). Never echo it.
		return nil, errors.New("parse database config: invalid connection string")
	}
	poolCfg.ConnConfig.ConnectTimeout = poolConnectTimeout
	poolCfg.MaxConns = poolMaxConns
	poolCfg.MaxConnLifetime = poolMaxConnLifetime
	poolCfg.MaxConnIdleTime = poolMaxConnIdleTime
	poolCfg.HealthCheckPeriod = poolHealthCheckPeriod
	poolCfg.ConnConfig.Tracer = newSanitizingTracer(newOTelPGXTracer())

	startupCtx, cancelStartup := context.WithTimeout(context.Background(), poolConnectTimeout+poolPingTimeout)
	pool, err := pgxpool.NewWithConfig(startupCtx, poolCfg)
	if err != nil {
		cancelStartup()
		return nil, fmt.Errorf("create database pool: %w", err)
	}
	app.pool = pool

	pingCtx, cancelPing := context.WithTimeout(startupCtx, poolPingTimeout)
	err = pool.Ping(pingCtx)
	cancelPing()
	cancelStartup()
	if err != nil {
		return nil, fmt.Errorf("ping database: %w", err)
	}

	app.verifierHTTPClient = newOutboundHTTPClient()
	verifier, err := auth.NewVerifier(cfg.AuthIssuer, cfg.AuthJWKSURL, cfg.AuthAudience, app.verifierHTTPClient)
	if err != nil {
		return nil, fmt.Errorf("configure auth verifier: %w", err)
	}

	app.adminHTTPClient = newOutboundHTTPClient()
	admin := auth.NewAdminClient(cfg.SupabaseURL, cfg.SupabaseSecretKey, app.adminHTTPClient)

	app.limiter = ratelimit.New(time.Now)
	app.hub = syncpkg.NewHub(pool, tel)
	app.changesListener = syncpkg.NewChangesListener(cfg.DatabaseURL, app.hub, tel)

	if cfg.WorkerEnabled {
		sender, err := notifications.NewFCMSender(context.Background(), cfg)
		if err != nil {
			return nil, fmt.Errorf("configure push sender: %w", err)
		}
		app.worker = notifications.NewWorker(cfg, pool, sender, admin, tel, time.Now)
	}

	wakeWorker := func() {}
	if app.worker != nil {
		wakeWorker = app.worker.Notify
	}
	app.sweeper = maintenance.New(time.Now, cfg.ChangeLogRetentionDays, wakeWorker)
	if app.worker != nil {
		app.worker.SetOnActivity(app.sweeper.OnActivity)
	}

	rateHooks := NewRateLimitHooks(cfg, app.limiter, tel)
	rearmBackground := func(ctx context.Context) {
		app.changesListener.Ensure(ctx)
		if app.worker != nil {
			app.worker.WakeFromRequest(ctx)
		}
	}
	hooks := Hooks{
		PreAuthRateLimit:  rateHooks.PreAuthRateLimit,
		PostAuthRateLimit: rateHooks.PostAuthRateLimit,
		OnRequestWake: func(ctx context.Context) {
			rearmBackground(ctx)
			app.observePoolMetrics()
			app.maybeUpdateChangeLogLag(ctx)
		},
		OnWatchOpen: rearmBackground,
		OnSweep: func(ctx context.Context) {
			if err := app.sweeper.OnRequest(ctx, store.New(pool)); err != nil {
				if tel.Logger != nil {
					tel.Logger.Warn("maintenance_sweep_failed")
				}
			}
			app.observePoolMetrics()
		},
		OnCommit: func(_ context.Context, _ []CommitEvent) {
			// Server.notifyCommit already publishes the committed sequence to
			// the local SSE hub before invoking this hook; here we only wake the
			// notification worker. Duplicate local publishes are deduplicated by
			// the hub sequence ring anyway.
			if app.worker != nil {
				app.worker.Notify()
			}
			app.observePoolMetrics()
		},
	}

	app.server = New(cfg, pool, Dependencies{
		Telemetry: tel,
		Verifier:  verifier,
		Admin:     admin,
		Hooks:     hooks,
		Hub:       app.hub,
	})

	app.httpServer = &http.Server{
		Addr:              cfg.Addr,
		Handler:           writeDeadlineMiddleware(app.server.Handler()),
		ReadHeaderTimeout: readHeaderTimeout,
		IdleTimeout:       idleTimeout,
		WriteTimeout:      0, // SSE streams own their per-write deadlines.
	}
	if strings.TrimSpace(cfg.AdminAddr) != "" {
		app.adminServer = &http.Server{
			Addr:              cfg.AdminAddr,
			Handler:           newAdminHandler(),
			ReadHeaderTimeout: readHeaderTimeout,
			IdleTimeout:       idleTimeout,
			WriteTimeout:      adminWriteTimeout,
		}
	}

	app.observePoolMetrics()
	success = true
	return app, nil
}

func contextOrBackground(ctx context.Context) context.Context {
	if ctx == nil {
		return context.Background()
	}
	return ctx
}

func newOutboundHTTPClient() *http.Client {
	transport := &http.Transport{
		Proxy:                 http.ProxyFromEnvironment,
		DialContext:           (&net.Dialer{Timeout: outboundDialTimeout, KeepAlive: 30 * time.Second}).DialContext,
		TLSHandshakeTimeout:   outboundTLSHandshake,
		ResponseHeaderTimeout: outboundResponseHeader,
		ExpectContinueTimeout: time.Second,
		MaxIdleConns:          20,
		IdleConnTimeout:       90 * time.Second,
	}
	return &http.Client{
		Timeout:   outboundHTTPTimeout,
		Transport: transport,
	}
}

func newAdminHandler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/debug/pprof/", pprof.Index)
	mux.HandleFunc("/debug/pprof/cmdline", pprof.Cmdline)
	mux.HandleFunc("/debug/pprof/profile", pprof.Profile)
	mux.HandleFunc("/debug/pprof/symbol", pprof.Symbol)
	mux.HandleFunc("/debug/pprof/trace", pprof.Trace)
	mux.HandleFunc("/debug/pprof", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/debug/pprof/", http.StatusMovedPermanently)
	})
	for _, name := range []string{"allocs", "block", "goroutine", "heap", "mutex", "threadcreate"} {
		mux.Handle("/debug/pprof/"+name, pprof.Handler(name))
	}
	return mux
}

// writeDeadlineMiddleware applies a bounded 30 second write deadline to normal
// handlers while leaving SSE watch streams without a request-wide deadline.
// The sync.Hub sets its own per-write deadline on every SSE chunk.
func writeDeadlineMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		controller := http.NewResponseController(w)
		isWatch := r != nil && r.URL != nil && r.URL.Path == "/v1/sync/watch"
		if isWatch {
			_ = controller.SetWriteDeadline(time.Time{})
		} else {
			_ = controller.SetWriteDeadline(time.Now().Add(nonStreamWriteTimeout))
			defer func() { _ = controller.SetWriteDeadline(time.Time{}) }()
		}
		next.ServeHTTP(w, r)
	})
}

func (a *App) observePoolMetrics() {
	if a == nil || a.pool == nil || a.telemetry == nil || a.telemetry.Metrics == nil {
		return
	}
	stat := a.pool.Stat()
	metrics := a.telemetry.Metrics
	metrics.SetDBPoolUsage("acquired", float64(stat.AcquiredConns()))
	metrics.SetDBPoolUsage("idle", float64(stat.IdleConns()))
	metrics.SetDBPoolUsage("total", float64(stat.TotalConns()))
	metrics.SetDBPoolUsage("max", float64(stat.MaxConns()))
	metrics.SetDBPoolUsage("constructing", float64(stat.ConstructingConns()))
	metrics.SetDBPoolUsage("empty", float64(stat.EmptyAcquireCount()))
	metrics.SetDBPoolUsage("canceled", float64(stat.CanceledAcquireCount()))
}

func (a *App) maybeUpdateChangeLogLag(ctx context.Context) {
	if a == nil || a.pool == nil || a.telemetry == nil || a.telemetry.Metrics == nil {
		return
	}
	now := time.Now()
	a.lagMu.Lock()
	if !a.lastLagAt.IsZero() && now.Sub(a.lastLagAt) < changeLogLagInterval {
		a.lagMu.Unlock()
		return
	}
	a.lastLagAt = now
	a.lagMu.Unlock()

	queryCtx, cancel := context.WithTimeout(context.WithoutCancel(contextOrBackground(ctx)), time.Second)
	defer cancel()
	var lagSeconds float64
	if err := a.pool.QueryRow(queryCtx,
		`SELECT COALESCE(EXTRACT(EPOCH FROM (now() - MAX(created_at))), 0)::float8 FROM change_log`,
	).Scan(&lagSeconds); err != nil {
		return
	}
	if lagSeconds < 0 {
		lagSeconds = 0
	}
	a.telemetry.Metrics.SetChangeLogLag(time.Duration(lagSeconds * float64(time.Second)))
}

func (a *App) run(ctx context.Context, opts serveOptions) error {
	ctx = contextOrBackground(ctx)
	if err := ctx.Err(); err != nil {
		a.closeResources()
		return nil
	}

	if a.listener == nil {
		ln, err := net.Listen("tcp", a.cfg.Addr)
		if err != nil {
			a.closeResources()
			return fmt.Errorf("serve: listen on configured address: %w", err)
		}
		a.listener = ln
	}
	if a.adminServer != nil && a.adminListener == nil {
		ln, err := net.Listen("tcp", a.cfg.AdminAddr)
		if err != nil {
			a.closeResources()
			return fmt.Errorf("serve: listen on admin address: %w", err)
		}
		a.adminListener = ln
	}

	// The SSE changes listener runs whenever the server runs, even when the
	// notification worker is disabled.
	a.changesListener.Start(ctx)

	if a.worker != nil {
		a.workerDone = make(chan struct{})
		go func(done chan struct{}) {
			defer close(done)
			a.worker.Run(ctx)
		}(a.workerDone)
	}

	var adminErrCh chan error
	if a.adminServer != nil {
		adminErrCh = make(chan error, 1)
		go func(ch chan error) {
			err := a.adminServer.Serve(a.adminListener)
			if err != nil && !errors.Is(err, http.ErrServerClosed) {
				ch <- fmt.Errorf("admin server: %w", err)
				return
			}
			ch <- nil
		}(adminErrCh)
	}
	if opts.onReady != nil {
		opts.onReady(a)
	}

	serveErrCh := make(chan error, 1)
	go func(ch chan error) {
		err := a.httpServer.Serve(a.listener)
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			ch <- fmt.Errorf("http server: %w", err)
			return
		}
		ch <- nil
	}(serveErrCh)

	var runErr error
	serveDone := false
	adminDone := false
	select {
	case <-ctx.Done():
	case err := <-serveErrCh:
		serveDone = true
		if err != nil {
			runErr = err
		}
	case err := <-adminErrCh:
		adminDone = true
		if err != nil {
			runErr = err
		}
	}

	// Flip readiness before draining so load balancers can stop routing while
	// in-flight requests finish.
	a.server.SetDraining()
	if opts.onDrain != nil {
		opts.onDrain()
	}

	shutdownCtx, cancelShutdown := context.WithTimeout(context.Background(), shutdownTimeout)
	shutdownErr := a.httpServer.Shutdown(shutdownCtx)
	cancelShutdown()
	if shutdownErr != nil {
		if a.telemetry != nil && a.telemetry.Logger != nil {
			a.telemetry.Logger.Warn("http_shutdown_incomplete")
		}
		_ = a.httpServer.Close()
	}
	if a.adminServer != nil {
		adminCtx, cancelAdmin := context.WithTimeout(context.Background(), adminShutdownTimeout)
		adminShutdownErr := a.adminServer.Shutdown(adminCtx)
		cancelAdmin()
		if adminShutdownErr != nil {
			_ = a.adminServer.Close()
		}
	}
	if !serveDone {
		select {
		case err := <-serveErrCh:
			_ = err
		case <-time.After(2 * time.Second):
			_ = a.httpServer.Close()
		}
	}
	if adminErrCh != nil && !adminDone {
		select {
		case err := <-adminErrCh:
			_ = err
		case <-time.After(2 * time.Second):
		}
	}

	a.closeResources()
	return runErr
}

func (a *App) closeResources() {
	if a == nil {
		return
	}
	a.closeOnce.Do(func() {
		if a.changesListener != nil {
			a.changesListener.Stop()
		}
		if a.worker != nil {
			a.worker.Stop()
			if a.workerDone != nil {
				<-a.workerDone
			}
		}
		if a.adminListener != nil {
			_ = a.adminListener.Close()
		}
		if a.listener != nil {
			_ = a.listener.Close()
		}
		if a.adminServer != nil {
			_ = a.adminServer.Close()
		}
		if a.httpServer != nil {
			_ = a.httpServer.Close()
		}
		if a.verifierHTTPClient != nil {
			a.verifierHTTPClient.CloseIdleConnections()
		}
		if a.adminHTTPClient != nil {
			a.adminHTTPClient.CloseIdleConnections()
		}
		if a.pool != nil {
			a.pool.Close()
		}
		if a.telemetry != nil && a.telemetry.Shutdown != nil {
			telCtx, cancel := context.WithTimeout(context.Background(), telemetryShutdownWindow)
			_ = a.telemetry.Shutdown(telCtx)
			cancel()
		}
	})
}

var sqlWhitespaceRe = regexp.MustCompile(`\s+`)

// sanitizeSQL normalises query text for telemetry: PostgreSQL string literals
// (standard, E'...' escape strings and $tag$...$tag$ dollar-quoted strings) are
// replaced with a placeholder, whitespace is collapsed and the result is
// bounded without splitting UTF-8. Bind arguments are never included.
func sanitizeSQL(sql string) string {
	var b strings.Builder
	b.Grow(len(sql))
	for i := 0; i < len(sql); {
		c := sql[i]
		if c == '$' {
			if tag, ok := dollarQuoteTag(sql[i:]); ok {
				rest := sql[i+len(tag):]
				if end := strings.Index(rest, tag); end >= 0 {
					b.WriteString("'?'")
					i += len(tag) + end + len(tag)
					continue
				}
				// Unterminated dollar quote: redact the remainder.
				b.WriteString("'?'")
				break
			}
		}
		if c == '\'' || ((c == 'E' || c == 'e') && i+1 < len(sql) && sql[i+1] == '\'' && (i == 0 || !isSQLWordChar(sql[i-1]))) {
			escaped := c != '\''
			if escaped {
				i++
			}
			i++ // opening quote
			for i < len(sql) {
				if escaped && sql[i] == '\\' {
					i += 2
					continue
				}
				if sql[i] == '\'' {
					if i+1 < len(sql) && sql[i+1] == '\'' {
						i += 2
						continue
					}
					i++
					break
				}
				i++
			}
			b.WriteString("'?'")
			continue
		}
		b.WriteByte(c)
		i++
	}
	clean := sqlWhitespaceRe.ReplaceAllString(strings.TrimSpace(b.String()), " ")
	const maxLen = 1024
	if len(clean) > maxLen {
		clean = clean[:maxLen]
		for len(clean) > 0 && !utf8.ValidString(clean) {
			clean = clean[:len(clean)-1]
		}
	}
	return clean
}

func dollarQuoteTag(s string) (string, bool) {
	if len(s) < 2 || s[0] != '$' {
		return "", false
	}
	if s[1] == '$' {
		return "$$", true
	}
	if !isSQLTagStartChar(s[1]) {
		return "", false
	}
	i := 2
	for i < len(s) && isSQLTagChar(s[i]) {
		i++
	}
	if i < len(s) && s[i] == '$' {
		return s[:i+1], true
	}
	return "", false
}

func isSQLWordChar(c byte) bool {
	return c == '_' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

func isSQLTagStartChar(c byte) bool {
	return c == '_' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

func isSQLTagChar(c byte) bool {
	return isSQLTagStartChar(c) || (c >= '0' && c <= '9')
}

func newOTelPGXTracer() *otelpgx.Tracer {
	return otelpgx.NewTracer(
		otelpgx.WithDisableConnectionDetailsInAttributes(),
		// Query errors can embed row values (for example duplicate-key
		// details). Never record raw error text on DB spans; the sanitizing
		// tracer marks failures with an empty status description instead.
		otelpgx.WithSpanErrorFilter(func(error) bool { return false }),
	)
}

type sanitizingTracer struct {
	*otelpgx.Tracer
}

func newSanitizingTracer(inner *otelpgx.Tracer) pgx.QueryTracer {
	return &sanitizingTracer{Tracer: inner}
}

func (t *sanitizingTracer) TraceQueryStart(ctx context.Context, conn *pgx.Conn, data pgx.TraceQueryStartData) context.Context {
	data.SQL = sanitizeSQL(data.SQL)
	data.Args = nil
	return t.Tracer.TraceQueryStart(ctx, conn, data)
}

func markDBSpanError(ctx context.Context, err error) {
	if err == nil {
		return
	}
	if span := trace.SpanFromContext(ctx); span.IsRecording() {
		// Empty description: error text can contain row values, so it must
		// never be recorded on the span or as an exception event.
		span.SetStatus(codes.Error, "")
	}
}

func (t *sanitizingTracer) TraceQueryEnd(ctx context.Context, conn *pgx.Conn, data pgx.TraceQueryEndData) {
	// The inner tracer ends the span, so mark failure before delegating.
	markDBSpanError(ctx, data.Err)
	t.Tracer.TraceQueryEnd(ctx, conn, data)
}

func (t *sanitizingTracer) TraceBatchEnd(ctx context.Context, conn *pgx.Conn, data pgx.TraceBatchEndData) {
	markDBSpanError(ctx, data.Err)
	t.Tracer.TraceBatchEnd(ctx, conn, data)
}

func (t *sanitizingTracer) TraceBatchQuery(ctx context.Context, conn *pgx.Conn, data pgx.TraceBatchQueryData) {
	data.SQL = sanitizeSQL(data.SQL)
	data.Args = nil
	t.Tracer.TraceBatchQuery(ctx, conn, data)
}

func (t *sanitizingTracer) TracePrepareStart(ctx context.Context, conn *pgx.Conn, data pgx.TracePrepareStartData) context.Context {
	data.SQL = sanitizeSQL(data.SQL)
	return t.Tracer.TracePrepareStart(ctx, conn, data)
}

func (t *sanitizingTracer) TracePrepareEnd(ctx context.Context, conn *pgx.Conn, data pgx.TracePrepareEndData) {
	markDBSpanError(ctx, data.Err)
	t.Tracer.TracePrepareEnd(ctx, conn, data)
}

func (t *sanitizingTracer) TraceCopyFromEnd(ctx context.Context, conn *pgx.Conn, data pgx.TraceCopyFromEndData) {
	markDBSpanError(ctx, data.Err)
	t.Tracer.TraceCopyFromEnd(ctx, conn, data)
}
