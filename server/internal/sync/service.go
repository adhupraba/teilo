package sync

import (
	"context"
	"fmt"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
)

const (
	// DefaultPullLimit is the page size used when limit is omitted.
	DefaultPullLimit = 500
	// MaxPullLimit is the largest accepted coalesced change batch size.
	MaxPullLimit = 1000
)

// PullResult is one batch of coalesced visible changes after a cursor.
// Cursor is the next cursor the caller should persist; HasMore reports whether
// another underlying page remains.
type PullResult struct {
	Cursor  int64    `json:"cursor"`
	HasMore bool     `json:"has_more"`
	Changes []Change `json:"changes"`
}

// Pull returns coalesced change-log rows visible to callerID after cursor.
// Visibility is limited to groups where callerID is an active member at query
// time, plus callerID's own latest group_member delete row so a departed
// member learns about the leave exactly once. Rows are coalesced per
// (entity_type, group_id, entity_id) keeping the latest sequence, ordered by
// sequence ascending, and capped at limit (default 500, maximum 1000). The
// returned cursor is the last returned sequence when more rows remain, or
// max(last returned sequence, current maximum sequence) when the page is
// complete so invisible rows are skipped without rescanning.
func Pull(ctx context.Context, q *store.Queries, callerID uuid.UUID, cursor int64, limit int) (PullResult, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if callerID == uuid.Nil {
		return PullResult{}, apperr.Unauthorized()
	}
	if q == nil {
		return PullResult{}, fmt.Errorf("sync: nil queries")
	}
	if cursor < 0 {
		return PullResult{}, apperr.Validation("The sync query is invalid.",
			apperr.FieldError{Field: "cursor", Message: "must be at least 0"})
	}
	if limit == 0 {
		limit = DefaultPullLimit
	}
	if limit < 1 || limit > MaxPullLimit {
		return PullResult{}, apperr.Validation("The sync query is invalid.",
			apperr.FieldError{Field: "limit", Message: "must be between 1 and 1000"})
	}

	meta, err := q.GetSyncMeta(ctx)
	if err != nil {
		return PullResult{}, fmt.Errorf("sync: load sync meta: %w", err)
	}
	if cursor < meta.PrunedBeforeSeq {
		return PullResult{}, apperr.CursorExpired()
	}
	currentMaxSeq, err := q.GetCurrentSeq(ctx)
	if err != nil {
		return PullResult{}, fmt.Errorf("sync: load current seq: %w", err)
	}
	if cursor > currentMaxSeq {
		return PullResult{Cursor: cursor, HasMore: false, Changes: []Change{}}, nil
	}

	rows, err := q.ListVisibleChanges(ctx, store.ListVisibleChangesParams{
		Cursor:   cursor,
		UserID:   callerID,
		RowLimit: int32(limit + 1),
	})
	if err != nil {
		return PullResult{}, fmt.Errorf("sync: list visible changes: %w", err)
	}
	hasMore := len(rows) > limit
	if hasMore {
		rows = rows[:limit]
	}
	changes := make([]Change, 0, len(rows))
	for _, row := range rows {
		change, err := buildChange(ctx, q, row)
		if err != nil {
			return PullResult{}, err
		}
		changes = append(changes, change)
	}
	nextCursor := currentMaxSeq
	if len(changes) > 0 {
		lastSeq := changes[len(changes)-1].Seq
		if hasMore || lastSeq > nextCursor {
			nextCursor = lastSeq
		}
	}
	return PullResult{Cursor: nextCursor, HasMore: hasMore, Changes: changes}, nil
}
