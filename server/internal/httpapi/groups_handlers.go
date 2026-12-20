package httpapi

import (
	"context"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/groups"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func toAPIGroup(g groups.Group) Group {
	return Group{
		Id:            g.ID,
		Name:          g.Name,
		Currency:      g.Currency,
		Icon:          GroupIcon(g.Icon),
		Color:         int(g.Color),
		SimplifyDebts: g.SimplifyDebts,
		CreatedBy:     g.CreatedBy,
		Version:       g.Version,
		CreatedAt:     g.CreatedAt,
		UpdatedAt:     g.UpdatedAt,
	}
}

func toAPIDeletedEntity(d groups.DeletedEntity) DeletedEntity {
	return DeletedEntity{
		Id:      d.ID,
		Deleted: DeletedEntityDeleted(d.Deleted),
		Version: d.Version,
	}
}

// CreateGroup implements POST /v1/groups.
func (s *Server) CreateGroup(ctx context.Context, request CreateGroupRequestObject) (CreateGroupResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	res, err := Mutation[Group](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/groups",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Group], error) {
		created, err := groups.Create(innerCtx, q, userID, groups.CreateGroupInput{
			ID:            uuid.UUID(body.Id),
			Name:          body.Name,
			Currency:      body.Currency,
			Icon:          string(body.Icon),
			Color:         int16(body.Color), // #nosec G115 -- OpenAPI validation bounds color to int16 range.
			SimplifyDebts: body.SimplifyDebts,
		})
		if err != nil {
			return MutationOutcome[Group]{}, err
		}
		return MutationOutcome[Group]{Status: http.StatusCreated, Payload: toAPIGroup(created)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// UpdateGroup implements PATCH /v1/groups/{id}.
func (s *Server) UpdateGroup(ctx context.Context, request UpdateGroupRequestObject) (UpdateGroupResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	groupID := uuid.UUID(request.Id)
	res, err := Mutation[Group](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/groups/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Group], error) {
		updated, err := groups.Update(innerCtx, q, userID, groupID, groups.UpdateGroupInput{
			Name:          body.Name,
			Currency:      body.Currency,
			Icon:          string(body.Icon),
			Color:         int16(body.Color), // #nosec G115 -- OpenAPI validation bounds color to int16 range.
			SimplifyDebts: body.SimplifyDebts,
			BaseVersion:   body.BaseVersion,
		})
		if err != nil {
			return MutationOutcome[Group]{}, err
		}
		return MutationOutcome[Group]{Status: http.StatusOK, Payload: toAPIGroup(updated)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteGroup implements DELETE /v1/groups/{id}.
func (s *Server) DeleteGroup(ctx context.Context, request DeleteGroupRequestObject) (DeleteGroupResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	groupID := uuid.UUID(request.Id)
	res, err := Mutation[DeletedEntity](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/groups/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[DeletedEntity], error) {
		deleted, err := groups.Delete(innerCtx, q, userID, groupID, request.Params.BaseVersion)
		if err != nil {
			return MutationOutcome[DeletedEntity]{}, err
		}
		return MutationOutcome[DeletedEntity]{Status: http.StatusOK, Payload: toAPIDeletedEntity(deleted)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
