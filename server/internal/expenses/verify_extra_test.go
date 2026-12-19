package expenses

import (
	"context"
	"testing"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestExpenseHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}
	if _, err := expenseFromRow(store.GetExpenseWithChildrenRow{Payers: []byte("{invalid")}); err == nil {
		t.Fatal("expenseFromRow(invalid payers) error = nil")
	}
	if _, err := expenseFromRow(store.GetExpenseWithChildrenRow{Splits: []byte("{invalid")}); err == nil {
		t.Fatal("expenseFromRow(invalid splits) error = nil")
	}
	empty, err := expenseFromRow(store.GetExpenseWithChildrenRow{Payers: []byte("null"), Splits: []byte("null")})
	if err != nil || empty.Payers == nil || empty.Splits == nil {
		t.Fatalf("expenseFromRow(null children) = %+v, %v", empty, err)
	}

	active := map[uuid.UUID]struct{}{userID: {}}
	valid := ExpenseInput{
		ID: expenseID, GroupID: userID, Description: "Lunch", AmountMinor: 100,
		Category: "food_drink", ExpenseDate: "2026-12-19", SplitMode: "equal",
		Payers: []PayerInput{{UserID: userID, AmountMinor: 100}},
		Splits: []SplitInput{{UserID: userID, AmountMinor: 100}},
	}
	if _, err := validateExpense(valid, "EUR", active); err != nil {
		t.Fatalf("validateExpense(valid) error = %v", err)
	}
	if _, err := validateExpense(valid, "ZZZ", active); err == nil {
		t.Fatal("validateExpense(unsupported currency) error = nil")
	}

	if _, err := GetExpense(nilCtx, nil, expenseID); err == nil {
		t.Fatal("GetExpense(nil queries) error = nil")
	}
	if _, err := Create(nilCtx, nil, userID, valid); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, valid); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, expenseID, valid, 1); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Update(ctx, store.New(nil), uuid.Nil, expenseID, valid, 1); err == nil {
		t.Fatal("Update(nil actor) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, expenseID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
	if _, err := Delete(ctx, store.New(nil), uuid.Nil, expenseID, 1); err == nil {
		t.Fatal("Delete(nil actor) error = nil")
	}
}

func TestExpenseDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	expenseID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	valid := ExpenseInput{
		ID: expenseID, GroupID: userID, Description: "Lunch", AmountMinor: 100,
		Category: "food_drink", ExpenseDate: "2026-12-19", SplitMode: "equal",
		Payers: []PayerInput{{UserID: userID, AmountMinor: 100}},
		Splits: []SplitInput{{UserID: userID, AmountMinor: 100}},
	}
	if _, err := GetExpense(ctx, q, expenseID); err == nil {
		t.Fatal("GetExpense(closed pool) error = nil")
	}
	if _, err := Create(ctx, q, userID, valid); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, expenseID, valid, 1); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, expenseID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
