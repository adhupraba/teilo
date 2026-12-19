package sync

import (
	"context"
	"errors"
	"fmt"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// Snapshot returns a consistent repeatable-read snapshot of one live group the
// caller actively belongs to, including its cursor. Non-members, left members
// and deleted or missing groups receive 404 not_member.
func Snapshot(ctx context.Context, pool *pgxpool.Pool, callerID, groupID uuid.UUID) (SnapshotResponse, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if callerID == uuid.Nil {
		return SnapshotResponse{}, apperr.Unauthorized()
	}
	var out SnapshotResponse
	err := withReadSnapshot(ctx, pool, func(q *store.Queries) error {
		cursor, err := q.GetCurrentSeq(ctx)
		if err != nil {
			return fmt.Errorf("sync: load snapshot cursor: %w", err)
		}
		runSnapshotPauseHook(ctx)

		if _, err := q.GetActiveGroupMembership(ctx, store.GetActiveGroupMembershipParams{
			GroupID: groupID,
			UserID:  callerID,
		}); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return apperr.NotMember()
			}
			return fmt.Errorf("sync: load snapshot membership: %w", err)
		}
		groupRow, err := q.GetSnapshotRows(ctx, groupID)
		if err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return apperr.NotMember()
			}
			return fmt.Errorf("sync: load snapshot group: %w", err)
		}

		groupFilter := &groupID
		membershipRows, err := q.ListSyncMemberships(ctx, store.ListSyncMembershipsParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot memberships: %w", err)
		}
		profileRows, err := q.ListSyncProfiles(ctx, store.ListSyncProfilesParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot profiles: %w", err)
		}
		expenseRows, err := q.ListSyncExpenses(ctx, store.ListSyncExpensesParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot expenses: %w", err)
		}
		expenses, err := expensesFromRows(expenseRows)
		if err != nil {
			return err
		}
		settlementRows, err := q.ListSyncSettlements(ctx, store.ListSyncSettlementsParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot settlements: %w", err)
		}
		commentRows, err := q.ListSyncComments(ctx, store.ListSyncCommentsParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot comments: %w", err)
		}
		activityRows, err := q.ListSyncActivity(ctx, store.ListSyncActivityParams{
			CallerID: callerID,
			GroupID:  groupFilter,
		})
		if err != nil {
			return fmt.Errorf("sync: load snapshot activity: %w", err)
		}

		memberships := make([]GroupMember, 0, len(membershipRows))
		for _, row := range membershipRows {
			memberships = append(memberships, groupMemberFromStore(row))
		}
		out = SnapshotResponse{
			Cursor: cursor,
			Group: GroupWithMemberships{
				ID:            groupRow.ID,
				Name:          groupRow.Name,
				Currency:      groupRow.Currency,
				Icon:          groupRow.Icon,
				Color:         int(groupRow.Color),
				SimplifyDebts: groupRow.SimplifyDebts,
				CreatedBy:     groupRow.CreatedBy,
				Version:       int(groupRow.Version),
				CreatedAt:     utcTime(groupRow.CreatedAt),
				UpdatedAt:     utcTime(groupRow.UpdatedAt),
				Memberships:   memberships,
			},
			Profiles:    publicProfilesFromRows(profileRows),
			Expenses:    expenses,
			Settlements: settlementsFromRows(settlementRows),
			Comments:    commentsFromRows(commentRows),
			Activity:    activitiesFromRows(activityRows),
		}
		return nil
	})
	if err != nil {
		return SnapshotResponse{}, err
	}
	return out, nil
}
