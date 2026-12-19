package sync

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// NotificationPrefs mirrors the OpenAPI NotificationPrefs shape.
type NotificationPrefs struct {
	ExpenseAdded       bool `json:"expense_added"`
	ExpenseUpdated     bool `json:"expense_updated"`
	ExpenseDeleted     bool `json:"expense_deleted"`
	SettlementRecorded bool `json:"settlement_recorded"`
	CommentAdded       bool `json:"comment_added"`
	MemberJoined       bool `json:"member_joined"`
}

// Profile is the caller's own profile including email and notification prefs.
type Profile struct {
	ID                uuid.UUID         `json:"id"`
	Email             string            `json:"email"`
	DisplayName       string            `json:"display_name"`
	AvatarColor       int               `json:"avatar_color"`
	Locale            string            `json:"locale"`
	NotificationPrefs NotificationPrefs `json:"notification_prefs"`
	Version           int               `json:"version"`
	CreatedAt         time.Time         `json:"created_at"`
	UpdatedAt         time.Time         `json:"updated_at"`
}

// PublicProfile is the co-member-safe profile projection; it never includes
// email or notification preferences.
type PublicProfile struct {
	ID          uuid.UUID `json:"id"`
	DisplayName string    `json:"display_name"`
	AvatarColor int       `json:"avatar_color"`
	Locale      string    `json:"locale"`
	Version     int       `json:"version"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

// GroupWithMemberships is a group with all membership rows, including left
// members kept for history.
type GroupWithMemberships struct {
	ID            uuid.UUID     `json:"id"`
	Name          string        `json:"name"`
	Currency      string        `json:"currency"`
	Icon          string        `json:"icon"`
	Color         int           `json:"color"`
	SimplifyDebts bool          `json:"simplify_debts"`
	CreatedBy     uuid.UUID     `json:"created_by"`
	Version       int           `json:"version"`
	CreatedAt     time.Time     `json:"created_at"`
	UpdatedAt     time.Time     `json:"updated_at"`
	Memberships   []GroupMember `json:"memberships"`
}

// GroupMember is one membership row.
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

// ExpensePayer is one payer allocation of an expense.
type ExpensePayer struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
}

// ExpenseSplit is one split allocation of an expense.
type ExpenseSplit struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
	InputValue  *int64    `json:"input_value"`
}

// Expense is the full expense entity including payers and splits.
type Expense struct {
	ID          uuid.UUID      `json:"id"`
	GroupID     uuid.UUID      `json:"group_id"`
	Description string         `json:"description"`
	AmountMinor int64          `json:"amount_minor"`
	Currency    string         `json:"currency"`
	Category    string         `json:"category"`
	ExpenseDate string         `json:"expense_date"`
	Notes       *string        `json:"notes"`
	SplitMode   string         `json:"split_mode"`
	CreatedBy   uuid.UUID      `json:"created_by"`
	Version     int            `json:"version"`
	CreatedAt   time.Time      `json:"created_at"`
	UpdatedAt   time.Time      `json:"updated_at"`
	Payers      []ExpensePayer `json:"payers"`
	Splits      []ExpenseSplit `json:"splits"`
}

// Settlement is the settlement entity.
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

// Comment is the comment entity.
type Comment struct {
	ID        uuid.UUID `json:"id"`
	GroupID   uuid.UUID `json:"group_id"`
	ExpenseID uuid.UUID `json:"expense_id"`
	AuthorID  uuid.UUID `json:"author_id"`
	Body      string    `json:"body"`
	Version   int       `json:"version"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

// Activity is the activity entity.
type Activity struct {
	ID           uuid.UUID       `json:"id"`
	GroupID      uuid.UUID       `json:"group_id"`
	Type         string          `json:"type"`
	ActorID      uuid.UUID       `json:"actor_id"`
	ExpenseID    *uuid.UUID      `json:"expense_id"`
	SettlementID *uuid.UUID      `json:"settlement_id"`
	CommentID    *uuid.UUID      `json:"comment_id"`
	Payload      json.RawMessage `json:"payload"`
	CreatedAt    time.Time       `json:"created_at"`
}

// BootstrapResponse is the consistent full bootstrap snapshot for a caller.
type BootstrapResponse struct {
	Cursor      int64                  `json:"cursor"`
	Me          Profile                `json:"me"`
	Groups      []GroupWithMemberships `json:"groups"`
	Profiles    []PublicProfile        `json:"profiles"`
	Expenses    []Expense              `json:"expenses"`
	Settlements []Settlement           `json:"settlements"`
	Comments    []Comment              `json:"comments"`
	Activity    []Activity             `json:"activity"`
}

// SnapshotResponse is the consistent one-group snapshot for a caller.
type SnapshotResponse struct {
	Cursor      int64                `json:"cursor"`
	Group       GroupWithMemberships `json:"group"`
	Profiles    []PublicProfile      `json:"profiles"`
	Expenses    []Expense            `json:"expenses"`
	Settlements []Settlement         `json:"settlements"`
	Comments    []Comment            `json:"comments"`
	Activity    []Activity           `json:"activity"`
}

type bootstrapPauseHookKey struct{}
type snapshotPauseHookKey struct{}

// WithBootstrapPauseHook attaches a callback that Bootstrap invokes inside its
// repeatable-read transaction after reading the cursor and before loading
// snapshot data. Tests use it to commit a concurrent write and prove snapshot
// consistency; production callers leave it unset.
func WithBootstrapPauseHook(ctx context.Context, hook func(context.Context)) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	if hook == nil {
		return ctx
	}
	return context.WithValue(ctx, bootstrapPauseHookKey{}, hook)
}

