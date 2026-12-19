package httpapi

import (
	"context"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"runtime"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/ratelimit"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	testUserAltID  = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f"
	testUserThird  = "0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f"
	testTokenAlice = "alice-test-token"
	testTokenBob   = "bob-test-token"
	testTokenCarol = "carol-test-token"
)

type multiUserVerifier struct {
	users map[string]auth.Claims
}

func newMultiUserVerifier() multiUserVerifier {
	return multiUserVerifier{users: map[string]auth.Claims{
		testTokenAlice: claimsFor(testUUIDv7),
		testTokenBob:   claimsFor(testUUIDv7Alt),
		testTokenCarol: claimsFor(testUserAltID),
	}}
}

func claimsFor(userID string) auth.Claims {
	return auth.Claims{
		UserID:      uuid.MustParse(userID),
		Email:       "user@example.com",
		DisplayName: "Test User",
		Locale:      "en",
		Role:        "authenticated",
	}
}

func (v multiUserVerifier) Verify(_ context.Context, rawJWT string) (auth.Claims, error) {
	claims, ok := v.users[rawJWT]
	if !ok {
		return auth.Claims{}, auth.ErrUnauthorized
	}
	return claims, nil
}

func rateLimitTestConfig() config.Config {
	cfg := testConfig()
	cfg.RateLimitDefault = 600
	cfg.RateLimitMutations = 120
	cfg.RateLimitInviteAccept = 20
	cfg.RateLimitConfig = 120
	return cfg
}

