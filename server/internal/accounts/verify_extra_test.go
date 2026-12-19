package accounts

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func assertAccountValidation(t *testing.T, err error, field string) {
	t.Helper()
	var ae *apperr.Error
	if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
		t.Fatalf("error = %v, want validation_error 400", err)
	}
	if field != "" && (len(ae.FieldErrors) == 0 || ae.FieldErrors[0].Field != field) {
		t.Fatalf("field errors = %+v, want %s", ae.FieldErrors, field)
	}
}

func TestAccountsNilQueriesAndValidationEdges(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	deviceID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")

	if got := (Profile{ID: userID, Email: "alice@example.com"}).Public(); got.ID != userID || got.DisplayName != "" {
		t.Fatalf("Public() = %+v", got)
	}
	if prefs, err := decodeNotificationPrefs(nil); err != nil || prefs != defaultNotificationPrefs() {
		t.Fatalf("decodeNotificationPrefs(nil) = %+v, %v", prefs, err)
	}
	if _, err := decodeNotificationPrefs([]byte("{invalid")); err == nil {
		t.Fatal("decodeNotificationPrefs(invalid) error = nil")
	}
	if _, err := profileFromStore(store.Profile{NotificationPrefs: []byte("{invalid")}); err == nil {
		t.Fatal("profileFromStore(invalid prefs) error = nil")
	}
	if _, err := profileFromInsertRow(store.InsertProfileOnConflictRow{NotificationPrefs: []byte("{invalid")}); err == nil {
		t.Fatal("profileFromInsertRow(invalid prefs) error = nil")
	}
	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v, want zero", got)
	}

	if got := safeDisplayName(auth.Claims{}); got != "Teilo user" {
		t.Fatalf("safeDisplayName(empty) = %q, want Teilo user", got)
	}
	if got := safeDisplayName(auth.Claims{DisplayName: strings.Repeat("a", 100)}); len([]rune(got)) != 80 {
		t.Fatalf("safeDisplayName(long) length = %d, want 80", len([]rune(got)))
	}
	if got := safeDisplayName(auth.Claims{Email: "alice@example.com"}); got != "alice" {
		t.Fatalf("safeDisplayName(email) = %q, want alice", got)
	}

	if _, err := EnsureProfile(nilCtx, nil, auth.Claims{UserID: userID}); err == nil {
		t.Fatal("EnsureProfile(nil queries) error = nil")
	}
	if _, err := EnsureProfile(ctx, store.New(nil), auth.Claims{}); err == nil {
		t.Fatal("EnsureProfile(nil user id) error = nil")
	}
	if _, err := GetProfile(nilCtx, nil, userID); err == nil {
		t.Fatal("GetProfile(nil queries) error = nil")
	}
	_, err := GetProfile(ctx, store.New(nil), uuid.Nil)
	assertAccountValidation(t, err, "user_id")

	validUpdate := UpdateInput{DisplayName: "Alice", AvatarColor: 0, Locale: "en", NotificationPrefs: defaultPrefs(), BaseVersion: 1}
	if _, err := UpdateProfile(nilCtx, nil, userID, validUpdate); err == nil {
		t.Fatal("UpdateProfile(nil queries) error = nil")
	}
	_, err = UpdateProfile(ctx, store.New(nil), uuid.Nil, validUpdate)
	assertAccountValidation(t, err, "user_id")
	blankLocale := validUpdate
	blankLocale.Locale = "  "
	_, err = UpdateProfile(ctx, store.New(nil), userID, blankLocale)
	assertAccountValidation(t, err, "locale")

	if _, err := DeleteAccount(nilCtx, nil, userID); err == nil {
		t.Fatal("DeleteAccount(nil queries) error = nil")
	}
	_, err = DeleteAccount(ctx, store.New(nil), uuid.Nil)
	assertAccountValidation(t, err, "user_id")

	if _, err := PutDevice(nilCtx, nil, userID, deviceID, "ios", "token"); err == nil {
		t.Fatal("PutDevice(nil queries) error = nil")
	}
	_, err = PutDevice(ctx, store.New(nil), uuid.Nil, deviceID, "ios", "token")
	assertAccountValidation(t, err, "user_id")
	if err := DeleteDevice(nilCtx, nil, userID, deviceID); err == nil {
		t.Fatal("DeleteDevice(nil queries) error = nil")
	}
	err = DeleteDevice(ctx, store.New(nil), uuid.Nil, deviceID)
	assertAccountValidation(t, err, "user_id")
	err = DeleteDevice(ctx, store.New(nil), userID, uuid.Nil)
	assertAccountValidation(t, err, "installation_id")
}
