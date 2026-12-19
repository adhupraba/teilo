// Package groups owns group settings, membership lifecycle and invite access
// rules. Group settings transitions and group deletion are version-gated,
// write change_log rows through internal/sync and record activity through
// internal/activity.
package groups

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"sort"
	"strings"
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
	// MaxGroupMembers is the hard cap on active members in a group.
	MaxGroupMembers = 64
	// MaxNameLength is the maximum group name length in Unicode code points.
	MaxNameLength = 80
	// MinColor and MaxColor bound the group colour token index.
	MinColor int16 = 0
	MaxColor int16 = 4
)

// AllowedIcons is the pinned set of curated group icon keys, including the
// empty value for the monogram fallback.
var AllowedIcons = []string{"", "plane", "home", "food", "gift", "mountain", "briefcase", "heart", "sparkles"}

// CanonicalCategories is the fixed expense category key list shared with the
// client. It matches the database CHECK constraint and Phase 4 UI keys.
var CanonicalCategories = []string{
	"general", "food_drink", "groceries", "transport", "lodging",
	"entertainment", "shopping", "utilities", "health", "travel",
	"fees", "other",
}

// CategoryKeys and Categories are aliases kept for callers that prefer either
// name; all refer to the same canonical list.
var (
	CategoryKeys = CanonicalCategories
	Categories   = CanonicalCategories
)

var allowedIconSet = func() map[string]struct{} {
	set := make(map[string]struct{}, len(AllowedIcons))
	for _, icon := range AllowedIcons {
		set[icon] = struct{}{}
	}
	return set
}()

var canonicalCategorySet = func() map[string]struct{} {
	set := make(map[string]struct{}, len(CanonicalCategories))
	for _, category := range CanonicalCategories {
		set[category] = struct{}{}
	}
	return set
}()

// IsAllowedIcon reports whether icon is in the pinned curated icon set.
func IsAllowedIcon(icon string) bool {
	_, ok := allowedIconSet[icon]
	return ok
}

// IsAllowedColor reports whether color is a valid group colour index.
func IsAllowedColor(color int16) bool {
	return color >= MinColor && color <= MaxColor
}

// IsCanonicalCategory reports whether category is one of the fixed keys.
func IsCanonicalCategory(category string) bool {
	_, ok := canonicalCategorySet[category]
	return ok
}

// Group is the wire-shaped group settings entity.
type Group struct {
	ID            uuid.UUID `json:"id"`
	Name          string    `json:"name"`
	Currency      string    `json:"currency"`
	Icon          string    `json:"icon"`
	Color         int16     `json:"color"`
	SimplifyDebts bool      `json:"simplify_debts"`
	CreatedBy     uuid.UUID `json:"created_by"`
	Version       int       `json:"version"`
	CreatedAt     time.Time `json:"created_at"`
	UpdatedAt     time.Time `json:"updated_at"`
}

// CreateGroupInput is a client-created group with its UUIDv7 id.
type CreateGroupInput struct {
	ID            uuid.UUID
	Name          string
	Currency      string
	Icon          string
	Color         int16
	SimplifyDebts bool
}

// UpdateGroupInput is the full-replacement group settings payload with the
// expected current version.
type UpdateGroupInput struct {
	Name          string
	Currency      string
	Icon          string
	Color         int16
	SimplifyDebts bool
	BaseVersion   int
}

// DeletedEntity is the tombstone returned by delete mutations and stored in
// change-log delete rows.
type DeletedEntity struct {
	ID      uuid.UUID `json:"id"`
	Deleted bool      `json:"deleted"`
	Version int       `json:"version"`
}

type groupCreatedPayload struct {
	Name     string `json:"name"`
	Currency string `json:"currency"`
}

type groupSettingsChangedPayload struct {
	Changed       []string `json:"changed"`
	Currency      *string  `json:"currency,omitempty"`
	SimplifyDebts *bool    `json:"simplify_debts,omitempty"`
}

func utcTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}

func groupFromStore(row store.Group) Group {
	return Group{
		ID:            row.ID,
		Name:          row.Name,
		Currency:      row.Currency,
		Icon:          row.Icon,
		Color:         row.Color,
		SimplifyDebts: row.SimplifyDebts,
		CreatedBy:     row.CreatedBy,
		Version:       int(row.Version),
		CreatedAt:     utcTime(row.CreatedAt),
		UpdatedAt:     utcTime(row.UpdatedAt),
	}
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr != nil && pgErr.Code == "23505"
}

func validateGroupFields(name, currency, icon string, color int16) []apperr.FieldError {
	var fields []apperr.FieldError
	nameLength := utf8.RuneCountInString(name)
	if strings.TrimSpace(name) == "" {
		fields = append(fields, apperr.FieldError{Field: "name", Message: "must not be blank"})
	} else if nameLength < 1 || nameLength > MaxNameLength {
		fields = append(fields, apperr.FieldError{Field: "name", Message: "must be between 1 and 80 characters"})
	}
	if _, ok := money.Lookup(currency); !ok {
		fields = append(fields, apperr.FieldError{Field: "currency", Message: "must be a supported currency"})
	}
	if !IsAllowedIcon(icon) {
		fields = append(fields, apperr.FieldError{Field: "icon", Message: "must be a supported icon"})
	}
	if !IsAllowedColor(color) {
		fields = append(fields, apperr.FieldError{Field: "color", Message: "must be between 0 and 4"})
	}
	return fields
}

