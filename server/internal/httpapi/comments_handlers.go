package httpapi

import (
	"context"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/comments"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func toAPIComment(c comments.Comment) Comment {
	return Comment{
		Id:        c.ID,
		GroupId:   c.GroupID,
		ExpenseId: c.ExpenseID,
		AuthorId:  c.AuthorID,
		Body:      c.Body,
		Version:   c.Version,
		CreatedAt: c.CreatedAt,
		UpdatedAt: c.UpdatedAt,
	}
}

func toAPICommentDeleted(d comments.DeletedEntity) DeletedEntity {
	return DeletedEntity{
		Id:      d.ID,
		Deleted: DeletedEntityDeleted(d.Deleted),
		Version: d.Version,
	}
}

// CreateComment implements POST /v1/expenses/{id}/comments.
func (s *Server) CreateComment(ctx context.Context, request CreateCommentRequestObject) (CreateCommentResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	expenseID := uuid.UUID(request.Id)
	body := request.Body
	input := comments.CreateCommentInput{
		ID:   uuid.UUID(body.Id),
		Body: body.Body,
	}
	res, err := Mutation[Comment](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/expenses/{id}/comments",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Comment], error) {
		created, err := comments.Create(innerCtx, q, userID, expenseID, input)
		if err != nil {
			return MutationOutcome[Comment]{}, err
		}
		return MutationOutcome[Comment]{Status: http.StatusCreated, Payload: toAPIComment(created)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// UpdateComment implements PATCH /v1/comments/{id}.
func (s *Server) UpdateComment(ctx context.Context, request UpdateCommentRequestObject) (UpdateCommentResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	commentID := uuid.UUID(request.Id)
	body := request.Body
	res, err := Mutation[Comment](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/comments/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Comment], error) {
		updated, err := comments.Update(innerCtx, q, userID, commentID, body.Body, body.BaseVersion)
		if err != nil {
			return MutationOutcome[Comment]{}, err
		}
		return MutationOutcome[Comment]{Status: http.StatusOK, Payload: toAPIComment(updated)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteComment implements DELETE /v1/comments/{id}.
func (s *Server) DeleteComment(ctx context.Context, request DeleteCommentRequestObject) (DeleteCommentResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	commentID := uuid.UUID(request.Id)
	res, err := Mutation[DeletedEntity](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/comments/{id}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[DeletedEntity], error) {
		deleted, err := comments.Delete(innerCtx, q, userID, commentID, request.Params.BaseVersion)
		if err != nil {
			return MutationOutcome[DeletedEntity]{}, err
		}
		return MutationOutcome[DeletedEntity]{Status: http.StatusOK, Payload: toAPICommentDeleted(deleted)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
