package httpapi

import (
	"context"
	"net/http"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/settlements"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func toAPISettlement(s settlements.Settlement) Settlement {
	var settlementDate openapi_types.Date
	if parsed, err := time.Parse("2006-01-02", s.SettlementDate); err == nil {
		settlementDate = openapi_types.Date{Time: parsed}
	}
	return Settlement{
		Id:             s.ID,
		GroupId:        s.GroupID,
		FromUserId:     s.FromUserID,
		ToUserId:       s.ToUserID,
		AmountMinor:    s.AmountMinor,
		Currency:       s.Currency,
		SettlementDate: settlementDate,
		Note:           s.Note,
		CreatedBy:      s.CreatedBy,
		Version:        s.Version,
		CreatedAt:      s.CreatedAt,
		UpdatedAt:      s.UpdatedAt,
	}
}

func toAPISettlementDeleted(d settlements.DeletedEntity) DeletedEntity {
	return DeletedEntity{
		Id:      d.ID,
		Deleted: DeletedEntityDeleted(d.Deleted),
		Version: d.Version,
	}
}

// CreateSettlement implements POST /v1/settlements.
func (s *Server) CreateSettlement(ctx context.Context, request CreateSettlementRequestObject) (CreateSettlementResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	input := settlements.SettlementInput{
		ID:             uuid.UUID(body.Id),
		GroupID:        uuid.UUID(body.GroupId),
		FromUserID:     uuid.UUID(body.FromUserId),
		ToUserID:       uuid.UUID(body.ToUserId),
		AmountMinor:    body.AmountMinor,
		SettlementDate: body.SettlementDate.String(),
		Note:           body.Note,
	}
	res, err := Mutation[Settlement](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/settlements",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Settlement], error) {
		created, err := settlements.Create(innerCtx, q, userID, input)
		if err != nil {
			return MutationOutcome[Settlement]{}, err
		}
		return MutationOutcome[Settlement]{Status: http.StatusCreated, Payload: toAPISettlement(created)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// UpdateSettlement implements PATCH /v1/settlements/{id}.
func (s *Server) UpdateSettlement(ctx context.Context, request UpdateSettlementRequestObject) (UpdateSettlementResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	settlementID := uuid.UUID(request.Id)
	input := settlements.SettlementInput{
		GroupID:        uuid.UUID(body.GroupId),
		FromUserID:     uuid.UUID(body.FromUserId),
		ToUserID:       uuid.UUID(body.ToUserId),
		AmountMinor:    body.AmountMinor,
		SettlementDate: body.SettlementDate.String(),
		Note:           body.Note,
	}
	res, err := Mutation[Settlement](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/settlements/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Settlement], error) {
		updated, err := settlements.Update(innerCtx, q, userID, settlementID, input, body.BaseVersion)
		if err != nil {
			return MutationOutcome[Settlement]{}, err
		}
		return MutationOutcome[Settlement]{Status: http.StatusOK, Payload: toAPISettlement(updated)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteSettlement implements DELETE /v1/settlements/{id}.
func (s *Server) DeleteSettlement(ctx context.Context, request DeleteSettlementRequestObject) (DeleteSettlementResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	settlementID := uuid.UUID(request.Id)
	res, err := Mutation[DeletedEntity](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/settlements/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[DeletedEntity], error) {
		deleted, err := settlements.Delete(innerCtx, q, userID, settlementID, request.Params.BaseVersion)
		if err != nil {
			return MutationOutcome[DeletedEntity]{}, err
		}
		return MutationOutcome[DeletedEntity]{Status: http.StatusOK, Payload: toAPISettlementDeleted(deleted)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