func validateCreateInput(in CreateGroupInput) error {
	var fields []apperr.FieldError
	if in.ID == uuid.Nil {
		fields = append(fields, apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	} else if _, err := idgen.ParseUUIDv7(in.ID.String()); err != nil {
		fields = append(fields, apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	fields = append(fields, validateGroupFields(in.Name, in.Currency, in.Icon, in.Color)...)
	if len(fields) > 0 {
		return apperr.Validation("The group is invalid.", fields...)
	}
	return nil
}

// ensureActiveMember resolves the caller's active membership in a live group.
// Missing, left, soft-deleted-group and non-member cases all collapse to
// 404 not_member so group existence is never revealed.
func ensureActiveMember(ctx context.Context, q *store.Queries, groupID, userID uuid.UUID) (store.GroupMember, error) {
	member, err := q.GetActiveGroupMembership(ctx, store.GetActiveGroupMembershipParams{
		GroupID: groupID,
		UserID:  userID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.GroupMember{}, apperr.NotMember()
		}
		return store.GroupMember{}, fmt.Errorf("groups: load active membership: %w", err)
	}
	return member, nil
}

func latestGroupChangeActor(ctx context.Context, q *store.Queries, groupID uuid.UUID) (*uuid.UUID, error) {
	actorID, err := q.GetLatestGroupChangeActor(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		return nil, fmt.Errorf("groups: load latest change actor: %w", err)
	}
	return &actorID, nil
}

func appendGroupChange(ctx context.Context, q *store.Queries, groupID uuid.UUID, entityType string, entityID uuid.UUID, op string, version int, actorID uuid.UUID) error {
	if _, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
		GroupID:       groupID,
		EntityType:    entityType,
		EntityID:      entityID,
		Op:            op,
		EntityVersion: version,
		ActorID:       actorID,
	}); err != nil {
		return fmt.Errorf("groups: append %s change: %w", entityType, err)
	}
	return nil
}

// Create creates a group with the caller as owner, writes change-log rows for
// the group and owner membership, and records only the group_created activity
// (no push notification outbox row).
func Create(ctx context.Context, q *store.Queries, actorID uuid.UUID, req CreateGroupInput) (Group, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Group{}, fmt.Errorf("groups: nil queries")
	}
	if actorID == uuid.Nil {
		return Group{}, apperr.Validation("An actor id is required.", apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateCreateInput(req); err != nil {
		return Group{}, err
	}
	row, err := q.CreateGroup(ctx, store.CreateGroupParams{
		ID:            req.ID,
		Name:          req.Name,
		Currency:      req.Currency,
		Icon:          req.Icon,
		Color:         req.Color,
		SimplifyDebts: req.SimplifyDebts,
		CreatedBy:     actorID,
	})
	if err != nil {
		if isUniqueViolation(err) {
			return Group{}, apperr.AlreadyExists("The group already exists.")
		}
		return Group{}, fmt.Errorf("groups: create group: %w", err)
	}
	member, err := q.InsertGroupMember(ctx, store.InsertGroupMemberParams{
		GroupID: row.ID,
		UserID:  actorID,
		Role:    "owner",
		Muted:   false,
	})
	if err != nil {
		if isUniqueViolation(err) {
			return Group{}, apperr.AlreadyExists("The group already exists.")
		}
		return Group{}, fmt.Errorf("groups: insert owner membership: %w", err)
	}
	if err := appendGroupChange(ctx, q, row.ID, "group", row.ID, "upsert", int(row.Version), actorID); err != nil {
		return Group{}, err
	}
	if err := appendGroupChange(ctx, q, row.ID, "group_member", actorID, "upsert", int(member.Version), actorID); err != nil {
		return Group{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID: row.ID,
		Type:    "group_created",
		ActorID: actorID,
		Payload: groupCreatedPayload{Name: row.Name, Currency: row.Currency},
	}); err != nil {
		return Group{}, fmt.Errorf("groups: record group_created activity: %w", err)
	}
	return groupFromStore(row), nil
}

// Update performs a full-replacement update of group settings. Any active
// member may update. Currency changes are locked once any expense or
// settlement row exists, including soft-deleted rows. Only currency and
// simplify_debts changes record group_settings_changed activity.
func Update(ctx context.Context, q *store.Queries, actorID, groupID uuid.UUID, req UpdateGroupInput) (Group, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Group{}, fmt.Errorf("groups: nil queries")
	}
	if _, err := ensureActiveMember(ctx, q, groupID, actorID); err != nil {
		return Group{}, err
	}
	existing, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Group{}, apperr.NotMember()
		}
		return Group{}, fmt.Errorf("groups: lock group: %w", err)
	}
	if existing.DeletedAt.Valid {
		return Group{}, apperr.NotMember()
	}
	if req.BaseVersion < 1 {
		return Group{}, apperr.Validation("The group update is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(existing.Version) != req.BaseVersion {
		actorID, err := latestGroupChangeActor(ctx, q, groupID)
		if err != nil {
			return Group{}, err
		}
		return Group{}, apperr.ConflictVersion(int(existing.Version), nil, actorID)
	}
	if fields := validateGroupFields(req.Name, req.Currency, req.Icon, req.Color); len(fields) > 0 {
		return Group{}, apperr.Validation("The group settings are invalid.", fields...)
	}
	currencyChanged := req.Currency != existing.Currency
	simplifyChanged := req.SimplifyDebts != existing.SimplifyDebts
	if currencyChanged {
		counts, err := q.CountGroupExpensesAndSettlements(ctx, groupID)
		if err != nil {
			return Group{}, fmt.Errorf("groups: count ledger rows: %w", err)
		}
		if counts.ExpenseCount > 0 || counts.SettlementCount > 0 {
			return Group{}, apperr.GroupCurrencyLocked()
		}
	}
	updated, err := q.UpdateGroup(ctx, store.UpdateGroupParams{
		Name:          req.Name,
		Currency:      req.Currency,
		Icon:          req.Icon,
		Color:         req.Color,
		SimplifyDebts: req.SimplifyDebts,
		ID:            groupID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Group{}, apperr.NotMember()
		}
		if isUniqueViolation(err) {
			return Group{}, apperr.AlreadyExists("The group already exists.")
		}
		return Group{}, fmt.Errorf("groups: update group: %w", err)
	}
	if err := appendGroupChange(ctx, q, groupID, "group", groupID, "upsert", int(updated.Version), actorID); err != nil {
		return Group{}, err
	}
	if currencyChanged || simplifyChanged {
		payload := groupSettingsChangedPayload{Changed: make([]string, 0, 2)}
		if currencyChanged {
			payload.Changed = append(payload.Changed, "currency")
			currency := updated.Currency
			payload.Currency = &currency
		}
		if simplifyChanged {
			payload.Changed = append(payload.Changed, "simplify_debts")
			simplify := updated.SimplifyDebts
			payload.SimplifyDebts = &simplify
		}
		if _, err := activity.Record(ctx, q, activity.Event{
			GroupID: groupID,
			Type:    "group_settings_changed",
			ActorID: actorID,
			Payload: payload,
		}); err != nil {
			return Group{}, fmt.Errorf("groups: record settings activity: %w", err)
		}
	}
	return groupFromStore(updated), nil
}

