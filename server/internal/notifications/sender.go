package notifications

import "context"

// Message is the platform-neutral push payload built from a notification
// outbox row. Title and Body are the visible notification text; Data carries
// only routing identifiers and the change-log seq (never entity payloads).
type Message struct {
	Title string
	Body  string
	Data  map[string]string
}

// PushResult reports a send outcome that is not an error but changes the
// stored device state (an unregistered or invalid push token).
type PushResult struct {
	Unregistered bool
}

// PushSender is the delivery boundary for push notifications. FCM implements
// it today; tests use a recording fake and another provider can be added later.
type PushSender interface {
	Send(ctx context.Context, token string, msg Message) (PushResult, error)
}
