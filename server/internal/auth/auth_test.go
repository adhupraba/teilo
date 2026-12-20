package auth

import (
	"context"
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/lestrrat-go/jwx/v3/jwa"
	"github.com/lestrrat-go/jwx/v3/jwk"
	"github.com/lestrrat-go/jwx/v3/jwt"
)

type fakeClock struct {
	nanos atomic.Int64
}

func newFakeClock(t time.Time) *fakeClock {
	c := &fakeClock{}
	c.nanos.Store(t.UnixNano())
	return c
}

func (c *fakeClock) Now() time.Time {
	return time.Unix(0, c.nanos.Load()).UTC()
}

func (c *fakeClock) Advance(d time.Duration) {
	c.nanos.Add(int64(d))
}

type testKey struct {
	alg  jwa.SignatureAlgorithm
	priv jwk.Key
	pub  jwk.Key
	kid  string
}

func generateRSAKey(t *testing.T, kid string) testKey {
	t.Helper()
	raw, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate RSA key: %v", err)
	}
	return importTestKey(t, jwa.RS256(), raw, kid)
}

func generateECKey(t *testing.T, kid string) testKey {
	t.Helper()
	raw, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("generate EC key: %v", err)
	}
	return importTestKey(t, jwa.ES256(), raw, kid)
}

func generateEd25519Key(t *testing.T, kid string) testKey {
	t.Helper()
	_, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatalf("generate Ed25519 key: %v", err)
	}
	return importTestKey(t, jwa.EdDSA(), priv, kid)
}

func importTestKey(t *testing.T, alg jwa.SignatureAlgorithm, raw any, kid string) testKey {
	t.Helper()
	priv, err := jwk.Import(raw)
	if err != nil {
		t.Fatalf("import private key: %v", err)
	}
	if err := priv.Set(jwk.KeyIDKey, kid); err != nil {
		t.Fatalf("set private kid: %v", err)
	}
	if err := priv.Set(jwk.AlgorithmKey, alg); err != nil {
		t.Fatalf("set private alg: %v", err)
	}
	pub, err := priv.PublicKey()
	if err != nil {
		t.Fatalf("derive public key: %v", err)
	}
	if err := pub.Set(jwk.KeyIDKey, kid); err != nil {
		t.Fatalf("set public kid: %v", err)
	}
	if err := pub.Set(jwk.AlgorithmKey, alg); err != nil {
		t.Fatalf("set public alg: %v", err)
	}
	return testKey{alg: alg, priv: priv, pub: pub, kid: kid}
}

func publicSet(t *testing.T, keys ...testKey) jwk.Set {
	t.Helper()
	set := jwk.NewSet()
	for _, k := range keys {
		if err := set.AddKey(k.pub); err != nil {
			t.Fatalf("add public key: %v", err)
		}
	}
	return set
}

type jwksTestServer struct {
	mu           sync.Mutex
	keys         jwk.Set
	hits         int
	cacheControl string
	status       int
	onRequest    func()
}

func newJWKSTestServer(t *testing.T, keys jwk.Set) (*jwksTestServer, *httptest.Server) {
	t.Helper()
	js := &jwksTestServer{keys: keys}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet {
			t.Errorf("JWKS method = %s, want GET", r.Method)
		}
		js.mu.Lock()
		js.hits++
		keys := js.keys
		cacheControl := js.cacheControl
		status := js.status
		onRequest := js.onRequest
		js.mu.Unlock()
		if onRequest != nil {
			onRequest()
		}
		if status != 0 && status != http.StatusOK {
			w.WriteHeader(status)
			return
		}
		if cacheControl != "" {
			w.Header().Set("Cache-Control", cacheControl)
		}
		w.Header().Set("Content-Type", "application/json")
		if err := json.NewEncoder(w).Encode(keys); err != nil {
			t.Errorf("encode JWKS: %v", err)
		}
	}))
	t.Cleanup(srv.Close)
	return js, srv
}

func (js *jwksTestServer) setKeys(t *testing.T, keys jwk.Set) {
	t.Helper()
	js.mu.Lock()
	js.keys = keys
	js.mu.Unlock()
}

func (js *jwksTestServer) setCacheControl(cc string) {
	js.mu.Lock()
	js.cacheControl = cc
	js.mu.Unlock()
}

