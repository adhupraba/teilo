package notifications

import (
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"github.com/adhupraba/teilo/server/internal/money"
	"github.com/google/uuid"
)

var errInvalidPayload = errors.New("notifications: invalid payload")

// outboxPayload mirrors every notification_outbox.payload schema from the
// shared conventions. Unused fields stay zero for each type.
type outboxPayload struct {
	ExpenseID          uuid.UUID `json:"expense_id"`
	SettlementID       uuid.UUID `json:"settlement_id"`
	CommentID          uuid.UUID `json:"comment_id"`
	GroupID            uuid.UUID `json:"group_id"`
	UserID             uuid.UUID `json:"user_id"`
	FromUserID         uuid.UUID `json:"from_user_id"`
	ToUserID           uuid.UUID `json:"to_user_id"`
	Description        string    `json:"description"`
	ExpenseDescription string    `json:"expense_description"`
	AmountMinor        int64     `json:"amount_minor"`
	Currency           string    `json:"currency"`
	SplitMode          string    `json:"split_mode"`
	Seq                int64     `json:"seq"`
}

func parseOutboxPayload(raw []byte) (outboxPayload, error) {
	if len(raw) == 0 {
		return outboxPayload{}, errInvalidPayload
	}
	var payload outboxPayload
	if err := json.Unmarshal(raw, &payload); err != nil {
		return outboxPayload{}, errInvalidPayload
	}
	if payload.GroupID == uuid.Nil {
		return outboxPayload{}, errInvalidPayload
	}
	return payload, nil
}

// BuildMessage renders the notification title, body and FCM data map for one
// outbox payload. locale is accepted for future localisation; English is the
// only supported language at launch. actorID is included in the data map when
// non-nil so foreground banners can resolve the actor avatar and title without
// relying on visible text. Errors never include payload values.
func BuildMessage(typ string, payload []byte, actorID uuid.UUID, actorName, groupName, locale string) (Message, error) {
	parsed, err := parseOutboxPayload(payload)
	if err != nil {
		return Message{}, err
	}
	_ = locale // English only at launch; recipient locale stays in the signature.

	actor := strings.TrimSpace(actorName)
	if actor == "" || actor == "Deleted user" {
		actor = "Someone"
	}

	data := map[string]string{
		"type":     typ,
		"group_id": parsed.GroupID.String(),
		"seq":      strconv.FormatInt(parsed.Seq, 10),
	}
	if actorID != uuid.Nil {
		data["actor_id"] = actorID.String()
	}

	var body string
	switch typ {
	case "expense_added":
		if parsed.ExpenseID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		data["expense_id"] = parsed.ExpenseID.String()
		body = fmt.Sprintf("%s added %s · %s", actor, parsed.Description, money.Format(parsed.AmountMinor, parsed.Currency))
	case "expense_updated":
		if parsed.ExpenseID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		data["expense_id"] = parsed.ExpenseID.String()
		body = fmt.Sprintf("%s updated %s", actor, parsed.Description)
	case "expense_deleted":
		if parsed.ExpenseID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		data["expense_id"] = parsed.ExpenseID.String()
		body = fmt.Sprintf("%s deleted %s", actor, parsed.Description)
	case "settlement_recorded":
		if parsed.SettlementID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		data["settlement_id"] = parsed.SettlementID.String()
		body = fmt.Sprintf("%s recorded a payment · %s", actor, money.Format(parsed.AmountMinor, parsed.Currency))
	case "comment_added":
		if parsed.CommentID == uuid.Nil || parsed.ExpenseID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		data["comment_id"] = parsed.CommentID.String()
		data["expense_id"] = parsed.ExpenseID.String()
		body = fmt.Sprintf("%s commented on %s", actor, parsed.ExpenseDescription)
	case "member_joined":
		if parsed.UserID == uuid.Nil {
			return Message{}, errInvalidPayload
		}
		body = fmt.Sprintf("%s joined the group", actor)
	default:
		return Message{}, errInvalidPayload
	}

	return Message{Title: groupName, Body: body, Data: data}, nil
}