func newRateLimitedTestAPI(t *testing.T, cfg config.Config, verifier auth.Verifier, limiter *ratelimit.Limiter, opts ...RateLimitOptions) *testAPI {
	t.Helper()
	if verifier == nil {
		verifier = fakeVerifier{}
	}
	tel, err := obs.New(config.Config{LogLevel: "debug", LogFormat: "json"}, "test")
	if err != nil {
		t.Fatalf("obs.New: %v", err)
	}
	t.Cleanup(func() { _ = tel.Shutdown(context.Background()) })
	logs := &safeBuffer{}
	tel.Logger = slog.New(slog.NewJSONHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	hooks := NewRateLimitHooks(cfg, limiter, tel, opts...)
	srv := New(cfg, (*pgxpool.Pool)(nil), Dependencies{
		Telemetry: tel,
		Verifier:  verifier,
		Hooks:     hooks,
	})
	return &testAPI{srv: srv, tel: tel, logs: logs}
}

func doRequestFrom(t *testing.T, h http.Handler, method, target, body, remoteAddr string, headers map[string]string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(method, target, strings.NewReader(body))
	if body == "" {
		req.Body = http.NoBody
		req.ContentLength = 0
	}
	if remoteAddr != "" {
		req.RemoteAddr = remoteAddr
	}
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func bearerIdempotencyHeaders(token, idempotencyKey string) map[string]string {
	headers := map[string]string{"Authorization": "Bearer " + token}
	if idempotencyKey != "" {
		headers["Idempotency-Key"] = idempotencyKey
	}
	return headers
}

func rateLimitMetricValue(t *testing.T, tel *obs.Telemetry, bucket string) float64 {
	t.Helper()
	families, err := tel.Registry.Gather()
	if err != nil {
		t.Fatalf("Gather: %v", err)
	}
	var total float64
	for _, mf := range families {
		if mf.GetName() != "teilo_rate_limit_hits_total" {
			continue
		}
		for _, metric := range mf.GetMetric() {
			match := false
			for _, label := range metric.GetLabel() {
				if label.GetName() == "bucket" && label.GetValue() == bucket {
					match = true
				}
			}
			if match && metric.GetCounter() != nil {
				total += metric.GetCounter().GetValue()
			}
		}
	}
	return total
}

func TestPublicConfigRateLimitRunsBeforeAuthPerIP(t *testing.T) {
	cfg := rateLimitTestConfig()
	cfg.RateLimitConfig = 20
	now := time.Unix(1_700_000_000, 0)
	limiter := ratelimit.New(func() time.Time { return now })
	api := newRateLimitedTestAPI(t, cfg, nil, limiter)
	handler := api.srv.Handler()
	const rawIP = "203.0.113.25"
	const remoteAddr = rawIP + ":4321"

	for i := 0; i < 20; i++ {
		rec := doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", remoteAddr, nil)
		if rec.Code != http.StatusOK {
			t.Fatalf("config request %d status = %d, want 200; body=%s", i, rec.Code, rec.Body.String())
		}
	}
	rec := doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", remoteAddr, nil)
	assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
	if got := rec.Header().Get("Retry-After"); got != "3" {
		t.Fatalf("Retry-After = %q, want %q", got, "3")
	}
	if strings.Contains(rec.Body.String(), rawIP) {
		t.Fatalf("problem body leaked raw IP: %s", rec.Body.String())
	}
	if got := rateLimitMetricValue(t, api.tel, "config"); got != 1 {
		t.Fatalf("rate limit metric config = %v, want 1", got)
	}
	if logs := api.logs.String(); strings.Contains(logs, rawIP) {
		t.Fatalf("logs leaked raw IP: %s", logs)
	}

	// A different client IP has an independent bucket.
	rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "198.51.100.9:9999", nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("other IP config status = %d, want 200; body=%s", rec.Code, rec.Body.String())
	}

	// Health and docs are exempt even after the public budget is exhausted.
	for _, target := range []string{"/healthz", "/docs", "/api/openapi.yaml"} {
		rec = doRequestFrom(t, handler, http.MethodGet, target, "", remoteAddr, nil)
		if rec.Code != http.StatusOK {
			t.Fatalf("exempt route %s status = %d, want 200; body=%s", target, rec.Code, rec.Body.String())
		}
	}
	rec = doRequestFrom(t, handler, http.MethodGet, "/readyz", "", remoteAddr, nil)
	if rec.Code == http.StatusTooManyRequests {
		t.Fatal("readyz was rate limited")
	}

	// Other public routes use their own per-IP bucket.
	for i := 0; i < 20; i++ {
		rec = doRequestFrom(t, handler, http.MethodGet, "/join/"+testSecret, "", remoteAddr, nil)
		if rec.Code != http.StatusOK {
			t.Fatalf("join request %d status = %d, want 200; body=%s", i, rec.Code, rec.Body.String())
		}
	}
	rec = doRequestFrom(t, handler, http.MethodGet, "/join/"+testSecret, "", remoteAddr, nil)
	assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
	if got := rateLimitMetricValue(t, api.tel, "public"); got != 1 {
		t.Fatalf("rate limit metric public = %v, want 1", got)
	}

	// A non-public route is not limited by the public IP bucket before auth.
	rec = doRequestFrom(t, handler, http.MethodGet, "/v1/me", "", remoteAddr, nil)
	assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")
}

func TestPostAuthDefaultRateLimitIsPerUser(t *testing.T) {
	cfg := rateLimitTestConfig()
	cfg.RateLimitDefault = 3
	now := time.Unix(1_700_000_000, 0)
	limiter := ratelimit.New(func() time.Time { return now })
	api := newRateLimitedTestAPI(t, cfg, newMultiUserVerifier(), limiter)
	handler := api.srv.Handler()
	const remoteAddr = "192.0.2.50:1234"

	for i := 0; i < 3; i++ {
		rec := doRequestFrom(t, handler, http.MethodGet, "/v1/me", "", remoteAddr, bearerIdempotencyHeaders(testTokenAlice, ""))
		if rec.Code == http.StatusTooManyRequests {
			t.Fatalf("alice request %d was rate limited early; body=%s", i, rec.Body.String())
		}
	}
	rec := doRequestFrom(t, handler, http.MethodGet, "/v1/me", "", remoteAddr, bearerIdempotencyHeaders(testTokenAlice, ""))
	assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
	retryAfter, err := strconv.Atoi(rec.Header().Get("Retry-After"))
	if err != nil || retryAfter < 1 {
		t.Fatalf("Retry-After = %q, want positive integer", rec.Header().Get("Retry-After"))
	}
	if got := rateLimitMetricValue(t, api.tel, "default"); got != 1 {
		t.Fatalf("rate limit metric default = %v, want 1", got)
	}

	// Another user from the same IP has an independent bucket.
	rec = doRequestFrom(t, handler, http.MethodGet, "/v1/me", "", remoteAddr, bearerIdempotencyHeaders(testTokenBob, ""))
	if rec.Code == http.StatusTooManyRequests {
		t.Fatalf("bob was rate limited by alice's bucket; body=%s", rec.Body.String())
	}
}

func TestPostAuthMutationAndInviteAcceptBuckets(t *testing.T) {
	t.Run("mutations", func(t *testing.T) {
		cfg := rateLimitTestConfig()
		cfg.RateLimitDefault = 10
		cfg.RateLimitMutations = 2
		now := time.Unix(1_700_000_000, 0)
		limiter := ratelimit.New(func() time.Time { return now })
		api := newRateLimitedTestAPI(t, cfg, newMultiUserVerifier(), limiter)
		handler := api.srv.Handler()
		const remoteAddr = "192.0.2.60:1234"

		for i := 0; i < 2; i++ {
			rec := doRequestFrom(t, handler, http.MethodPost, "/v1/groups", "{}", remoteAddr,
				bearerIdempotencyHeaders(testTokenAlice, testUUIDv7))
			if rec.Code == http.StatusTooManyRequests {
				t.Fatalf("alice mutation %d was rate limited early; body=%s", i, rec.Body.String())
			}
		}
		rec := doRequestFrom(t, handler, http.MethodPost, "/v1/groups", "{}", remoteAddr,
			bearerIdempotencyHeaders(testTokenAlice, testUUIDv7))
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		if got := rateLimitMetricValue(t, api.tel, "mutations"); got != 1 {
			t.Fatalf("rate limit metric mutations = %v, want 1", got)
		}

		// Mutation and default buckets are separate.
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/me", "", remoteAddr,
			bearerIdempotencyHeaders(testTokenAlice, ""))
		if rec.Code == http.StatusTooManyRequests {
			t.Fatalf("default bucket was affected by exhausted mutation bucket; body=%s", rec.Body.String())
		}

		// Another user has an independent mutation bucket.
		rec = doRequestFrom(t, handler, http.MethodPost, "/v1/groups", "{}", remoteAddr,
			bearerIdempotencyHeaders(testTokenBob, testUUIDv7Alt))
		if rec.Code == http.StatusTooManyRequests {
			t.Fatalf("bob was rate limited by alice's mutation bucket; body=%s", rec.Body.String())
		}
	})

	t.Run("invite accept", func(t *testing.T) {
		cfg := rateLimitTestConfig()
		cfg.RateLimitDefault = 10
		cfg.RateLimitInviteAccept = 2
		now := time.Unix(1_700_000_000, 0)
		limiter := ratelimit.New(func() time.Time { return now })
		api := newRateLimitedTestAPI(t, cfg, newMultiUserVerifier(), limiter)
		handler := api.srv.Handler()
		const remoteAddr = "192.0.2.70:1234"
		target := "/v1/invites/" + testSecret + "/accept"

		for i := 0; i < 2; i++ {
			rec := doRequestFrom(t, handler, http.MethodPost, target, "{}", remoteAddr,
				bearerIdempotencyHeaders(testTokenAlice, testUUIDv7))
			if rec.Code == http.StatusTooManyRequests {
				t.Fatalf("alice invite accept %d was rate limited early; body=%s", i, rec.Body.String())
			}
		}
		rec := doRequestFrom(t, handler, http.MethodPost, target, "{}", remoteAddr,
			bearerIdempotencyHeaders(testTokenAlice, testUUIDv7))
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		if got := rateLimitMetricValue(t, api.tel, "invite_accept"); got != 1 {
			t.Fatalf("rate limit metric invite_accept = %v, want 1", got)
		}
		if retryAfter, err := strconv.Atoi(rec.Header().Get("Retry-After")); err != nil || retryAfter < 1 {
			t.Fatalf("Retry-After = %q, want positive integer", rec.Header().Get("Retry-After"))
		}
		if strings.Contains(rec.Body.String(), testSecret) {
			t.Fatalf("problem body leaked invite token: %s", rec.Body.String())
		}
		if logs := api.logs.String(); strings.Contains(logs, testSecret) {
			t.Fatalf("logs leaked invite token: %s", logs)
		}

		// Unauthenticated invite acceptance is rejected before the post-auth
		// limiter and does not share the authenticated bucket.
		rec = doRequestFrom(t, handler, http.MethodPost, target, "{}", remoteAddr, nil)
		assertProblem(t, rec, http.StatusUnauthorized, "unauthorized")

		// Another authenticated user has an independent invite bucket.
		rec = doRequestFrom(t, handler, http.MethodPost, target, "{}", remoteAddr,
			bearerIdempotencyHeaders(testTokenBob, testUUIDv7Alt))
		if rec.Code == http.StatusTooManyRequests {
			t.Fatalf("bob was rate limited by alice's invite bucket; body=%s", rec.Body.String())
		}

		// Invite acceptance is keyed by user and IP: the same user from a
		// different client IP gets a separate bucket.
		rec = doRequestFrom(t, handler, http.MethodPost, target, "{}", "192.0.2.71:4321",
			bearerIdempotencyHeaders(testTokenAlice, testUUIDv7))
		if rec.Code == http.StatusTooManyRequests {
			t.Fatalf("alice from another IP was rate limited by the previous IP bucket; body=%s", rec.Body.String())
		}
	})
}