func (js *jwksTestServer) setStatus(status int) {
	js.mu.Lock()
	js.status = status
	js.mu.Unlock()
}

func (js *jwksTestServer) setOnRequest(fn func()) {
	js.mu.Lock()
	js.onRequest = fn
	js.mu.Unlock()
}

func (js *jwksTestServer) Hits() int {
	js.mu.Lock()
	defer js.mu.Unlock()
	return js.hits
}

type testTokenOptions struct {
	issuer       string
	audience     string
	subject      string
	email        string
	role         string
	userMetadata map[string]any
	exp          *time.Time
	nbf          *time.Time
	alg          jwa.SignatureAlgorithm
	key          jwk.Key
	omitSub      bool
	omitRole     bool
	omitEmail    bool
}

func signTestToken(t *testing.T, opts testTokenOptions) string {
	t.Helper()
	issuer := opts.issuer
	if issuer == "" {
		issuer = "https://auth.example.com/auth/v1"
	}
	audience := opts.audience
	if audience == "" {
		audience = "authenticated"
	}
	sub := opts.subject
	if sub == "" {
		sub = uuid.NewString()
	}
	role := opts.role
	if role == "" {
		role = "authenticated"
	}
	exp := time.Now().Add(time.Hour)
	if opts.exp != nil {
		exp = *opts.exp
	}
	alg := opts.alg
	if alg == (jwa.SignatureAlgorithm{}) {
		alg = jwa.RS256()
	}

	tok := jwt.New()
	mustSet := func(name string, value any) {
		t.Helper()
		if err := tok.Set(name, value); err != nil {
			t.Fatalf("set %s: %v", name, err)
		}
	}
	mustSet(jwt.IssuerKey, issuer)
	mustSet(jwt.AudienceKey, audience)
	mustSet(jwt.ExpirationKey, exp)
	if !opts.omitSub {
		mustSet(jwt.SubjectKey, sub)
	}
	if !opts.omitRole {
		mustSet("role", role)
	}
	if !opts.omitEmail {
		email := opts.email
		if email == "" {
			email = "alice@example.com"
		}
		mustSet("email", email)
	}
	if opts.userMetadata != nil {
		mustSet("user_metadata", opts.userMetadata)
	}
	if opts.nbf != nil {
		mustSet(jwt.NotBeforeKey, *opts.nbf)
	}
	raw, err := jwt.Sign(tok, jwt.WithKey(alg, opts.key))
	if err != nil {
		t.Fatalf("sign token: %v", err)
	}
	return string(raw)
}

func mustUnauthorized(t *testing.T, err error) {
	t.Helper()
	if err == nil {
		t.Fatal("error = nil, want ErrUnauthorized")
	}
	if !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("error = %v, want errors.Is(ErrUnauthorized)", err)
	}
}

func newTestVerifier(t *testing.T, jwksURL string, clock *fakeClock) *JWKSVerifier {
	t.Helper()
	v, err := NewVerifier(
		"https://auth.example.com/auth/v1",
		jwksURL,
		"authenticated",
		http.DefaultClient,
	)
	if err != nil {
		t.Fatalf("NewVerifier() error = %v", err)
	}
	if clock != nil {
		v.now = clock.Now
	}
	return v
}

func TestVerifierValidTokensAllAlgorithms(t *testing.T) {
	rsaKey := generateRSAKey(t, "rsa-1")
	ecKey := generateECKey(t, "ec-1")
	edKey := generateEd25519Key(t, "ed-1")
	_, srv := newJWKSTestServer(t, publicSet(t, rsaKey, ecKey, edKey))
	v := newTestVerifier(t, srv.URL, nil)

	userID := uuid.New()
	cases := []struct {
		name string
		key  testKey
	}{
		{"RS256", rsaKey},
		{"ES256", ecKey},
		{"EdDSA", edKey},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			raw := signTestToken(t, testTokenOptions{
				subject: userID.String(),
				email:   "alice@example.com",
				userMetadata: map[string]any{
					"display_name": "Alice Example",
					"locale":       "fr-FR",
				},
				alg: tc.key.alg,
				key: tc.key.priv,
			})
			claims, err := v.Verify(context.Background(), raw)
			if err != nil {
				t.Fatalf("Verify() error = %v", err)
			}
			if claims.UserID != userID {
				t.Errorf("UserID = %v, want %v", claims.UserID, userID)
			}
			if claims.Email != "alice@example.com" {
				t.Errorf("Email = %q, want %q", claims.Email, "alice@example.com")
			}
			if claims.DisplayName != "Alice Example" {
				t.Errorf("DisplayName = %q, want %q", claims.DisplayName, "Alice Example")
			}
			if claims.Locale != "fr-FR" {
				t.Errorf("Locale = %q, want %q", claims.Locale, "fr-FR")
			}
			if claims.Role != "authenticated" {
				t.Errorf("Role = %q, want %q", claims.Role, "authenticated")
			}
		})
	}
}

