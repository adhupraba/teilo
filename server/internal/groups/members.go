package groups

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/money"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// GroupMember is the wire-shaped membership entity.
type GroupMember struct {
	GroupID   uuid.UUID  `json:"group_id"`
	UserID    uuid.UUID  `json:"user_id"`
	Role      string     `json:"role"`
	Muted     bool       `json:"muted"`
	JoinedAt  time.Time  `json:"joined_at"`
	LeftAt    *time.Time `json:"left_at"`
	Version   int        `json:"version"`
	UpdatedAt time.Time  `json:"updated_at"`
}

type memberActivityPayload struct {
	UserID uuid.UUID `json:"user_id"`
}

func groupMemberFromStore(row store.GroupMember) GroupMember {
	var leftAt *time.Time
	if row.LeftAt.Valid {
		ts := row.LeftAt.Time.UTC()
		leftAt = &ts
	}
	return GroupMember{
		GroupID:   row.GroupID,
		UserID:    row.UserID,
		Role:      row.Role,
		Muted:     row.Muted,
		JoinedAt:  utcTime(row.JoinedAt),
		LeftAt:    leftAt,
		Version:   int(row.Version),
		UpdatedAt: utcTime(row.UpdatedAt),
	}
}

// lockLiveGroupForMembership locks the group row before membership state is
// read. Group mutations serialize on this lock so a concurrent leave cannot
// slip between an active-membership check and the mutation under READ
// COMMITTED. Missing and soft-deleted groups collapse to 404 not_member.
func lockLiveGroupForMembership(ctx context.Context, q *store.Queries, groupID uuid.UUID) (store.Group, error) {
	existing, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.Group{}, apperr.NotMember()
		}
		return store.Group{}, fmt.Errorf("groups: lock group: %w", err)
	}
	if existing.DeletedAt.Valid {
		return store.Group{}, apperr.NotMember()
	}
	return existing, nil
}

func lockGroupAndRequireActiveMemberWithGroup(ctx context.Context, q *store.Queries, groupID, userID uuid.UUID) (store.Group, store.GroupMember, error) {
	group, err := lockLiveGroupForMembership(ctx, q, groupID)
	if err != nil {
		return store.Group{}, store.GroupMember{}, err
	}
	member, err := ensureActiveMember(ctx, q, groupID, userID)
	if err != nil {
		return store.Group{}, store.GroupMember{}, err
	}
	return group, member, nil
}

func lockGroupAndRequireActiveMember(ctx context.Context, q *store.Queries, groupID, userID uuid.UUID) (store.GroupMember, error) {
	_, member, err := lockGroupAndRequireActiveMemberWithGroup(ctx, q, groupID, userID)
	return member, err
}

// AddMember adds a known person (someone who already shares at least one
// active group with the caller) to a group. Existing active memberships are
// returned unchanged; previously left memberships are reactivated as member
// with mute cleared and version+1; new memberships start at version 1. The
// 64 active-member cap is enforced under the group row lock. A successful
// mutation writes the group_member change row and records member_joined with
// the joined user as the activity actor (notification recipients therefore
// exclude the joined user).
func AddMember(ctx context.Context, q *store.Queries, actorID, groupID, targetID uuid.UUID) (GroupMember, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return GroupMember{}, fmt.Errorf("groups: nil queries")
	}
	if _, err := lockGroupAndRequireActiveMember(ctx, q, groupID, actorID); err != nil {
		return GroupMember{}, err
	}

	existing, err := q.GetGroupMembership(ctx, store.GetGroupMembershipParams{GroupID: groupID, UserID: targetID})
	exists := err == nil
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return GroupMember{}, fmt.Errorf("groups: load target membership: %w", err)
	}
	if exists && !existing.LeftAt.Valid {
		return groupMemberFromStore(existing), nil
	}

	shared, err := q.ShareActiveGroupWithMember(ctx, store.ShareActiveGroupWithMemberParams{
		ActorID:  actorID,
		TargetID: targetID,
	})
	if err != nil {
		return GroupMember{}, fmt.Errorf("groups: check shared active group: %w", err)
	}
	if !shared {
		return GroupMember{}, apperr.NotFound("")
	}

	activeCount, err := q.CountActiveGroupMembers(ctx, groupID)
	if err != nil {
		return GroupMember{}, fmt.Errorf("groups: count active members: %w", err)
	}
	if activeCount >= int64(MaxGroupMembers) {
		return GroupMember{}, apperr.MemberLimitReached()
	}

	var member store.GroupMember
	if exists {
		member, err = q.ReactivateGroupMember(ctx, store.ReactivateGroupMemberParams{GroupID: groupID, UserID: targetID})
	} else {
		member, err = q.InsertGroupMember(ctx, store.InsertGroupMemberParams{
			GroupID: groupID,
			UserID:  targetID,
			Role:    "member",
			Muted:   false,
		})
	}
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return GroupMember{}, apperr.NotMember()
		}
		return GroupMember{}, fmt.Errorf("groups: save membership: %w", err)
	}

	if err := appendGroupChange(ctx, q, groupID, "group_member", targetID, "upsert", int(member.Version), actorID); err != nil {
		return GroupMember{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID: groupID,
		Type:    "member_joined",
		ActorID: targetID,
		Payload: memberActivityPayload{UserID: targetID},
	}); err != nil {
		return GroupMember{}, fmt.Errorf("groups: record member_joined activity: %w", err)
	}
	return groupMemberFromStore(member), nil
}

