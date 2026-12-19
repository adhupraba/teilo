package store_test

import (
	"context"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func TestWithTxPanicRollsBackAndRepanics(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)
	insertedID := uuid.New()
	func() {
		defer func() {
			if rec := recover(); rec == nil {
				t.Fatal("WithTx did not re-panic on panic")
			}
		}()
		_ = store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			if _, err := tx.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'panic@example.com', 'Panic', 0, 'en')`, insertedID); err != nil {
				return err
			}
			panic("rollback and re-panic")
		})
	}()
	var count int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM profiles WHERE id = $1`, insertedID).Scan(&count); err != nil {
		t.Fatalf("count profile: %v", err)
	}
	if count != 0 {
		t.Fatalf("profile rows after panicked tx = %d, want 0", count)
	}
}
