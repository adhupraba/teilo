package httpapi

import (
	"context"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/groups"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func toAPIPublicProfile(p accounts.PublicProfile) PublicProfile {
	return PublicProfile{
		Id:          p.ID,
		DisplayName: p.DisplayName,
		AvatarColor: p.AvatarColor,
		Locale:      p.Locale,
		Version:     p.Version,
		CreatedAt:   p.CreatedAt,
		UpdatedAt:   p.UpdatedAt,
	}
}

func toAPIInviteCreateResponse(r groups.InviteCreateResponse) InviteCreateResponse {
	return InviteCreateResponse{
		Id:        r.ID,
		Token:     r.Token,
		Url:       r.URL,
		ExpiresAt: r.ExpiresAt,
		MaxUses:   r.MaxUses,
		Uses:      r.Uses,
	}
}

func toAPIInviteListResponse(r groups.InviteListResponse) InviteListResponse {
	out := InviteListResponse{Invites: make([]InviteListItem, 0, len(r.Invites))}
	for _, item := range r.Invites {
		out.Invites = append(out.Invites, InviteListItem{
			Id:        item.ID,
			ExpiresAt: item.ExpiresAt,
			MaxUses:   item.MaxUses,
			Uses:      item.Uses,
			CreatedAt: item.CreatedAt,
		})
	}
	return out
}

func toAPIInvitePreview(p groups.InvitePreview) InvitePreview {
	members := make([]PublicProfile, 0, len(p.Members))
	for _, member := range p.Members {
		members = append(members, toAPIPublicProfile(member))
	}
	return InvitePreview{
		GroupId:     p.GroupID,
		GroupName:   p.GroupName,
		Inviter:     toAPIPublicProfile(p.Inviter),
		Members:     members,
		MemberCount: p.MemberCount,
		Currency:    p.Currency,
	}
}

func toAPIInviteAcceptResponse(r groups.InviteAcceptResponse) InviteAcceptResponse {
	return InviteAcceptResponse{
		GroupId:    r.GroupID,
		Membership: toAPIGroupMember(r.Membership),
	}
}

// ListInvites implements GET /v1/groups/{id}/invites.
func (s *Server) ListInvites(ctx context.Context, request ListInvitesRequestObject) (ListInvitesResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	groupID := uuid.UUID(request.Id)
	list, err := groups.ListInvites(ctx, store.New(s.pool), userID, groupID)
	if err != nil {
		return nil, err
	}
	return ListInvites200JSONResponse(toAPIInviteListResponse(list)), nil
}

// CreateInvite implements POST /v1/groups/{id}/invites.
func (s *Server) CreateInvite(ctx context.Context, request CreateInviteRequestObject) (CreateInviteResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	groupID := uuid.UUID(request.Id)
	input := groups.InviteCreateInput{PublicURL: s.cfg.PublicURL}
	if request.Body != nil {
		input.ExpiresInDays = request.Body.ExpiresInDays
		input.MaxUses = request.Body.MaxUses
	}
	res, err := Mutation[InviteCreateResponse](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/groups/{id}/invites",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[InviteCreateResponse], error) {
		created, err := groups.CreateInvite(innerCtx, q, userID, groupID, input)
		if err != nil {
			return MutationOutcome[InviteCreateResponse]{}, err
		}
		return MutationOutcome[InviteCreateResponse]{
			Status:  http.StatusCreated,
			Payload: toAPIInviteCreateResponse(created),
		}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// RevokeInvite implements DELETE /v1/groups/{id}/invites/{inviteId}.
func (s *Server) RevokeInvite(ctx context.Context, request RevokeInviteRequestObject) (RevokeInviteResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	groupID := uuid.UUID(request.Id)
	inviteID := uuid.UUID(request.InviteId)
	res, err := Mutation[struct{}](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/groups/{id}/invites/{inviteId}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[struct{}], error) {
		if err := groups.RevokeInvite(innerCtx, q, userID, groupID, inviteID); err != nil {
			return MutationOutcome[struct{}]{}, err
		}
		return MutationOutcome[struct{}]{Status: http.StatusNoContent}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// PreviewInvite implements GET /v1/invites/{token}.
func (s *Server) PreviewInvite(ctx context.Context, request PreviewInviteRequestObject) (PreviewInviteResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	preview, err := groups.PreviewInvite(ctx, store.New(s.pool), userID, request.Token)
	if err != nil {
		return nil, err
	}
	return PreviewInvite200JSONResponse(toAPIInvitePreview(preview)), nil
}

// AcceptInvite implements POST /v1/invites/{token}/accept.
func (s *Server) AcceptInvite(ctx context.Context, request AcceptInviteRequestObject) (AcceptInviteResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	res, err := Mutation[InviteAcceptResponse](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPost,
		RouteTemplate: "/v1/invites/{token}/accept",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[InviteAcceptResponse], error) {
		accepted, err := groups.AcceptInvite(innerCtx, q, userID, request.Token)
		if err != nil {
			return MutationOutcome[InviteAcceptResponse]{}, err
		}
		return MutationOutcome[InviteAcceptResponse]{
			Status:  http.StatusOK,
			Payload: toAPIInviteAcceptResponse(accepted),
		}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
