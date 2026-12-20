// Package accounts owns the authenticated user's profile, settings, devices
// and account deletion scheduling.
package accounts

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"hash/fnv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

// NotificationPrefs mirrors the NotificationPrefs wire schema. All
// preferences default to true when a profile is created.
type NotificationPrefs struct {
	ExpenseAdded       bool `json:"expense_added"`
	ExpenseUpdated     bool `json:"expense_updated"`
	ExpenseDeleted     bool `json:"expense_deleted"`
	SettlementRecorded bool `json:"settlement_recorded"`
	CommentAdded       bool `json:"comment_added"`
	MemberJoined       bool `json:"member_joined"`
}

// Profile is the caller's own profile (self only; includes email and
// notification preferences).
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
	// DeletedAt is set once the account is anonymised. It is never emitted on
	// the wire; auth middleware uses it to reject deleted accounts.
	DeletedAt *time.Time `json:"-"`
}

// PublicProfile is the safe co-member shape shared with other users; it never
// includes email or notification preferences.
type PublicProfile struct {
	ID          uuid.UUID `json:"id"`
	DisplayName string    `json:"display_name"`
	AvatarColor int       `json:"avatar_color"`
	Locale      string    `json:"locale"`
	Version     int       `json:"version"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

// Public returns the co-member-safe projection of a profile.
func (p Profile) Public() PublicProfile {
	return PublicProfile{
		ID:          p.ID,
		DisplayName: p.DisplayName,
		AvatarColor: p.AvatarColor,
		Locale:      p.Locale,
		Version:     p.Version,
		CreatedAt:   p.CreatedAt,
		UpdatedAt:   p.UpdatedAt,
	}
}

// Device is a registered push-notification installation.
type Device struct {
	ID        uuid.UUID `json:"id"`
	UserID    uuid.UUID `json:"user_id"`
	Platform  string    `json:"platform"`
	PushToken string    `json:"push_token"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

// UpdateInput is the full-replacement profile update request.
type UpdateInput struct {
	DisplayName       string
	AvatarColor       int
	Locale            string
	NotificationPrefs NotificationPrefs
	BaseVersion       int
}

func defaultNotificationPrefs() NotificationPrefs {
	return NotificationPrefs{
		ExpenseAdded:       true,
		ExpenseUpdated:     true,
		ExpenseDeleted:     true,
		SettlementRecorded: true,
		CommentAdded:       true,
		MemberJoined:       true,
	}
}

// avatarColor deterministically derives the default avatar colour from the
// user's UUID using FNV-1a 32-bit modulo 5.
func avatarColor(userID uuid.UUID) uint8 {
	h := fnv.New32a()
	_, _ = h.Write(userID[:])
	return uint8(h.Sum32() % 5)
}

func decodeNotificationPrefs(raw []byte) (NotificationPrefs, error) {
	if len(raw) == 0 {
		return defaultNotificationPrefs(), nil
	}
	var prefs NotificationPrefs
	if err := json.Unmarshal(raw, &prefs); err != nil {
		return NotificationPrefs{}, fmt.Errorf("accounts: decode notification prefs: %w", err)
	}
	return prefs, nil
}

func utcTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}

func deletedAtFromStore(ts pgtype.Timestamptz) *time.Time {
	if !ts.Valid {
		return nil
	}
	deletedAt := ts.Time.UTC()
	return &deletedAt
}

func profileFromStore(row store.Profile) (Profile, error) {
	prefs, err := decodeNotificationPrefs(row.NotificationPrefs)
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
		DeletedAt:         deletedAtFromStore(row.DeletedAt),
	}, nil
}

func profileFromInsertRow(row store.InsertProfileOnConflictRow) (Profile, error) {
	prefs, err := decodeNotificationPrefs(row.NotificationPrefs)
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
		DeletedAt:         deletedAtFromStore(row.DeletedAt),
	}, nil
}

func deviceFromStore(row store.Device) Device {
	return Device{
		ID:        row.ID,
		UserID:    row.UserID,
		Platform:  row.Platform,
		PushToken: row.PushToken,
		CreatedAt: utcTime(row.CreatedAt),
		UpdatedAt: utcTime(row.UpdatedAt),
	}
}