func TestVerifierDisplayNameAndLocaleFallbacks(t *testing.T) {
	key := generateRSAKey(t, "rsa-1")
	_, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, nil)

	cases := []struct {
		name      string
		metadata  map[string]any
		wantName  string
		wantLocal string
	}{
		{
			name: "display_name wins",
			metadata: map[string]any{
				"display_name": "Display",
				"full_name":    "Full",
				"name":         "Name",
				"locale":       "de-DE",
			},
			wantName:  "Display",
			wantLocal: "de-DE",
		},
		{
			name: "full_name fallback",
			metadata: map[string]any{
				"full_name": "Full",
				"name":      "Name",
			},
			wantName:  "Full",
			wantLocal: "en",
		},
		{
			name: "name fallback",
			metadata: map[string]any{
				"name": "Name",
			},
			wantName:  "Name",
			wantLocal: "en",
		},
		{
			name:      "email local part fallback",
			metadata:  nil,
			wantName:  "alice",
			wantLocal: "en",
		},
		{
			name: "blank values skipped",
			metadata: map[string]any{
				"display_name": " ",
				"full_name":    "",
				"name":         "Fallback Name",
				"locale":       "",
			},
			wantName:  "Fallback Name",
			wantLocal: "en",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			raw := signTestToken(t, testTokenOptions{
				email:        "alice@example.com",
				userMetadata: tc.metadata,
				alg:          key.alg,
				key:          key.priv,
			})
			claims, err := v.Verify(context.Background(), raw)
			if err != nil {
				t.Fatalf("Verify() error = %v", err)
			}
			if claims.DisplayName != tc.wantName {
				t.Errorf("DisplayName = %q, want %q", claims.DisplayName, tc.wantName)
			}
			if claims.Locale != tc.wantLocal {
				t.Errorf("Locale = %q, want %q", claims.Locale, tc.wantLocal)
			}
		})
	}
}

func TestVerifierRejectsInvalidClaims(t *testing.T) {
	key := generateRSAKey(t, "rsa-1")
	_, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, nil)

	now := time.Now()
	expired := now.Add(-time.Hour)
	future := now.Add(time.Hour)
	validSub := uuid.NewString()

	cases := []struct {
		name string
		opts testTokenOptions
	}{
		{
			name: "wrong issuer",
			opts: testTokenOptions{issuer: "https://other.example.com", subject: validSub, alg: key.alg, key: key.priv},
		},
		{
			name: "wrong audience",
			opts: testTokenOptions{audience: "anon", subject: validSub, alg: key.alg, key: key.priv},
		},
		{
			name: "expired",
			opts: testTokenOptions{subject: validSub, exp: &expired, alg: key.alg, key: key.priv},
		},
		{
			name: "not yet valid",
			opts: testTokenOptions{subject: validSub, nbf: &future, alg: key.alg, key: key.priv},
		},
		{
			name: "anon role",
			opts: testTokenOptions{subject: validSub, role: "anon", alg: key.alg, key: key.priv},
		},
		{
			name: "missing sub",
			opts: testTokenOptions{omitSub: true, alg: key.alg, key: key.priv},
		},
		{
			name: "non-uuid sub",
			opts: testTokenOptions{subject: "not-a-uuid", alg: key.alg, key: key.priv},
		},
		{
			name: "empty sub",
			opts: testTokenOptions{subject: "-", alg: key.alg, key: key.priv},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			raw := signTestToken(t, tc.opts)
			_, err := v.Verify(context.Background(), raw)
			mustUnauthorized(t, err)
			if strings.Contains(err.Error(), raw) {
				t.Fatal("error leaked raw token")
			}
		})
	}
}

