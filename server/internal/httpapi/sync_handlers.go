package httpapi

import (
	"context"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
)

func toAPISyncChange(change syncpkg.Change) SyncChange {
	data := change.Data
	if data == nil {
		data = map[string]any{}
	}
	return SyncChange{
		Seq:     change.Seq,
		Type:    SyncChangeType(change.Type),
		Id:      change.ID,
		GroupId: change.GroupID,
		Op:      SyncChangeOp(change.Op),
		Version: change.Version,
		Data:    &data,
	}
}

// PullSync implements GET /v1/sync.
func (s *Server) PullSync(ctx context.Context, request PullSyncRequestObject) (PullSyncResponseObject, error) {
	userID, err := requireUserID(ctx)
	if err != nil {
		return nil, err
	}
	if s.pool == nil {
		return nil, apperr.Internal()
	}
	cursor := int64(0)
	if request.Params.Cursor != nil {
		if *request.Params.Cursor < 0 {
			return nil, apperr.Validation("The sync query is invalid.",
				apperr.FieldError{Field: "cursor", Message: "must be at least 0"})
		}
		cursor = *request.Params.Cursor
	}
	limit := 0
	if request.Params.Limit != nil {
		if *request.Params.Limit < 1 || *request.Params.Limit > syncpkg.MaxPullLimit {
			return nil, apperr.Validation("The sync query is invalid.",
				apperr.FieldError{Field: "limit", Message: "must be between 1 and 1000"})
		}
		limit = *request.Params.Limit
	}
	result, err := syncpkg.Pull(ctx, store.New(s.pool), userID, cursor, limit)
	if err != nil {
		return nil, err
	}
	changes := make([]SyncChange, 0, len(result.Changes))
	for _, change := range result.Changes {
		changes = append(changes, toAPISyncChange(change))
	}
	return PullSync200JSONResponse(SyncPullResponse{
		Cursor:  result.Cursor,
		HasMore: result.HasMore,
		Changes: changes,
	}), nil
}
