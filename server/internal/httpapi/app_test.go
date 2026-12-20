package httpapi

import (
	"context"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"runtime"
	"strings"
	"testing"
	"time"

	"errors"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	dto "github.com/prometheus/client_model/go"
)

func lifecycleConfig(dsn, addr string) config.Config {
	return config.Config{
		Addr:                   addr,
		DatabaseURL:            dsn,
		PublicURL:              "https://teilo.example.com",
		AuthIssuer:             "https://auth.example.com/auth/v1",
		AuthJWKSURL:            "https://auth.example.com/auth/v1/.well-known/jwks.json",
		AuthAudience:           "authenticated",
		SupabaseURL:            "https://auth.example.com",
		SupabasePublishableKey: "publishable-key-placeholder",
		SupabaseSecretKey:      "secret-key-placeholder",
		WorkerEnabled:          false,
		LogLevel:               "debug",
		LogFormat:              "json",
		RateLimitDefault:       600,
		RateLimitMutations:     120,
		RateLimitInviteAccept:  20,
		RateLimitConfig:        120,
		ChangeLogRetentionDays: 90,
	}
}

func lifecycleSchemaDSN(t *testing.T, pool *pgxpool.Pool) string {
	t.Helper()
	connCfg := pool.Config().ConnConfig
	schema := connCfg.RuntimeParams["search_path"]
	if schema == "" {
		t.Fatal("test pool has no search_path runtime param")
	}
	parsed, err := url.Parse(connCfg.ConnString())
	if err != nil {
		t.Fatalf("parse test DSN: %v", err)
	}
	query := parsed.Query()
	query.Set("search_path", schema)
	parsed.RawQuery = query.Encode()
	return parsed.String()
}

func lifecycleHTTPClient() *http.Client {
	return &http.Client{
		Timeout:   2 * time.Second,
		Transport: &http.Transport{Proxy: nil},
	}
}

