package httpapi

import (
	"context"
	"net/http"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func toAPIExpense(e expenses.Expense) Expense {
	payers := make([]ExpensePayer, 0, len(e.Payers))
	for _, p := range e.Payers {
		payers = append(payers, ExpensePayer{
			UserId:      p.UserID,
			AmountMinor: p.AmountMinor,
		})
	}
	splits := make([]ExpenseSplit, 0, len(e.Splits))
	for _, s := range e.Splits {
		var inputValue *int64
		if s.InputValue != nil {
			v := *s.InputValue
			inputValue = &v
		}
		splits = append(splits, ExpenseSplit{
			UserId:      s.UserID,
			AmountMinor: s.AmountMinor,
			InputValue:  inputValue,
		})
	}
	var expenseDate openapi_types.Date
	if parsed, err := time.Parse("2006-01-02", e.ExpenseDate); err == nil {
		expenseDate = openapi_types.Date{Time: parsed}
	}
	return Expense{
		Id:          e.ID,
		GroupId:     e.GroupID,
		Description: e.Description,
		AmountMinor: e.AmountMinor,
		Currency:    e.Currency,
		Category:    ExpenseCategory(e.Category),
		ExpenseDate: expenseDate,
		Notes:       e.Notes,
		SplitMode:   ExpenseSplitMode(e.SplitMode),
		CreatedBy:   e.CreatedBy,
		Version:     e.Version,
		CreatedAt:   e.CreatedAt,
		UpdatedAt:   e.UpdatedAt,
		Payers:      payers,
		Splits:      splits,
	}
}

func toAPIExpenseDeleted(d expenses.DeletedEntity) DeletedEntity {
	return DeletedEntity{
		Id:      d.ID,
		Deleted: DeletedEntityDeleted(d.Deleted),
		Version: d.Version,
	}
}

func payerInputsFromAPI(in []ExpensePayerInput) []expenses.PayerInput {
	out := make([]expenses.PayerInput, 0, len(in))
	for _, p := range in {
		out = append(out, expenses.PayerInput{
			UserID:      uuid.UUID(p.UserId),
			AmountMinor: p.AmountMinor,
		})
	}
	return out
}

func splitInputsFromAPI(in []ExpenseSplitInput) []expenses.SplitInput {
	out := make([]expenses.SplitInput, 0, len(in))
	for _, s := range in {
		var inputValue *int64
		if s.InputValue != nil {
			v := *s.InputValue
			inputValue = &v
		}
		out = append(out, expenses.SplitInput{
			UserID:      uuid.UUID(s.UserId),
			AmountMinor: s.AmountMinor,
			InputValue:  inputValue,
		})
	}
	return out
}

// CreateExpense implements POST /v1/expenses.
func (s *Server) CreateExpense(ctx context.Context, request CreateExpenseRequestObject) (CreateExpenseResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	input := expenses.ExpenseInput{
		ID:          uuid.UUID(body.Id),
		GroupID:     uuid.UUID(body.GroupId),
		Description: body.Description,
		AmountMinor: body.AmountMinor,
		Category:    string(body.Category),
		ExpenseDate: body.ExpenseDate.String(),
		Notes:       body.Notes,
		SplitMode:   string(body.SplitMode),
		Payers:      payerInputsFromAPI(body.Payers),
		Splits:      splitInputsFromAPI(body.Splits),
	}
	res, err := Mutation[Expense](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/expenses",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Expense], error) {
		created, err := expenses.Create(innerCtx, q, userID, input)
		if err != nil {
			return MutationOutcome[Expense]{}, err
		}
		return MutationOutcome[Expense]{Status: http.StatusCreated, Payload: toAPIExpense(created)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// UpdateExpense implements PATCH /v1/expenses/{id}.
func (s *Server) UpdateExpense(ctx context.Context, request UpdateExpenseRequestObject) (UpdateExpenseResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	expenseID := uuid.UUID(request.Id)
	input := expenses.ExpenseInput{
		GroupID:     uuid.UUID(body.GroupId),
		Description: body.Description,
		AmountMinor: body.AmountMinor,
		Category:    string(body.Category),
		ExpenseDate: body.ExpenseDate.String(),
		Notes:       body.Notes,
		SplitMode:   string(body.SplitMode),
		Payers:      payerInputsFromAPI(body.Payers),
		Splits:      splitInputsFromAPI(body.Splits),
	}
	res, err := Mutation[Expense](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/expenses/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Expense], error) {
		updated, err := expenses.Update(innerCtx, q, userID, expenseID, input, body.BaseVersion)
		if err != nil {
			return MutationOutcome[Expense]{}, err
		}
		return MutationOutcome[Expense]{Status: http.StatusOK, Payload: toAPIExpense(updated)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteExpense implements DELETE /v1/expenses/{id}.
func (s *Server) DeleteExpense(ctx context.Context, request DeleteExpenseRequestObject) (DeleteExpenseResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	expenseID := uuid.UUID(request.Id)
	res, err := Mutation[DeletedEntity](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/expenses/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[DeletedEntity], error) {
		deleted, err := expenses.Delete(innerCtx, q, userID, expenseID, request.Params.BaseVersion)
		if err != nil {
			return MutationOutcome[DeletedEntity]{}, err
		}
		return MutationOutcome[DeletedEntity]{Status: http.StatusOK, Payload: toAPIExpenseDeleted(deleted)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
