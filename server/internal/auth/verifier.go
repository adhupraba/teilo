package auth

import (
	"context"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/lestrrat-go/jwx/v3/jwa"
	"github.com/lestrrat-go/jwx/v3/jws"
	"github.com/lestrrat-go/jwx/v3/jwt"
)

// Verifier verifies raw bearer JWTs and returns normalised claims.
type Verifier interface {
	Verify(ctx context.Context, rawJWT string) (Claims, error)
}

// NewVerifier validates the auth configuration and constructs a JWKS-backed
// verifier. No network request is made until the first verification.
func NewVerifier(issuer, jwksURL, audience string, client *http.Client) (*JWKSVerifier, error) {
	issuer = strings.TrimSpace(issuer)
	jwksURL = strings.TrimSpace(jwksURL)
	audience = strings.TrimSpace(audience)
	if issuer == "" {
		return nil, fmt.Errorf("auth: issuer is required")
	}
	if jwksURL == "" {
		return nil, fmt.Errorf("auth: jwks URL is required")
	}
	parsed, err := url.Parse(jwksURL)
	if err != nil || parsed.Scheme == "" || parsed.Host == "" {
		return nil, fmt.Errorf("auth: jwks URL is invalid")
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, fmt.Errorf("auth: jwks URL scheme must be http or https")
	}
	if audience == "" {
		return nil, fmt.Errorf("auth: audience is required")
	}
	if client == nil {
		client = &http.Client{Timeout: defaultHTTPTimeout}
	}
	return &JWKSVerifier{
		issuer:             issuer,
		jwksURL:            jwksURL,
		audience:           audience,
		client:             client,
		now:                time.Now,
		keys:               make(map[string]cachedKey),
		minRefreshInterval: minRefreshInterval,
	}, nil
}

// Verify checks the token's signature and standard claims against the
// configured issuer, audience and clock. Every failure wraps ErrUnauthorized
// and never includes the raw token or its claims.
func (v *JWKSVerifier) Verify(ctx context.Context, rawJWT string) (Claims, error) {
	if v == nil {
		return Claims{}, fmt.Errorf("%w: nil verifier", ErrUnauthorized)
	}
	if ctx == nil {
		ctx = context.Background()
	}
	if err := ctx.Err(); err != nil {
		return Claims{}, fmt.Errorf("%w: request canceled", ErrUnauthorized)
	}
	if strings.TrimSpace(rawJWT) == "" {
		return Claims{}, fmt.Errorf("%w: missing token", ErrUnauthorized)
	}

	msg, err := jws.ParseString(rawJWT)
	if err != nil {
		return Claims{}, fmt.Errorf("%w: malformed token", ErrUnauthorized)
	}
	sigs := msg.Signatures()
	if len(sigs) != 1 || sigs[0].ProtectedHeaders() == nil {
		return Claims{}, fmt.Errorf("%w: malformed token", ErrUnauthorized)
	}
	headers := sigs[0].ProtectedHeaders()
	alg, ok := headers.Algorithm()
	if !ok || !allowedSignatureAlgorithm(alg) {
		return Claims{}, fmt.Errorf("%w: unsupported algorithm", ErrUnauthorized)
	}
	kid, ok := headers.KeyID()
	if !ok || strings.TrimSpace(kid) == "" {
		return Claims{}, fmt.Errorf("%w: missing kid", ErrUnauthorized)
	}

	key, err := v.keyForKid(ctx, kid)
	if err != nil {
		return Claims{}, err
	}
	payload, err := jws.Verify([]byte(rawJWT), jws.WithKey(alg, key))
	if err != nil {
		return Claims{}, fmt.Errorf("%w: invalid signature", ErrUnauthorized)
	}

	tok, err := jwt.Parse(payload, jwt.WithVerify(false), jwt.WithValidate(false))
	if err != nil {
		return Claims{}, fmt.Errorf("%w: malformed claims", ErrUnauthorized)
	}
	if err := v.validateTokenClaims(tok); err != nil {
		return Claims{}, err
	}
	claims, err := ClaimsFromToken(tok)
	if err != nil {
		return Claims{}, err
	}
	return claims, nil
}

func allowedSignatureAlgorithm(alg jwa.SignatureAlgorithm) bool {
	return alg == jwa.RS256() || alg == jwa.ES256() || alg == jwa.EdDSA()
}

func (v *JWKSVerifier) validateTokenClaims(tok jwt.Token) error {
	iss, ok := tok.Issuer()
	if !ok || iss != v.issuer {
		return fmt.Errorf("%w: invalid issuer", ErrUnauthorized)
	}

	audiences, ok := tok.Audience()
	if !ok || len(audiences) == 0 {
		return fmt.Errorf("%w: missing audience", ErrUnauthorized)
	}
	audienceMatch := false
	for _, audience := range audiences {
		if audience == v.audience {
			audienceMatch = true
			break
		}
	}
	if !audienceMatch {
		return fmt.Errorf("%w: invalid audience", ErrUnauthorized)
	}

	now := v.now()
	exp, ok := tok.Expiration()
	if !ok {
		return fmt.Errorf("%w: missing expiration", ErrUnauthorized)
	}
	if !now.Before(exp) {
		return fmt.Errorf("%w: token expired", ErrUnauthorized)
	}
	if nbf, ok := tok.NotBefore(); ok && now.Before(nbf) {
		return fmt.Errorf("%w: token not yet valid", ErrUnauthorized)
	}
	return nil
}
