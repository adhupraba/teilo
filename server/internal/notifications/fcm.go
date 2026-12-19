package notifications

import (
	"context"
	"errors"
	"fmt"
	"strings"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/messaging"
	"github.com/adhupraba/teilo/server/internal/config"
	"google.golang.org/api/option"
)

const (
	androidChannelID    = "teilo_default"
	androidHighPriority = "high"
	apnsDefaultSound    = "default"
	apnsThreadIDDataKey = "group_id"
)

// fcmClient is the narrow surface of *messaging.Client used by fcmSender so
// Send mapping can be unit tested without network access.
type fcmClient interface {
	Send(ctx context.Context, msg *messaging.Message) (string, error)
}

// fcmSender implements PushSender with Firebase Cloud Messaging HTTP v1.
type fcmSender struct {
	client         fcmClient
	isUnregistered func(error) bool
}

// NewFCMSender constructs the FCM-backed PushSender using
// cfg.FCMCredentialsFile. When no credentials file is configured push is
// disabled and (nil, nil) is returned, so callers can pass the sender straight
// to NewWorker and the worker records last_error='push_disabled'.
func NewFCMSender(ctx context.Context, cfg config.Config) (PushSender, error) {
	if strings.TrimSpace(cfg.FCMCredentialsFile) == "" {
		return nil, nil
	}
	if ctx == nil {
		ctx = context.Background()
	}
	app, err := firebase.NewApp(ctx, nil, option.WithAuthCredentialsFile(option.ServiceAccount, cfg.FCMCredentialsFile))
	if err != nil {
		return nil, fmt.Errorf("notifications: initialize firebase app: %w", err)
	}
	client, err := app.Messaging(ctx)
	if err != nil {
		return nil, fmt.Errorf("notifications: initialize firebase messaging: %w", err)
	}
	return &fcmSender{client: client, isUnregistered: defaultFCMUnregistered}, nil
}

// Send delivers msg to one device token. Unregistered or invalid tokens are
// reported as PushResult{Unregistered:true} with a nil error so the worker can
// delete the device row and continue. Every other failure is transient for the
// outbox retry policy.
func (s *fcmSender) Send(ctx context.Context, token string, msg Message) (PushResult, error) {
	if s == nil || s.client == nil {
		return PushResult{}, errors.New("notifications: fcm client is not configured")
	}
	if ctx == nil {
		ctx = context.Background()
	}
	if _, err := s.client.Send(ctx, buildFCMMessage(token, msg)); err != nil {
		check := s.isUnregistered
		if check == nil {
			check = defaultFCMUnregistered
		}
		if check(err) {
			return PushResult{Unregistered: true}, nil
		}
		return PushResult{}, err
	}
	return PushResult{}, nil
}

func defaultFCMUnregistered(err error) bool {
	return messaging.IsUnregistered(err) || messaging.IsInvalidArgument(err)
}

// buildFCMMessage converts the platform-neutral Message into the FCM message
// structure: visible notification, routing data, Android high-priority
// channel teilo_default, and APNs default sound with thread-id = group id.
func buildFCMMessage(token string, msg Message) *messaging.Message {
	data := make(map[string]string, len(msg.Data))
	for key, value := range msg.Data {
		data[key] = value
	}
	return &messaging.Message{
		Fid: token,
		Notification: &messaging.Notification{
			Title: msg.Title,
			Body:  msg.Body,
		},
		Data: data,
		Android: &messaging.AndroidConfig{
			Priority: androidHighPriority,
			Notification: &messaging.AndroidNotification{
				ChannelID: androidChannelID,
			},
		},
		APNS: &messaging.APNSConfig{
			Payload: &messaging.APNSPayload{
				Aps: &messaging.Aps{
					Sound:    apnsDefaultSound,
					ThreadID: msg.Data[apnsThreadIDDataKey],
				},
			},
		},
	}
}
