package accounts

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/auth"
	"github.com/adhupraba/teilo/server/internal/idempotency"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

func requireNoError(t *testing.T, err error, what string) {
	t.Helper()
	if err != nil {
		t.Fatalf("%s: %v", what, err)
	}
}

func withAccountsTx[T any](t *testing.T, ctx context.Context, pool *pgxpool.Pool, fn func(ctx context.Context, q *store.Queries) (T, error)) (T, error) {
	t.Helper()
	var out T
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		out, err = fn(ctx, q)
		return err
	})
	return out, err
}

func defaultPrefs() NotificationPrefs {
	return NotificationPrefs{
		ExpenseAdded:       true,
		ExpenseUpdated:     true,
		ExpenseDeleted:     true,
		SettlementRecorded: true,
		CommentAdded:       true,
		MemberJoined:       true,
	}
}

func assertPrefs(t *testing.T, got, want NotificationPrefs) {
	t.Helper()
	if got != want {
		t.Fatalf("notification prefs = %+v, want %+v", got, want)
	}
}

func assertUTCTimestamp(t *testing.T, ts time.Time, name string) {
	t.Helper()
	if ts.IsZero() {
		t.Fatalf("%s is zero", name)
	}
	if ts.Location() != time.UTC {
		t.Fatalf("%s location = %v, want UTC", name, ts.Location())
	}
}

func insertProfileFixture(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, name string) {
	t.Helper()
	_, err := pool.Exec(context.Background(), `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`, id, email, name)
	requireNoError(t, err, "insert profile fixture")
}

func insertGroupFixture(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID) {
	t.Helper()
	_, err := pool.Exec(context.Background(), `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`, id, owner)
	requireNoError(t, err, "insert group fixture")
}

func insertMembershipFixture(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	var err error
	if left {
		_, err = pool.Exec(context.Background(), `INSERT INTO group_members (group_id, user_id, role, muted, left_at) VALUES ($1, $2, $3, false, now())`, groupID, userID, role)
	} else {
		_, err = pool.Exec(context.Background(), `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, $3, false)`, groupID, userID, role)
	}
	requireNoError(t, err, "insert membership fixture")
}

func TestEnsureProfileCreatesDeterministicallyAndPreservesUpdates(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	userID := idgen.NewUUIDv7()
	claims := auth.Claims{
		UserID:      userID,
		Email:       "alice@example.com",
		DisplayName: "Alice",
		Locale:      "fr",
	}

	profile, err := EnsureProfile(ctx, q, claims)
	requireNoError(t, err, "EnsureProfile first")
	if profile.ID != userID {
		t.Fatalf("profile id = %s, want %s", profile.ID, userID)
	}
	if profile.Email != "alice@example.com" || profile.DisplayName != "Alice" || profile.Locale != "fr" {
		t.Fatalf("profile claims fields = %+v, want alice/fr", profile)
	}
	if profile.AvatarColor != int(avatarColor(userID)) {
		t.Fatalf("avatar color = %d, want %d", profile.AvatarColor, avatarColor(userID))
	}
	if profile.AvatarColor < 0 || profile.AvatarColor > 4 {
		t.Fatalf("avatar color = %d, want 0..4", profile.AvatarColor)
	}
	if profile.Version != 1 {
		t.Fatalf("version = %d, want 1", profile.Version)
	}
	assertPrefs(t, profile.NotificationPrefs, defaultPrefs())
	assertUTCTimestamp(t, profile.CreatedAt, "created_at")
	assertUTCTimestamp(t, profile.UpdatedAt, "updated_at")
	if profile.DeletedAt != nil {
		t.Fatalf("new profile DeletedAt = %v, want nil", profile.DeletedAt)
	}

	updated, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		prefs := defaultPrefs()
		prefs.CommentAdded = false
		return UpdateProfile(ctx, q, userID, UpdateInput{
			DisplayName:       "Alice Updated",
			AvatarColor:       3,
			Locale:            "de",
			NotificationPrefs: prefs,
			BaseVersion:       1,
		})
	})
	requireNoError(t, err, "UpdateProfile")
	if updated.Version != 2 {
		t.Fatalf("updated version = %d, want 2", updated.Version)
	}

	preserved, err := EnsureProfile(ctx, q, claims)
	requireNoError(t, err, "EnsureProfile second")
	if preserved.DisplayName != "Alice Updated" || preserved.Email != "alice@example.com" || preserved.AvatarColor != 3 || preserved.Locale != "de" || preserved.Version != 2 {
		t.Fatalf("EnsureProfile overwrote existing profile: %+v", preserved)
	}
	prefs := defaultPrefs()
	prefs.CommentAdded = false
	assertPrefs(t, preserved.NotificationPrefs, prefs)

	// A second ensure for a different user uses the deterministic colour
	// formula and defaults locale when the claim is empty.
	otherID := idgen.NewUUIDv7()
	other, err := EnsureProfile(ctx, q, auth.Claims{UserID: otherID, Email: "bob@example.com", DisplayName: "", Locale: ""})
	requireNoError(t, err, "EnsureProfile fallback claims")
	if other.AvatarColor != int(avatarColor(otherID)) {
		t.Fatalf("other avatar color = %d, want %d", other.AvatarColor, avatarColor(otherID))
	}
	if other.Locale != "en" {
		t.Fatalf("fallback locale = %q, want en", other.Locale)
	}
	if strings.TrimSpace(other.DisplayName) == "" || utf8.RuneCountInString(other.DisplayName) > 80 {
		t.Fatalf("fallback display name = %q, want non-empty <= 80 runes", other.DisplayName)
	}
}

