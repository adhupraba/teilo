// Package settlements owns settlement creation, full-replacement updates and
// soft deletion. Mutations serialize on the group row before writing,
// validate participants and amounts, keep the plain calendar date untouched,
// and write change-log, activity and notification-outbox rows in the caller's
// transaction.
package settlements

import (
	"context"
	"errors"
	"fmt"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/money"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
)

const (
	// MaxNoteLength bounds the optional settlement note in Unicode code points.
	MaxNoteLength = 200
	// MinAmountMinor is the smallest valid settlement amount.
	MinAmountMinor int64 = 1
	// MaxAmountMinor is the largest valid settlement amount.
	MaxAmountMinor int64 = 999_999_999_999

	dateLayout = "2006-01-02"
)

// SettlementInput is the full replacement payload for creating or updating a
// settlement. ID is required for Create; GroupID must match the existing
// settlement group for Update. Currency is never accepted from the client: it
// always comes from the group.
type SettlementInput struct {
	ID             uuid.UUID
	GroupID        uuid.UUID
	FromUserID     uuid.UUID
	ToUserID       uuid.UUID
	AmountMinor    int64
	SettlementDate string
	Note           *string
}

// Settlement is the wire-shaped settlement entity. SettlementDate is a plain
// calendar date string (YYYY-MM-DD) with no timezone.
type Settlement struct {
	ID             uuid.UUID `json:"id"`
	GroupID        uuid.UUID `json:"group_id"`
	FromUserID     uuid.UUID `json:"from_user_id"`
	ToUserID       uuid.UUID `json:"to_user_id"`
	AmountMinor    int64     `json:"amount_minor"`
	Currency       string    `json:"currency"`
	SettlementDate string    `json:"settlement_date"`
	Note           *string   `json:"note"`
	CreatedBy      uuid.UUID `json:"created_by"`
	Version        int       `json:"version"`
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

// DeletedEntity is the tombstone returned by Delete.
type DeletedEntity struct {
	ID      uuid.UUID `json:"id"`
	Deleted bool      `json:"deleted"`
	Version int       `json:"version"`
}

type settlementActivityPayload struct {
	FromUserID  uuid.UUID `json:"from_user_id"`
	ToUserID    uuid.UUID `json:"to_user_id"`
	AmountMinor int64     `json:"amount_minor"`
	Currency    string    `json:"currency"`
}

func utcTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}

func dateString(d pgtype.Date) string {
	if !d.Valid {
		return ""
	}
	return d.Time.Format(dateLayout)
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr != nil && pgErr.Code == "23505"
}

func settlementFromStore(row store.Settlement) Settlement {
	return Settlement{
		ID:             row.ID,
		GroupID:        row.GroupID,
		FromUserID:     row.FromUserID,
		ToUserID:       row.ToUserID,
		AmountMinor:    row.AmountMinor,
		Currency:       row.Currency,
		SettlementDate: dateString(row.SettlementDate),
		Note:           row.Note,
		CreatedBy:      row.CreatedBy,
		Version:        int(row.Version),
		CreatedAt:      utcTime(row.CreatedAt),
		UpdatedAt:      utcTime(row.UpdatedAt),
	}
}

// lockLiveGroup locks the group row and collapses missing or soft-deleted
// groups to 404 not_member. Settlement mutations lock the group row first so
// concurrent membership and balance reads cannot race settlement commits.
func lockLiveGroup(ctx context.Context, q *store.Queries, groupID uuid.UUID) (store.Group, error) {
	group, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.Group{}, apperr.NotMember()
		}
		return store.Group{}, fmt.Errorf("settlements: lock group: %w", err)
	}
	if group.DeletedAt.Valid {
		return store.Group{}, apperr.NotMember()
	}
	return group, nil
}

func ensureActiveMember(ctx context.Context, q *store.Queries, groupID, userID uuid.UUID) error {
	_, err := q.GetActiveGroupMembership(ctx, store.GetActiveGroupMembershipParams{
		GroupID: groupID,
		UserID:  userID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.NotMember()
		}
		return fmt.Errorf("settlements: load active membership: %w", err)
	}
	return nil
}

func activeMemberSet(ctx context.Context, q *store.Queries, groupID uuid.UUID) (map[uuid.UUID]struct{}, error) {
	ids, err := q.ListActiveMemberIDs(ctx, groupID)
	if err != nil {
		return nil, fmt.Errorf("settlements: list active members: %w", err)
	}
	set := make(map[uuid.UUID]struct{}, len(ids))
	for _, id := range ids {
		set[id] = struct{}{}
	}
	return set, nil
}

