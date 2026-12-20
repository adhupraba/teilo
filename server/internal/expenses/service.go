// Package expenses owns expense creation, full-replacement updates and soft
// deletion. It validates canonical split allocations with internal/money,
// serializes mutations on the group row, and writes change-log, activity and
// notification-outbox rows in the caller's transaction.
package expenses

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/groups"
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
	// MaxDescriptionLength bounds description in Unicode code points.
	MaxDescriptionLength = 200
	// MaxNotesLength bounds optional notes in Unicode code points.
	MaxNotesLength = 2000
	// MinAmountMinor is the smallest valid expense total.
	MinAmountMinor int64 = 1
	// MaxAmountMinor is the largest valid expense total.
	MaxAmountMinor int64 = 999_999_999_999
	// MaxPercentInput is 100% in basis points.
	MaxPercentInput int64 = 10_000
	// MaxSharesInput bounds one participant's share units.
	MaxSharesInput int64 = 1_000_000

	dateLayout = "2006-01-02"
)

// ExpenseInput is the full replacement payload for creating or updating an
// expense. ID is required for Create; GroupID must match the existing expense
// group for Update. Currency is never accepted from the client: it always
// comes from the group.
type ExpenseInput struct {
	ID          uuid.UUID
	GroupID     uuid.UUID
	Description string
	AmountMinor int64
	Category    string
	ExpenseDate string
	Notes       *string
	SplitMode   string
	Payers      []PayerInput
	Splits      []SplitInput
}

// PayerInput is one payer's declared contribution. The JSON tags also define
// the payload stored by InsertExpensePayers.
type PayerInput struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
}

// SplitInput is one participant's declared share and optional split-mode input.
// A nil InputValue marshals as JSON null and is stored as SQL NULL.
type SplitInput struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
	InputValue  *int64    `json:"input_value"`
}

// Payer is one payer allocation in an expense response.
type Payer struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
}

// Split is one participant allocation in an expense response.
type Split struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
	InputValue  *int64    `json:"input_value"`
}

