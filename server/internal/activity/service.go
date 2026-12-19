package activity

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

const (
	// DefaultLimit is the page size used when the caller does not pass limit.
	DefaultLimit = 50
	// MaxLimit is the largest accepted page size.
	MaxLimit = 200
)

// ActivityFilter restricts and paginates the activity history read.
type ActivityFilter struct {
	GroupID   *uuid.UUID
	ExpenseID *uuid.UUID
	Before    *uuid.UUID
	Limit     int
}

// ActivityPage is one page of activity history ordered newest first.
// NextBefore is the id of the last returned item when older rows exist.
type ActivityPage struct {
	Items      []Activity
	NextBefore *uuid.UUID
}

// List returns paginated activity rows from groups where callerID is an active
// member. Activities from left or deleted groups are never returned. A group_id
// filter requires active membership in that group (404 not_member otherwise);
// an expense_id filter requires the expense to belong to a visible active group
// and, when group_id is also set, to that same group. The before cursor must be
// a visible activity UUIDv7 (422 validation_error otherwise).
func List(ctx context.Context, q *store.Queries, callerID uuid.UUID, filter ActivityFilter) (ActivityPage, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if callerID == uuid.Nil {
		return ActivityPage{}, apperr.Unauthorized()
	}
	if q == nil {
		return ActivityPage{}, fmt.Errorf("activity: nil queries")
	}

	limit := filter.Limit
	if limit == 0 {
		limit = DefaultLimit
	}
	if limit < 1 || limit > MaxLimit {
		return ActivityPage{}, apperr.Validation("The activity query is invalid.",
			apperr.FieldError{Field: "limit", Message: "must be between 1 and 200"})
	}

	if filter.GroupID != nil {
		if _, err := q.GetActiveGroupMembership(ctx, store.GetActiveGroupMembershipParams{
			GroupID: *filter.GroupID,
			UserID:  callerID,
		}); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ActivityPage{}, apperr.NotMember()
			}
			return ActivityPage{}, fmt.Errorf("activity: load group membership: %w", err)
		}
	}

	if filter.ExpenseID != nil {
		expenseGroupID, err := q.GetVisibleExpenseGroup(ctx, store.GetVisibleExpenseGroupParams{
			CallerID: callerID,
			ID:       *filter.ExpenseID,
		})
		if err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ActivityPage{}, apperr.NotMember()
			}
			return ActivityPage{}, fmt.Errorf("activity: load expense group: %w", err)
		}
		if filter.GroupID != nil && expenseGroupID != *filter.GroupID {
			return ActivityPage{}, apperr.NotMember()
		}
	}

	var beforeAt pgtype.Timestamptz
	var beforeID *uuid.UUID
	if filter.Before != nil {
		if _, err := idgen.ParseUUIDv7(filter.Before.String()); err != nil {
			return ActivityPage{}, apperr.Unprocessable("The activity cursor is invalid.",
				apperr.FieldError{Field: "before", Message: "must be an activity UUIDv7"})
		}
		cursor, err := q.GetVisibleActivityCursor(ctx, store.GetVisibleActivityCursorParams{
			CallerID: callerID,
			ID:       *filter.Before,
		})
		if err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ActivityPage{}, apperr.Unprocessable("The activity cursor is invalid.",
					apperr.FieldError{Field: "before", Message: "must reference a visible activity"})
			}
			return ActivityPage{}, fmt.Errorf("activity: load cursor: %w", err)
		}
		beforeAt = cursor.CreatedAt
		id := cursor.ID
		beforeID = &id
	}

	rows, err := q.ListVisibleActivity(ctx, store.ListVisibleActivityParams{
		CallerID:  callerID,
		GroupID:   filter.GroupID,
		ExpenseID: filter.ExpenseID,
		BeforeAt:  beforeAt,
		BeforeID:  beforeID,
		RowLimit:  int32(limit + 1),
	})
	if err != nil {
		return ActivityPage{}, fmt.Errorf("activity: list: %w", err)
	}

	hasMore := len(rows) > limit
	if hasMore {
		rows = rows[:limit]
	}
	items := make([]Activity, 0, len(rows))
	for _, row := range rows {
		items = append(items, activityFromStore(row))
	}
	var next *uuid.UUID
	if hasMore && len(items) > 0 {
		id := items[len(items)-1].ID
		next = &id
	}
	return ActivityPage{Items: items, NextBefore: next}, nil
}

func activityFromStore(row store.Activity) Activity {
	var payload json.RawMessage
	if len(row.Payload) > 0 {
		payload = append(json.RawMessage(nil), row.Payload...)
	} else {
		payload = json.RawMessage("{}")
	}
	return Activity{
		ID:           row.ID,
		GroupID:      row.GroupID,
		Type:         row.Type,
		ActorID:      row.ActorID,
		ExpenseID:    row.ExpenseID,
		SettlementID: row.SettlementID,
		CommentID:    row.CommentID,
		Payload:      payload,
		CreatedAt:    createdTime(row.CreatedAt),
	}
}
