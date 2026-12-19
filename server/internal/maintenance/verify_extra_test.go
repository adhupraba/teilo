package maintenance

import (
	"context"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
)

func TestSweeperDefaultsAndNilPaths(t *testing.T) {
	var nilCtx context.Context
	s := New(nil, 0, nil)
	if s.currentTime().IsZero() {
		t.Fatal("New(nil, 0, nil).currentTime() is zero")
	}
	if s.retentionDays != defaultRetentionDays {
		t.Fatalf("retentionDays = %d, want %d", s.retentionDays, defaultRetentionDays)
	}
	(&Sweeper{}).currentTime()

	var nilSweeper *Sweeper
	if err := nilSweeper.OnRequest(context.Background(), nil); err != nil {
		t.Fatalf("nil Sweeper.OnRequest() error = %v", err)
	}
	nilSweeper.OnActivity(context.Background(), nil)
	if err := s.OnRequest(context.Background(), nil); err == nil {
		t.Fatal("OnRequest(nil queries) error = nil")
	}
	s.OnActivity(context.Background(), nil)

	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	if err := s.OnRequest(nilCtx, q); err == nil {
		t.Fatal("OnRequest(closed pool) error = nil")
	}
	s.OnActivity(nilCtx, q)
}