func TestClientIPExtraction(t *testing.T) {
	cases := []struct {
		name    string
		remote  string
		xff     []string
		trusted bool
		hops    int
		want    string
	}{
		{name: "remote ipv4 with port", remote: "192.0.2.10:54321", want: "192.0.2.10"},
		{name: "remote ipv4 without port", remote: "192.0.2.10", want: "192.0.2.10"},
		{name: "remote ipv6 with port", remote: "[2001:db8::1]:443", want: "2001:db8::1"},
		{name: "remote ipv6 without port", remote: "2001:db8::1", want: "2001:db8::1"},
		{name: "remote ipv6 bracketed", remote: "[2001:db8::1]", want: "2001:db8::1"},
		{name: "remote malformed", remote: "not-an-ip:abc", want: "unknown"},
		{name: "untrusted ignores xff", remote: "192.0.2.10:1111", xff: []string{"198.51.100.1, 203.0.113.7"}, trusted: false, want: "192.0.2.10"},
		{name: "trusted uses rightmost xff", remote: "10.0.0.1:1111", xff: []string{"198.51.100.1, 203.0.113.7"}, trusted: true, hops: 1, want: "203.0.113.7"},
		{name: "trusted combines multiple header lines", remote: "10.0.0.1:1111", xff: []string{"198.51.100.1", "203.0.113.7"}, trusted: true, hops: 1, want: "203.0.113.7"},
		{name: "trusted hop count two", remote: "10.0.0.1:1111", xff: []string{"198.51.100.1, 203.0.113.7, 192.0.2.50"}, trusted: true, hops: 2, want: "203.0.113.7"},
		{name: "zero hops defaults to one", remote: "10.0.0.1:1111", xff: []string{"198.51.100.1, 203.0.113.7"}, trusted: true, hops: 0, want: "203.0.113.7"},
		{name: "hops larger than list uses leftmost", remote: "10.0.0.1:1111", xff: []string{"198.51.100.1, 203.0.113.7"}, trusted: true, hops: 5, want: "198.51.100.1"},
		{name: "xff entry strips ipv4 port", remote: "10.0.0.1:1111", xff: []string{"203.0.113.7:1234"}, trusted: true, hops: 1, want: "203.0.113.7"},
		{name: "xff entry strips ipv6 port", remote: "10.0.0.1:1111", xff: []string{"[2001:db8::7]:8443"}, trusted: true, hops: 1, want: "2001:db8::7"},
		{name: "xff entry raw ipv6", remote: "10.0.0.1:1111", xff: []string{"2001:db8::8"}, trusted: true, hops: 1, want: "2001:db8::8"},
		{name: "malformed selected xff falls back to remote", remote: "10.0.0.1:1111", xff: []string{"garbage, 203.0.113.7"}, trusted: true, hops: 2, want: "10.0.0.1"},
		{name: "empty xff falls back to remote", remote: "10.0.0.1:1111", xff: []string{""}, trusted: true, hops: 1, want: "10.0.0.1"},
		{name: "malformed remote with trusted xff", remote: "bad", xff: []string{"203.0.113.7"}, trusted: true, hops: 1, want: "203.0.113.7"},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodGet, "/v1/config", nil)
			req.RemoteAddr = tc.remote
			for _, value := range tc.xff {
				req.Header.Add("X-Forwarded-For", value)
			}
			got := ClientIPWithHops(req, tc.trusted, tc.hops)
			if got != tc.want {
				t.Fatalf("ClientIPWithHops = %q, want %q", got, tc.want)
			}
		})
	}
}

