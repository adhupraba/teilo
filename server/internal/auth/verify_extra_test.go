package auth

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/google/uuid"
	jwt "github.com/lestrrat-go/jwx/v3/jwt"
)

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