// Delete soft-deletes an empty group. Only an active owner may delete; all
// active memberships are marked left in place (never hard deleted), change-log
// delete rows are written for the group and each active member, and no
// activity or notification row is produced.
func Delete(ctx context.Context, q *store.Queries, actorID, groupID uuid.UUID, baseVersion int) (DeletedEntity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return DeletedEntity{}, fmt.Errorf("groups: nil queries")
	}
	member, err := ensureActiveMember(ctx, q, groupID, actorID)
	if err != nil {
		return DeletedEntity{}, err
	}
	if member.Role != "owner" {
		return DeletedEntity{}, apperr.Forbidden("Only the group owner can delete the group.")
	}
	existing, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("groups: lock group: %w", err)
	}
	if existing.DeletedAt.Valid {
		return DeletedEntity{}, apperr.NotMember()
	}
	if baseVersion < 1 {
		return DeletedEntity{}, apperr.Validation("The group delete is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(existing.Version) != baseVersion {
		actorID, err := latestGroupChangeActor(ctx, q, groupID)
		if err != nil {
			return DeletedEntity{}, err
		}
		return DeletedEntity{}, apperr.ConflictVersion(int(existing.Version), nil, actorID)
	}
	counts, err := q.CountGroupExpensesAndSettlements(ctx, groupID)
	if err != nil {
		return DeletedEntity{}, fmt.Errorf("groups: count ledger rows: %w", err)
	}
	if counts.ExpenseCount > 0 || counts.SettlementCount > 0 {
		return DeletedEntity{}, apperr.GroupNotEmpty()
	}
	deleted, err := q.SoftDeleteGroup(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("groups: soft delete group: %w", err)
	}
	if err := appendGroupChange(ctx, q, groupID, "group", groupID, "delete", int(deleted.Version), actorID); err != nil {
		return DeletedEntity{}, err
	}
	members, err := q.SetActiveGroupMembersLeftAt(ctx, groupID)
	if err != nil {
		return DeletedEntity{}, fmt.Errorf("groups: mark members left: %w", err)
	}
	sort.Slice(members, func(i, j int) bool {
		return bytes.Compare(members[i].UserID[:], members[j].UserID[:]) < 0
	})
	for _, m := range members {
		if err := appendGroupChange(ctx, q, groupID, "group_member", m.UserID, "delete", int(m.Version), actorID); err != nil {
			return DeletedEntity{}, err
		}
	}
	return DeletedEntity{ID: groupID, Deleted: true, Version: int(deleted.Version)}, nil
}
