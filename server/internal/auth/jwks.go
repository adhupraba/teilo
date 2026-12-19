package auth

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/lestrrat-go/jwx/v3/jwa"
	"github.com/lestrrat-go/jwx/v3/jwk"
)

const (
	defaultCacheTTL     = 5 * time.Minute
	minRefreshInterval  = 30 * time.Second
	defaultHTTPTimeout  = 10 * time.Second
	maxJWKSResponseSize = 1 << 20
)

type cachedKey struct {
	key       jwk.Key
	expiresAt time.Time
}

type refreshCall struct {
	done chan struct{}
	err  error
}

// JWKSVerifier verifies JWTs against keys fetched from a JWKS endpoint. Keys
// are cached by kid until the response's Cache-Control max-age (defaulting to
// five minutes). Unknown kids trigger a coalesced refresh, rate-limited to at
// most one fetch per thirty seconds.
type JWKSVerifier struct {
	issuer   string
	jwksURL  string
	audience string
	client   *http.Client
	now      func() time.Time

	mu                 sync.Mutex
	keys               map[string]cachedKey
	inflight           *refreshCall
	lastAttempt        time.Time
	minRefreshInterval time.Duration
}

func parseMaxAge(cacheControl string) time.Duration {
	for _, directive := range strings.Split(cacheControl, ",") {
		directive = strings.TrimSpace(directive)
		lower := strings.ToLower(directive)
		if !strings.HasPrefix(lower, "max-age=") {
			continue
		}
		raw := strings.TrimSpace(directive[len("max-age="):])
		raw = strings.Trim(raw, `"`)
		seconds, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || seconds < 0 {
			continue
		}
		return time.Duration(seconds) * time.Second
	}
	return defaultCacheTTL
}

// fetchKeys performs one JWKS HTTP GET and returns the usable asymmetric
// public keys plus the cache TTL derived from Cache-Control.
func (v *JWKSVerifier) fetchKeys(ctx context.Context) ([]jwk.Key, time.Duration, error) {
	fetchCtx, cancel := context.WithTimeout(ctx, defaultHTTPTimeout)
	defer cancel()

	req, err := http.NewRequestWithContext(fetchCtx, http.MethodGet, v.jwksURL, nil)
	if err != nil {
		return nil, 0, fmt.Errorf("build jwks request: %w", err)
	}
	req.Header.Set("Accept", "application/json")

	resp, err := v.client.Do(req)
	if err != nil {
		return nil, 0, fmt.Errorf("fetch jwks: %w", err)
	}
	defer func() { _ = resp.Body.Close() }()

	if resp.StatusCode < http.StatusOK || resp.StatusCode >= http.StatusMultipleChoices {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
		return nil, 0, fmt.Errorf("fetch jwks: unexpected status %d", resp.StatusCode)
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxJWKSResponseSize+1))
	if err != nil {
		return nil, 0, fmt.Errorf("read jwks: %w", err)
	}
	if len(body) > maxJWKSResponseSize {
		return nil, 0, fmt.Errorf("read jwks: response too large")
	}

	set, err := jwk.Parse(body)
	if err != nil {
		return nil, 0, fmt.Errorf("parse jwks: %w", err)
	}

	keys := make([]jwk.Key, 0, set.Len())
	for i := 0; i < set.Len(); i++ {
		key, ok := set.Key(i)
		if !ok {
			continue
		}
		kid, ok := key.KeyID()
		if !ok || strings.TrimSpace(kid) == "" {
			continue
		}
		switch key.KeyType() {
		case jwa.RSA(), jwa.EC(), jwa.OKP():
		default:
			continue
		}
		if usage, ok := key.KeyUsage(); ok && usage != string(jwk.ForSignature) {
			continue
		}
		if pub, err := key.PublicKey(); err == nil {
			key = pub
		}
		keys = append(keys, key)
	}

	ttl := parseMaxAge(resp.Header.Get("Cache-Control"))
	return keys, ttl, nil
}

// keyForKid returns the cached key for kid, refreshing the JWKS on a cache
// miss or expiry. Concurrent refreshes share a single in-flight HTTP fetch;
// refreshes are suppressed until the minimum refresh interval has elapsed.
func (v *JWKSVerifier) keyForKid(ctx context.Context, kid string) (jwk.Key, error) {
	for {
		v.mu.Lock()
		now := v.now()
		if entry, ok := v.keys[kid]; ok && !now.After(entry.expiresAt) {
			key := entry.key
			v.mu.Unlock()
			return key, nil
		}
		if call := v.inflight; call != nil {
			done := call.done
			v.mu.Unlock()
			select {
			case <-done:
				continue
			case <-ctx.Done():
				return nil, fmt.Errorf("%w: jwks refresh canceled", ErrUnauthorized)
			}
		}
		minInterval := v.minRefreshInterval
		if minInterval <= 0 {
			minInterval = minRefreshInterval
		}
		if !v.lastAttempt.IsZero() && now.Sub(v.lastAttempt) < minInterval {
			v.mu.Unlock()
			return nil, fmt.Errorf("%w: jwks refresh rate limited", ErrUnauthorized)
		}

		v.lastAttempt = now
		call := &refreshCall{done: make(chan struct{})}
		v.inflight = call
		v.mu.Unlock()

		keys, ttl, err := v.fetchKeys(ctx)

		v.mu.Lock()
		if err == nil && len(keys) > 0 {
			next := make(map[string]cachedKey, len(keys))
			expiresAt := v.now().Add(ttl)
			for _, key := range keys {
				keyID, ok := key.KeyID()
				if !ok || keyID == "" {
					continue
				}
				next[keyID] = cachedKey{key: key, expiresAt: expiresAt}
			}
			if len(next) == 0 {
				err = fmt.Errorf("jwks contained no usable keys")
			} else {
				v.keys = next
			}
		}
		v.lastAttempt = v.now()
		call.err = err
		v.inflight = nil
		v.mu.Unlock()
		close(call.done)

		if err != nil {
			return nil, fmt.Errorf("%w: jwks unavailable", ErrUnauthorized)
		}
	}
}