func TestEnsureProfileRejectsInvalidClaims(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	if _, err := EnsureProfile(ctx, nil, auth.Claims{UserID: idgen.NewUUIDv7()}); err == nil {
		t.Fatal("EnsureProfile(nil queries) error = nil, want error")
	}
	if _, err := EnsureProfile(ctx, q, auth.Claims{}); err == nil {
		t.Fatal("EnsureProfile(zero user id) error = nil, want error")
	}
}

func waitForBackendBlockedBy(t *testing.T, pool *pgxpool.Pool, blockerPID int) {
	t.Helper()
	ctx := context.Background()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		var blocked int
		if err := pool.QueryRow(ctx, `
			SELECT count(*)
			FROM pg_stat_activity
			WHERE $1 = ANY(pg_blocking_pids(pid))`, blockerPID).Scan(&blocked); err != nil {
			t.Fatalf("query blocked backend: %v", err)
		}
		if blocked > 0 {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for a backend blocked by pid %d", blockerPID)
}

func TestEnsureProfileConcurrentFirstRequestsDoNotFail(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	claims := auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"}

	// Simulate a competing first request whose INSERT is still uncommitted.
	tx, err := pool.Begin(ctx)
	requireNoError(t, err, "begin competing insert")
	defer func() { _ = tx.Rollback(ctx) }()
	_, err = tx.Exec(ctx,
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'winner@example.com', 'Concurrent Winner', 2, 'fr')`,
		userID)
	requireNoError(t, err, "insert uncommitted profile")
	var blockerPID int
	requireNoError(t, tx.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&blockerPID), "read blocker pid")

	type result struct {
		profile Profile
		err     error
	}
	done := make(chan result, 1)
	go func() {
		profile, ensureErr := EnsureProfile(ctx, store.New(pool), claims)
		done <- result{profile: profile, err: ensureErr}
	}()

	waitForBackendBlockedBy(t, pool, blockerPID)
	requireNoError(t, tx.Commit(ctx), "commit competing insert")

	select {
	case got := <-done:
		requireNoError(t, got.err, "concurrent EnsureProfile")
		if got.profile.ID != userID {
			t.Fatalf("profile id = %s, want %s", got.profile.ID, userID)
		}
		if got.profile.DisplayName != "Concurrent Winner" || got.profile.Email != "winner@example.com" || got.profile.AvatarColor != 2 || got.profile.Locale != "fr" {
			t.Fatalf("concurrent EnsureProfile = %+v, want committed winner profile", got.profile)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for concurrent EnsureProfile")
	}

	var count int
	requireNoError(t, pool.QueryRow(ctx, `SELECT count(*) FROM profiles WHERE id = $1`, userID).Scan(&count), "count profiles")
	if count != 1 {
		t.Fatalf("profile rows = %d, want 1", count)
	}
}

func TestUpdateProfileBumpsVersionAndFansOutToActiveGroups(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	userID := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, q, auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile")

	active1, active2 := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	leftGroup, deletedGroup := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertGroupFixture(t, pool, active1, userID)
	insertGroupFixture(t, pool, active2, userID)
	insertGroupFixture(t, pool, leftGroup, userID)
	insertGroupFixture(t, pool, deletedGroup, userID)
	insertMembershipFixture(t, pool, active1, userID, "owner", false)
	insertMembershipFixture(t, pool, active2, userID, "member", false)
	insertMembershipFixture(t, pool, leftGroup, userID, "member", true)
	insertMembershipFixture(t, pool, deletedGroup, userID, "owner", false)
	if _, err := pool.Exec(ctx, `UPDATE groups SET deleted_at = now() WHERE id = $1`, deletedGroup); err != nil {
		t.Fatalf("soft delete group fixture: %v", err)
	}

	collector := &syncpkg.CommitEvents{}
	txCtx := syncpkg.WithCommitCollector(ctx, collector)
	prefs := defaultPrefs()
	prefs.SettlementRecorded = false
	var updated Profile
	err = store.WithTx(txCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		updated, err = UpdateProfile(txCtx, q, userID, UpdateInput{
			DisplayName:       "Alice Two",
			AvatarColor:       4,
			Locale:            "es",
			NotificationPrefs: prefs,
			BaseVersion:       1,
		})
		return err
	})
	requireNoError(t, err, "UpdateProfile")

	if updated.DisplayName != "Alice Two" || updated.AvatarColor != 4 || updated.Locale != "es" || updated.Version != 2 {
		t.Fatalf("updated profile = %+v", updated)
	}
	if updated.Email != "alice@example.com" {
		t.Fatalf("updated email = %q, want preserved", updated.Email)
	}
	assertPrefs(t, updated.NotificationPrefs, prefs)
	assertUTCTimestamp(t, updated.CreatedAt, "created_at")
	assertUTCTimestamp(t, updated.UpdatedAt, "updated_at")

	events := collector.Events()
	if len(events) != 2 {
		t.Fatalf("fanout events = %d, want 2", len(events))
	}
	seen := map[uuid.UUID]bool{}
	for _, ev := range events {
		seen[ev.GroupID] = true
		var entityType, op string
		var entityID, actorID, groupID uuid.UUID
		var version int
		if err := pool.QueryRow(ctx, `
			SELECT group_id, entity_type, entity_id, op, entity_version, actor_id
			FROM change_log WHERE seq = $1`, ev.Seq).
			Scan(&groupID, &entityType, &entityID, &op, &version, &actorID); err != nil {
			t.Fatalf("query change_log seq %d: %v", ev.Seq, err)
		}
		if groupID != ev.GroupID || entityType != "profile" || entityID != userID || op != "upsert" || version != 2 || actorID != userID {
			t.Fatalf("change_log row = (%s,%s,%s,%s,%d,%s)", groupID, entityType, entityID, op, version, actorID)
		}
	}
	if !seen[active1] || !seen[active2] || len(seen) != 2 {
		t.Fatalf("fanout groups = %v, want only active groups %s and %s", seen, active1, active2)
	}
	var inactiveRows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM change_log WHERE entity_type = 'profile' AND entity_id = $1 AND group_id IN ($2, $3)`, userID, leftGroup, deletedGroup).Scan(&inactiveRows); err != nil {
		t.Fatalf("count inactive change_log: %v", err)
	}
	if inactiveRows != 0 {
		t.Fatalf("inactive group change_log rows = %d, want 0", inactiveRows)
	}
}