func safeDisplayName(claims auth.Claims) string {
	name := strings.TrimSpace(claims.DisplayName)
	if name == "" {
		email := strings.TrimSpace(claims.Email)
		if at := strings.IndexByte(email, '@'); at > 0 {
			name = strings.TrimSpace(email[:at])
		}
	}
	if name == "" {
		name = "Teilo user"
	}
	if runes := []rune(name); len(runes) > 80 {
		name = string(runes[:80])
	}
	return name
}

func safeLocale(locale string) string {
	locale = strings.TrimSpace(locale)
	if n := utf8.RuneCountInString(locale); n < 2 || n > 16 {
		return "en"
	}
	return locale
}

// EnsureProfile creates the profile on first sight from verified identity
// claims and returns the existing row unchanged thereafter (including when the
// account has been anonymised/deleted). It is called by auth middleware before
// a request handler runs.
func EnsureProfile(ctx context.Context, q *store.Queries, claims auth.Claims) (Profile, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Profile{}, fmt.Errorf("accounts: nil queries")
	}
	if claims.UserID == uuid.Nil {
		return Profile{}, fmt.Errorf("accounts: user id is required")
	}
	prefs, err := json.Marshal(defaultNotificationPrefs())
	if err != nil {
		return Profile{}, fmt.Errorf("accounts: marshal default notification prefs: %w", err)
	}
	row, err := q.InsertProfileOnConflict(ctx, store.InsertProfileOnConflictParams{
		ID:                claims.UserID,
		Email:             strings.TrimSpace(claims.Email),
		DisplayName:       safeDisplayName(claims),
		AvatarColor:       int16(avatarColor(claims.UserID)),
		Locale:            safeLocale(claims.Locale),
		NotificationPrefs: prefs,
	})
	if err != nil {
		// Under concurrent first requests, INSERT ... ON CONFLICT DO NOTHING
		// can wait for the winner and then miss it in the same statement
		// snapshot, returning no rows. Re-read the committed profile.
		if errors.Is(err, pgx.ErrNoRows) {
			existing, getErr := q.GetProfile(ctx, claims.UserID)
			if getErr != nil {
				return Profile{}, fmt.Errorf("accounts: load concurrent profile: %w", getErr)
			}
			return profileFromStore(existing)
		}
		return Profile{}, fmt.Errorf("accounts: ensure profile: %w", err)
	}
	return profileFromInsertRow(row)
}

// GetProfile loads the caller's own profile.
func GetProfile(ctx context.Context, q *store.Queries, userID uuid.UUID) (Profile, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Profile{}, fmt.Errorf("accounts: nil queries")
	}
	if userID == uuid.Nil {
		return Profile{}, apperr.Validation("A user id is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	row, err := q.GetProfile(ctx, userID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Profile{}, apperr.NotFound("")
		}
		return Profile{}, fmt.Errorf("accounts: get profile: %w", err)
	}
	if row.DeletedAt.Valid {
		return Profile{}, apperr.NotFound("")
	}
	return profileFromStore(row)
}

func validateUpdateInput(in UpdateInput) error {
	var fields []apperr.FieldError
	displayRunes := utf8.RuneCountInString(in.DisplayName)
	if strings.TrimSpace(in.DisplayName) == "" {
		fields = append(fields, apperr.FieldError{Field: "display_name", Message: "must not be blank"})
	} else if displayRunes < 1 || displayRunes > 80 {
		fields = append(fields, apperr.FieldError{Field: "display_name", Message: "must be between 1 and 80 characters"})
	}
	if in.AvatarColor < 0 || in.AvatarColor > 4 {
		fields = append(fields, apperr.FieldError{Field: "avatar_color", Message: "must be between 0 and 4"})
	}
	localeRunes := utf8.RuneCountInString(in.Locale)
	if strings.TrimSpace(in.Locale) == "" {
		fields = append(fields, apperr.FieldError{Field: "locale", Message: "must not be blank"})
	} else if localeRunes < 2 || localeRunes > 16 {
		fields = append(fields, apperr.FieldError{Field: "locale", Message: "must be between 2 and 16 characters"})
	}
	if in.BaseVersion < 1 {
		fields = append(fields, apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if len(fields) > 0 {
		return apperr.Validation("The profile update is invalid.", fields...)
	}
	return nil
}

func appendProfileFanout(ctx context.Context, q *store.Queries, userID uuid.UUID, version int) error {
	groupIDs, err := q.ListActiveGroupIDsForUser(ctx, userID)
	if err != nil {
		return fmt.Errorf("accounts: list active groups for profile fanout: %w", err)
	}
	for _, groupID := range groupIDs {
		if _, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
			GroupID:       groupID,
			EntityType:    "profile",
			EntityID:      userID,
			Op:            "upsert",
			EntityVersion: version,
			ActorID:       userID,
		}); err != nil {
			return fmt.Errorf("accounts: append profile change: %w", err)
		}
	}
	return nil
}