// WithSnapshotPauseHook attaches a callback that Snapshot invokes inside its
// repeatable-read transaction after reading the cursor and before loading
// snapshot data.
func WithSnapshotPauseHook(ctx context.Context, hook func(context.Context)) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	if hook == nil {
		return ctx
	}
	return context.WithValue(ctx, snapshotPauseHookKey{}, hook)
}

func runBootstrapPauseHook(ctx context.Context) {
	if hook, ok := ctx.Value(bootstrapPauseHookKey{}).(func(context.Context)); ok && hook != nil {
		hook(ctx)
	}
}

func runSnapshotPauseHook(ctx context.Context) {
	if hook, ok := ctx.Value(snapshotPauseHookKey{}).(func(context.Context)); ok && hook != nil {
		hook(ctx)
	}
}

func withReadSnapshot(ctx context.Context, pool *pgxpool.Pool, fn func(q *store.Queries) error) (err error) {
	if pool == nil {
		return fmt.Errorf("sync: nil pool")
	}
	tx, err := pool.BeginTx(ctx, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly})
	if err != nil {
		return fmt.Errorf("sync: begin read snapshot: %w", err)
	}
	defer func() {
		if p := recover(); p != nil {
			_ = tx.Rollback(context.Background())
			panic(p)
		}
		if err != nil {
			_ = tx.Rollback(context.Background())
		}
	}()
	if err = fn(store.New(tx)); err != nil {
		return err
	}
	if err = tx.Commit(ctx); err != nil {
		return fmt.Errorf("sync: commit read snapshot: %w", err)
	}
	return nil
}

func defaultSyncNotificationPrefs() NotificationPrefs {
	return NotificationPrefs{
		ExpenseAdded:       true,
		ExpenseUpdated:     true,
		ExpenseDeleted:     true,
		SettlementRecorded: true,
		CommentAdded:       true,
		MemberJoined:       true,
	}
}

func decodeSyncNotificationPrefs(raw []byte) (NotificationPrefs, error) {
	prefs := defaultSyncNotificationPrefs()
	if len(raw) == 0 {
		return prefs, nil
	}
	if err := json.Unmarshal(raw, &prefs); err != nil {
		return NotificationPrefs{}, fmt.Errorf("sync: decode notification prefs: %w", err)
	}
	return prefs, nil
}