func waitForHTTPStatus(t *testing.T, client *http.Client, target string, want int, timeout time.Duration) string {
	t.Helper()
	deadline := time.Now().Add(timeout)
	var lastStatus int
	var lastBody string
	var lastErr error
	for {
		resp, err := client.Get(target)
		if err == nil {
			data, _ := io.ReadAll(resp.Body)
			_ = resp.Body.Close()
			lastStatus = resp.StatusCode
			lastBody = string(data)
			if resp.StatusCode == want {
				return lastBody
			}
		} else {
			lastErr = err
		}
		if time.Now().After(deadline) {
			t.Fatalf("GET %s status = %d body=%q err=%v, want %d within %s", target, lastStatus, lastBody, lastErr, want, timeout)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func startLifecycleServer(t *testing.T, cfg config.Config, opts serveOptions) (string, context.CancelFunc, <-chan error) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen random port: %v", err)
	}
	if opts.listener == nil {
		opts.listener = ln
	}
	if strings.TrimSpace(cfg.Addr) == "" {
		cfg.Addr = ln.Addr().String()
	}
	ctx, cancel := context.WithCancel(context.Background())
	errCh := make(chan error, 1)
	go func() {
		errCh <- serve(ctx, cfg, "test-version", opts)
	}()
	return ln.Addr().String(), cancel, errCh
}

func waitForServeExit(t *testing.T, cancel context.CancelFunc, errCh <-chan error) {
	t.Helper()
	cancel()
	select {
	case err := <-errCh:
		if err != nil {
			t.Fatalf("serve returned error = %v, want nil on context cancel", err)
		}
	case <-time.After(8 * time.Second):
		t.Fatal("serve did not return within shutdown timeout")
	}
}

func TestServeLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	client := lifecycleHTTPClient()
	t.Cleanup(client.CloseIdleConnections)

	baselineGoroutines := runtime.NumGoroutine()

	drainStarted := make(chan struct{})
	releaseDrain := make(chan struct{})
	cfg := lifecycleConfig(dsn, "")
	addr, cancel, errCh := startLifecycleServer(t, cfg, serveOptions{
		onDrain: func() {
			close(drainStarted)
			<-releaseDrain
		},
	})

	waitForHTTPStatus(t, client, "http://"+addr+"/readyz", http.StatusOK, 5*time.Second)
	waitForHTTPStatus(t, client, "http://"+addr+"/healthz", http.StatusOK, 5*time.Second)
	metrics := waitForHTTPStatus(t, client, "http://"+addr+"/metrics", http.StatusOK, 5*time.Second)
	if !strings.Contains(metrics, "teilo_db_pool_usage") {
		t.Errorf("metrics missing teilo_db_pool_usage: %s", metrics)
	}
	if !strings.Contains(metrics, "teilo_change_log_lag_seconds") {
		t.Errorf("metrics missing teilo_change_log_lag_seconds: %s", metrics)
	}

	cancel()
	select {
	case <-drainStarted:
	case <-time.After(5 * time.Second):
		t.Fatal("shutdown did not begin draining after cancel")
	}
	body := waitForHTTPStatus(t, client, "http://"+addr+"/readyz", http.StatusServiceUnavailable, 2*time.Second)
	if !strings.Contains(body, "service_unavailable") {
		t.Errorf("draining readyz body = %q, want service_unavailable problem", body)
	}
	close(releaseDrain)

	select {
	case err := <-errCh:
		if err != nil {
			t.Fatalf("serve returned error = %v, want nil on context cancel", err)
		}
	case <-time.After(8 * time.Second):
		t.Fatal("serve did not exit after drain release")
	}

	client.CloseIdleConnections()
	if conn, err := net.DialTimeout("tcp", addr, 200*time.Millisecond); err == nil {
		_ = conn.Close()
		t.Fatal("listener still accepts connections after shutdown")
	}

	deadline := time.Now().Add(3 * time.Second)
	for {
		current := runtime.NumGoroutine()
		if current <= baselineGoroutines+2 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("leaked goroutines after shutdown: before=%d after=%d", baselineGoroutines, current)
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func TestAdminListenerLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	client := lifecycleHTTPClient()
	t.Cleanup(client.CloseIdleConnections)

	cfg := lifecycleConfig(dsn, "")
	cfg.AdminAddr = "127.0.0.1:0"
	adminAddrCh := make(chan string, 1)
	addr, cancel, errCh := startLifecycleServer(t, cfg, serveOptions{
		onReady: func(app *App) {
			if app.adminListener == nil {
				adminAddrCh <- ""
				return
			}
			adminAddrCh <- app.adminListener.Addr().String()
		},
	})

	waitForHTTPStatus(t, client, "http://"+addr+"/readyz", http.StatusOK, 5*time.Second)
	var adminAddr string
	select {
	case adminAddr = <-adminAddrCh:
	case <-time.After(2 * time.Second):
		t.Fatal("admin listener was not started")
	}
	if adminAddr == "" {
		t.Fatal("admin listener address is empty")
	}
	adminBase := "http://" + adminAddr
	pprofBody := waitForHTTPStatus(t, client, adminBase+"/debug/pprof/", http.StatusOK, 3*time.Second)
	if !strings.Contains(pprofBody, "goroutine") {
		t.Errorf("pprof index missing goroutine profile: %q", pprofBody)
	}
	waitForHTTPStatus(t, client, adminBase+"/debug/pprof/goroutine?debug=1", http.StatusOK, 3*time.Second)

	resp, err := client.Get(adminBase + "/metrics")
	if err != nil {
		t.Fatalf("GET admin /metrics: %v", err)
	}
	_, _ = io.Copy(io.Discard, resp.Body)
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusNotFound {
		t.Errorf("admin /metrics status = %d, want 404 (metrics stay on main port)", resp.StatusCode)
	}

	waitForServeExit(t, cancel, errCh)
	client.CloseIdleConnections()
	if conn, err := net.DialTimeout("tcp", adminAddr, 200*time.Millisecond); err == nil {
		_ = conn.Close()
		t.Fatal("admin listener still accepts connections after shutdown")
	}
}

func TestNoAdminListenerByDefaultLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	cfg := lifecycleConfig(dsn, ":0")
	app, err := newApp(cfg, "test-version", serveOptions{})
	if err != nil {
		t.Fatalf("newApp error = %v", err)
	}
	t.Cleanup(app.closeResources)
	if app.adminServer != nil || app.adminListener != nil {
		t.Fatalf("default admin listener = server:%v listener:%v, want both nil", app.adminServer != nil, app.adminListener != nil)
	}
}

func seedWorkerRows(t *testing.T, pool *pgxpool.Pool, outboxType string) (outboxID int64, deleteUserID uuid.UUID) {
	t.Helper()
	ctx := context.Background()
	actorID := uuid.New()
	deleteUserID = uuid.New()
	groupID := uuid.New()
	for _, profile := range []struct {
		id   uuid.UUID
		name string
	}{
		{actorID, "Alice"},
		{deleteUserID, "Bob"},
	} {
		if _, err := pool.Exec(ctx, `
			INSERT INTO profiles (id, email, display_name, avatar_color, locale)
			VALUES ($1, $2, $3, 1, 'en')`,
			profile.id, strings.ToLower(profile.name)+"@example.com", profile.name); err != nil {
			t.Fatalf("insert profile %s: %v", profile.name, err)
		}
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO groups (id, name, currency, icon, color, created_by)
		VALUES ($1, 'Trip', 'EUR', 'travel', 1, $2)`, groupID, actorID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if err := pool.QueryRow(ctx, `
		INSERT INTO notification_outbox (type, group_id, actor_id, payload, available_at)
		VALUES ($1, $2, $3, '{}'::jsonb, now())
		RETURNING id`, outboxType, groupID, actorID).Scan(&outboxID); err != nil {
		t.Fatalf("insert outbox row: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO account_deletion_jobs (user_id, requested_at, available_at)
		VALUES ($1, now(), now())`, deleteUserID); err != nil {
		t.Fatalf("insert deletion job: %v", err)
	}
	return outboxID, deleteUserID
}

func TestWorkerDisabledLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	client := lifecycleHTTPClient()
	t.Cleanup(client.CloseIdleConnections)

	outboxID, deleteUserID := seedWorkerRows(t, pool, "expense_added")
	cfg := lifecycleConfig(dsn, "")
	cfg.WorkerEnabled = false
	appCh := make(chan *App, 1)
	addr, cancel, errCh := startLifecycleServer(t, cfg, serveOptions{
		onReady: func(app *App) { appCh <- app },
	})
	waitForHTTPStatus(t, client, "http://"+addr+"/readyz", http.StatusOK, 5*time.Second)
	app := <-appCh
	if app.worker != nil {
		t.Fatal("worker constructed while TEILO_WORKER_ENABLED=false")
	}
	deadline := time.Now().Add(3 * time.Second)
	for !app.changesListener.Connected() {
		if time.Now().After(deadline) {
			t.Fatal("SSE changes listener did not connect while worker was disabled")
		}
		time.Sleep(20 * time.Millisecond)
	}

	// A request runs the wake/sweep hooks. With the worker disabled, neither
	// the outbox row nor the due deletion job may be drained.
	waitForHTTPStatus(t, client, "http://"+addr+"/healthz", http.StatusOK, 2*time.Second)
	time.Sleep(400 * time.Millisecond)

	var outboxProcessed *time.Time
	if err := pool.QueryRow(context.Background(),
		`SELECT processed_at FROM notification_outbox WHERE id = $1`, outboxID).Scan(&outboxProcessed); err != nil {
		t.Fatalf("load outbox row: %v", err)
	}
	if outboxProcessed != nil {
		t.Fatal("outbox row was processed while worker was disabled")
	}
	var deletionCompleted *time.Time
	if err := pool.QueryRow(context.Background(),
		`SELECT completed_at FROM account_deletion_jobs WHERE user_id = $1`, deleteUserID).Scan(&deletionCompleted); err != nil {
		t.Fatalf("load deletion job: %v", err)
	}
	if deletionCompleted != nil {
		t.Fatal("deletion job was completed while worker was disabled")
	}
	waitForServeExit(t, cancel, errCh)
}

func TestWorkerEnabledLifecycle(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := lifecycleSchemaDSN(t, pool)
	client := lifecycleHTTPClient()
	t.Cleanup(client.CloseIdleConnections)

	adminCalls := make(chan string, 4)
	adminServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodDelete && strings.HasPrefix(r.URL.Path, "/auth/v1/admin/users/") {
			adminCalls <- r.URL.Path
			w.WriteHeader(http.StatusOK)
			return
		}
		w.WriteHeader(http.StatusNotFound)
	}))
	t.Cleanup(adminServer.Close)

	outboxID, deleteUserID := seedWorkerRows(t, pool, "expense_added")
	cfg := lifecycleConfig(dsn, "")
	cfg.WorkerEnabled = true
	cfg.SupabaseURL = adminServer.URL
	appCh := make(chan *App, 1)
	addr, cancel, errCh := startLifecycleServer(t, cfg, serveOptions{
		onReady: func(app *App) { appCh <- app },
	})
	waitForHTTPStatus(t, client, "http://"+addr+"/readyz", http.StatusOK, 5*time.Second)
	app := <-appCh
	if app.worker == nil {
		t.Fatal("worker not constructed while TEILO_WORKER_ENABLED=true")
	}
	waitForHTTPStatus(t, client, "http://"+addr+"/healthz", http.StatusOK, 2*time.Second)

	deadline := time.Now().Add(5 * time.Second)
	for {
		var processed *time.Time
		var lastError *string
		err := pool.QueryRow(context.Background(),
			`SELECT processed_at, last_error FROM notification_outbox WHERE id = $1`, outboxID).
			Scan(&processed, &lastError)
		if err != nil {
			t.Fatalf("load outbox row: %v", err)
		}
		if processed != nil {
			if lastError == nil || *lastError != "push_disabled" {
				t.Fatalf("outbox last_error = %v, want push_disabled", lastError)
			}
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("worker did not drain outbox row after wake")
		}
		time.Sleep(20 * time.Millisecond)
	}

	for {
		var completed *time.Time
		err := pool.QueryRow(context.Background(),
			`SELECT completed_at FROM account_deletion_jobs WHERE user_id = $1`, deleteUserID).Scan(&completed)
		if err != nil {
			t.Fatalf("load deletion job: %v", err)
		}
		if completed != nil {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("worker did not complete deletion job after wake")
		}
		time.Sleep(20 * time.Millisecond)
	}
	select {
	case path := <-adminCalls:
		if path != "/auth/v1/admin/users/"+deleteUserID.String() {
			t.Errorf("admin delete path = %q, want user id path", path)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("Supabase admin client was not called for deletion job")
	}
	waitForServeExit(t, cancel, errCh)
}

