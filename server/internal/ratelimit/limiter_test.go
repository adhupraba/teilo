package ratelimit

import (
	"runtime"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"golang.org/x/time/rate"
)

func TestAllowTokenBucketWithFakeClock(t *testing.T) {
	now := time.Unix(1_700_000_000, 0)
	limiter := New(func() time.Time { return now })

	for i := 0; i < 2; i++ {
		allowed, retryAfter := limiter.Allow("user-1", rate.Limit(2), 2)
		if !allowed || retryAfter != 0 {
			t.Fatalf("call %d = (%v, %v), want (true, 0)", i, allowed, retryAfter)
		}
	}

	allowed, retryAfter := limiter.Allow("user-1", rate.Limit(2), 2)
	if allowed {
		t.Fatal("third token was allowed before refill")
	}
	if retryAfter < 450*time.Millisecond || retryAfter > 550*time.Millisecond {
		t.Fatalf("retryAfter = %v, want about 500ms", retryAfter)
	}

	// A denied attempt must not consume tokens or push the retry window out.
	allowed, retryAfterAgain := limiter.Allow("user-1", rate.Limit(2), 2)
	if allowed {
		t.Fatal("second denied token was allowed")
	}
	if retryAfterAgain < 450*time.Millisecond || retryAfterAgain > 550*time.Millisecond {
		t.Fatalf("repeat retryAfter = %v, want about 500ms", retryAfterAgain)
	}

	now = now.Add(500 * time.Millisecond)
	allowed, retryAfter = limiter.Allow("user-1", rate.Limit(2), 2)
	if !allowed || retryAfter != 0 {
		t.Fatalf("after refill = (%v, %v), want (true, 0)", allowed, retryAfter)
	}
	allowed, retryAfter = limiter.Allow("user-1", rate.Limit(2), 2)
	if allowed || retryAfter <= 0 {
		t.Fatalf("immediately after refill = (%v, %v), want (false, >0)", allowed, retryAfter)
	}
}

func TestAllowIsolatesKeys(t *testing.T) {
	now := time.Unix(1_700_000_000, 0)
	limiter := New(func() time.Time { return now })

	if allowed, _ := limiter.Allow("a", rate.Limit(1), 1); !allowed {
		t.Fatal("first request for key a was denied")
	}
	if allowed, _ := limiter.Allow("a", rate.Limit(1), 1); allowed {
		t.Fatal("second request for key a was allowed")
	}
	if allowed, _ := limiter.Allow("b", rate.Limit(1), 1); !allowed {
		t.Fatal("first request for key b was denied")
	}
}

func TestNewNilClockFallsBackToTimeNow(t *testing.T) {
	limiter := New(nil)
	if limiter == nil {
		t.Fatal("New(nil) returned nil")
	}
	if allowed, _ := limiter.Allow("key", rate.Limit(1), 1); !allowed {
		t.Fatal("first request with default clock was denied")
	}
}

func TestCleanupRemovesIdleBucketsLazily(t *testing.T) {
	now := time.Unix(1_700_000_000, 0)
	limiter := New(func() time.Time { return now })

	if allowed, _ := limiter.Allow("stale", rate.Limit(1), 1); !allowed {
		t.Fatal("stale first request denied")
	}
	if allowed, _ := limiter.Allow("active", rate.Limit(1), 1); !allowed {
		t.Fatal("active first request denied")
	}

	// Keep "active" warm across the first cleanup interval.
	now = now.Add(5 * time.Minute)
	if allowed, _ := limiter.Allow("active", rate.Limit(1), 1); !allowed {
		t.Fatal("active warm-up request denied")
	}
	if len(limiter.buckets) != 2 {
		t.Fatalf("bucket count after warm-up = %d, want 2", len(limiter.buckets))
	}

	// Once "stale" exceeds the idle TTL, the next access drops it while the
	// recently used bucket remains.
	now = now.Add(6 * time.Minute)
	if allowed, _ := limiter.Allow("active", rate.Limit(1), 1); !allowed {
		t.Fatal("active request denied")
	}
	if len(limiter.buckets) != 1 {
		t.Fatalf("bucket count after cleanup = %d, want 1", len(limiter.buckets))
	}
	if _, ok := limiter.buckets["stale"]; ok {
		t.Fatal("stale bucket was not removed")
	}
	if _, ok := limiter.buckets["active"]; !ok {
		t.Fatal("active bucket was removed")
	}
}

func TestAllowConcurrentAccessIsSafe(t *testing.T) {
	now := time.Unix(1_700_000_000, 0)
	limiter := New(func() time.Time { return now })

	const (
		goroutines = 16
		perRoutine = 50
	)
	var allowedCount atomic.Int64
	var wg sync.WaitGroup
	for g := 0; g < goroutines; g++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			for i := 0; i < perRoutine; i++ {
				key := "shared"
				if i%2 == 0 {
					key = "worker-" + string(rune('a'+id))
				}
				if allowed, _ := limiter.Allow(key, rate.Limit(10), 10); allowed {
					allowedCount.Add(1)
				}
			}
		}(g)
	}
	wg.Wait()
	if allowedCount.Load() == 0 {
		t.Fatal("no concurrent requests were allowed")
	}
	if allowedCount.Load() > goroutines*perRoutine {
		t.Fatalf("allowed %d > total %d", allowedCount.Load(), goroutines*perRoutine)
	}
}

func TestNoGoroutineLeak(t *testing.T) {
	runtime.GC()
	before := runtime.NumGoroutine()
	now := time.Unix(1_700_000_000, 0)
	limiter := New(func() time.Time { return now })
	for i := 0; i < 1000; i++ {
		_, _ = limiter.Allow("key", rate.Limit(10), 10)
	}
	runtime.GC()
	after := runtime.NumGoroutine()
	if after > before {
		t.Fatalf("goroutines grew from %d to %d after repeated Allow calls", before, after)
	}
}

func TestLimiterNilAndInvalidParameters(t *testing.T) {
	var nilLimiter *Limiter
	if allowed, retry := nilLimiter.Allow("key", rate.Limit(1), 1); allowed || retry != time.Second {
		t.Fatalf("nil Limiter.Allow() = %v, %v", allowed, retry)
	}

	zeroValue := &Limiter{}
	if allowed, _ := zeroValue.Allow("zero-rate", 0, 1); allowed {
		t.Fatal("Allow(zero rate) = true, want false")
	}
	if allowed, _ := zeroValue.Allow("zero-burst", rate.Limit(1), 0); allowed {
		t.Fatal("Allow(zero burst) = true, want false")
	}
	if allowed, retry := zeroValue.Allow("ok", rate.Limit(1), 1); !allowed || retry != 0 {
		t.Fatalf("zero-value Limiter.Allow() = %v, %v, want true, 0", allowed, retry)
	}
}
