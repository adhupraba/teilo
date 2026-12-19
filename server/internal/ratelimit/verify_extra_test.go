package ratelimit

import (
	"testing"
	"time"

	"golang.org/x/time/rate"
)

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
