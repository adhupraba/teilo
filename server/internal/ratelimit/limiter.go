// Package ratelimit provides an in-memory token-bucket limiter with lazy
// bucket cleanup. It uses no background goroutines, so idle processes stay
// idle and cleanup happens only when Allow is next called.
package ratelimit

import (
	"sync"
	"time"

	"golang.org/x/time/rate"
)

const (
	// bucketIdleTTL is how long an unused bucket is retained before a later
	// Allow call may drop it.
	bucketIdleTTL = 10 * time.Minute
	// cleanupInterval bounds how often lazy cleanup scans the bucket map.
	cleanupInterval = time.Minute
)

type bucket struct {
	limiter  *rate.Limiter
	lastSeen time.Time
}

// Limiter stores one token bucket per opaque key. Keys should already be
// hashed or otherwise opaque; raw client IPs are never stored here.
type Limiter struct {
	now         func() time.Time
	buckets     map[string]*bucket
	mu          sync.Mutex
	lastCleanup time.Time
}

// New constructs a Limiter using now as its clock. A nil clock defaults to
// time.Now.
func New(now func() time.Time) *Limiter {
	if now == nil {
		now = time.Now
	}
	return &Limiter{
		now:     now,
		buckets: make(map[string]*bucket),
	}
}

// Allow reports whether one event for key is permitted at the current time
// under the token bucket with rate r (tokens per second) and burst capacity.
// When denied, retryAfter is the duration until the next token is available.
// Old buckets are cleared lazily during Allow; no goroutine is started.
func (l *Limiter) Allow(key string, r rate.Limit, burst int) (allowed bool, retryAfter time.Duration) {
	if l == nil {
		return false, time.Second
	}
	l.mu.Lock()
	defer l.mu.Unlock()

	nowFn := l.now
	if nowFn == nil {
		nowFn = time.Now
	}
	now := nowFn()
	if l.buckets == nil {
		l.buckets = make(map[string]*bucket)
	}
	l.cleanupLocked(now)

	b, ok := l.buckets[key]
	if !ok {
		if r <= 0 || burst <= 0 {
			return false, time.Second
		}
		b = &bucket{
			limiter:  rate.NewLimiter(r, burst),
			lastSeen: now,
		}
		l.buckets[key] = b
	}
	b.lastSeen = now

	reservation := b.limiter.ReserveN(now, 1)
	if !reservation.OK() {
		return false, time.Second
	}
	delay := reservation.DelayFrom(now)
	if delay > 0 {
		// Cancelling restores the reserved token so a rejected request does
		// not make the next retry window longer.
		reservation.CancelAt(now)
		return false, delay
	}
	return true, 0
}

func (l *Limiter) cleanupLocked(now time.Time) {
	if !l.lastCleanup.IsZero() && now.Sub(l.lastCleanup) < cleanupInterval {
		return
	}
	for key, b := range l.buckets {
		if now.Sub(b.lastSeen) >= bucketIdleTTL {
			delete(l.buckets, key)
		}
	}
	l.lastCleanup = now
}