// UpdateProfile performs a full-replacement update of the caller's own profile
// with optimistic version checking and fan-out to every active group the user
// belongs to.
func UpdateProfile(ctx context.Context, q *store.Queries, userID uuid.UUID, in UpdateInput) (Profile, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Profile{}, fmt.Errorf("accounts: nil queries")
	}
	if userID == uuid.Nil {
		return Profile{}, apperr.Validation("A user id is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	if err := validateUpdateInput(in); err != nil {
		return Profile{}, err
	}
	existing, err := q.GetProfileForUpdate(ctx, userID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Profile{}, apperr.NotFound("")
		}
		return Profile{}, fmt.Errorf("accounts: lock profile: %w", err)
	}
	if existing.DeletedAt.Valid {
		return Profile{}, apperr.NotFound("")
	}
	if int(existing.Version) != in.BaseVersion {
		return Profile{}, apperr.ConflictVersion(int(existing.Version), nil, nil)
	}
	prefsJSON, err := json.Marshal(in.NotificationPrefs)
	if err != nil {
		return Profile{}, fmt.Errorf("accounts: marshal notification prefs: %w", err)
	}
	updated, err := q.UpdateProfile(ctx, store.UpdateProfileParams{
		DisplayName:       in.DisplayName,
		AvatarColor:       int16(in.AvatarColor), // #nosec G115 -- Update validates AvatarColor to 0..4.
		Locale:            in.Locale,
		NotificationPrefs: prefsJSON,
		ID:                userID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Profile{}, apperr.NotFound("")
		}
		return Profile{}, fmt.Errorf("accounts: update profile: %w", err)
	}
	profile, err := profileFromStore(updated)
	if err != nil {
		return Profile{}, err
	}
	if err := appendProfileFanout(ctx, q, userID, profile.Version); err != nil {
		return Profile{}, err
	}
	return profile, nil
}

// DeleteAccount purges non-delete idempotency responses, anonymises the
// profile, removes the user's devices, fans out profile changes to active
// groups, queues the delayed identity deletion job and wakes the jobs worker,
// all inside the caller's transaction. The idempotency-row purge runs before
// profile/device locks to preserve the idempotency-row -> domain-row lock order
// used by every mutation. Membership and ledger history rows are retained.
func DeleteAccount(ctx context.Context, q *store.Queries, userID uuid.UUID) (Profile, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Profile{}, fmt.Errorf("accounts: nil queries")
	}
	if userID == uuid.Nil {
		return Profile{}, apperr.Validation("A user id is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	if err := q.DeleteSensitiveIdempotencyKeysForUser(ctx, userID); err != nil {
		return Profile{}, fmt.Errorf("accounts: delete idempotency responses: %w", err)
	}
	row, err := q.AnonymiseProfile(ctx, userID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			existing, getErr := q.GetProfile(ctx, userID)
			if getErr != nil {
				if errors.Is(getErr, pgx.ErrNoRows) {
					return Profile{}, apperr.NotFound("")
				}
				return Profile{}, fmt.Errorf("accounts: get already deleted profile: %w", getErr)
			}
			return profileFromStore(existing)
		}
		return Profile{}, fmt.Errorf("accounts: anonymise profile: %w", err)
	}
	profile, err := profileFromStore(row)
	if err != nil {
		return Profile{}, err
	}
	if err := q.DeleteDevicesForUser(ctx, userID); err != nil {
		return Profile{}, fmt.Errorf("accounts: delete devices: %w", err)
	}
	if err := appendProfileFanout(ctx, q, userID, profile.Version); err != nil {
		return Profile{}, err
	}
	if _, err := q.InsertAccountDeletionJob(ctx, userID); err != nil {
		return Profile{}, fmt.Errorf("accounts: insert deletion job: %w", err)
	}
	if err := q.NotifyTeiloJobs(ctx, `{"job":"account_deletion"}`); err != nil {
		return Profile{}, fmt.Errorf("accounts: notify teilo_jobs: %w", err)
	}
	return profile, nil
}

