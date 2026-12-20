package notifications

import (
	"context"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
)

// recipient is one device eligible for a notification at send time, resolved
// from active membership, mute, active profile, per-type preference and devices.
type recipient struct {
	DeviceID  uuid.UUID
	UserID    uuid.UUID
	PushToken string
	Locale    string
}

// resolveRecipients runs the single recipient SQL query for an outbox row:
// active (left_at IS NULL) group members excluding actor, not muted, active
// profiles (deleted_at IS NULL), whose notification_prefs[type] is true, joined
// to their registered devices.
func resolveRecipients(ctx context.Context, q *store.Queries, groupID uuid.UUID, typ string, actorID uuid.UUID) ([]recipient, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	rows, err := q.ListOutboxRecipientDevices(ctx, store.ListOutboxRecipientDevicesParams{
		GroupID: groupID,
		ActorID: actorID,
		Type:    typ,
	})
	if err != nil {
		return nil, err
	}
	recipients := make([]recipient, 0, len(rows))
	for _, row := range rows {
		recipients = append(recipients, recipient{
			DeviceID:  row.DeviceID,
			UserID:    row.UserID,
			PushToken: row.PushToken,
			Locale:    row.Locale,
		})
	}
	return recipients, nil
}