func profileFromStore(row store.Profile) (Profile, error) {
	prefs, err := decodeSyncNotificationPrefs(row.NotificationPrefs)
	if err != nil {
		return Profile{}, err
	}
	return Profile{
		ID:                row.ID,
		Email:             row.Email,
		DisplayName:       row.DisplayName,
		AvatarColor:       int(row.AvatarColor),
		Locale:            row.Locale,
		NotificationPrefs: prefs,
		Version:           int(row.Version),
		CreatedAt:         utcTime(row.CreatedAt),
		UpdatedAt:         utcTime(row.UpdatedAt),
	}, nil
}

func publicProfilesFromRows(rows []store.ListSyncProfilesRow) []PublicProfile {
	out := make([]PublicProfile, 0, len(rows))
	for _, row := range rows {
		out = append(out, PublicProfile{
			ID:          row.ID,
			DisplayName: row.DisplayName,
			AvatarColor: int(row.AvatarColor),
			Locale:      row.Locale,
			Version:     int(row.Version),
			CreatedAt:   utcTime(row.CreatedAt),
			UpdatedAt:   utcTime(row.UpdatedAt),
		})
	}
	return out
}

func groupMemberFromStore(row store.GroupMember) GroupMember {
	return GroupMember{
		GroupID:   row.GroupID,
		UserID:    row.UserID,
		Role:      row.Role,
		Muted:     row.Muted,
		JoinedAt:  utcTime(row.JoinedAt),
		LeftAt:    utcTimePtr(row.LeftAt),
		Version:   int(row.Version),
		UpdatedAt: utcTime(row.UpdatedAt),
	}
}

func groupWithMembershipsFromRows(groupRows []store.Group, membershipRows []store.GroupMember) []GroupWithMemberships {
	byGroup := make(map[uuid.UUID][]GroupMember, len(groupRows))
	for _, row := range membershipRows {
		byGroup[row.GroupID] = append(byGroup[row.GroupID], groupMemberFromStore(row))
	}
	out := make([]GroupWithMemberships, 0, len(groupRows))
	for _, row := range groupRows {
		members := byGroup[row.ID]
		if members == nil {
			members = []GroupMember{}
		}
		out = append(out, GroupWithMemberships{
			ID:            row.ID,
			Name:          row.Name,
			Currency:      row.Currency,
			Icon:          row.Icon,
			Color:         int(row.Color),
			SimplifyDebts: row.SimplifyDebts,
			CreatedBy:     row.CreatedBy,
			Version:       int(row.Version),
			CreatedAt:     utcTime(row.CreatedAt),
			UpdatedAt:     utcTime(row.UpdatedAt),
			Memberships:   members,
		})
	}
	return out
}

func expensesFromRows(rows []store.ListSyncExpensesRow) ([]Expense, error) {
	out := make([]Expense, 0, len(rows))
	for _, row := range rows {
		payers := []ExpensePayer{}
		if len(row.Payers) > 0 {
			if err := json.Unmarshal(row.Payers, &payers); err != nil {
				return nil, fmt.Errorf("sync: decode expense payers: %w", err)
			}
			if payers == nil {
				payers = []ExpensePayer{}
			}
		}
		splits := []ExpenseSplit{}
		if len(row.Splits) > 0 {
			if err := json.Unmarshal(row.Splits, &splits); err != nil {
				return nil, fmt.Errorf("sync: decode expense splits: %w", err)
			}
			if splits == nil {
				splits = []ExpenseSplit{}
			}
		}
		out = append(out, Expense{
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
		})
	}
	return out, nil
}

func settlementsFromRows(rows []store.ListSyncSettlementsRow) []Settlement {
	out := make([]Settlement, 0, len(rows))
	for _, row := range rows {
		out = append(out, Settlement{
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
		})
	}
	return out
}

