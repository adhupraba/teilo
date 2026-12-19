package settlements

import (
	"context"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestSettlementHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}

	active := map[uuid.UUID]struct{}{userID: {}, otherID: {}}
	valid := SettlementInput{
		ID: settlementID, GroupID: groupID, FromUserID: userID, ToUserID: otherID,
		AmountMinor: 100, SettlementDate: "2026-12-19",
	}
	if _, err := validateSettlement(valid, "EUR", active); err != nil {
		t.Fatalf("validateSettlement(valid) error = %v", err)
	}
	if _, err := validateSettlement(valid, "ZZZ", active); err == nil {
		t.Fatal("validateSettlement(unsupported currency) error = nil")
	}

	if _, err := Create(nilCtx, nil, userID, valid); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, valid); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, settlementID, valid, 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, settlementID, valid, 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, settlementID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, settlementID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestSettlementDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	settlementID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")
	valid := SettlementInput{
		ID: settlementID, GroupID: groupID, FromUserID: userID, ToUserID: otherID,
		AmountMinor: 100, SettlementDate: "2026-12-19",
	}
	if _, err := Create(ctx, q, userID, valid); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, settlementID, valid, 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, settlementID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