func TestUpdateProfileVersionConflictHasGenericMetadataOnly(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	userID := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, q, auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile")

	_, err = withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return UpdateProfile(ctx, q, userID, UpdateInput{
			DisplayName:       "Alice Two",
			AvatarColor:       2,
			Locale:            "en",
			NotificationPrefs: defaultPrefs(),
			BaseVersion:       1,
		})
	})
	requireNoError(t, err, "first UpdateProfile")

	collector := &syncpkg.CommitEvents{}
	txCtx := syncpkg.WithCommitCollector(ctx, collector)
	_, err = withAccountsTx(t, txCtx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return UpdateProfile(ctx, q, userID, UpdateInput{
			DisplayName:       "Secret Conflict Name",
			AvatarColor:       1,
			Locale:            "en",
			NotificationPrefs: defaultPrefs(),
			BaseVersion:       1,
		})
	})
	if err == nil {
		t.Fatal("conflicting UpdateProfile error = nil, want conflict")
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("conflict error = %T %v, want *apperr.Error", err, err)
	}
	if ae.Code != "conflict_version" || ae.Status != 409 {
		t.Fatalf("conflict code/status = %s/%d, want conflict_version/409", ae.Code, ae.Status)
	}
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 2 {
		t.Fatalf("conflict current_version = %v, want 2", ae.CurrentVersion)
	}
	if ae.CurrentDeleted != nil || ae.ActorID != nil || len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict carries unexpected metadata: %+v", ae)
	}
	if strings.Contains(ae.Detail, "Secret Conflict Name") || strings.Contains(ae.Detail, "alice@example.com") || strings.Contains(ae.Error(), "Secret") {
		t.Fatalf("conflict error leaked PII: detail=%q err=%q", ae.Detail, ae.Error())
	}
	if len(collector.Events()) != 0 {
		t.Fatalf("conflict emitted %d commit events, want 0", len(collector.Events()))
	}

	var displayName string
	var version int
	if err := pool.QueryRow(ctx, `SELECT display_name, version FROM profiles WHERE id = $1`, userID).Scan(&displayName, &version); err != nil {
		t.Fatalf("query profile after conflict: %v", err)
	}
	if displayName != "Alice Two" || version != 2 {
		t.Fatalf("profile after conflict = (%q,%d), want unchanged (Alice Two,2)", displayName, version)
	}
}

func TestUpdateProfileValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	userID := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, q, auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile")

	valid := UpdateInput{DisplayName: "Alice", AvatarColor: 0, Locale: "en", NotificationPrefs: defaultPrefs(), BaseVersion: 1}
	cases := []struct {
		name   string
		mutate func(*UpdateInput)
		field  string
	}{
		{"blank display name", func(in *UpdateInput) { in.DisplayName = "  " }, "display_name"},
		{"too long display name", func(in *UpdateInput) { in.DisplayName = strings.Repeat("a", 81) }, "display_name"},
		{"avatar below range", func(in *UpdateInput) { in.AvatarColor = -1 }, "avatar_color"},
		{"avatar above range", func(in *UpdateInput) { in.AvatarColor = 5 }, "avatar_color"},
		{"locale too short", func(in *UpdateInput) { in.Locale = "e" }, "locale"},
		{"locale too long", func(in *UpdateInput) { in.Locale = "abcdefghijklmnopq" }, "locale"},
		{"base version invalid", func(in *UpdateInput) { in.BaseVersion = 0 }, "base_version"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			in := valid
			tc.mutate(&in)
			_, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
				return UpdateProfile(ctx, q, userID, in)
			})
			var ae *apperr.Error
			if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
				t.Fatalf("UpdateProfile error = %v, want 400 validation_error", err)
			}
			if len(ae.FieldErrors) != 1 || ae.FieldErrors[0].Field != tc.field {
				t.Fatalf("field errors = %+v, want field %s", ae.FieldErrors, tc.field)
			}
			if strings.Contains(ae.Detail, in.DisplayName) && strings.TrimSpace(in.DisplayName) != "" {
				t.Fatalf("validation detail leaked display name: %q", ae.Detail)
			}
		})
	}
	if _, err := EnsureProfile(ctx, nil, auth.Claims{UserID: userID}); err == nil {
		t.Fatal("EnsureProfile(nil) error = nil, want error")
	}
}

