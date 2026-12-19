package comments

import (
	"context"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestCommentHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}

	if _, err := Create(nilCtx, nil, userID, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, commentID, "updated", 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, commentID, "updated", 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, commentID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, commentID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestCommentDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	commentID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	if _, err := Create(ctx, q, userID, expenseID, CreateCommentInput{ID: commentID, Body: "hello"}); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, commentID, "updated", 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, commentID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