// Expense is the wire-shaped expense entity including its payers and splits.
// ExpenseDate is a plain calendar date string (YYYY-MM-DD) with no timezone.
type Expense struct {
	ID          uuid.UUID `json:"id"`
	GroupID     uuid.UUID `json:"group_id"`
	Description string    `json:"description"`
	AmountMinor int64     `json:"amount_minor"`
	Currency    string    `json:"currency"`
	Category    string    `json:"category"`
	ExpenseDate string    `json:"expense_date"`
	Notes       *string   `json:"notes"`
	SplitMode   string    `json:"split_mode"`
	CreatedBy   uuid.UUID `json:"created_by"`
	Version     int       `json:"version"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
	Payers      []Payer   `json:"payers"`
	Splits      []Split   `json:"splits"`
}

// DeletedEntity is the tombstone returned by Delete.
type DeletedEntity struct {
	ID      uuid.UUID `json:"id"`
	Deleted bool      `json:"deleted"`
	Version int       `json:"version"`
}

type expenseActivityPayload struct {
	Description string `json:"description"`
	AmountMinor int64  `json:"amount_minor"`
	Currency    string `json:"currency"`
	SplitMode   string `json:"split_mode"`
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

func expenseFromRow(row store.GetExpenseWithChildrenRow) (Expense, error) {
	payers := []Payer{}
	if len(row.Payers) > 0 {
		if err := json.Unmarshal(row.Payers, &payers); err != nil {
			return Expense{}, fmt.Errorf("expenses: decode payers: %w", err)
		}
		if payers == nil {
			payers = []Payer{}
		}
	}
	splits := []Split{}
	if len(row.Splits) > 0 {
		if err := json.Unmarshal(row.Splits, &splits); err != nil {
			return Expense{}, fmt.Errorf("expenses: decode splits: %w", err)
		}
		if splits == nil {
			splits = []Split{}
		}
	}
	return Expense{
		ID:          row.ID,
		GroupID:     row.GroupID,
		Description: row.Description,
		AmountMinor: row.AmountMinor,
		Currency:    row.Currency,
		Category:    row.Category,
		ExpenseDate: dateString(row.ExpenseDate),
		Notes:       row.Notes,
		SplitMode:   row.SplitMode,
		CreatedBy:   row.CreatedBy,
		Version:     int(row.Version),
		CreatedAt:   utcTime(row.CreatedAt),
		UpdatedAt:   utcTime(row.UpdatedAt),
		Payers:      payers,
		Splits:      splits,
	}, nil
}

// GetExpense loads an expense with its payers and splits, including retained
// children of soft-deleted rows. Unknown ids return 404 not_member.
func GetExpense(ctx context.Context, q *store.Queries, id uuid.UUID) (Expense, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Expense{}, fmt.Errorf("expenses: nil queries")
	}
	row, err := q.GetExpenseWithChildren(ctx, id)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, apperr.NotMember()
		}
		return Expense{}, fmt.Errorf("expenses: load expense: %w", err)
	}
	return expenseFromRow(row)
}

// lockLiveGroup locks the group row and collapses missing or soft-deleted
// groups to 404 not_member. All expense mutations lock the group row first so
// they share lock ordering with membership and invite mutations.
func lockLiveGroup(ctx context.Context, q *store.Queries, groupID uuid.UUID) (store.Group, error) {
	group, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.Group{}, apperr.NotMember()
		}
		return store.Group{}, fmt.Errorf("expenses: lock group: %w", err)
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
		return fmt.Errorf("expenses: load active membership: %w", err)
	}
	return nil
}

func activeMemberSet(ctx context.Context, q *store.Queries, groupID uuid.UUID) (map[uuid.UUID]struct{}, error) {
	ids, err := q.ListActiveMemberIDs(ctx, groupID)
	if err != nil {
		return nil, fmt.Errorf("expenses: list active members: %w", err)
	}
	set := make(map[uuid.UUID]struct{}, len(ids))
	for _, id := range ids {
		set[id] = struct{}{}
	}
	return set, nil
}

func latestExpenseChangeActor(ctx context.Context, q *store.Queries, groupID, expenseID uuid.UUID) (*uuid.UUID, error) {
	actorID, err := q.GetLatestExpenseChangeActor(ctx, store.GetLatestExpenseChangeActorParams{
		GroupID:  groupID,
		EntityID: expenseID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		return nil, fmt.Errorf("expenses: load latest expense change actor: %w", err)
	}
	return &actorID, nil
}

func appendExpenseChange(ctx context.Context, q *store.Queries, groupID, expenseID uuid.UUID, op string, version int, actorID uuid.UUID) error {
	if _, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
		GroupID:       groupID,
		EntityType:    "expense",
		EntityID:      expenseID,
		Op:            op,
		EntityVersion: version,
		ActorID:       actorID,
	}); err != nil {
		return fmt.Errorf("expenses: append expense change: %w", err)
	}
	return nil
}

func activityPayloadFor(row store.Expense) expenseActivityPayload {
	return expenseActivityPayload{
		Description: row.Description,
		AmountMinor: row.AmountMinor,
		Currency:    row.Currency,
		SplitMode:   row.SplitMode,
	}
}

func replaceChildren(ctx context.Context, q *store.Queries, expenseID uuid.UUID, payers []PayerInput, splits []SplitInput) error {
	payerBytes, err := json.Marshal(payers)
	if err != nil {
		return fmt.Errorf("expenses: marshal payers: %w", err)
	}
	if err := q.DeleteExpensePayers(ctx, expenseID); err != nil {
		return fmt.Errorf("expenses: delete payers: %w", err)
	}
	if err := q.InsertExpensePayers(ctx, store.InsertExpensePayersParams{
		ExpenseID: expenseID,
		Payers:    payerBytes,
	}); err != nil {
		return fmt.Errorf("expenses: insert payers: %w", err)
	}
	splitBytes, err := json.Marshal(splits)
	if err != nil {
		return fmt.Errorf("expenses: marshal splits: %w", err)
	}
	if err := q.DeleteExpenseSplits(ctx, expenseID); err != nil {
		return fmt.Errorf("expenses: delete splits: %w", err)
	}
	if err := q.InsertExpenseSplits(ctx, store.InsertExpenseSplitsParams{
		ExpenseID: expenseID,
		Splits:    splitBytes,
	}); err != nil {
		return fmt.Errorf("expenses: insert splits: %w", err)
	}
	return nil
}

// validateExpense checks scalar fields, participant membership, payer sums and
// canonical split allocation. Messages name fields and limits only; they never
// embed request values or user data.
func validateExpense(req ExpenseInput, groupCurrency string, activeMembers map[uuid.UUID]struct{}) (pgtype.Date, error) {
	var fields []apperr.FieldError
	add := func(field, message string) {
		fields = append(fields, apperr.FieldError{Field: field, Message: message})
	}

	if _, ok := money.Lookup(groupCurrency); !ok {
		add("currency", "must be a supported currency")
	}

	descLen := utf8.RuneCountInString(req.Description)
	if descLen < 1 || descLen > MaxDescriptionLength {
		add("description", "must be between 1 and 200 characters")
	}
	amountValid := req.AmountMinor >= MinAmountMinor && req.AmountMinor <= MaxAmountMinor
	if !amountValid {
		add("amount_minor", "must be between 1 and 999999999999")
	}
	if !groups.IsCanonicalCategory(req.Category) {
		add("category", "must be a supported category")
	}

	var parsedDate time.Time
	var date pgtype.Date
	parsed, err := time.Parse(dateLayout, req.ExpenseDate)
	if err != nil || parsed.Format(dateLayout) != req.ExpenseDate {
		add("expense_date", "must be a valid date in YYYY-MM-DD format")
	} else {
		parsedDate = time.Date(parsed.Year(), parsed.Month(), parsed.Day(), 0, 0, 0, 0, time.UTC)
		date = pgtype.Date{Time: parsedDate, Valid: true}
	}

	if req.Notes != nil && utf8.RuneCountInString(*req.Notes) > MaxNotesLength {
		add("notes", "must be at most 2000 characters")
	}

	modeValid := true
	switch money.SplitMode(req.SplitMode) {
	case money.SplitEqual, money.SplitExact, money.SplitPercent, money.SplitShares:
	default:
		modeValid = false
		add("split_mode", "must be one of equal, exact, percent or shares")
	}

	// Payers: at least one, active group members, unique, positive amounts and
	// sum equal to amount_minor.
	if len(req.Payers) == 0 {
		add("payers", "must contain at least one payer")
	}
	seenPayers := make(map[uuid.UUID]struct{}, len(req.Payers))
	var payerSum int64
	for _, p := range req.Payers {
		if _, dup := seenPayers[p.UserID]; dup {
			add("payers", "must not contain duplicate users")
		}
		seenPayers[p.UserID] = struct{}{}
		if _, ok := activeMembers[p.UserID]; !ok {
			add("payers", "must reference active group members")
		}
		if p.AmountMinor < 1 || p.AmountMinor > MaxAmountMinor {
			add("payers", "each amount must be between 1 and 999999999999")
		}
		payerSum += p.AmountMinor
	}
	if len(req.Payers) > 0 && amountValid && payerSum != req.AmountMinor {
		add("payers", "amounts must sum to amount_minor")
	}

	// Splits: at least one, unique active group members, non-negative amounts,
	// and valid per-mode input_value shape.
	if len(req.Splits) == 0 {
		add("splits", "must contain at least one participant")
	}
	seenSplits := make(map[uuid.UUID]struct{}, len(req.Splits))
	inputSum := int64(0)
	allInputsValid := true
	for _, s := range req.Splits {
		if _, dup := seenSplits[s.UserID]; dup {
			add("splits", "must not contain duplicate users")
		}
		seenSplits[s.UserID] = struct{}{}
		if _, ok := activeMembers[s.UserID]; !ok {
			add("splits", "must reference active group members")
		}
		if s.AmountMinor < 0 || s.AmountMinor > MaxAmountMinor {
			add("splits", "each amount must be between 0 and 999999999999")
		}
		if !modeValid {
			continue
		}
		switch money.SplitMode(req.SplitMode) {
		case money.SplitEqual, money.SplitExact:
			if s.InputValue != nil {
				add("splits", "must not include input_value for this split mode")
			}
		case money.SplitPercent:
			if s.InputValue == nil {
				allInputsValid = false
				add("splits", "requires input_value for percent splits")
				continue
			}
			v := *s.InputValue
			if v < 0 || v > MaxPercentInput {
				allInputsValid = false
				add("splits", "percent input_value must be between 0 and 10000")
				continue
			}
			inputSum += v
		case money.SplitShares:
			if s.InputValue == nil {
				allInputsValid = false
				add("splits", "requires input_value for shares splits")
				continue
			}
			v := *s.InputValue
			if v < 0 || v > MaxSharesInput {
				allInputsValid = false
				add("splits", "shares input_value must be between 0 and 1000000")
				continue
			}
			inputSum += v
		}
	}
	if len(req.Splits) > 0 && modeValid && allInputsValid {
		switch money.SplitMode(req.SplitMode) {
		case money.SplitPercent:
			if inputSum != MaxPercentInput {
				add("splits", "percent input_value must sum to 10000")
			}
		case money.SplitShares:
			if inputSum <= 0 {
				add("splits", "shares input_value must sum to a positive value")
			}
		}
	}

	if len(fields) > 0 {
		return pgtype.Date{}, apperr.Validation("The expense is invalid.", fields...)
	}

	splitInputs := make([]money.SplitInput, len(req.Splits))
	for i, s := range req.Splits {
		splitInputs[i] = money.SplitInput{
			UserID:      s.UserID,
			AmountMinor: s.AmountMinor,
			InputValue:  s.InputValue,
		}
	}
	if _, err := money.CanonicalSplit(money.SplitMode(req.SplitMode), req.AmountMinor, splitInputs); err != nil {
		if errors.Is(err, money.ErrAllocationMismatch) {
			return pgtype.Date{}, apperr.AllocationMismatch()
		}
		return pgtype.Date{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "splits", Message: "must match the split mode and amount_minor"})
	}
	return date, nil
}

func validateExpenseID(expenseID uuid.UUID) error {
	if expenseID == uuid.Nil {
		return apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	if _, err := idgen.ParseUUIDv7(expenseID.String()); err != nil {
		return apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	return nil
}

// Create creates an expense with payers and splits, writes the expense
// change-log row and records expense_added activity with its outbox row. The
// group row is locked first so concurrent membership changes cannot race the
// active-member validation.
func Create(ctx context.Context, q *store.Queries, actorID uuid.UUID, req ExpenseInput) (Expense, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Expense{}, fmt.Errorf("expenses: nil queries")
	}
	if actorID == uuid.Nil {
		return Expense{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateExpenseID(req.ID); err != nil {
		return Expense{}, err
	}

	group, err := lockLiveGroup(ctx, q, req.GroupID)
	if err != nil {
		return Expense{}, err
	}
	if err := ensureActiveMember(ctx, q, req.GroupID, actorID); err != nil {
		return Expense{}, err
	}
	activeMembers, err := activeMemberSet(ctx, q, req.GroupID)
	if err != nil {
		return Expense{}, err
	}
	expenseDate, err := validateExpense(req, group.Currency, activeMembers)
	if err != nil {
		return Expense{}, err
	}

	row, err := q.InsertExpense(ctx, store.InsertExpenseParams{
		ID:          req.ID,
		GroupID:     req.GroupID,
		Description: req.Description,
		AmountMinor: req.AmountMinor,
		Currency:    group.Currency,
		Category:    req.Category,
		ExpenseDate: expenseDate,
		Notes:       req.Notes,
		SplitMode:   req.SplitMode,
		CreatedBy:   actorID,
	})
	if err != nil {
		if isUniqueViolation(err) {
			return Expense{}, apperr.AlreadyExists("The expense already exists.")
		}
		return Expense{}, fmt.Errorf("expenses: insert expense: %w", err)
	}
	if err := replaceChildren(ctx, q, row.ID, req.Payers, req.Splits); err != nil {
		return Expense{}, err
	}
	if err := appendExpenseChange(ctx, q, row.GroupID, row.ID, "upsert", int(row.Version), actorID); err != nil {
		return Expense{}, err
	}
	expenseID := row.ID
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID:   row.GroupID,
		Type:      "expense_added",
		ActorID:   actorID,
		ExpenseID: &expenseID,
		Payload:   activityPayloadFor(row),
	}); err != nil {
		return Expense{}, fmt.Errorf("expenses: record expense_added activity: %w", err)
	}
	return GetExpense(ctx, q, row.ID)
}

// Update performs a full-replacement update with version checking. An already
// soft-deleted expense returns 409 conflict_version with current_deleted=true
// and no entity data.
func Update(ctx context.Context, q *store.Queries, actorID, expenseID uuid.UUID, req ExpenseInput, baseVersion int) (Expense, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Expense{}, fmt.Errorf("expenses: nil queries")
	}
	if actorID == uuid.Nil {
		return Expense{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateExpenseID(expenseID); err != nil {
		return Expense{}, err
	}

	existing, err := q.GetExpense(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, apperr.NotMember()
		}
		return Expense{}, fmt.Errorf("expenses: load expense: %w", err)
	}
	group, err := lockLiveGroup(ctx, q, existing.GroupID)
	if err != nil {
		return Expense{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return Expense{}, err
	}
	locked, err := q.GetExpenseForUpdate(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, apperr.NotMember()
		}
		return Expense{}, fmt.Errorf("expenses: lock expense: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return Expense{}, apperr.NotMember()
	}
	if req.GroupID != locked.GroupID {
		return Expense{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "group_id", Message: "must match the existing expense group"})
	}
	if locked.DeletedAt.Valid {
		actorID, err := latestExpenseChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Expense{}, err
		}
		currentDeleted := true
		return Expense{}, apperr.ConflictVersion(int(locked.Version), &currentDeleted, actorID)
	}
	if baseVersion < 1 {
		return Expense{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestExpenseChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Expense{}, err
		}
		return Expense{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}

	activeMembers, err := activeMemberSet(ctx, q, locked.GroupID)
	if err != nil {
		return Expense{}, err
	}
	expenseDate, err := validateExpense(req, group.Currency, activeMembers)
	if err != nil {
		return Expense{}, err
	}

	updated, err := q.UpdateExpense(ctx, store.UpdateExpenseParams{
		Description: req.Description,
		AmountMinor: req.AmountMinor,
		Currency:    group.Currency,
		Category:    req.Category,
		ExpenseDate: expenseDate,
		Notes:       req.Notes,
		SplitMode:   req.SplitMode,
		ID:          expenseID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, apperr.NotMember()
		}
		if isUniqueViolation(err) {
			return Expense{}, apperr.AlreadyExists("The expense already exists.")
		}
		return Expense{}, fmt.Errorf("expenses: update expense: %w", err)
	}
	if err := replaceChildren(ctx, q, updated.ID, req.Payers, req.Splits); err != nil {
		return Expense{}, err
	}
	if err := appendExpenseChange(ctx, q, updated.GroupID, updated.ID, "upsert", int(updated.Version), actorID); err != nil {
		return Expense{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID:   updated.GroupID,
		Type:      "expense_updated",
		ActorID:   actorID,
		ExpenseID: &expenseID,
		Payload:   activityPayloadFor(updated),
	}); err != nil {
		return Expense{}, fmt.Errorf("expenses: record expense_updated activity: %w", err)
	}
	return GetExpense(ctx, q, updated.ID)
}

// Delete soft-deletes an expense with version checking. Deleting an already
// soft-deleted expense succeeds with the current version and writes nothing.
func Delete(ctx context.Context, q *store.Queries, actorID, expenseID uuid.UUID, baseVersion int) (DeletedEntity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return DeletedEntity{}, fmt.Errorf("expenses: nil queries")
	}
	if actorID == uuid.Nil {
		return DeletedEntity{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}

	existing, err := q.GetExpense(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("expenses: load expense: %w", err)
	}
	if _, err := lockLiveGroup(ctx, q, existing.GroupID); err != nil {
		return DeletedEntity{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return DeletedEntity{}, err
	}
	locked, err := q.GetExpenseForUpdate(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("expenses: lock expense: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return DeletedEntity{}, apperr.NotMember()
	}
	if locked.DeletedAt.Valid {
		return DeletedEntity{ID: expenseID, Deleted: true, Version: int(locked.Version)}, nil
	}
	if baseVersion < 1 {
		return DeletedEntity{}, apperr.Validation("The expense is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestExpenseChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return DeletedEntity{}, err
		}
		return DeletedEntity{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}

	deleted, err := q.SoftDeleteExpense(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("expenses: soft delete expense: %w", err)
	}
	if err := appendExpenseChange(ctx, q, deleted.GroupID, deleted.ID, "delete", int(deleted.Version), actorID); err != nil {
		return DeletedEntity{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID:   deleted.GroupID,
		Type:      "expense_deleted",
		ActorID:   actorID,
		ExpenseID: &expenseID,
		Payload:   activityPayloadFor(deleted),
	}); err != nil {
		return DeletedEntity{}, fmt.Errorf("expenses: record expense_deleted activity: %w", err)
	}
	return DeletedEntity{ID: expenseID, Deleted: true, Version: int(deleted.Version)}, nil
}