func TestTrustedProxyHeadersMiddlewareUsesRightmostHop(t *testing.T) {
	t.Run("rightmost xff entry", func(t *testing.T) {
		cfg := rateLimitTestConfig()
		cfg.RateLimitConfig = 1
		cfg.TrustedProxyHeaders = true
		now := time.Unix(1_700_000_000, 0)
		limiter := ratelimit.New(func() time.Time { return now })
		api := newRateLimitedTestAPI(t, cfg, nil, limiter)
		handler := api.srv.Handler()

		rec := doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "198.51.100.99, 203.0.113.7"})
		if rec.Code != http.StatusOK {
			t.Fatalf("first trusted request status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		// Attacker-controlled leftmost entry changes but rightmost stays the same.
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "198.51.100.98, 203.0.113.7"})
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		// A different rightmost entry is a different client bucket.
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "198.51.100.99, 203.0.113.8"})
		if rec.Code != http.StatusOK {
			t.Fatalf("different rightmost status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
	})

	t.Run("configurable hop count", func(t *testing.T) {
		cfg := rateLimitTestConfig()
		cfg.RateLimitConfig = 1
		cfg.TrustedProxyHeaders = true
		now := time.Unix(1_700_000_000, 0)
		limiter := ratelimit.New(func() time.Time { return now })
		api := newRateLimitedTestAPI(t, cfg, nil, limiter, RateLimitOptions{TrustedProxyHops: 2})
		handler := api.srv.Handler()

		rec := doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.7, 192.0.2.1, 10.0.0.1"})
		if rec.Code != http.StatusOK {
			t.Fatalf("first hop request status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		// Changing the rightmost (proxy) entry does not change the selected hop.
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.7, 192.0.2.1, 10.0.0.2"})
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		// Changing the configured hop selects a new client.
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.7, 192.0.2.2, 10.0.0.2"})
		if rec.Code != http.StatusOK {
			t.Fatalf("new hop request status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
	})

	t.Run("untrusted ignores xff", func(t *testing.T) {
		cfg := rateLimitTestConfig()
		cfg.RateLimitConfig = 1
		cfg.TrustedProxyHeaders = false
		now := time.Unix(1_700_000_000, 0)
		limiter := ratelimit.New(func() time.Time { return now })
		api := newRateLimitedTestAPI(t, cfg, nil, limiter)
		handler := api.srv.Handler()

		rec := doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.7"})
		if rec.Code != http.StatusOK {
			t.Fatalf("first request status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.1:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.8"})
		assertProblem(t, rec, http.StatusTooManyRequests, "rate_limited")
		rec = doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "10.0.0.2:1234",
			map[string]string{"X-Forwarded-For": "203.0.113.7"})
		if rec.Code != http.StatusOK {
			t.Fatalf("other remote request status = %d, want 200; body=%s", rec.Code, rec.Body.String())
		}
	})
}

func TestRateLimitHooksNilSafe(t *testing.T) {
	cfg := rateLimitTestConfig()
	cfg.RateLimitConfig = 1
	hooks := NewRateLimitHooks(cfg, nil, nil)
	if hooks.PreAuthRateLimit == nil || hooks.PostAuthRateLimit == nil {
		t.Fatal("NewRateLimitHooks returned nil callbacks")
	}

	// Health is exempt and needs no limiter setup.
	req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
	rec := httptest.NewRecorder()
	if !hooks.PreAuthRateLimit(rec, req) {
		t.Fatal("healthz pre-auth hook denied request")
	}

	// A nil limiter and nil telemetry still enforce limits without panicking.
	req = httptest.NewRequest(http.MethodGet, "/v1/config", nil)
	rec = httptest.NewRecorder()
	if !hooks.PreAuthRateLimit(rec, req) {
		t.Fatal("first config request denied")
	}
	rec = httptest.NewRecorder()
	if hooks.PreAuthRateLimit(rec, req) {
		t.Fatal("second config request allowed with limit 1")
	}
	if rec.Code != http.StatusTooManyRequests {
		t.Fatalf("nil telemetry rejection status = %d, want 429", rec.Code)
	}

	// Public routes are never charged to the post-auth user bucket.
	req = httptest.NewRequest(http.MethodGet, "/v1/config", nil)
	rec = httptest.NewRecorder()
	if !hooks.PostAuthRateLimit(rec, req, auth.Principal{}) {
		t.Fatal("post-auth hook denied public route with zero principal")
	}
}

func TestOpaqueKeyNeverContainsRawIP(t *testing.T) {
	raw := "203.0.113.25"
	key := opaqueKey("pre", "config", raw)
	if strings.Contains(key, raw) {
		t.Fatalf("opaqueKey leaked raw IP: %s", key)
	}
	if key != opaqueKey("pre", "config", raw) {
		t.Fatal("opaqueKey is not deterministic")
	}
	if key == opaqueKey("pre", "config", "203.0.113.26") {
		t.Fatal("opaqueKey collided for different IPs")
	}
}

func TestRetryAfterSecondsRoundsUpAndFloorsAtOne(t *testing.T) {
	cases := []struct {
		input time.Duration
		want  int64
	}{
		{input: -time.Second, want: 1},
		{input: 0, want: 1},
		{input: time.Nanosecond, want: 1},
		{input: 999 * time.Millisecond, want: 1},
		{input: time.Second, want: 1},
		{input: time.Second + time.Nanosecond, want: 2},
		{input: 3500 * time.Millisecond, want: 4},
		{input: 3 * time.Second, want: 3},
	}
	for _, tc := range cases {
		if got := retryAfterSeconds(tc.input); got != tc.want {
			t.Errorf("retryAfterSeconds(%v) = %d, want %d", tc.input, got, tc.want)
		}
	}
}

func TestRateLimitMiddlewareNoGoroutineLeak(t *testing.T) {
	cfg := rateLimitTestConfig()
	now := time.Unix(1_700_000_000, 0)
	api := newRateLimitedTestAPI(t, cfg, nil, ratelimit.New(func() time.Time { return now }))
	handler := api.srv.Handler()

	// Warm up the middleware chain and telemetry before sampling.
	doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "192.0.2.1:1234", nil)
	runtime.GC()
	before := runtime.NumGoroutine()
	for i := 0; i < 200; i++ {
		doRequestFrom(t, handler, http.MethodGet, "/v1/config", "", "192.0.2.1:1234", nil)
	}
	runtime.GC()
	after := runtime.NumGoroutine()
	if after > before {
		t.Fatalf("goroutines grew from %d to %d during repeated rate-limited requests", before, after)
	}
}