func TestVerifierRejectsMissingExp(t *testing.T) {
	key := generateRSAKey(t, "rsa-1")
	_, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, nil)

	tok := jwt.New()
	if err := tok.Set(jwt.IssuerKey, "https://auth.example.com/auth/v1"); err != nil {
		t.Fatal(err)
	}
	if err := tok.Set(jwt.AudienceKey, "authenticated"); err != nil {
		t.Fatal(err)
	}
	if err := tok.Set(jwt.SubjectKey, uuid.NewString()); err != nil {
		t.Fatal(err)
	}
	if err := tok.Set("role", "authenticated"); err != nil {
		t.Fatal(err)
	}
	raw, err := jwt.Sign(tok, jwt.WithKey(key.alg, key.priv))
	if err != nil {
		t.Fatal(err)
	}
	_, err = v.Verify(context.Background(), string(raw))
	mustUnauthorized(t, err)
}

func TestVerifierRejectsNonAsymmetricAlgorithms(t *testing.T) {
	key := generateRSAKey(t, "rsa-1")
	_, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, nil)

	secret := []byte("01234567890123456789012345678901")
	hsKey, err := jwk.Import(secret)
	if err != nil {
		t.Fatalf("import symmetric key: %v", err)
	}
	if err := hsKey.Set(jwk.KeyIDKey, "rsa-1"); err != nil {
		t.Fatal(err)
	}
	hsToken := signTestToken(t, testTokenOptions{
		alg: jwa.HS256(),
		key: hsKey,
	})
	_, err = v.Verify(context.Background(), hsToken)
	mustUnauthorized(t, err)

	header := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"none","kid":"rsa-1","typ":"JWT"}`))
	payload := base64.RawURLEncoding.EncodeToString([]byte(fmt.Sprintf(
		`{"iss":"https://auth.example.com/auth/v1","aud":"authenticated","exp":%d,"sub":%q,"role":"authenticated"}`,
		time.Now().Add(time.Hour).Unix(), uuid.NewString(),
	)))
	noneToken := header + "." + payload + "."
	_, err = v.Verify(context.Background(), noneToken)
	mustUnauthorized(t, err)
}

func TestVerifierRejectsMalformedAndBadSignature(t *testing.T) {
	key := generateRSAKey(t, "rsa-1")
	wrongKey := generateECKey(t, "rsa-1")
	_, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, nil)

	// Sign with an EC key but claim the RSA key's kid and alg.
	badSig := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     jwa.ES256(),
		key:     wrongKey.priv,
	})

	for _, raw := range []string{"", "not-a-jwt", "a.b.c", "e30.e30.e30", badSig} {
		_, err := v.Verify(context.Background(), raw)
		mustUnauthorized(t, err)
		if raw != "" && strings.Contains(err.Error(), raw) {
			t.Errorf("error leaked raw token for input %q", raw)
		}
	}
}

func TestVerifierUnknownKidRefetchesOnce(t *testing.T) {
	keyA := generateRSAKey(t, "kid-a")
	keyB := generateRSAKey(t, "kid-b")
	js, srv := newJWKSTestServer(t, publicSet(t, keyA))
	clock := newFakeClock(time.Now())
	v := newTestVerifier(t, srv.URL, clock)

	rawA := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     keyA.alg,
		key:     keyA.priv,
	})
	if _, err := v.Verify(context.Background(), rawA); err != nil {
		t.Fatalf("Verify(A) error = %v", err)
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("JWKS hits after first verify = %d, want 1", got)
	}

	// Unknown kid within the minimum refresh interval must not refetch.
	rawB := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     keyB.alg,
		key:     keyB.priv,
	})
	_, err := v.Verify(context.Background(), rawB)
	mustUnauthorized(t, err)
	if got := js.Hits(); got != 1 {
		t.Fatalf("JWKS hits during rate-limit window = %d, want 1", got)
	}

	// Key rotation becomes visible after the minimum refresh interval.
	clock.Advance(31 * time.Second)
	js.setKeys(t, publicSet(t, keyA, keyB))
	if _, err := v.Verify(context.Background(), rawB); err != nil {
		t.Fatalf("Verify(B) error = %v", err)
	}
	if got := js.Hits(); got != 2 {
		t.Fatalf("JWKS hits after unknown kid refresh = %d, want 2", got)
	}

	// The refreshed kid is cached; no additional fetch is needed.
	if _, err := v.Verify(context.Background(), rawB); err != nil {
		t.Fatalf("Verify(B cached) error = %v", err)
	}
	if got := js.Hits(); got != 2 {
		t.Fatalf("JWKS hits after cached verify = %d, want 2", got)
	}
}

func TestVerifierCacheDefaultExpiryWithFakeClock(t *testing.T) {
	key := generateRSAKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	clock := newFakeClock(time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC))
	v := newTestVerifier(t, srv.URL, clock)

	raw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		exp:     ptrTime(clock.Now().Add(24 * time.Hour)),
		alg:     key.alg,
		key:     key.priv,
	})
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify() error = %v", err)
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("hits = %d, want 1", got)
	}

	clock.Advance(4*time.Minute + 59*time.Second)
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify(within TTL) error = %v", err)
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("hits within 5m TTL = %d, want 1", got)
	}

	clock.Advance(2 * time.Second)
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify(after TTL) error = %v", err)
	}
	if got := js.Hits(); got != 2 {
		t.Fatalf("hits after 5m TTL = %d, want 2", got)
	}
}

func TestVerifierHonorsCacheControlMaxAge(t *testing.T) {
	key := generateECKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	js.setCacheControl("public, max-age=60")
	clock := newFakeClock(time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC))
	v := newTestVerifier(t, srv.URL, clock)

	raw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		exp:     ptrTime(clock.Now().Add(24 * time.Hour)),
		alg:     key.alg,
		key:     key.priv,
	})
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify() error = %v", err)
	}
	clock.Advance(59 * time.Second)
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify(within max-age) error = %v", err)
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("hits within max-age = %d, want 1", got)
	}
	clock.Advance(2 * time.Second)
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify(after max-age) error = %v", err)
	}
	if got := js.Hits(); got != 2 {
		t.Fatalf("hits after max-age = %d, want 2", got)
	}
}

func TestVerifierUnknownKidFloodRateLimited(t *testing.T) {
	key := generateRSAKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	clock := newFakeClock(time.Now())
	v := newTestVerifier(t, srv.URL, clock)

	validRaw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     key.alg,
		key:     key.priv,
	})
	if _, err := v.Verify(context.Background(), validRaw); err != nil {
		t.Fatalf("Verify() error = %v", err)
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("initial hits = %d, want 1", got)
	}

	ecPriv := generateECKey(t, "placeholder")
	flood := make([]string, 20)
	for i := range flood {
		k := ecPriv
		k.kid = fmt.Sprintf("random-kid-%d", i)
		if err := k.priv.Set(jwk.KeyIDKey, k.kid); err != nil {
			t.Fatal(err)
		}
		flood[i] = signTestToken(t, testTokenOptions{
			subject: uuid.NewString(),
			alg:     k.alg,
			key:     k.priv,
		})
	}

	for i, raw := range flood {
		_, err := v.Verify(context.Background(), raw)
		mustUnauthorized(t, err)
		if got := js.Hits(); got != 1 {
			t.Fatalf("hit %d: JWKS hits during flood = %d, want 1", i, got)
		}
	}

	clock.Advance(31 * time.Second)
	_, err := v.Verify(context.Background(), flood[0])
	mustUnauthorized(t, err)
	if got := js.Hits(); got != 2 {
		t.Fatalf("JWKS hits after rate-limit window = %d, want 2", got)
	}
	for i, raw := range flood {
		_, err := v.Verify(context.Background(), raw)
		mustUnauthorized(t, err)
		if got := js.Hits(); got != 2 {
			t.Fatalf("hit %d after refresh: JWKS hits = %d, want 2", i, got)
		}
	}
}

func TestVerifierUnknownKidSingleFlight(t *testing.T) {
	key := generateECKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	clock := newFakeClock(time.Now())
	v := newTestVerifier(t, srv.URL, clock)

	raw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     key.alg,
		key:     key.priv,
	})

	entered := make(chan struct{}, 1)
	release := make(chan struct{})
	js.setOnRequest(func() {
		select {
		case entered <- struct{}{}:
		default:
		}
		<-release
	})

	const workers = 10
	var wg sync.WaitGroup
	errs := make(chan error, workers)
	start := make(chan struct{})
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			<-start
			_, err := v.Verify(context.Background(), raw)
			errs <- err
		}()
	}
	close(start)
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("JWKS fetch never started")
	}
	time.Sleep(50 * time.Millisecond)
	close(release)
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Errorf("concurrent Verify() error = %v", err)
		}
	}
	if got := js.Hits(); got != 1 {
		t.Fatalf("JWKS hits under concurrent cold cache = %d, want 1", got)
	}
}

func TestVerifierJWKSFetchFailure(t *testing.T) {
	key := generateRSAKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	js.setStatus(http.StatusInternalServerError)
	clock := newFakeClock(time.Now())
	v := newTestVerifier(t, srv.URL, clock)

	raw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(),
		alg:     key.alg,
		key:     key.priv,
	})
	_, err := v.Verify(context.Background(), raw)
	mustUnauthorized(t, err)
	if got := js.Hits(); got != 1 {
		t.Fatalf("hits = %d, want 1", got)
	}

	clock.Advance(31 * time.Second)
	js.setStatus(http.StatusOK)
	if _, err := v.Verify(context.Background(), raw); err != nil {
		t.Fatalf("Verify() after recovery error = %v", err)
	}
	if got := js.Hits(); got != 2 {
		t.Fatalf("hits after recovery = %d, want 2", got)
	}
}

func TestNewVerifierValidatesConfig(t *testing.T) {
	if _, err := NewVerifier("", "https://auth.example.com/jwks", "authenticated", nil); err == nil {
		t.Error("NewVerifier with empty issuer error = nil, want error")
	}
	if _, err := NewVerifier("https://auth.example.com", "", "authenticated", nil); err == nil {
		t.Error("NewVerifier with empty jwks URL error = nil, want error")
	}
	if _, err := NewVerifier("https://auth.example.com", "https://auth.example.com/jwks", "", nil); err == nil {
		t.Error("NewVerifier with empty audience error = nil, want error")
	}
	if _, err := NewVerifier("https://auth.example.com", "://bad", "authenticated", nil); err == nil {
		t.Error("NewVerifier with invalid jwks URL error = nil, want error")
	}
}

func TestClaimsFromTokenErrors(t *testing.T) {
	if _, err := ClaimsFromToken(nil); err == nil {
		t.Fatal("ClaimsFromToken(nil) error = nil, want error")
	}
	tok := jwt.New()
	if err := tok.Set("role", "anon"); err != nil {
		t.Fatal(err)
	}
	if _, err := ClaimsFromToken(tok); err == nil {
		t.Fatal("ClaimsFromToken(anon) error = nil, want error")
	}
}

func TestCacheControlMaxAgeParsing(t *testing.T) {
	cases := []struct {
		header string
		want   time.Duration
	}{
		{"", 5 * time.Minute},
		{"public, max-age=60", 60 * time.Second},
		{"max-age=120, public", 120 * time.Second},
		{"Max-Age=45", 45 * time.Second},
		{"no-store", 5 * time.Minute},
		{"max-age=abc", 5 * time.Minute},
		{"max-age=-5", 5 * time.Minute},
		{"max-age=0", 0},
	}
	for _, tc := range cases {
		if got := parseMaxAge(tc.header); got != tc.want {
			t.Errorf("parseMaxAge(%q) = %v, want %v", tc.header, got, tc.want)
		}
	}
}

func ptrTime(t time.Time) *time.Time {
	return &t
}

func TestAdminDeleteUserSuccess(t *testing.T) {
	userID := uuid.New()
	const secret = "sb_secret_test_do_not_log_1234567890"
	var gotMethod, gotPath, gotAPIKey, gotAuth string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotMethod = r.Method
		gotPath = r.URL.Path
		gotAPIKey = r.Header.Get("apikey")
		gotAuth = r.Header.Get("Authorization")
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()

	client := NewAdminClient(srv.URL+"/", secret, srv.Client())
	if err := client.DeleteUser(context.Background(), userID); err != nil {
		t.Fatalf("DeleteUser() error = %v", err)
	}
	if gotMethod != http.MethodDelete {
		t.Errorf("method = %q, want DELETE", gotMethod)
	}
	wantPath := "/auth/v1/admin/users/" + userID.String()
	if gotPath != wantPath {
		t.Errorf("path = %q, want %q", gotPath, wantPath)
	}
	if gotAPIKey != secret {
		t.Errorf("apikey header = %q, want secret", gotAPIKey)
	}
	if gotAuth != "Bearer "+secret {
		t.Errorf("Authorization header = %q, want Bearer secret", gotAuth)
	}
}

func TestAdminDeleteUserStatusHandling(t *testing.T) {
	userID := uuid.New()
	const secret = "sb_secret_test_do_not_log_1234567890"

	cases := []struct {
		status  int
		wantErr bool
	}{
		{http.StatusOK, false},
		{http.StatusNoContent, false},
		{http.StatusNotFound, false},
		{http.StatusBadRequest, true},
		{http.StatusUnauthorized, true},
		{http.StatusTooManyRequests, true},
		{http.StatusInternalServerError, true},
		{http.StatusServiceUnavailable, true},
	}
	for _, tc := range cases {
		t.Run(fmt.Sprintf("status_%d", tc.status), func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.WriteHeader(tc.status)
			}))
			defer srv.Close()
			client := NewAdminClient(srv.URL, secret, srv.Client())
			err := client.DeleteUser(context.Background(), userID)
			if !tc.wantErr {
				if err != nil {
					t.Fatalf("DeleteUser() error = %v, want nil", err)
				}
				return
			}
			if err == nil {
				t.Fatal("DeleteUser() error = nil, want *AdminHTTPError")
			}
			var httpErr *AdminHTTPError
			if !errors.As(err, &httpErr) {
				t.Fatalf("error type = %T, want *AdminHTTPError", err)
			}
			if httpErr.Status != tc.status {
				t.Errorf("AdminHTTPError.Status = %d, want %d", httpErr.Status, tc.status)
			}
			if strings.Contains(err.Error(), secret) {
				t.Error("error string leaked secret key")
			}
		})
	}
}

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) {
	return f(r)
}

func TestAdminDeleteUserTransportErrorDoesNotLeakSecret(t *testing.T) {
	const secret = "sb_secret_test_do_not_log_1234567890"
	var buf strings.Builder
	prev := slog.Default()
	slog.SetDefault(slog.New(slog.NewJSONHandler(&buf, nil)))
	defer slog.SetDefault(prev)

	for _, transportErr := range []error{
		errors.New("network unreachable"),
		fmt.Errorf("transport saw header: Bearer %s", secret),
	} {
		client := NewAdminClient("https://auth.example.com", secret, &http.Client{
			Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
				if r.Header.Get("apikey") != secret {
					t.Errorf("apikey header missing on transport request")
				}
				return nil, transportErr
			}),
		})
		err := client.DeleteUser(context.Background(), uuid.New())
		if err == nil {
			t.Fatal("DeleteUser() error = nil, want error")
		}
		if strings.Contains(err.Error(), secret) {
			t.Error("transport error leaked secret key")
		}
		if strings.Contains(fmt.Sprintf("%+v", err), secret) {
			t.Error("formatted transport error leaked secret key")
		}
		if strings.Contains(buf.String(), secret) {
			t.Error("logs leaked secret key")
		}
	}
}

func TestAdminDeleteUserInvalidURL(t *testing.T) {
	const secret = "sb_secret_test_do_not_log_1234567890"
	client := NewAdminClient("://bad url", secret, nil)
	err := client.DeleteUser(context.Background(), uuid.New())
	if err == nil {
		t.Fatal("DeleteUser() error = nil, want error")
	}
	if strings.Contains(err.Error(), secret) {
		t.Error("error string leaked secret key")
	}
}

var _ Verifier = (*JWKSVerifier)(nil)

func TestVerifierEdgeCases(t *testing.T) {
	var nilCtx context.Context
	if _, err := NewVerifier("issuer", "ftp://auth.example.com/jwks", "aud", nil); err == nil {
		t.Fatal("NewVerifier(ftp) error = nil")
	}
	if _, err := NewVerifier("issuer", "https://auth.example.com/jwks", "aud", nil); err != nil {
		t.Fatalf("NewVerifier(valid, nil client) error = %v", err)
	}

	var nilVerifier *JWKSVerifier
	mustUnauthorized(t, func() error {
		_, err := nilVerifier.Verify(context.Background(), "token")
		return err
	}())

	key := generateRSAKey(t, "kid-a")
	js, srv := newJWKSTestServer(t, publicSet(t, key))
	v := newTestVerifier(t, srv.URL, newFakeClock(time.Now()))

	// Nil ctx uses background and still rejects a missing token.
	_, err := v.Verify(nilCtx, "")
	mustUnauthorized(t, err)

	canceled, cancel := context.WithCancel(context.Background())
	cancel()
	_, err = v.Verify(canceled, "token")
	mustUnauthorized(t, err)

	_, err = v.Verify(context.Background(), "not-a-jwt")
	mustUnauthorized(t, err)

	// A signed token with an empty kid is rejected before any JWKS fetch.
	noKid := generateRSAKey(t, "")
	raw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(), alg: noKid.alg, key: noKid.priv,
	})
	_, err = v.Verify(context.Background(), raw)
	mustUnauthorized(t, err)
	if js.Hits() != 0 {
		t.Fatalf("JWKS hits for missing kid = %d, want 0", js.Hits())
	}

	// An unsupported key type/usage in JWKS is skipped; empty usable set errors.
	badSet := publicSet(t, key)
	other := generateRSAKey(t, "kid-b")
	_ = other.pub.Set("use", "enc")
	_ = badSet.AddKey(other.pub)
	badJS, badSrv := newJWKSTestServer(t, badSet)
	_ = badJS
	badV := newTestVerifier(t, badSrv.URL, newFakeClock(time.Now()))
	badRaw := signTestToken(t, testTokenOptions{
		subject: uuid.NewString(), alg: other.alg, key: other.priv,
	})
	_, err = badV.Verify(context.Background(), badRaw)
	mustUnauthorized(t, err)

	// Refresh rate-limit path with zero configured minimum interval.
	limited := newTestVerifier(t, srv.URL, newFakeClock(time.Now()))
	limited.minRefreshInterval = 0
	limited.lastAttempt = limited.now()
	limited.keys = map[string]cachedKey{}
	if _, err := limited.keyForKid(context.Background(), "missing"); err == nil {
		t.Fatal("keyForKid(rate limited) error = nil")
	}

	// A canceled waiter on an in-flight refresh returns unauthorized.
	waiting := newTestVerifier(t, srv.URL, newFakeClock(time.Now()))
	waiting.inflight = &refreshCall{done: make(chan struct{})}
	wctx, wcancel := context.WithCancel(context.Background())
	wcancel()
	if _, err := waiting.keyForKid(wctx, "missing"); err == nil {
		t.Fatal("keyForKid(canceled waiter) error = nil")
	}
}

func TestPrincipalHelpersAndAdminNil(t *testing.T) {
	var nilCtx context.Context
	if got := metadataString(nil, "name"); got != "" {
		t.Fatalf("metadataString(nil) = %q, want empty", got)
	}
	if got := metadataString(map[string]any{"name": 42}, "name"); got != "" {
		t.Fatalf("metadataString(non-string) = %q, want empty", got)
	}
	if got := emailLocalPart(""); got != "" {
		t.Fatalf("emailLocalPart(empty) = %q", got)
	}
	if got := emailLocalPart("alice"); got != "alice" {
		t.Fatalf("emailLocalPart(no @) = %q", got)
	}
	if got := emailLocalPart("alice@example.com"); got != "alice" {
		t.Fatalf("emailLocalPart(@) = %q", got)
	}
	tok := jwt.New()
	if err := tok.Set("user_metadata", map[string]any{"display_name": "Alice", "locale": "fr"}); err != nil {
		t.Fatal(err)
	}
	claims, err := ClaimsFromToken(jwtWithSubject(t, tok))
	if err != nil || claims.DisplayName != "Alice" || claims.Locale != "fr" {
		t.Fatalf("ClaimsFromToken(metadata) = %+v, %v", claims, err)
	}

	var nilAdmin *AdminClient
	if err := nilAdmin.DeleteUser(context.Background(), uuid.New()); err == nil {
		t.Fatal("nil AdminClient.DeleteUser error = nil")
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()
	admin := NewAdminClient(srv.URL, "secret", srv.Client())
	if err := admin.DeleteUser(nilCtx, uuid.New()); err != nil {
		t.Fatalf("DeleteUser(nil ctx) error = %v", err)
	}
}

func jwtWithSubject(t *testing.T, tok jwt.Token) jwt.Token {
	t.Helper()
	if err := tok.Set(jwt.SubjectKey, uuid.NewString()); err != nil {
		t.Fatal(err)
	}
	if err := tok.Set("role", "authenticated"); err != nil {
		t.Fatal(err)
	}
	return tok
}