func TestServeInvalidDSNDoesNotLeakSecret(t *testing.T) {
	const secret = "synthetic-dsn-secret-value"
	cases := []struct {
		name string
		dsn  string
	}{
		{name: "url", dsn: "postgres://teilo:" + secret + "@127.0.0.1:notaport/teilo_test?sslmode=disable"},
		{name: "keyword", dsn: "host=127.0.0.1 port=notaport user=teilo password=" + secret + " dbname=teilo"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			cfg := lifecycleConfig(tc.dsn, "127.0.0.1:0")
			err := Serve(context.Background(), cfg, "test-version")
			if err == nil {
				t.Fatal("Serve with malformed database URL error = nil, want error")
			}
			if !strings.Contains(err.Error(), "invalid connection string") {
				t.Errorf("error = %q, want safe invalid connection string message", err)
			}
			if strings.Contains(err.Error(), secret) {
				t.Fatalf("error leaked database secret: %q", err)
			}
		})
	}
}

func TestPullSyncObservesMetrics(t *testing.T) {
	pool := testdb.NewPool(t)
	api := newTestAPI(t, testConfig(), pool, Hooks{})
	rec := doRequest(t, api.srv.Handler(), http.MethodGet, "/v1/sync", "", authHeaders(""))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /v1/sync status = %d, body=%s", rec.Code, rec.Body.String())
	}
	durationMetric := &dto.Metric{}
	if err := api.tel.Metrics.SyncPullDuration.Write(durationMetric); err != nil {
		t.Fatalf("write sync pull duration metric: %v", err)
	}
	if got := durationMetric.GetHistogram().GetSampleCount(); got != 1 {
		t.Errorf("sync pull duration samples = %d, want 1", got)
	}
	batchMetric := &dto.Metric{}
	if err := api.tel.Metrics.SyncPullBatchSize.Write(batchMetric); err != nil {
		t.Fatalf("write sync pull batch metric: %v", err)
	}
	if got := batchMetric.GetHistogram().GetSampleCount(); got != 1 {
		t.Errorf("sync pull batch samples = %d, want 1", got)
	}
}

type deadlineResponseWriter struct {
	header   http.Header
	deadline time.Time
	code     int
}

func (w *deadlineResponseWriter) Header() http.Header { return w.header }
func (w *deadlineResponseWriter) WriteHeader(code int) {
	w.code = code
}
func (w *deadlineResponseWriter) Write(data []byte) (int, error) { return len(data), nil }
func (w *deadlineResponseWriter) SetWriteDeadline(deadline time.Time) error {
	w.deadline = deadline
	return nil
}

func TestWriteDeadlineMiddleware(t *testing.T) {
	cases := []struct {
		path       string
		wantBudget bool
	}{
		{path: "/v1/me", wantBudget: true},
		{path: "/v1/sync/watch", wantBudget: false},
	}
	for _, tc := range cases {
		t.Run(tc.path, func(t *testing.T) {
			rec := &deadlineResponseWriter{header: http.Header{}}
			var observed time.Time
			handler := writeDeadlineMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				observed = rec.deadline
				w.WriteHeader(http.StatusNoContent)
			}))
			req := httptest.NewRequest(http.MethodGet, tc.path, nil)
			handler.ServeHTTP(rec, req)
			if tc.wantBudget {
				if observed.IsZero() {
					t.Fatal("non-SSE request has no write deadline")
				}
				budget := time.Until(observed)
				if budget < 25*time.Second || budget > 35*time.Second {
					t.Fatalf("non-SSE write deadline budget = %s, want about 30s", budget)
				}
				if rec.deadline.IsZero() == false {
					t.Fatal("write deadline was not cleared after non-SSE handler")
				}
			} else {
				if !observed.IsZero() {
					t.Fatalf("SSE request write deadline = %s, want zero (no deadline)", observed)
				}
			}
		})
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

type failingListener struct {
	err error
}

func (l *failingListener) Accept() (net.Conn, error) { return nil, l.err }

func (l *failingListener) Close() error { return nil }

func (l *failingListener) Addr() net.Addr { return &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)} }

func cancelledContext() context.Context {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	return ctx
}