func TestDeleteAccountAnonymisesFansOutAndSchedulesJob(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, q, auth.Claims{UserID: alice, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")

	active1, active2 := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	leftGroup, deletedGroup := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	for _, g := range []uuid.UUID{active1, active2, leftGroup, deletedGroup} {
		insertGroupFixture(t, pool, g, alice)
	}
	insertMembershipFixture(t, pool, active1, alice, "owner", false)
	insertMembershipFixture(t, pool, active2, alice, "member", false)
	insertMembershipFixture(t, pool, leftGroup, alice, "member", true)
	insertMembershipFixture(t, pool, deletedGroup, alice, "owner", false)
	if _, err := pool.Exec(ctx, `UPDATE groups SET deleted_at = now() WHERE id = $1`, deletedGroup); err != nil {
		t.Fatalf("soft delete group: %v", err)
	}
	insertMembershipFixture(t, pool, active1, bob, "member", false)

	aliceDevice1, aliceDevice2, bobDevice := idgen.NewUUIDv7(), idgen.NewUUIDv7(), idgen.NewUUIDv7()
	for _, d := range []struct {
		id, user uuid.UUID
		token    string
	}{{aliceDevice1, alice, "alice-device-1"}, {aliceDevice2, alice, "alice-device-2"}, {bobDevice, bob, "bob-device"}} {
		if _, err := pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`, d.id, d.user, d.token); err != nil {
			t.Fatalf("insert device: %v", err)
		}
	}

	// Kept rows: memberships, expenses (+payers/splits), settlements, comments, activity.
	expenseID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'Dinner', 1200, 'EUR', 'food_drink', '2026-12-19', 'equal', $3)`, expenseID, active1, alice); err != nil {
		t.Fatalf("insert expense: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 1200)`, expenseID, alice); err != nil {
		t.Fatalf("insert payer: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, 1200)`, expenseID, alice); err != nil {
		t.Fatalf("insert split: %v", err)
	}
	settlementID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, created_by) VALUES ($1, $2, $3, $4, 600, 'EUR', '2026-12-19', $3)`, settlementID, active1, alice, bob); err != nil {
		t.Fatalf("insert settlement: %v", err)
	}
	commentID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO comments (id, group_id, expense_id, author_id, body) VALUES ($1, $2, $3, $4, 'Thanks')`, commentID, active1, expenseID, alice); err != nil {
		t.Fatalf("insert comment: %v", err)
	}
	activityID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO activity (id, group_id, type, actor_id, expense_id, payload) VALUES ($1, $2, 'expense_added', $3, $4, '{}'::jsonb)`, activityID, active1, alice, expenseID); err != nil {
		t.Fatalf("insert activity: %v", err)
	}

	listenCtx, cancelListen := context.WithTimeout(ctx, 10*time.Second)
	defer cancelListen()
	listener, err := pgx.ConnectConfig(listenCtx, pool.Config().ConnConfig.Copy())
	requireNoError(t, err, "connect listener")
	t.Cleanup(func() { _ = listener.Close(context.Background()) })
	_, err = listener.Exec(listenCtx, "LISTEN teilo_jobs")
	requireNoError(t, err, "listen teilo_jobs")

	collector := &syncpkg.CommitEvents{}
	txCtx := syncpkg.WithCommitCollector(ctx, collector)
	var deleted Profile
	err = store.WithTx(txCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		deleted, err = DeleteAccount(txCtx, q, alice)
		return err
	})
	requireNoError(t, err, "DeleteAccount")

	if deleted.ID != alice || deleted.DisplayName != "Deleted user" || deleted.Email != "" || deleted.Version != 2 {
		t.Fatalf("deleted profile result = %+v", deleted)
	}
	assertPrefs(t, deleted.NotificationPrefs, defaultPrefs())

	var displayName, email string
	var deletedAt bool
	var version int
	var prefsRaw []byte
	if err := pool.QueryRow(ctx, `SELECT display_name, email, deleted_at IS NOT NULL, version, notification_prefs FROM profiles WHERE id = $1`, alice).
		Scan(&displayName, &email, &deletedAt, &version, &prefsRaw); err != nil {
		t.Fatalf("query anonymised profile: %v", err)
	}
	if displayName != "Deleted user" || email != "" || !deletedAt || version != 2 {
		t.Fatalf("anonymised row = (%q,%q,deleted=%v,v%d)", displayName, email, deletedAt, version)
	}
	var prefs NotificationPrefs
	if err := json.Unmarshal(prefsRaw, &prefs); err != nil {
		t.Fatalf("decode stored prefs: %v", err)
	}
	assertPrefs(t, prefs, defaultPrefs())

	var aliceDevices, bobDevices int
	if err := pool.QueryRow(ctx, `SELECT count(*) FILTER (WHERE user_id = $1), count(*) FILTER (WHERE user_id = $2) FROM devices`, alice, bob).Scan(&aliceDevices, &bobDevices); err != nil {
		t.Fatalf("count devices: %v", err)
	}
	if aliceDevices != 0 || bobDevices == 0 {
		t.Fatalf("devices after delete = alice:%d bob:%d, want 0/non-zero", aliceDevices, bobDevices)
	}

	events := collector.Events()
	if len(events) != 2 {
		t.Fatalf("delete fanout events = %d, want 2", len(events))
	}
	seenGroups := map[uuid.UUID]bool{}
	for _, ev := range events {
		seenGroups[ev.GroupID] = true
		var entityType, op string
		var entityID, actorID uuid.UUID
		var entityVersion int
		if err := pool.QueryRow(ctx, `SELECT entity_type, entity_id, op, entity_version, actor_id FROM change_log WHERE seq = $1`, ev.Seq).
			Scan(&entityType, &entityID, &op, &entityVersion, &actorID); err != nil {
			t.Fatalf("query delete change_log: %v", err)
		}
		if entityType != "profile" || entityID != alice || op != "upsert" || entityVersion != 2 || actorID != alice {
			t.Fatalf("delete change_log = (%s,%s,%s,%d,%s)", entityType, entityID, op, entityVersion, actorID)
		}
	}
	if !seenGroups[active1] || !seenGroups[active2] || len(seenGroups) != 2 {
		t.Fatalf("delete fanout groups = %v, want active1/active2 only", seenGroups)
	}

	var jobAttempts int
	var jobCompleted, jobLastError bool
	if err := pool.QueryRow(ctx, `SELECT attempts, completed_at IS NOT NULL, last_error IS NOT NULL FROM account_deletion_jobs WHERE user_id = $1`, alice).
		Scan(&jobAttempts, &jobCompleted, &jobLastError); err != nil {
		t.Fatalf("query deletion job: %v", err)
	}
	if jobAttempts != 0 || jobCompleted || jobLastError {
		t.Fatalf("deletion job = attempts:%d completed:%v last_error:%v, want 0/false/false", jobAttempts, jobCompleted, jobLastError)
	}

	// Kept historical data.
	var memberships, expenses, payers, splits, settlements, comments, activities int
	checkCount := func(name, query string, dest *int, args ...any) {
		t.Helper()
		if err := pool.QueryRow(ctx, query, args...).Scan(dest); err != nil {
			t.Fatalf("count %s: %v", name, err)
		}
	}
	checkCount("memberships", `SELECT count(*) FROM group_members WHERE user_id = $1`, &memberships, alice)
	checkCount("expenses", `SELECT count(*) FROM expenses WHERE created_by = $1`, &expenses, alice)
	checkCount("payers", `SELECT count(*) FROM expense_payers WHERE expense_id = $1`, &payers, expenseID)
	checkCount("splits", `SELECT count(*) FROM expense_splits WHERE expense_id = $1`, &splits, expenseID)
	checkCount("settlements", `SELECT count(*) FROM settlements WHERE created_by = $1`, &settlements, alice)
	checkCount("comments", `SELECT count(*) FROM comments WHERE author_id = $1`, &comments, alice)
	checkCount("activities", `SELECT count(*) FROM activity WHERE actor_id = $1`, &activities, alice)
	if memberships != 4 || expenses != 1 || payers != 1 || splits != 1 || settlements != 1 || comments != 1 || activities != 1 {
		t.Fatalf("kept rows = memberships:%d expenses:%d payers:%d splits:%d settlements:%d comments:%d activities:%d", memberships, expenses, payers, splits, settlements, comments, activities)
	}

	waitCtx, cancelWait := context.WithTimeout(ctx, 5*time.Second)
	defer cancelWait()
	foundJobNotify := false
	for !foundJobNotify {
		notification, err := listener.WaitForNotification(waitCtx)
		if err != nil {
			t.Fatalf("wait for teilo_jobs notification: %v", err)
		}
		var payload map[string]any
		if err := json.Unmarshal([]byte(notification.Payload), &payload); err != nil {
			t.Fatalf("decode teilo_jobs payload %q: %v", notification.Payload, err)
		}
		if payload["job"] == "account_deletion" {
			foundJobNotify = true
			if strings.Contains(notification.Payload, "alice@example.com") || strings.Contains(notification.Payload, "Alice") {
				t.Fatalf("teilo_jobs payload leaked PII: %q", notification.Payload)
			}
		}
	}

	// Repeating DeleteAccount after the profile is already anonymised is a
	// no-op: no extra version bump, fanout or job reset.
	beforeVersion := version
	collector2 := &syncpkg.CommitEvents{}
	again, err := withAccountsTx(t, syncpkg.WithCommitCollector(ctx, collector2), pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return DeleteAccount(ctx, q, alice)
	})
	requireNoError(t, err, "DeleteAccount already deleted")
	if again.Version != beforeVersion || len(collector2.Events()) != 0 {
		t.Fatalf("second delete mutated profile: %+v events=%d", again, len(collector2.Events()))
	}

	// EnsureProfile must not resurrect an anonymised profile.
	preserved, err := EnsureProfile(ctx, store.New(pool), auth.Claims{UserID: alice, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile after delete")
	if preserved.DisplayName != "Deleted user" || preserved.Email != "" || preserved.Version != beforeVersion {
		t.Fatalf("EnsureProfile resurrected deleted profile: %+v", preserved)
	}
	if preserved.DeletedAt == nil || preserved.DeletedAt.Location() != time.UTC {
		t.Fatalf("EnsureProfile deleted profile DeletedAt = %v, want UTC timestamp", preserved.DeletedAt)
	}
}

func TestDeleteAccountConcurrentWithExpiredKeyProfileUpdateNoDeadlock(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, store.New(pool), auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile")

	expiredKey := idgen.NewUUIDv7().String()
	_, err = pool.Exec(ctx, `
		INSERT INTO idempotency_keys (user_id, key, method, path, status, body, expires_at)
		VALUES ($1, $2, 'PATCH', '/v1/me', 200, '{"display_name":"Old"}'::jsonb, now() - interval '1 hour')`,
		userID, expiredKey)
	requireNoError(t, err, "seed expired idempotency row")

	// Mutation A: expired-key PATCH /v1/me acquires its idempotency row first
	// and has not yet locked the profile row.
	txA, err := pool.Begin(ctx)
	requireNoError(t, err, "begin patch tx")
	defer func() { _ = txA.Rollback(context.Background()) }()
	qA := store.New(txA)
	stored, err := idempotency.Begin(ctx, qA, idempotency.BeginParams{
		UserID: userID, Key: expiredKey, Method: "PATCH", RouteTemplate: "/v1/me",
	})
	requireNoError(t, err, "idempotency.Begin")
	if stored != nil {
		t.Fatalf("expired idempotency key replayed stored response: %+v", stored)
	}
	var pidA int
	requireNoError(t, txA.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&pidA), "read patch tx pid")

	// Mutation B: DELETE /v1/me starts concurrently.
	errBCh := make(chan error, 1)
	go func() {
		errBCh <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := DeleteAccount(ctx, q, userID)
			return err
		})
	}()
	waitForBackendBlockedBy(t, pool, pidA)

	// Mutation A now tries to lock the profile row.
	_, updateErr := UpdateProfile(ctx, qA, userID, UpdateInput{
		DisplayName: "Alice Updated", AvatarColor: 1, Locale: "en",
		NotificationPrefs: defaultNotificationPrefs(), BaseVersion: 1,
	})
	var finishErr error
	if updateErr == nil {
		_, finishErr = idempotency.Finish(ctx, qA, idempotency.FinishParams{
			UserID: userID, Key: expiredKey, Status: 200, Body: []byte(`{"display_name":"Alice Updated"}`),
		})
		if finishErr == nil {
			finishErr = txA.Commit(ctx)
		} else {
			_ = txA.Rollback(context.Background())
		}
	} else {
		_ = txA.Rollback(context.Background())
	}

	var errB error
	select {
	case errB = <-errBCh:
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for concurrent DeleteAccount")
	}
	if updateErr != nil {
		t.Fatalf("concurrent expired-key profile update error = %v", updateErr)
	}
	if finishErr != nil {
		t.Fatalf("concurrent expired-key finish/commit error = %v", finishErr)
	}
	if errB != nil {
		t.Fatalf("concurrent DeleteAccount error = %v", errB)
	}

	var displayName string
	var deletedAt bool
	requireNoError(t, pool.QueryRow(ctx, `SELECT display_name, deleted_at IS NOT NULL FROM profiles WHERE id = $1`, userID).Scan(&displayName, &deletedAt), "query final profile")
	if displayName != "Deleted user" || !deletedAt {
		t.Fatalf("final profile = (%q, deleted=%v), want anonymised deleted profile", displayName, deletedAt)
	}
}

func TestDeleteAccountKeepsEarliestJobAndResetsAttempts(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	userID := idgen.NewUUIDv7()
	_, err := EnsureProfile(ctx, q, auth.Claims{UserID: userID, Email: "alice@example.com", DisplayName: "Alice", Locale: "en"})
	requireNoError(t, err, "EnsureProfile")
	if _, err := pool.Exec(ctx, `
		INSERT INTO account_deletion_jobs (user_id, requested_at, attempts, last_error, completed_at)
		VALUES ($1, now() - interval '2 days', 4, 'previous_failure', now())`, userID); err != nil {
		t.Fatalf("seed deletion job: %v", err)
	}
	_, err = withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return DeleteAccount(ctx, q, userID)
	})
	requireNoError(t, err, "DeleteAccount")

	var oldRequested bool
	var attempts int
	var lastError, completed bool
	if err := pool.QueryRow(ctx, `
		SELECT requested_at < now() - interval '1 day', attempts, last_error IS NOT NULL, completed_at IS NOT NULL
		FROM account_deletion_jobs WHERE user_id = $1`, userID).
		Scan(&oldRequested, &attempts, &lastError, &completed); err != nil {
		t.Fatalf("query reset deletion job: %v", err)
	}
	if !oldRequested || attempts != 0 || lastError || completed {
		t.Fatalf("reset deletion job = oldRequested:%v attempts:%d lastError:%v completed:%v, want true/0/false/false", oldRequested, attempts, lastError, completed)
	}
}

func TestPutDeviceUpsertsReassignsAndEnforcesUniqueToken(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")

	deviceID := idgen.NewUUIDv7()
	created, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Device, error) {
		return PutDevice(ctx, q, alice, deviceID, "ios", "push-token-a")
	})
	requireNoError(t, err, "PutDevice create")
	if created.ID != deviceID || created.UserID != alice || created.Platform != "ios" || created.PushToken != "push-token-a" {
		t.Fatalf("created device = %+v", created)
	}
	assertUTCTimestamp(t, created.CreatedAt, "device created_at")
	assertUTCTimestamp(t, created.UpdatedAt, "device updated_at")

	time.Sleep(10 * time.Millisecond)
	updated, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Device, error) {
		return PutDevice(ctx, q, alice, deviceID, "android", "push-token-b")
	})
	requireNoError(t, err, "PutDevice update")
	if updated.Platform != "android" || updated.PushToken != "push-token-b" || updated.UserID != alice {
		t.Fatalf("updated device = %+v", updated)
	}
	if !updated.CreatedAt.Equal(created.CreatedAt) {
		t.Fatalf("created_at changed: %v -> %v", created.CreatedAt, updated.CreatedAt)
	}
	if !updated.UpdatedAt.After(created.UpdatedAt) {
		t.Fatalf("updated_at = %v, want after %v", updated.UpdatedAt, created.UpdatedAt)
	}

	reassigned, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Device, error) {
		return PutDevice(ctx, q, bob, deviceID, "android", "push-token-b")
	})
	requireNoError(t, err, "PutDevice reassign")
	if reassigned.UserID != bob {
		t.Fatalf("reassigned user = %s, want bob %s", reassigned.UserID, bob)
	}
	var rows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, deviceID).Scan(&rows); err != nil {
		t.Fatalf("count device rows: %v", err)
	}
	if rows != 1 {
		t.Fatalf("device rows = %d, want 1", rows)
	}

	// Another device owns a token; registering that token on deviceID deletes
	// the other row first so the token exists only once.
	otherDevice := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', 'shared-token')`, otherDevice, alice); err != nil {
		t.Fatalf("insert colliding device: %v", err)
	}
	collided, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Device, error) {
		return PutDevice(ctx, q, alice, deviceID, "ios", "shared-token")
	})
	requireNoError(t, err, "PutDevice token collision")
	if collided.PushToken != "shared-token" || collided.UserID != alice {
		t.Fatalf("collided device = %+v", collided)
	}
	var otherCount, tokenCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, otherDevice).Scan(&otherCount); err != nil {
		t.Fatalf("count other device: %v", err)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE push_token = 'shared-token'`).Scan(&tokenCount); err != nil {
		t.Fatalf("count push token: %v", err)
	}
	if otherCount != 0 || tokenCount != 1 {
		t.Fatalf("collision cleanup = other:%d token:%d, want 0/1", otherCount, tokenCount)
	}

	var changeRows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM change_log`).Scan(&changeRows); err != nil {
		t.Fatalf("count change_log: %v", err)
	}
	if changeRows != 0 {
		t.Fatalf("device upserts wrote %d change_log rows, want 0", changeRows)
	}
}