func commentsFromRows(rows []store.ListSyncCommentsRow) []Comment {
	out := make([]Comment, 0, len(rows))
	for _, row := range rows {
		out = append(out, Comment{
			ID:        row.ID,
			GroupID:   row.GroupID,
			ExpenseID: row.ExpenseID,
			AuthorID:  row.AuthorID,
			Body:      row.Body,
			Version:   int(row.Version),
			CreatedAt: utcTime(row.CreatedAt),
			UpdatedAt: utcTime(row.UpdatedAt),
		})
	}
	return out
}

func activitiesFromRows(rows []store.Activity) []Activity {
	out := make([]Activity, 0, len(rows))
	for _, row := range rows {
		payload := row.Payload
		if len(payload) == 0 || string(payload) == "null" {
			payload = []byte("{}")
		}
		copied := append([]byte(nil), payload...)
		out = append(out, Activity{
			ID:           row.ID,
			GroupID:      row.GroupID,
			Type:         row.Type,
			ActorID:      row.ActorID,
			ExpenseID:    row.ExpenseID,
			SettlementID: row.SettlementID,
			CommentID:    row.CommentID,
			Payload:      json.RawMessage(copied),
			CreatedAt:    utcTime(row.CreatedAt),
		})
	}
	return out
}

// Bootstrap returns a consistent snapshot of the caller's active groups and
// synced entities at one repeatable-read cursor. Left groups, deleted groups,
// soft-deleted entities and non-member data are excluded.
func Bootstrap(ctx context.Context, pool *pgxpool.Pool, callerID uuid.UUID) (BootstrapResponse, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if callerID == uuid.Nil {
		return BootstrapResponse{}, apperr.Unauthorized()
	}
	var out BootstrapResponse
	err := withReadSnapshot(ctx, pool, func(q *store.Queries) error {
		cursor, err := q.GetCurrentSeq(ctx)
		if err != nil {
			return fmt.Errorf("sync: load bootstrap cursor: %w", err)
		}
		runBootstrapPauseHook(ctx)

		profileRow, err := q.GetProfile(ctx, callerID)
		if err != nil {
			return fmt.Errorf("sync: load bootstrap self profile: %w", err)
		}
		me, err := profileFromStore(profileRow)
		if err != nil {
			return err
		}

		groupRows, err := q.GetBootstrapRows(ctx, callerID)
		if err != nil {
			return fmt.Errorf("sync: load bootstrap groups: %w", err)
		}
		membershipRows, err := q.ListSyncMemberships(ctx, store.ListSyncMembershipsParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap memberships: %w", err)
		}
		profileRows, err := q.ListSyncProfiles(ctx, store.ListSyncProfilesParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap profiles: %w", err)
		}
		expenseRows, err := q.ListSyncExpenses(ctx, store.ListSyncExpensesParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap expenses: %w", err)
		}
		expenses, err := expensesFromRows(expenseRows)
		if err != nil {
			return err
		}
		settlementRows, err := q.ListSyncSettlements(ctx, store.ListSyncSettlementsParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap settlements: %w", err)
		}
		commentRows, err := q.ListSyncComments(ctx, store.ListSyncCommentsParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap comments: %w", err)
		}
		activityRows, err := q.ListSyncActivity(ctx, store.ListSyncActivityParams{CallerID: callerID})
		if err != nil {
			return fmt.Errorf("sync: load bootstrap activity: %w", err)
		}

		out = BootstrapResponse{
			Cursor:      cursor,
			Me:          me,
			Groups:      groupWithMembershipsFromRows(groupRows, membershipRows),
			Profiles:    publicProfilesFromRows(profileRows),
			Expenses:    expenses,
			Settlements: settlementsFromRows(settlementRows),
			Comments:    commentsFromRows(commentRows),
			Activity:    activitiesFromRows(activityRows),
		}
		return nil
	})
	if err != nil {
		return BootstrapResponse{}, err
	}
	return out, nil
}
