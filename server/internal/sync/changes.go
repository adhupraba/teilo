package sync

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

// Change is one coalesced visible change-log entry returned by Pull. Data is
// the current entity JSON (or a delete stub carrying {deleted, version}).
type Change struct {
	Seq     int64          `json:"seq"`
	Type    string         `json:"type"`
	ID      uuid.UUID      `json:"id"`
	GroupID uuid.UUID      `json:"group_id"`
	Op      string         `json:"op"`
	Version int            `json:"version"`
	Data    map[string]any `json:"data"`
}

type deleteStub struct {
	Deleted bool `json:"deleted"`
	Version int  `json:"version"`
}

type publicProfileData struct {
	ID          uuid.UUID `json:"id"`
	DisplayName string    `json:"display_name"`
	AvatarColor int       `json:"avatar_color"`
	Locale      string    `json:"locale"`
	Version     int       `json:"version"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

type groupData struct {
	ID            uuid.UUID `json:"id"`
	Name          string    `json:"name"`
	Currency      string    `json:"currency"`
	Icon          string    `json:"icon"`
	Color         int       `json:"color"`
	SimplifyDebts bool      `json:"simplify_debts"`
	CreatedBy     uuid.UUID `json:"created_by"`
	Version       int       `json:"version"`
	CreatedAt     time.Time `json:"created_at"`
	UpdatedAt     time.Time `json:"updated_at"`
}

type groupMemberData struct {
	GroupID   uuid.UUID  `json:"group_id"`
	UserID    uuid.UUID  `json:"user_id"`
	Role      string     `json:"role"`
	Muted     bool       `json:"muted"`
	JoinedAt  time.Time  `json:"joined_at"`
	LeftAt    *time.Time `json:"left_at"`
	Version   int        `json:"version"`
	UpdatedAt time.Time  `json:"updated_at"`
}

type expensePayerData struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
}

type expenseSplitData struct {
	UserID      uuid.UUID `json:"user_id"`
	AmountMinor int64     `json:"amount_minor"`
	InputValue  *int64    `json:"input_value"`
}

type expenseData struct {
	ID          uuid.UUID          `json:"id"`
	GroupID     uuid.UUID          `json:"group_id"`
	Description string             `json:"description"`
	AmountMinor int64              `json:"amount_minor"`
	Currency    string             `json:"currency"`
	Category    string             `json:"category"`
	ExpenseDate string             `json:"expense_date"`
	Notes       *string            `json:"notes"`
	SplitMode   string             `json:"split_mode"`
	CreatedBy   uuid.UUID          `json:"created_by"`
	Version     int                `json:"version"`
	CreatedAt   time.Time          `json:"created_at"`
	UpdatedAt   time.Time          `json:"updated_at"`
	Payers      []expensePayerData `json:"payers"`
	Splits      []expenseSplitData `json:"splits"`
}

type settlementData struct {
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

type commentData struct {
	ID        uuid.UUID `json:"id"`
	GroupID   uuid.UUID `json:"group_id"`
	ExpenseID uuid.UUID `json:"expense_id"`
	AuthorID  uuid.UUID `json:"author_id"`
	Body      string    `json:"body"`
	Version   int       `json:"version"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

type activityData struct {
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

func utcTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}

func utcTimePtr(ts pgtype.Timestamptz) *time.Time {
	if !ts.Valid {
		return nil
	}
	t := ts.Time.UTC()
	return &t
}

func dateString(d pgtype.Date) string {
	if !d.Valid {
		return ""
	}
	return d.Time.Format("2006-01-02")
}

func dataMap(v any) (map[string]any, error) {
	encoded, err := json.Marshal(v)
	if err != nil {
		return nil, fmt.Errorf("sync: marshal change data: %w", err)
	}
	var out map[string]any
	if err := json.Unmarshal(encoded, &out); err != nil {
		return nil, fmt.Errorf("sync: decode change data: %w", err)
	}
	return out, nil
}

func stubData(version int) map[string]any {
	return map[string]any{"deleted": true, "version": float64(version)}
}

func buildChange(ctx context.Context, q *store.Queries, src store.ListVisibleChangesRow) (Change, error) {
	version := int(src.EntityVersion)
	if src.EntityType == "activity" {
		version = 1
	}
	change := Change{
		Seq:     src.Seq,
		Type:    src.EntityType,
		ID:      src.EntityID,
		GroupID: src.GroupID,
		Op:      src.Op,
		Version: version,
	}
	if src.Op == "delete" {
		change.Data = stubData(version)
		return change, nil
	}

	switch src.EntityType {
	case "profile":
		loaded, err := q.GetProfile(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load profile %s: %w", src.EntityID, err)
		}
		data, err := dataMap(publicProfileData{
			ID:          loaded.ID,
			DisplayName: loaded.DisplayName,
			AvatarColor: int(loaded.AvatarColor),
			Locale:      loaded.Locale,
			Version:     int(loaded.Version),
			CreatedAt:   utcTime(loaded.CreatedAt),
			UpdatedAt:   utcTime(loaded.UpdatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "group":
		loaded, err := q.GetGroup(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load group %s: %w", src.EntityID, err)
		}
		if loaded.DeletedAt.Valid {
			change.Data = stubData(version)
			return change, nil
		}
		data, err := dataMap(groupData{
			ID:            loaded.ID,
			Name:          loaded.Name,
			Currency:      loaded.Currency,
			Icon:          loaded.Icon,
			Color:         int(loaded.Color),
			SimplifyDebts: loaded.SimplifyDebts,
			CreatedBy:     loaded.CreatedBy,
			Version:       int(loaded.Version),
			CreatedAt:     utcTime(loaded.CreatedAt),
			UpdatedAt:     utcTime(loaded.UpdatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "group_member":
		loaded, err := q.GetGroupMembership(ctx, store.GetGroupMembershipParams{
			GroupID: src.GroupID,
			UserID:  src.EntityID,
		})
		if err != nil {
			return Change{}, fmt.Errorf("sync: load group member %s/%s: %w", src.GroupID, src.EntityID, err)
		}
		if loaded.LeftAt.Valid {
			change.Data = stubData(version)
			return change, nil
		}
		data, err := dataMap(groupMemberData{
			GroupID:   loaded.GroupID,
			UserID:    loaded.UserID,
			Role:      loaded.Role,
			Muted:     loaded.Muted,
			JoinedAt:  utcTime(loaded.JoinedAt),
			LeftAt:    utcTimePtr(loaded.LeftAt),
			Version:   int(loaded.Version),
			UpdatedAt: utcTime(loaded.UpdatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "expense":
		loaded, err := q.GetExpenseWithChildren(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load expense %s: %w", src.EntityID, err)
		}
		if loaded.DeletedAt.Valid {
			change.Data = stubData(version)
			return change, nil
		}
		payers := []expensePayerData{}
		if len(loaded.Payers) > 0 {
			if err := json.Unmarshal(loaded.Payers, &payers); err != nil {
				return Change{}, fmt.Errorf("sync: decode expense payers: %w", err)
			}
			if payers == nil {
				payers = []expensePayerData{}
			}
		}
		splits := []expenseSplitData{}
		if len(loaded.Splits) > 0 {
			if err := json.Unmarshal(loaded.Splits, &splits); err != nil {
				return Change{}, fmt.Errorf("sync: decode expense splits: %w", err)
			}
			if splits == nil {
				splits = []expenseSplitData{}
			}
		}
		data, err := dataMap(expenseData{
			ID:          loaded.ID,
			GroupID:     loaded.GroupID,
			Description: loaded.Description,
			AmountMinor: loaded.AmountMinor,
			Currency:    loaded.Currency,
			Category:    loaded.Category,
			ExpenseDate: dateString(loaded.ExpenseDate),
			Notes:       loaded.Notes,
			SplitMode:   loaded.SplitMode,
			CreatedBy:   loaded.CreatedBy,
			Version:     int(loaded.Version),
			CreatedAt:   utcTime(loaded.CreatedAt),
			UpdatedAt:   utcTime(loaded.UpdatedAt),
			Payers:      payers,
			Splits:      splits,
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "settlement":
		loaded, err := q.GetSettlement(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load settlement %s: %w", src.EntityID, err)
		}
		if loaded.DeletedAt.Valid {
			change.Data = stubData(version)
			return change, nil
		}
		data, err := dataMap(settlementData{
			ID:             loaded.ID,
			GroupID:        loaded.GroupID,
			FromUserID:     loaded.FromUserID,
			ToUserID:       loaded.ToUserID,
			AmountMinor:    loaded.AmountMinor,
			Currency:       loaded.Currency,
			SettlementDate: dateString(loaded.SettlementDate),
			Note:           loaded.Note,
			CreatedBy:      loaded.CreatedBy,
			Version:        int(loaded.Version),
			CreatedAt:      utcTime(loaded.CreatedAt),
			UpdatedAt:      utcTime(loaded.UpdatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "comment":
		loaded, err := q.GetComment(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load comment %s: %w", src.EntityID, err)
		}
		if loaded.DeletedAt.Valid {
			change.Data = stubData(version)
			return change, nil
		}
		data, err := dataMap(commentData{
			ID:        loaded.ID,
			GroupID:   loaded.GroupID,
			ExpenseID: loaded.ExpenseID,
			AuthorID:  loaded.AuthorID,
			Body:      loaded.Body,
			Version:   int(loaded.Version),
			CreatedAt: utcTime(loaded.CreatedAt),
			UpdatedAt: utcTime(loaded.UpdatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	case "activity":
		loaded, err := q.GetActivity(ctx, src.EntityID)
		if err != nil {
			return Change{}, fmt.Errorf("sync: load activity %s: %w", src.EntityID, err)
		}
		payload := json.RawMessage(loaded.Payload)
		if len(payload) == 0 || string(payload) == "null" {
			payload = json.RawMessage("{}")
		}
		data, err := dataMap(activityData{
			ID:           loaded.ID,
			GroupID:      loaded.GroupID,
			Type:         loaded.Type,
			ActorID:      loaded.ActorID,
			ExpenseID:    loaded.ExpenseID,
			SettlementID: loaded.SettlementID,
			CommentID:    loaded.CommentID,
			Payload:      payload,
			CreatedAt:    utcTime(loaded.CreatedAt),
		})
		if err != nil {
			return Change{}, err
		}
		change.Data = data
	default:
		return Change{}, fmt.Errorf("sync: unsupported change entity type %q", src.EntityType)
	}
	return change, nil
}