func latestSettlementChangeActor(ctx context.Context, q *store.Queries, groupID, settlementID uuid.UUID) (*uuid.UUID, error) {
	actorID, err := q.GetLatestSettlementChangeActor(ctx, store.GetLatestSettlementChangeActorParams{
		GroupID:  groupID,
		EntityID: settlementID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		return nil, fmt.Errorf("settlements: load latest settlement change actor: %w", err)
	}
	return &actorID, nil
}

func appendSettlementChange(ctx context.Context, q *store.Queries, groupID, settlementID uuid.UUID, op string, version int, actorID uuid.UUID) error {
	if _, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
		GroupID:       groupID,
		EntityType:    "settlement",
		EntityID:      settlementID,
		Op:            op,
		EntityVersion: version,
		ActorID:       actorID,
	}); err != nil {
		return fmt.Errorf("settlements: append settlement change: %w", err)
	}
	return nil
}

func validateSettlementID(settlementID uuid.UUID) error {
	if settlementID == uuid.Nil {
		return apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	if _, err := idgen.ParseUUIDv7(settlementID.String()); err != nil {
		return apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	return nil
}

// validateSettlement checks scalar fields and active-member participation.
// Messages name fields and limits only; they never embed request values or
// user data.
func validateSettlement(req SettlementInput, groupCurrency string, activeMembers map[uuid.UUID]struct{}) (pgtype.Date, error) {
	var fields []apperr.FieldError
	add := func(field, message string) {
		fields = append(fields, apperr.FieldError{Field: field, Message: message})
	}

	if _, ok := money.Lookup(groupCurrency); !ok {
		add("currency", "must be a supported currency")
	}
	if _, ok := activeMembers[req.FromUserID]; !ok {
		add("from_user_id", "must be an active group member")
	}
	if _, ok := activeMembers[req.ToUserID]; !ok {
		add("to_user_id", "must be an active group member")
	}
	if req.FromUserID == req.ToUserID && req.FromUserID != uuid.Nil {
		add("to_user_id", "must differ from from_user_id")
	}
	if req.AmountMinor < MinAmountMinor || req.AmountMinor > MaxAmountMinor {
		add("amount_minor", "must be between 1 and 999999999999")
	}

	var date pgtype.Date
	parsed, err := time.Parse(dateLayout, req.SettlementDate)
	if err != nil || parsed.Format(dateLayout) != req.SettlementDate {
		add("settlement_date", "must be a valid date in YYYY-MM-DD format")
	} else {
		// Keep the calendar date in UTC so encoding/decoding never shifts it.
		date = pgtype.Date{
			Time:  time.Date(parsed.Year(), parsed.Month(), parsed.Day(), 0, 0, 0, 0, time.UTC),
			Valid: true,
		}
	}

	if req.Note != nil && utf8.RuneCountInString(*req.Note) > MaxNoteLength {
		add("note", "must be at most 200 characters")
	}

	if len(fields) > 0 {
		return pgtype.Date{}, apperr.Validation("The settlement is invalid.", fields...)
	}
	return date, nil
}

// Create creates a settlement, writes the settlement change-log row and
// records settlement_recorded activity with its outbox row. The group row is
// locked first so concurrent membership or balance mutations cannot race the
// active-member validation and settlement commit.
func Create(ctx context.Context, q *store.Queries, actorID uuid.UUID, req SettlementInput) (Settlement, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Settlement{}, fmt.Errorf("settlements: nil queries")
	}
	if actorID == uuid.Nil {
		return Settlement{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateSettlementID(req.ID); err != nil {
		return Settlement{}, err
	}

	group, err := lockLiveGroup(ctx, q, req.GroupID)
	if err != nil {
		return Settlement{}, err
	}
	if err := ensureActiveMember(ctx, q, req.GroupID, actorID); err != nil {
		return Settlement{}, err
	}
	activeMembers, err := activeMemberSet(ctx, q, req.GroupID)
	if err != nil {
		return Settlement{}, err
	}
	settlementDate, err := validateSettlement(req, group.Currency, activeMembers)
	if err != nil {
		return Settlement{}, err
	}

	row, err := q.InsertSettlement(ctx, store.InsertSettlementParams{
		ID:             req.ID,
		GroupID:        req.GroupID,
		FromUserID:     req.FromUserID,
		ToUserID:       req.ToUserID,
		AmountMinor:    req.AmountMinor,
		Currency:       group.Currency,
		SettlementDate: settlementDate,
		Note:           req.Note,
		CreatedBy:      actorID,
	})
	if err != nil {
		if isUniqueViolation(err) {
			return Settlement{}, apperr.AlreadyExists("The settlement already exists.")
		}
		return Settlement{}, fmt.Errorf("settlements: insert settlement: %w", err)
	}
	if err := appendSettlementChange(ctx, q, row.GroupID, row.ID, "upsert", int(row.Version), actorID); err != nil {
		return Settlement{}, err
	}
	settlementID := row.ID
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID:      row.GroupID,
		Type:         "settlement_recorded",
		ActorID:      actorID,
		SettlementID: &settlementID,
		Payload: settlementActivityPayload{
			FromUserID:  row.FromUserID,
			ToUserID:    row.ToUserID,
			AmountMinor: row.AmountMinor,
			Currency:    row.Currency,
		},
	}); err != nil {
		return Settlement{}, fmt.Errorf("settlements: record settlement_recorded activity: %w", err)
	}
	return settlementFromStore(row), nil
}

// Update performs a full-replacement update with version checking. An already
// soft-deleted settlement returns 409 conflict_version with current_deleted=true
// and no entity data. Updates write only change_log (no activity or push).
func Update(ctx context.Context, q *store.Queries, actorID, settlementID uuid.UUID, req SettlementInput, baseVersion int) (Settlement, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Settlement{}, fmt.Errorf("settlements: nil queries")
	}
	if actorID == uuid.Nil {
		return Settlement{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateSettlementID(settlementID); err != nil {
		return Settlement{}, err
	}

	existing, err := q.GetSettlement(ctx, settlementID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Settlement{}, apperr.NotMember()
		}
		return Settlement{}, fmt.Errorf("settlements: load settlement: %w", err)
	}
	group, err := lockLiveGroup(ctx, q, existing.GroupID)
	if err != nil {
		return Settlement{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return Settlement{}, err
	}
	locked, err := q.GetSettlementForUpdate(ctx, settlementID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Settlement{}, apperr.NotMember()
		}
		return Settlement{}, fmt.Errorf("settlements: lock settlement: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return Settlement{}, apperr.NotMember()
	}
	if req.GroupID != locked.GroupID {
		return Settlement{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "group_id", Message: "must match the existing settlement group"})
	}
	if locked.DeletedAt.Valid {
		latestActor, err := latestSettlementChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Settlement{}, err
		}
		currentDeleted := true
		return Settlement{}, apperr.ConflictVersion(int(locked.Version), &currentDeleted, latestActor)
	}
	if baseVersion < 1 {
		return Settlement{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestSettlementChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Settlement{}, err
		}
		return Settlement{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}

	activeMembers, err := activeMemberSet(ctx, q, locked.GroupID)
	if err != nil {
		return Settlement{}, err
	}
	settlementDate, err := validateSettlement(req, group.Currency, activeMembers)
	if err != nil {
		return Settlement{}, err
	}

	updated, err := q.UpdateSettlement(ctx, store.UpdateSettlementParams{
		FromUserID:     req.FromUserID,
		ToUserID:       req.ToUserID,
		AmountMinor:    req.AmountMinor,
		Currency:       group.Currency,
		SettlementDate: settlementDate,
		Note:           req.Note,
		ID:             settlementID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Settlement{}, apperr.NotMember()
		}
		if isUniqueViolation(err) {
			return Settlement{}, apperr.AlreadyExists("The settlement already exists.")
		}
		return Settlement{}, fmt.Errorf("settlements: update settlement: %w", err)
	}
	if err := appendSettlementChange(ctx, q, updated.GroupID, updated.ID, "upsert", int(updated.Version), actorID); err != nil {
		return Settlement{}, err
	}
	return settlementFromStore(updated), nil
}

// Delete soft-deletes a settlement with version checking. Deleting an already
// soft-deleted settlement succeeds with the current version and writes
// nothing. Deletes write only change_log (no activity or push).
func Delete(ctx context.Context, q *store.Queries, actorID, settlementID uuid.UUID, baseVersion int) (DeletedEntity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return DeletedEntity{}, fmt.Errorf("settlements: nil queries")
	}
	if actorID == uuid.Nil {
		return DeletedEntity{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateSettlementID(settlementID); err != nil {
		return DeletedEntity{}, err
	}

	existing, err := q.GetSettlement(ctx, settlementID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("settlements: load settlement: %w", err)
	}
	if _, err := lockLiveGroup(ctx, q, existing.GroupID); err != nil {
		return DeletedEntity{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return DeletedEntity{}, err
	}
	locked, err := q.GetSettlementForUpdate(ctx, settlementID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("settlements: lock settlement: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return DeletedEntity{}, apperr.NotMember()
	}
	if locked.DeletedAt.Valid {
		return DeletedEntity{ID: settlementID, Deleted: true, Version: int(locked.Version)}, nil
	}
	if baseVersion < 1 {
		return DeletedEntity{}, apperr.Validation("The settlement is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestSettlementChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return DeletedEntity{}, err
		}
		return DeletedEntity{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}

	deleted, err := q.SoftDeleteSettlement(ctx, settlementID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("settlements: soft delete settlement: %w", err)
	}
	if err := appendSettlementChange(ctx, q, deleted.GroupID, deleted.ID, "delete", int(deleted.Version), actorID); err != nil {
		return DeletedEntity{}, err
	}
	return DeletedEntity{ID: settlementID, Deleted: true, Version: int(deleted.Version)}, nil
}
