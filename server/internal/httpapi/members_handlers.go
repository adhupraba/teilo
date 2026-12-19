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

func toAPIGroupMember(m groups.GroupMember) GroupMember {
	return GroupMember{
		GroupId:   m.GroupID,
		UserId:    m.UserID,
		Role:      GroupMemberRole(m.Role),
		Muted:     m.Muted,
		JoinedAt:  m.JoinedAt,
		LeftAt:    m.LeftAt,
		Version:   m.Version,
		UpdatedAt: m.UpdatedAt,
	}
}

// AddGroupMember implements POST /v1/groups/{id}/members.
func (s *Server) AddGroupMember(ctx context.Context, request AddGroupMemberRequestObject) (AddGroupMemberResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	groupID := uuid.UUID(request.Id)
	targetID := uuid.UUID(request.Body.UserId)
	res, err := Mutation[GroupMember](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/groups/{id}/members",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[GroupMember], error) {
		member, err := groups.AddMember(innerCtx, q, userID, groupID, targetID)
		if err != nil {
			return MutationOutcome[GroupMember]{}, err
		}
		return MutationOutcome[GroupMember]{Status: http.StatusCreated, Payload: toAPIGroupMember(member)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// UpdateMyMembership implements PATCH /v1/groups/{id}/members/me.
func (s *Server) UpdateMyMembership(ctx context.Context, request UpdateMyMembershipRequestObject) (UpdateMyMembershipResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	groupID := uuid.UUID(request.Id)
	muted := request.Body.Muted
	res, err := Mutation[GroupMember](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/groups/{id}/members/me",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[GroupMember], error) {
		member, err := groups.SetMuted(innerCtx, q, userID, groupID, muted)
		if err != nil {
			return MutationOutcome[GroupMember]{}, err
		}
		return MutationOutcome[GroupMember]{Status: http.StatusOK, Payload: toAPIGroupMember(member)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// RemoveGroupMember implements DELETE /v1/groups/{id}/members/{userId}.
func (s *Server) RemoveGroupMember(ctx context.Context, request RemoveGroupMemberRequestObject) (RemoveGroupMemberResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	groupID := uuid.UUID(request.Id)
	targetID := uuid.UUID(request.UserId)
	res, err := Mutation[DeletedEntity](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/groups/{id}/members/{userId}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[DeletedEntity], error) {
		deleted, err := groups.Leave(innerCtx, q, userID, groupID, targetID)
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
