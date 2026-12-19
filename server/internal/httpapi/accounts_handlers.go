package httpapi

import (
	"context"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	openapi_types "github.com/oapi-codegen/runtime/types"
)

func toAPIProfile(p accounts.Profile) Profile {
	return Profile{
		Id:          p.ID,
		Email:       openapi_types.Email(p.Email),
		DisplayName: p.DisplayName,
		AvatarColor: p.AvatarColor,
		Locale:      p.Locale,
		NotificationPrefs: NotificationPrefs{
			ExpenseAdded:       p.NotificationPrefs.ExpenseAdded,
			ExpenseUpdated:     p.NotificationPrefs.ExpenseUpdated,
			ExpenseDeleted:     p.NotificationPrefs.ExpenseDeleted,
			SettlementRecorded: p.NotificationPrefs.SettlementRecorded,
			CommentAdded:       p.NotificationPrefs.CommentAdded,
			MemberJoined:       p.NotificationPrefs.MemberJoined,
		},
		Version:   p.Version,
		CreatedAt: p.CreatedAt,
		UpdatedAt: p.UpdatedAt,
	}
}

func toAPIDevice(d accounts.Device) Device {
	return Device{
		Id:        d.ID,
		UserId:    d.UserID,
		Platform:  DevicePlatform(d.Platform),
		PushToken: d.PushToken,
		CreatedAt: d.CreatedAt,
		UpdatedAt: d.UpdatedAt,
	}
}

func requireUserID(ctx context.Context) (uuid.UUID, error) {
	principal, ok := PrincipalFromContext(ctx)
	if !ok || principal.UserID == uuid.Nil {
		return uuid.Nil, apperr.Unauthorized()
	}
	return principal.UserID, nil
}

// GetMe implements GET /v1/me.
func (s *Server) GetMe(ctx context.Context, request GetMeRequestObject) (GetMeResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	profile, err := accounts.GetProfile(ctx, store.New(s.pool), userID)
	if err != nil {
		return nil, err
	}
	return GetMe200JSONResponse(toAPIProfile(profile)), nil
}

// UpdateMe implements PATCH /v1/me.
func (s *Server) UpdateMe(ctx context.Context, request UpdateMeRequestObject) (UpdateMeResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	res, err := Mutation[Profile](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPatch,
		RouteTemplate: "/v1/me",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Profile], error) {
		updated, err := accounts.UpdateProfile(innerCtx, q, userID, accounts.UpdateInput{
			DisplayName: body.DisplayName,
			AvatarColor: body.AvatarColor,
			Locale:      body.Locale,
			NotificationPrefs: accounts.NotificationPrefs{
				ExpenseAdded:       body.NotificationPrefs.ExpenseAdded,
				ExpenseUpdated:     body.NotificationPrefs.ExpenseUpdated,
				ExpenseDeleted:     body.NotificationPrefs.ExpenseDeleted,
				SettlementRecorded: body.NotificationPrefs.SettlementRecorded,
				CommentAdded:       body.NotificationPrefs.CommentAdded,
				MemberJoined:       body.NotificationPrefs.MemberJoined,
			},
			BaseVersion: body.BaseVersion,
		})
		if err != nil {
			return MutationOutcome[Profile]{}, err
		}
		return MutationOutcome[Profile]{Status: http.StatusOK, Payload: toAPIProfile(updated)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteMe implements DELETE /v1/me.
func (s *Server) DeleteMe(ctx context.Context, request DeleteMeRequestObject) (DeleteMeResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	res, err := Mutation[struct{}](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/me",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[struct{}], error) {
		if _, err := accounts.DeleteAccount(innerCtx, q, userID); err != nil {
			return MutationOutcome[struct{}]{}, err
		}
		return MutationOutcome[struct{}]{Status: http.StatusNoContent}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// PutDevice implements PUT /v1/devices/{installationId}.
func (s *Server) PutDevice(ctx context.Context, request PutDeviceRequestObject) (PutDeviceResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	deviceID := uuid.UUID(request.InstallationId)
	if _, err := idgen.ParseUUIDv7(deviceID.String()); err != nil {
		return nil, apperr.Validation("The installation id must be a UUIDv7.",
			apperr.FieldError{Field: "installationId", Message: "must be a UUIDv7"})
	}
	if request.Body == nil {
		return nil, apperr.Validation("The request body is required.")
	}
	body := request.Body
	res, err := Mutation[Device](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodPut,
		RouteTemplate: "/v1/devices/{installationId}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[Device], error) {
		device, err := accounts.PutDevice(innerCtx, q, userID, deviceID, string(body.Platform), body.PushToken)
		if err != nil {
			return MutationOutcome[Device]{}, err
		}
		return MutationOutcome[Device]{Status: http.StatusOK, Payload: toAPIDevice(device)}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}

// DeleteDevice implements DELETE /v1/devices/{installationId}.
func (s *Server) DeleteDevice(ctx context.Context, request DeleteDeviceRequestObject) (DeleteDeviceResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	deviceID := uuid.UUID(request.InstallationId)
	if _, err := idgen.ParseUUIDv7(deviceID.String()); err != nil {
		return nil, apperr.Validation("The installation id must be a UUIDv7.",
			apperr.FieldError{Field: "installationId", Message: "must be a UUIDv7"})
	}
	res, err := Mutation[struct{}](ctx, s, MutationSpec{
		Key:           request.Params.IdempotencyKey.String(),
		Method:        http.MethodDelete,
		RouteTemplate: "/v1/devices/{installationId}",
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[struct{}], error) {
		if err := accounts.DeleteDevice(innerCtx, q, userID, deviceID); err != nil {
			return MutationOutcome[struct{}]{}, err
		}
		return MutationOutcome[struct{}]{Status: http.StatusNoContent}, nil
	})
	if err != nil {
		return nil, err
	}
	return res, nil
}