type deviceReassignPauseHookKey struct{}

func withDeviceReassignPauseHook(ctx context.Context, hook func(context.Context)) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	if hook == nil {
		return ctx
	}
	return context.WithValue(ctx, deviceReassignPauseHookKey{}, hook)
}

func runDeviceReassignPauseHook(ctx context.Context) {
	if ctx == nil {
		return
	}
	if hook, ok := ctx.Value(deviceReassignPauseHookKey{}).(func(context.Context)); ok && hook != nil {
		hook(ctx)
	}
}

// PutDevice upserts a push installation keyed by installation id. Reassigning
// an existing installation moves it to the caller, and a push token already
// owned by another device row is deleted first so a token is registered once.
// Devices are not synced and write no change_log rows.
func PutDevice(ctx context.Context, q *store.Queries, userID, deviceID uuid.UUID, platform, pushToken string) (Device, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Device{}, fmt.Errorf("accounts: nil queries")
	}
	if userID == uuid.Nil {
		return Device{}, apperr.Validation("A user id is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	var fields []apperr.FieldError
	if deviceID == uuid.Nil {
		fields = append(fields, apperr.FieldError{Field: "installation_id", Message: "required"})
	}
	if platform != "android" && platform != "ios" {
		fields = append(fields, apperr.FieldError{Field: "platform", Message: "must be android or ios"})
	}
	switch tokenLen := utf8.RuneCountInString(pushToken); {
	case tokenLen == 0:
		fields = append(fields, apperr.FieldError{Field: "push_token", Message: "required"})
	case tokenLen > 4096:
		fields = append(fields, apperr.FieldError{Field: "push_token", Message: "must be at most 4096 characters"})
	}
	if len(fields) > 0 {
		return Device{}, apperr.Validation("The device registration is invalid.", fields...)
	}
	if err := q.AcquireDeviceReassignLock(ctx); err != nil {
		return Device{}, fmt.Errorf("accounts: lock device reassignment: %w", err)
	}
	if err := q.DeleteDeviceByPushToken(ctx, store.DeleteDeviceByPushTokenParams{
		PushToken: pushToken,
		ID:        deviceID,
	}); err != nil {
		return Device{}, fmt.Errorf("accounts: clear duplicate push token: %w", err)
	}
	runDeviceReassignPauseHook(ctx)
	row, err := q.UpsertDevice(ctx, store.UpsertDeviceParams{
		ID:        deviceID,
		UserID:    userID,
		Platform:  platform,
		PushToken: pushToken,
	})
	if err != nil {
		return Device{}, fmt.Errorf("accounts: upsert device: %w", err)
	}
	return deviceFromStore(row), nil
}

// DeleteDevice removes an installation owned by the caller. An absent or
// foreign device is a no-op.
func DeleteDevice(ctx context.Context, q *store.Queries, userID, deviceID uuid.UUID) error {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return fmt.Errorf("accounts: nil queries")
	}
	if userID == uuid.Nil {
		return apperr.Validation("A user id is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	if deviceID == uuid.Nil {
		return apperr.Validation("A device installation id is required.", apperr.FieldError{Field: "installation_id", Message: "required"})
	}
	if err := q.DeleteDevice(ctx, store.DeleteDeviceParams{ID: deviceID, UserID: userID}); err != nil {
		return fmt.Errorf("accounts: delete device: %w", err)
	}
	return nil
}