// ensureZeroPairwiseBalance rejects leaving/removing a member whose canonical
// pairwise net with any other active member is non-zero. Only non-deleted
// expenses and settlements are included, matching the client ledger.
func ensureZeroPairwiseBalance(ctx context.Context, q *store.Queries, groupID, targetID uuid.UUID) error {
	activeMembers, err := q.ListActiveMemberIDs(ctx, groupID)
	if err != nil {
		return fmt.Errorf("groups: list active members for balance: %w", err)
	}
	payers, err := q.ListGroupExpensePayers(ctx, groupID)
	if err != nil {
		return fmt.Errorf("groups: list expense payers for balance: %w", err)
	}
	splits, err := q.ListGroupExpenseSplits(ctx, groupID)
	if err != nil {
		return fmt.Errorf("groups: list expense splits for balance: %w", err)
	}
	settlementRows, err := q.ListGroupNonDeletedSettlements(ctx, groupID)
	if err != nil {
		return fmt.Errorf("groups: list settlements for balance: %w", err)
	}

	ledgers := make(map[uuid.UUID]*money.ExpenseLedger)
	ledgerFor := func(expenseID uuid.UUID) *money.ExpenseLedger {
		ledger := ledgers[expenseID]
		if ledger == nil {
			ledger = &money.ExpenseLedger{
				Payers: make(map[uuid.UUID]int64),
				Splits: make(map[uuid.UUID]int64),
			}
			ledgers[expenseID] = ledger
		}
		return ledger
	}
	for _, payer := range payers {
		ledgerFor(payer.ExpenseID).Payers[payer.UserID] = payer.AmountMinor
	}
	for _, split := range splits {
		ledgerFor(split.ExpenseID).Splits[split.UserID] = split.AmountMinor
	}
	expenses := make([]money.ExpenseLedger, 0, len(ledgers))
	for _, ledger := range ledgers {
		expenses = append(expenses, *ledger)
	}
	settlements := make([]money.SettlementLedger, 0, len(settlementRows))
	for _, row := range settlementRows {
		settlements = append(settlements, money.SettlementLedger{
			From:        row.FromUserID,
			To:          row.ToUserID,
			AmountMinor: row.AmountMinor,
		})
	}

	net := money.PairwiseNet(activeMembers, expenses, settlements)
	for pair, amount := range net {
		if amount != 0 && (pair.A == targetID || pair.B == targetID) {
			return apperr.BalanceNotZero()
		}
	}
	return nil
}

// Leave lets a member leave a group or lets the owner remove a member.
// Removing someone else requires the owner role. The target must be active and
// have zero pairwise balance with every other active member. A leaving owner is
// replaced by the earliest-joined remaining active member (lowest user id on a
// tie). Membership rows are kept with left_at set and a group_member delete
// change row.
func Leave(ctx context.Context, q *store.Queries, actorID, groupID, targetID uuid.UUID) (DeletedEntity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return DeletedEntity{}, fmt.Errorf("groups: nil queries")
	}
	actorMember, err := lockGroupAndRequireActiveMember(ctx, q, groupID, actorID)
	if err != nil {
		return DeletedEntity{}, err
	}
	if targetID != actorID && actorMember.Role != "owner" {
		return DeletedEntity{}, apperr.Forbidden("Only the group owner can remove another member.")
	}

	targetMember := actorMember
	if targetID != actorID {
		targetMember, err = ensureActiveMember(ctx, q, groupID, targetID)
		if err != nil {
			return DeletedEntity{}, err
		}
	}
	if err := ensureZeroPairwiseBalance(ctx, q, groupID, targetID); err != nil {
		return DeletedEntity{}, err
	}

	left, err := q.SetGroupMemberLeftAt(ctx, store.SetGroupMemberLeftAtParams{GroupID: groupID, UserID: targetID})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("groups: mark member left: %w", err)
	}
	if err := appendGroupChange(ctx, q, groupID, "group_member", targetID, "delete", int(left.Version), actorID); err != nil {
		return DeletedEntity{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID: groupID,
		Type:    "member_left",
		ActorID: actorID,
		Payload: memberActivityPayload{UserID: targetID},
	}); err != nil {
		return DeletedEntity{}, fmt.Errorf("groups: record member_left activity: %w", err)
	}

	if targetMember.Role == "owner" {
		promoted, err := q.PromoteEarliestActiveMember(ctx, groupID)
		if err != nil {
			if !errors.Is(err, pgx.ErrNoRows) {
				return DeletedEntity{}, fmt.Errorf("groups: promote next owner: %w", err)
			}
		} else if err := appendGroupChange(ctx, q, groupID, "group_member", promoted.UserID, "upsert", int(promoted.Version), actorID); err != nil {
			return DeletedEntity{}, err
		}
	}
	return DeletedEntity{ID: targetID, Deleted: true, Version: int(left.Version)}, nil
}

// SetMuted sets the caller's own group mute flag. It bumps the membership
// version and writes a group_member change row without activity or push.
func SetMuted(ctx context.Context, q *store.Queries, actorID, groupID uuid.UUID, muted bool) (GroupMember, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return GroupMember{}, fmt.Errorf("groups: nil queries")
	}
	if _, err := lockGroupAndRequireActiveMember(ctx, q, groupID, actorID); err != nil {
		return GroupMember{}, err
	}
	updated, err := q.SetGroupMemberMuted(ctx, store.SetGroupMemberMutedParams{
		Muted:   muted,
		GroupID: groupID,
		UserID:  actorID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return GroupMember{}, apperr.NotMember()
		}
		return GroupMember{}, fmt.Errorf("groups: update member mute: %w", err)
	}
	if err := appendGroupChange(ctx, q, groupID, "group_member", actorID, "upsert", int(updated.Version), actorID); err != nil {
		return GroupMember{}, err
	}
	return groupMemberFromStore(updated), nil
}
