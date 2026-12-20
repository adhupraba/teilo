package httpapi

import (
	"context"
	"encoding/json"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
)

func toAPIActivity(a activity.Activity) (Activity, error) {
	payload := map[string]any{}
	if len(a.Payload) > 0 {
		if err := json.Unmarshal(a.Payload, &payload); err != nil {
			return Activity{}, apperr.Internal()
		}
		if payload == nil {
			payload = map[string]any{}
		}
	}
	return Activity{
		Id:           a.ID,
		GroupId:      a.GroupID,
		Type:         ActivityType(a.Type),
		ActorId:      a.ActorID,
		ExpenseId:    a.ExpenseID,
		SettlementId: a.SettlementID,
		CommentId:    a.CommentID,
		Payload:      payload,
		CreatedAt:    a.CreatedAt.UTC(),
	}, nil
}

// ListActivity implements GET /v1/activity.
func (s *Server) ListActivity(ctx context.Context, request ListActivityRequestObject) (ListActivityResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	filter := activity.ActivityFilter{
		GroupID:   request.Params.GroupId,
		ExpenseID: request.Params.ExpenseId,
		Before:    request.Params.Before,
	}
	if request.Params.Limit != nil {
		if *request.Params.Limit < 1 || *request.Params.Limit > activity.MaxLimit {
			return nil, apperr.Validation("The activity query is invalid.",
				apperr.FieldError{Field: "limit", Message: "must be between 1 and 200"})
		}
		filter.Limit = *request.Params.Limit
	}
	page, err := activity.List(ctx, store.New(s.pool), userID, filter)
	if err != nil {
		return nil, err
	}
	items := make([]Activity, 0, len(page.Items))
	for _, item := range page.Items {
		apiItem, err := toAPIActivity(item)
		if err != nil {
			return nil, err
		}
		items = append(items, apiItem)
	}
	return ListActivity200JSONResponse(ActivityListResponse{
		Items:      items,
		NextBefore: page.NextBefore,
	}), nil
}