func TestPutDeviceConcurrentSamePushTokenSucceedsAndLeavesOneOwner(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice, bob := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	const token = "shared-concurrent-push-token"
	deviceA, deviceB := idgen.NewUUIDv7(), idgen.NewUUIDv7()

	paused := make(chan struct{})
	release := make(chan struct{})
	var pauseOnce, releaseOnce sync.Once
	releaseFn := func() { releaseOnce.Do(func() { close(release) }) }
	defer releaseFn()
	ctxA := withDeviceReassignPauseHook(ctx, func(context.Context) {
		pauseOnce.Do(func() {
			close(paused)
			<-release
		})
	})

	errA := make(chan error, 1)
	go func() {
		errA <- store.WithTx(ctxA, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := PutDevice(ctxA, q, alice, deviceA, "ios", token)
			return err
		})
	}()
	select {
	case <-paused:
	case <-time.After(5 * time.Second):
		t.Fatal("first PutDevice did not reach token reassign pause")
	}

	errB := make(chan error, 1)
	go func() {
		errB <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := PutDevice(ctx, q, bob, deviceB, "ios", token)
			return err
		})
	}()

	var errBResult error
	bFinished := false
	select {
	case errBResult = <-errB:
		bFinished = true
	case <-time.After(300 * time.Millisecond):
	}
	releaseFn()
	if err := <-errA; err != nil {
		t.Fatalf("first PutDevice error = %v", err)
	}
	if !bFinished {
		errBResult = <-errB
	}
	if errBResult != nil {
		t.Fatalf("second PutDevice error = %v", errBResult)
	}

	var tokenRows, tokenOwnerRows int
	requireNoError(t, pool.QueryRow(ctx, `SELECT count(*) FILTER (WHERE push_token = $1), count(*) FILTER (WHERE push_token = $1 AND user_id = $2) FROM devices`, token, bob).Scan(&tokenRows, &tokenOwnerRows), "count devices for token")
	if tokenRows != 1 || tokenOwnerRows != 1 {
		t.Fatalf("device rows for token = total:%d bob:%d, want exactly one owned by last writer bob", tokenRows, tokenOwnerRows)
	}
	var totalDevices int
	requireNoError(t, pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE push_token = $1`, token).Scan(&totalDevices), "count exact token")
	if totalDevices != 1 {
		t.Fatalf("devices owning token = %d, want 1", totalDevices)
	}
}

func TestPutDeviceConcurrentCrossTokenSwapNoDeadlock(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	const token1 = "swap-token-1"
	const token2 = "swap-token-2"
	device1, device2 := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	// device1 initially owns token2; device2 initially owns token1.
	_, err := pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`, device1, alice, token2)
	requireNoError(t, err, "insert device1")
	_, err = pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', $3)`, device2, alice, token1)
	requireNoError(t, err, "insert device2")

	txA, err := pool.Begin(ctx)
	requireNoError(t, err, "begin tx A")
	defer func() { _ = txA.Rollback(context.Background()) }()
	var pidA int
	requireNoError(t, txA.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&pidA), "read tx A pid")

	paused := make(chan struct{})
	release := make(chan struct{})
	var pauseOnce, releaseOnce sync.Once
	releaseFn := func() { releaseOnce.Do(func() { close(release) }) }
	defer releaseFn()
	ctxA := withDeviceReassignPauseHook(ctx, func(context.Context) {
		pauseOnce.Do(func() {
			close(paused)
			<-release
		})
	})

	errA := make(chan error, 1)
	go func() {
		_, putErr := PutDevice(ctxA, store.New(txA), alice, device1, "ios", token1)
		if putErr == nil {
			putErr = txA.Commit(ctx)
		} else {
			_ = txA.Rollback(context.Background())
		}
		errA <- putErr
	}()
	select {
	case <-paused:
	case <-time.After(5 * time.Second):
		t.Fatal("tx A did not reach token reassign pause")
	}

	errB := make(chan error, 1)
	go func() {
		errB <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, putErr := PutDevice(ctx, q, alice, device2, "ios", token2)
			return putErr
		})
	}()
	waitForBackendBlockedBy(t, pool, pidA)

	releaseFn()
	var gotA, gotB error
	select {
	case gotA = <-errA:
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for tx A")
	}
	select {
	case gotB = <-errB:
	case <-time.After(5 * time.Second):
		t.Fatal("timed out waiting for tx B")
	}
	if gotA != nil {
		t.Fatalf("PutDevice tx A error = %v", gotA)
	}
	if gotB != nil {
		t.Fatalf("PutDevice tx B error = %v", gotB)
	}

	var token1Owners, token2Owners int
	requireNoError(t, pool.QueryRow(ctx, `
		SELECT count(*) FILTER (WHERE push_token = $1 AND id = $2),
		       count(*) FILTER (WHERE push_token = $3 AND id = $4)
		FROM devices`, token1, device1, token2, device2).Scan(&token1Owners, &token2Owners), "check swapped owners")
	if token1Owners != 1 || token2Owners != 1 {
		t.Fatalf("swapped device owners = token1/device1:%d token2/device2:%d, want 1/1", token1Owners, token2Owners)
	}
	var totalForTokens int
	requireNoError(t, pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE push_token IN ($1, $2)`, token1, token2).Scan(&totalForTokens), "count token rows")
	if totalForTokens != 2 {
		t.Fatalf("device rows for swapped tokens = %d, want exactly 2", totalForTokens)
	}
}

func TestDeleteDeviceOwnershipAndAbsentNoOp(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	aliceDevice, bobDevice := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	for _, d := range []struct {
		id, user uuid.UUID
		token    string
	}{{aliceDevice, alice, "alice-token"}, {bobDevice, bob, "bob-token"}} {
		if _, err := pool.Exec(ctx, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'android', $3)`, d.id, d.user, d.token); err != nil {
			t.Fatalf("insert device: %v", err)
		}
	}

	// Deleting another user's device is a no-op and leaves the row intact.
	_, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (struct{}, error) {
		return struct{}{}, DeleteDevice(ctx, q, alice, bobDevice)
	})
	requireNoError(t, err, "DeleteDevice other user")
	var bobRows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, bobDevice).Scan(&bobRows); err != nil {
		t.Fatalf("count bob device: %v", err)
	}
	if bobRows != 1 {
		t.Fatalf("bob device rows = %d, want 1", bobRows)
	}

	for _, id := range []uuid.UUID{aliceDevice, aliceDevice} {
		_, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (struct{}, error) {
			return struct{}{}, DeleteDevice(ctx, q, alice, id)
		})
		requireNoError(t, err, "DeleteDevice own/absent")
	}
	var aliceRows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices WHERE id = $1`, aliceDevice).Scan(&aliceRows); err != nil {
		t.Fatalf("count alice device: %v", err)
	}
	if aliceRows != 0 {
		t.Fatalf("alice device rows = %d, want 0", aliceRows)
	}
}

func TestPutDeviceValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, userID, "alice@example.com", "Alice")
	cases := []struct {
		name     string
		id       uuid.UUID
		platform string
		token    string
		field    string
	}{
		{"nil id", uuid.Nil, "ios", "token", "installation_id"},
		{"invalid platform", idgen.NewUUIDv7(), "windows", "token-secret-value", "platform"},
		{"empty token", idgen.NewUUIDv7(), "ios", "", "push_token"},
		{"too long token", idgen.NewUUIDv7(), "ios", strings.Repeat("t", 4097), "push_token"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Device, error) {
				return PutDevice(ctx, q, userID, tc.id, tc.platform, tc.token)
			})
			var ae *apperr.Error
			if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
				t.Fatalf("PutDevice error = %v, want 400 validation_error", err)
			}
			if len(ae.FieldErrors) != 1 || ae.FieldErrors[0].Field != tc.field {
				t.Fatalf("field errors = %+v, want field %s", ae.FieldErrors, tc.field)
			}
			if strings.Contains(ae.Detail, "token-secret-value") || strings.Contains(ae.Detail, "windows") {
				t.Fatalf("validation detail leaked request value: %q", ae.Detail)
			}
		})
	}
	var rows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM devices`).Scan(&rows); err != nil {
		t.Fatalf("count devices: %v", err)
	}
	if rows != 0 {
		t.Fatalf("invalid PutDevice created %d rows, want 0", rows)
	}
}

func TestMissingProfileReturnsNotFound(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	q := store.New(pool)
	missing := idgen.NewUUIDv7()

	if _, err := GetProfile(ctx, q, missing); err == nil {
		t.Fatal("GetProfile missing error = nil, want 404")
	} else {
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "not_found" || ae.Status != 404 {
			t.Fatalf("GetProfile missing error = %v, want not_found 404", err)
		}
	}
	if _, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return UpdateProfile(ctx, q, missing, UpdateInput{
			DisplayName:       "Nobody",
			AvatarColor:       0,
			Locale:            "en",
			NotificationPrefs: defaultPrefs(),
			BaseVersion:       1,
		})
	}); err == nil {
		t.Fatal("UpdateProfile missing error = nil, want 404")
	} else {
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "not_found" || ae.Status != 404 {
			t.Fatalf("UpdateProfile missing error = %v, want not_found 404", err)
		}
	}
	if _, err := withAccountsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Profile, error) {
		return DeleteAccount(ctx, q, missing)
	}); err == nil {
		t.Fatal("DeleteAccount missing error = nil, want 404")
	} else {
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "not_found" || ae.Status != 404 {
			t.Fatalf("DeleteAccount missing error = %v, want not_found 404", err)
		}
	}
}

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
