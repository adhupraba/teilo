package store_test

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/adhupraba/teilo/server/migrations"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pressly/goose/v3"
)

type fixture struct {
	profile1 uuid.UUID
	profile2 uuid.UUID
	device   uuid.UUID
	group    uuid.UUID
	invite   uuid.UUID
	expense1 uuid.UUID
	expense2 uuid.UUID
	settle   uuid.UUID
	comment  uuid.UUID
	activity uuid.UUID
}

func ctxWithTimeout(t *testing.T) context.Context {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	t.Cleanup(cancel)
	return ctx
}

func mustExec(t *testing.T, pool *pgxpool.Pool, query string, args ...any) {
	t.Helper()
	if _, err := pool.Exec(ctxWithTimeout(t), query, args...); err != nil {
		t.Fatalf("exec %q: %v", query, err)
	}
}

func seedFixture(t *testing.T, pool *pgxpool.Pool) fixture {
	t.Helper()
	f := fixture{
		profile1: uuid.New(),
		profile2: uuid.New(),
		device:   uuid.New(),
		group:    uuid.New(),
		invite:   uuid.New(),
		expense1: uuid.New(),
		expense2: uuid.New(),
		settle:   uuid.New(),
		comment:  uuid.New(),
		activity: uuid.New(),
	}
	mustExec(t, pool, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'alice@example.com', 'Alice', 0, 'en')`, f.profile1)
	mustExec(t, pool, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'bob@example.com', 'Bob', 1, 'en')`, f.profile2)
	mustExec(t, pool, `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'ios', 'push-token-1')`, f.device, f.profile1)
	mustExec(t, pool, `INSERT INTO groups (id, name, currency, icon, color, created_by) VALUES ($1, 'Trip', 'USD', 'plane', 0, $2)`, f.group, f.profile1)
	mustExec(t, pool, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`, f.group, f.profile1)
	mustExec(t, pool, `INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses) VALUES ($1, $2, $3, $4, now() + interval '7 days', 10)`, f.invite, f.group, []byte{1, 2, 3, 4}, f.profile1)
	mustExec(t, pool, `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, notes, split_mode, created_by) VALUES ($1, $2, 'Dinner', 1000, 'USD', 'food_drink', '2026-12-19', NULL, 'equal', $3)`, f.expense1, f.group, f.profile1)
	mustExec(t, pool, `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, notes, split_mode, created_by) VALUES ($1, $2, 'Lunch', 2000, 'USD', 'food_drink', '2026-12-19', NULL, 'equal', $3)`, f.expense2, f.group, f.profile1)
	mustExec(t, pool, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 1000)`, f.expense1, f.profile1)
	mustExec(t, pool, `INSERT INTO expense_splits (expense_id, user_id, amount_minor, input_value) VALUES ($1, $2, 1000, NULL)`, f.expense1, f.profile1)
	mustExec(t, pool, `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by) VALUES ($1, $2, $3, $4, 500, 'USD', '2026-12-19', NULL, $3)`, f.settle, f.group, f.profile1, f.profile2)
	mustExec(t, pool, `INSERT INTO comments (id, group_id, expense_id, author_id, body) VALUES ($1, $2, $3, $4, 'Thanks')`, f.comment, f.group, f.expense1, f.profile1)
	mustExec(t, pool, `INSERT INTO activity (id, group_id, type, actor_id, expense_id, payload) VALUES ($1, $2, 'expense_added', $3, $4, '{}'::jsonb)`, f.activity, f.group, f.profile1, f.expense1)
	mustExec(t, pool, `INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id) VALUES ($1, 'expense', $2, 'upsert', 1, $3)`, f.group, f.expense1, f.profile1)
	mustExec(t, pool, `INSERT INTO idempotency_keys (user_id, key, method, path, status, body, expires_at) VALUES ($1, 'key-1', 'POST', '/v1/groups', 201, '{}'::jsonb, now() + interval '24 hours')`, f.profile1)
	mustExec(t, pool, `INSERT INTO notification_outbox (type, group_id, actor_id, payload) VALUES ('expense_added', $1, $2, '{}'::jsonb)`, f.group, f.profile1)
	mustExec(t, pool, `INSERT INTO account_deletion_jobs (user_id) VALUES ($1)`, f.profile2)
	return f
}

func TestSchemaTablesExist(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)

	rows, err := pool.Query(ctx, `SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema()`)
	if err != nil {
		t.Fatalf("query tables: %v", err)
	}
	defer rows.Close()
	got := make(map[string]bool)
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			t.Fatalf("scan table name: %v", err)
		}
		got[name] = true
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("iterate tables: %v", err)
	}

	want := []string{
		"profiles", "devices", "groups", "group_members", "group_invites",
		"expenses", "expense_payers", "expense_splits", "settlements",
		"comments", "activity", "change_log", "sync_meta", "idempotency_keys",
		"account_deletion_jobs", "notification_outbox", "goose_db_version",
	}
	for _, table := range want {
		if !got[table] {
			t.Errorf("table %q not found in schema; got %v", table, got)
		}
	}

	var id bool
	var prunedBefore int64
	if err := pool.QueryRow(ctx, `SELECT id, pruned_before_seq FROM sync_meta`).Scan(&id, &prunedBefore); err != nil {
		t.Fatalf("query sync_meta singleton: %v", err)
	}
	if !id || prunedBefore != 0 {
		t.Fatalf("sync_meta = (id=%v, pruned_before_seq=%d), want (true, 0)", id, prunedBefore)
	}
}

func TestRequiredIndexes(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)

	want := map[string]string{
		"expenses_group_expense_date_idx":             "(group_id, expense_date desc)",
		"change_log_group_seq_idx":                    "(group_id, seq)",
		"change_log_seq_idx":                          "(seq)",
		"notification_outbox_processed_available_idx": "(processed_at, available_at)",
		"account_deletion_jobs_due_idx":               "(available_at) where (completed_at is null)",
	}
	for indexName, fragment := range want {
		var def string
		err := pool.QueryRow(ctx, `SELECT indexdef FROM pg_indexes WHERE schemaname = current_schema() AND indexname = $1`, indexName).Scan(&def)
		if err != nil {
			t.Errorf("index %q missing: %v", indexName, err)
			continue
		}
		if !strings.Contains(strings.ToLower(def), fragment) {
			t.Errorf("index %q definition %q does not contain %q", indexName, def, fragment)
		}
	}
}

func TestSchemaAcceptsValidFixtureAndSpecialValues(t *testing.T) {
	pool := testdb.NewPool(t)
	f := seedFixture(t, pool)
	ctx := ctxWithTimeout(t)

	// Boundary expense amount and the special anonymised display name.
	mustExec(t, pool, `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, notes, split_mode, created_by) VALUES ($1, $2, $3, 999999999999, 'USD', 'other', '2026-12-19', $4, 'exact', $5)`, uuid.New(), f.group, strings.Repeat("d", 200), strings.Repeat("n", 2000), f.profile1)
	mustExec(t, pool, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, '', 'Deleted user', 0, 'en')`, uuid.New())
	mustExec(t, pool, `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by) VALUES ($1, $2, $3, $4, 1, 'USD', '2026-12-19', $5, $3)`, uuid.New(), f.group, f.profile2, f.profile1, strings.Repeat("s", 200))
	mustExec(t, pool, `INSERT INTO comments (id, group_id, expense_id, author_id, body) VALUES ($1, $2, $3, $4, $5)`, uuid.New(), f.group, f.expense1, f.profile1, strings.Repeat("c", 2000))

	var count int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM profiles WHERE display_name = 'Deleted user'`).Scan(&count); err != nil {
		t.Fatalf("count deleted profile: %v", err)
	}
	if count != 1 {
		t.Fatalf("deleted profile count = %d, want 1", count)
	}
}

func TestConstraintViolations(t *testing.T) {
	pool := testdb.NewPool(t)
	f := seedFixture(t, pool)

	cases := []struct {
		name string
		sql  string
		args []any
		code string
	}{
		{
			name: "expense_amount_zero",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'x', 0, 'USD', 'general', '2026-12-19', 'equal', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "expense_amount_negative",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'x', -1, 'USD', 'general', '2026-12-19', 'equal', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "expense_amount_over_max",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'x', 1000000000000, 'USD', 'general', '2026-12-19', 'equal', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "payer_amount_zero",
			sql:  `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 0)`,
			args: []any{f.expense2, f.profile1},
			code: "23514",
		},
		{
			name: "split_amount_negative",
			sql:  `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, -1)`,
			args: []any{f.expense2, f.profile1},
			code: "23514",
		},
		{
			name: "split_input_value_negative",
			sql:  `INSERT INTO expense_splits (expense_id, user_id, amount_minor, input_value) VALUES ($1, $2, 0, -1)`,
			args: []any{f.expense2, f.profile1},
			code: "23514",
		},
		{
			name: "settlement_from_equals_to",
			sql:  `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, created_by) VALUES ($1, $2, $3, $3, 100, 'USD', '2026-12-19', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "settlement_amount_zero",
			sql:  `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, created_by) VALUES ($1, $2, $3, $4, 0, 'USD', '2026-12-19', $3)`,
			args: []any{uuid.New(), f.group, f.profile1, f.profile2},
			code: "23514",
		},
		{
			name: "bad_expense_category",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'x', 100, 'USD', 'rent', '2026-12-19', 'equal', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "bad_split_mode",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, 'x', 100, 'USD', 'general', '2026-12-19', 'even', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "bad_activity_type",
			sql:  `INSERT INTO activity (id, group_id, type, actor_id, payload) VALUES ($1, $2, 'group_deleted', $3, '{}'::jsonb)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "bad_member_role",
			sql:  `INSERT INTO group_members (group_id, user_id, role) VALUES ($1, $2, 'admin')`,
			args: []any{f.group, f.profile2},
			code: "23514",
		},
		{
			name: "bad_device_platform",
			sql:  `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'web', 'push-token-2')`,
			args: []any{uuid.New(), f.profile1},
			code: "23514",
		},
		{
			name: "bad_change_log_entity_type",
			sql:  `INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id) VALUES ($1, 'device', $2, 'upsert', 1, $3)`,
			args: []any{f.group, f.expense1, f.profile1},
			code: "23514",
		},
		{
			name: "bad_change_log_op",
			sql:  `INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id) VALUES ($1, 'expense', $2, 'update', 1, $3)`,
			args: []any{f.group, f.expense1, f.profile1},
			code: "23514",
		},
		{
			name: "duplicate_device_push_token",
			sql:  `INSERT INTO devices (id, user_id, platform, push_token) VALUES ($1, $2, 'android', 'push-token-1')`,
			args: []any{uuid.New(), f.profile1},
			code: "23505",
		},
		{
			name: "duplicate_invite_token_hash",
			sql:  `INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses) VALUES ($1, $2, $3, $4, now() + interval '1 day', 1)`,
			args: []any{uuid.New(), f.group, []byte{1, 2, 3, 4}, f.profile1},
			code: "23505",
		},
		{
			name: "duplicate_idempotency_key",
			sql:  `INSERT INTO idempotency_keys (user_id, key, method, path, expires_at) VALUES ($1, 'key-1', 'POST', '/v1/groups', now() + interval '1 day')`,
			args: []any{f.profile1},
			code: "23505",
		},
		{
			name: "profile_display_name_empty",
			sql:  `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'c@example.com', '', 0, 'en')`,
			args: []any{uuid.New()},
			code: "23514",
		},
		{
			name: "profile_display_name_too_long",
			sql:  `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'c@example.com', $2, 0, 'en')`,
			args: []any{uuid.New(), strings.Repeat("a", 81)},
			code: "23514",
		},
		{
			name: "group_name_empty",
			sql:  `INSERT INTO groups (id, name, currency, icon, color, created_by) VALUES ($1, '', 'USD', '', 0, $2)`,
			args: []any{uuid.New(), f.profile1},
			code: "23514",
		},
		{
			name: "group_name_too_long",
			sql:  `INSERT INTO groups (id, name, currency, icon, color, created_by) VALUES ($1, $2, 'USD', '', 0, $3)`,
			args: []any{uuid.New(), strings.Repeat("g", 81), f.profile1},
			code: "23514",
		},
		{
			name: "expense_description_empty",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, '', 100, 'USD', 'general', '2026-12-19', 'equal', $3)`,
			args: []any{uuid.New(), f.group, f.profile1},
			code: "23514",
		},
		{
			name: "expense_description_too_long",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by) VALUES ($1, $2, $3, 100, 'USD', 'general', '2026-12-19', 'equal', $4)`,
			args: []any{uuid.New(), f.group, strings.Repeat("d", 201), f.profile1},
			code: "23514",
		},
		{
			name: "expense_notes_too_long",
			sql:  `INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, notes, split_mode, created_by) VALUES ($1, $2, 'x', 100, 'USD', 'general', '2026-12-19', $3, 'equal', $4)`,
			args: []any{uuid.New(), f.group, strings.Repeat("n", 2001), f.profile1},
			code: "23514",
		},
		{
			name: "comment_body_empty",
			sql:  `INSERT INTO comments (id, group_id, expense_id, author_id, body) VALUES ($1, $2, $3, $4, '')`,
			args: []any{uuid.New(), f.group, f.expense1, f.profile1},
			code: "23514",
		},
		{
			name: "comment_body_too_long",
			sql:  `INSERT INTO comments (id, group_id, expense_id, author_id, body) VALUES ($1, $2, $3, $4, $5)`,
			args: []any{uuid.New(), f.group, f.expense1, f.profile1, strings.Repeat("c", 2001)},
			code: "23514",
		},
		{
			name: "settlement_note_too_long",
			sql:  `INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by) VALUES ($1, $2, $3, $4, 100, 'USD', '2026-12-19', $5, $3)`,
			args: []any{uuid.New(), f.group, f.profile1, f.profile2, strings.Repeat("s", 201)},
			code: "23514",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := pool.Exec(ctxWithTimeout(t), tc.sql, tc.args...)
			if err == nil {
				t.Fatalf("statement succeeded, want SQLSTATE %s", tc.code)
			}
			var pgErr *pgconn.PgError
			if !errors.As(err, &pgErr) {
				t.Fatalf("error %v is not *pgconn.PgError", err)
			}
			if pgErr.Code != tc.code {
				t.Fatalf("SQLSTATE = %s (%s), want %s", pgErr.Code, pgErr.Message, tc.code)
			}
		})
	}
}

func TestBaselineQueriesSmoke(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)
	q := store.New(pool)

	check := func(err error, what string) {
		t.Helper()
		if err != nil {
			t.Fatalf("%s: %v", what, err)
		}
	}
	now := time.Now()
	ts := func(offset time.Duration) pgtype.Timestamptz {
		return pgtype.Timestamptz{Time: now.Add(offset), Valid: true}
	}
	date := pgtype.Date{Time: time.Date(2026, 12, 19, 0, 0, 0, 0, time.UTC), Valid: true}
	str := func(s string) *string { return &s }

	p1, p2 := uuid.New(), uuid.New()
	profile, err := q.InsertProfileOnConflict(ctx, store.InsertProfileOnConflictParams{
		ID: p1, Email: "alice@example.com", DisplayName: "Alice", AvatarColor: 0, Locale: "en", NotificationPrefs: []byte(`{}`),
	})
	check(err, "InsertProfileOnConflict insert")
	if profile.ID != p1 {
		t.Fatalf("profile id = %s, want %s", profile.ID, p1)
	}
	existing, err := q.InsertProfileOnConflict(ctx, store.InsertProfileOnConflictParams{
		ID: p1, Email: "changed@example.com", DisplayName: "Changed", AvatarColor: 1, Locale: "fr", NotificationPrefs: []byte(`{}`),
	})
	check(err, "InsertProfileOnConflict existing")
	if existing.DisplayName != "Alice" || existing.Email != "alice@example.com" {
		t.Fatalf("InsertProfileOnConflict overwrote existing profile: %+v", existing)
	}
	_, err = q.InsertProfileOnConflict(ctx, store.InsertProfileOnConflictParams{
		ID: p2, Email: "bob@example.com", DisplayName: "Bob", AvatarColor: 1, Locale: "en", NotificationPrefs: []byte(`{}`),
	})
	check(err, "InsertProfileOnConflict p2")

	updatedProfile, err := q.UpdateProfile(ctx, store.UpdateProfileParams{
		ID: p1, DisplayName: "Alice Two", AvatarColor: 2, Locale: "en", NotificationPrefs: []byte(`{"comment_added":true}`),
	})
	check(err, "UpdateProfile")
	if updatedProfile.Version != 2 {
		t.Fatalf("UpdateProfile version = %d, want 2", updatedProfile.Version)
	}
	_, err = q.GetProfile(ctx, p1)
	check(err, "GetProfile")

	deviceID := uuid.New()
	_, err = q.UpsertDevice(ctx, store.UpsertDeviceParams{ID: deviceID, UserID: p1, Platform: "ios", PushToken: "token-a"})
	check(err, "UpsertDevice insert")
	device, err := q.UpsertDevice(ctx, store.UpsertDeviceParams{ID: deviceID, UserID: p1, Platform: "android", PushToken: "token-b"})
	check(err, "UpsertDevice update")
	if device.Platform != "android" || device.PushToken != "token-b" {
		t.Fatalf("UpsertDevice update = %+v", device)
	}
	check(q.DeleteDevice(ctx, store.DeleteDeviceParams{ID: deviceID, UserID: p1}), "DeleteDevice")

	groupID := uuid.New()
	_, err = q.CreateGroup(ctx, store.CreateGroupParams{
		ID: groupID, Name: "Trip", Currency: "USD", Icon: "plane", Color: 0, SimplifyDebts: true, CreatedBy: p1,
	})
	check(err, "CreateGroup")
	group, err := q.GetGroup(ctx, groupID)
	check(err, "GetGroup")
	if group.Version != 1 {
		t.Fatalf("GetGroup version = %d, want 1", group.Version)
	}
	_, err = q.UpdateGroup(ctx, store.UpdateGroupParams{
		ID: groupID, Name: "Trip 2", Currency: "EUR", Icon: "home", Color: 1, SimplifyDebts: false,
	})
	check(err, "UpdateGroup")
	_, err = q.InsertGroupMember(ctx, store.InsertGroupMemberParams{GroupID: groupID, UserID: p1, Role: "owner", Muted: false})
	check(err, "InsertGroupMember p1")
	_, err = q.InsertGroupMember(ctx, store.InsertGroupMemberParams{GroupID: groupID, UserID: p2, Role: "member", Muted: false})
	check(err, "InsertGroupMember p2")
	_, err = q.UpdateGroupMember(ctx, store.UpdateGroupMemberParams{GroupID: groupID, UserID: p2, Role: "member", Muted: true})
	check(err, "UpdateGroupMember")
	members, err := q.ListActiveMemberIDs(ctx, groupID)
	check(err, "ListActiveMemberIDs")
	if len(members) != 2 {
		t.Fatalf("ListActiveMemberIDs len = %d, want 2", len(members))
	}
	groupIDs, err := q.ListActiveGroupIDsForUser(ctx, p1)
	check(err, "ListActiveGroupIDsForUser")
	if len(groupIDs) != 1 || groupIDs[0] != groupID {
		t.Fatalf("ListActiveGroupIDsForUser = %v, want [%s]", groupIDs, groupID)
	}
	_, err = q.GetGroupMembership(ctx, store.GetGroupMembershipParams{GroupID: groupID, UserID: p1})
	check(err, "GetGroupMembership")
	count, err := q.CountActiveGroupMembers(ctx, groupID)
	check(err, "CountActiveGroupMembers")
	if count != 2 {
		t.Fatalf("CountActiveGroupMembers = %d, want 2", count)
	}
	_, err = q.SetGroupMemberLeftAt(ctx, store.SetGroupMemberLeftAtParams{GroupID: groupID, UserID: p2})
	check(err, "SetGroupMemberLeftAt")

	inviteID := uuid.New()
	tokenHash := []byte{9, 9, 9, 9}
	invite, err := q.CreateInvite(ctx, store.CreateInviteParams{
		ID: inviteID, GroupID: groupID, TokenHash: tokenHash, CreatedBy: p1, ExpiresAt: ts(24 * time.Hour), MaxUses: 2,
	})
	check(err, "CreateInvite")
	if invite.Uses != 0 {
		t.Fatalf("CreateInvite uses = %d, want 0", invite.Uses)
	}
	_, err = q.GetInviteByTokenHashForUpdate(ctx, tokenHash)
	check(err, "GetInviteByTokenHashForUpdate")
	consumed, err := q.ConsumeInviteUse(ctx, inviteID)
	check(err, "ConsumeInviteUse")
	if consumed.Uses != 1 {
		t.Fatalf("ConsumeInviteUse uses = %d, want 1", consumed.Uses)
	}
	revoked, err := q.RevokeInvite(ctx, store.RevokeInviteParams{ID: inviteID, GroupID: groupID})
	check(err, "RevokeInvite")
	if !revoked.RevokedAt.Valid {
		t.Fatal("RevokeInvite did not set revoked_at")
	}

	expenseID := uuid.New()
	expense, err := q.InsertExpense(ctx, store.InsertExpenseParams{
		ID: expenseID, GroupID: groupID, Description: "Dinner", AmountMinor: 1000, Currency: "EUR",
		Category: "food_drink", ExpenseDate: date, Notes: str("tasty"), SplitMode: "equal", CreatedBy: p1,
	})
	check(err, "InsertExpense")
	if expense.AmountMinor != 1000 {
		t.Fatalf("InsertExpense amount = %d, want 1000", expense.AmountMinor)
	}
	check(q.DeleteExpensePayers(ctx, expenseID), "DeleteExpensePayers")
	check(q.InsertExpensePayers(ctx, store.InsertExpensePayersParams{
		ExpenseID: expenseID,
		Payers:    []byte(`[{"user_id":"` + p1.String() + `","amount_minor":1000}]`),
	}), "InsertExpensePayers")
	check(q.DeleteExpenseSplits(ctx, expenseID), "DeleteExpenseSplits")
	check(q.InsertExpenseSplits(ctx, store.InsertExpenseSplitsParams{
		ExpenseID: expenseID,
		Splits: []byte(`[{"user_id":"` + p1.String() + `","amount_minor":600,"input_value":null},` +
			`{"user_id":"` + p2.String() + `","amount_minor":400,"input_value":2}]`),
	}), "InsertExpenseSplits")
	withChildren, err := q.GetExpenseWithChildren(ctx, expenseID)
	check(err, "GetExpenseWithChildren")
	if len(withChildren.Payers) == 0 || len(withChildren.Splits) == 0 {
		t.Fatalf("GetExpenseWithChildren payers=%q splits=%q", withChildren.Payers, withChildren.Splits)
	}
	var splitInputNull int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM expense_splits WHERE expense_id = $1 AND input_value IS NULL`, expenseID).Scan(&splitInputNull); err != nil {
		t.Fatalf("count null split input: %v", err)
	}
	if splitInputNull != 1 {
		t.Fatalf("splits with NULL input_value = %d, want 1", splitInputNull)
	}
	_, err = q.UpdateExpense(ctx, store.UpdateExpenseParams{
		ID: expenseID, Description: "Dinner 2", AmountMinor: 1200, Currency: "EUR", Category: "food_drink",
		ExpenseDate: date, Notes: nil, SplitMode: "exact",
	})
	check(err, "UpdateExpense")
	_, err = q.SoftDeleteExpense(ctx, expenseID)
	check(err, "SoftDeleteExpense")

	settlementID := uuid.New()
	_, err = q.InsertSettlement(ctx, store.InsertSettlementParams{
		ID: settlementID, GroupID: groupID, FromUserID: p1, ToUserID: p2, AmountMinor: 500, Currency: "EUR",
		SettlementDate: date, Note: str("partial"), CreatedBy: p1,
	})
	check(err, "InsertSettlement")
	_, err = q.UpdateSettlement(ctx, store.UpdateSettlementParams{
		ID: settlementID, FromUserID: p1, ToUserID: p2, AmountMinor: 600, Currency: "EUR",
		SettlementDate: date, Note: nil,
	})
	check(err, "UpdateSettlement")
	_, err = q.SoftDeleteSettlement(ctx, settlementID)
	check(err, "SoftDeleteSettlement")

	commentID := uuid.New()
	_, err = q.InsertComment(ctx, store.InsertCommentParams{
		ID: commentID, GroupID: groupID, ExpenseID: expenseID, AuthorID: p1, Body: "Thanks",
	})
	check(err, "InsertComment")
	_, err = q.UpdateComment(ctx, store.UpdateCommentParams{ID: commentID, Body: "Thanks!"})
	check(err, "UpdateComment")
	_, err = q.SoftDeleteComment(ctx, commentID)
	check(err, "SoftDeleteComment")

	_, err = q.InsertActivity(ctx, store.InsertActivityParams{
		ID: uuid.New(), GroupID: groupID, Type: "group_created", ActorID: p1, Payload: []byte(`{}`),
	})
	check(err, "InsertActivity nil nullable ids")
	_, err = q.InsertActivity(ctx, store.InsertActivityParams{
		ID: uuid.New(), GroupID: groupID, Type: "expense_added", ActorID: p1, ExpenseID: &expenseID, Payload: []byte(`{}`),
	})
	check(err, "InsertActivity non-nil nullable id")

	check(q.InsertNotificationOutbox(ctx, store.InsertNotificationOutboxParams{
		Type: "expense_added", GroupID: groupID, ActorID: p1, Payload: []byte(`{}`),
	}), "InsertNotificationOutbox")
	claimed, err := q.ClaimNotificationOutbox(ctx, store.ClaimNotificationOutboxParams{Now: ts(time.Minute), BatchSize: 10})
	check(err, "ClaimNotificationOutbox")
	if len(claimed) == 0 {
		t.Fatal("ClaimNotificationOutbox returned no rows")
	}
	check(q.MarkOutboxFailed(ctx, store.MarkOutboxFailedParams{
		ID: claimed[0].ID, LastError: str("safe_code"), AvailableAt: ts(0), ProcessedAt: pgtype.Timestamptz{},
	}), "MarkOutboxFailed")
	claimed, err = q.ClaimNotificationOutbox(ctx, store.ClaimNotificationOutboxParams{Now: ts(time.Minute), BatchSize: 10})
	check(err, "ClaimNotificationOutbox retry")
	if len(claimed) == 0 {
		t.Fatal("ClaimNotificationOutbox retry returned no rows")
	}
	check(q.MarkOutboxProcessed(ctx, store.MarkOutboxProcessedParams{ProcessedAt: ts(0), ID: claimed[0].ID, LastError: str("push_disabled")}), "MarkOutboxProcessed")

	seq, err := q.InsertChangeLog(ctx, store.InsertChangeLogParams{
		GroupID: groupID, EntityType: "group", EntityID: groupID, Op: "upsert", EntityVersion: 2, ActorID: p1,
	})
	check(err, "InsertChangeLog")
	if seq < 1 {
		t.Fatalf("InsertChangeLog seq = %d, want >= 1", seq)
	}
	check(q.NotifyTeiloChanges(ctx, `{"seq":1,"groups":[]}`), "NotifyTeiloChanges")
	check(q.NotifyTeiloJobs(ctx, `{}`), "NotifyTeiloJobs")
	currentSeq, err := q.GetCurrentSeq(ctx)
	check(err, "GetCurrentSeq")
	if currentSeq < seq {
		t.Fatalf("GetCurrentSeq = %d, want >= %d", currentSeq, seq)
	}
	_, err = q.GetSyncMeta(ctx)
	check(err, "GetSyncMeta")
	visible, err := q.GetChangeLogVisible(ctx, store.GetChangeLogVisibleParams{Cursor: 0, UserID: p1, RowLimit: 50})
	check(err, "GetChangeLogVisible")
	if len(visible) == 0 {
		t.Fatal("GetChangeLogVisible returned no rows for active member")
	}
	bootstrapGroups, err := q.GetBootstrapRows(ctx, p1)
	check(err, "GetBootstrapRows")
	if len(bootstrapGroups) != 1 {
		t.Fatalf("GetBootstrapRows len = %d, want 1", len(bootstrapGroups))
	}
	_, err = q.GetSnapshotRows(ctx, groupID)
	check(err, "GetSnapshotRows")
	pruned, err := q.PruneChangeLog(ctx, ts(time.Hour))
	check(err, "PruneChangeLog")
	if pruned.RemovedMaxSeq < seq || pruned.PrunedBeforeSeq < seq {
		t.Fatalf("PruneChangeLog = %+v, want removed/advanced >= %d", pruned, seq)
	}

	check(q.InsertIdempotencyKey(ctx, store.InsertIdempotencyKeyParams{
		UserID: p1, Key: "key-1", Method: "POST", Path: "/v1/groups", ExpiresAt: ts(time.Hour),
	}), "InsertIdempotencyKey")
	_, err = q.GetIdempotencyKeyForUpdate(ctx, store.GetIdempotencyKeyForUpdateParams{UserID: p1, Key: "key-1"})
	check(err, "GetIdempotencyKeyForUpdate")
	status := int16(201)
	check(q.FinishIdempotencyKey(ctx, store.FinishIdempotencyKeyParams{
		UserID: p1, Key: "key-1", Status: &status, Body: []byte(`{"ok":true}`), ExpiresAt: ts(time.Hour),
	}), "FinishIdempotencyKey")
	check(q.InsertIdempotencyKey(ctx, store.InsertIdempotencyKeyParams{
		UserID: p1, Key: "key-expired", Method: "POST", Path: "/v1/groups", ExpiresAt: ts(-time.Hour),
	}), "InsertIdempotencyKey expired")
	deletedKeys, err := q.DeleteExpiredIdempotencyKeys(ctx, ts(0))
	check(err, "DeleteExpiredIdempotencyKeys")
	if deletedKeys != 1 {
		t.Fatalf("DeleteExpiredIdempotencyKeys = %d, want 1", deletedKeys)
	}
	_, err = q.CreateInvite(ctx, store.CreateInviteParams{
		ID: uuid.New(), GroupID: groupID, TokenHash: []byte{8, 8, 8, 8}, CreatedBy: p1, ExpiresAt: ts(-48 * time.Hour), MaxUses: 1,
	})
	check(err, "CreateInvite expired")
	deletedInvites, err := q.DeleteExpiredInvites(ctx, ts(0))
	check(err, "DeleteExpiredInvites")
	if deletedInvites != 1 {
		t.Fatalf("DeleteExpiredInvites = %d, want 1", deletedInvites)
	}

	_, err = q.InsertAccountDeletionJob(ctx, p2)
	check(err, "InsertAccountDeletionJob")
	due, err := q.HasDueDeletionJobs(ctx, ts(time.Minute))
	check(err, "HasDueDeletionJobs")
	if !due {
		t.Fatal("HasDueDeletionJobs = false, want true")
	}
	jobs, err := q.ClaimDeletionJobs(ctx, store.ClaimDeletionJobsParams{Now: ts(time.Minute), BatchSize: 10})
	check(err, "ClaimDeletionJobs")
	if len(jobs) != 1 || jobs[0].UserID != p2 {
		t.Fatalf("ClaimDeletionJobs = %+v, want user %s", jobs, p2)
	}
	check(q.FailDeletionJob(ctx, store.FailDeletionJobParams{UserID: p2, LastError: str("retry"), AvailableAt: ts(0)}), "FailDeletionJob")
	check(q.CompleteDeletionJob(ctx, store.CompleteDeletionJobParams{CompletedAt: ts(0), UserID: p2}), "CompleteDeletionJob")
	due, err = q.HasDueDeletionJobs(ctx, ts(time.Minute))
	check(err, "HasDueDeletionJobs after complete")
	if due {
		t.Fatal("HasDueDeletionJobs after complete = true, want false")
	}
}

func TestWithTxCommitAndRollback(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)

	committedID := uuid.New()
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		if q == nil {
			return errors.New("queries is nil")
		}
		_, err := tx.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'commit@example.com', 'Commit', 0, 'en')`, committedID)
		return err
	})
	if err != nil {
		t.Fatalf("WithTx commit error = %v", err)
	}
	var count int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM profiles WHERE id = $1`, committedID).Scan(&count); err != nil {
		t.Fatalf("count committed profile: %v", err)
	}
	if count != 1 {
		t.Fatalf("committed profile count = %d, want 1", count)
	}

	rollbackID := uuid.New()
	sentinel := errors.New("boom")
	err = store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		if _, err := tx.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'rollback@example.com', 'Rollback', 0, 'en')`, rollbackID); err != nil {
			return err
		}
		return sentinel
	})
	if !errors.Is(err, sentinel) {
		t.Fatalf("WithTx rollback error = %v, want %v", err, sentinel)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM profiles WHERE id = $1`, rollbackID).Scan(&count); err != nil {
		t.Fatalf("count rolled back profile: %v", err)
	}
	if count != 0 {
		t.Fatalf("rolled back profile count = %d, want 0", count)
	}
}

func TestResetTruncatesAndRestoresSyncMeta(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)
	seedFixture(t, pool)
	mustExec(t, pool, `UPDATE sync_meta SET pruned_before_seq = 42, pruned_at = now()`)

	var gooseRows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM goose_db_version`).Scan(&gooseRows); err != nil {
		t.Fatalf("count goose_db_version before reset: %v", err)
	}
	if gooseRows == 0 {
		t.Fatal("goose_db_version is empty before reset")
	}

	// Consume one change_log identity value so Reset's RESTART IDENTITY has
	// something observable to restore.
	mustExec(t, pool, `INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id) SELECT id, 'group', id, 'upsert', 1, created_by FROM groups LIMIT 1`)

	testdb.Reset(t, pool)

	var profiles, groupsCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM profiles`).Scan(&profiles); err != nil {
		t.Fatalf("count profiles after reset: %v", err)
	}
	if profiles != 0 {
		t.Fatalf("profiles after reset = %d, want 0", profiles)
	}
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM groups`).Scan(&groupsCount); err != nil {
		t.Fatalf("count groups after reset: %v", err)
	}
	if groupsCount != 0 {
		t.Fatalf("groups after reset = %d, want 0", groupsCount)
	}

	var metaRows int
	var prunedBefore int64
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM sync_meta`).Scan(&metaRows); err != nil {
		t.Fatalf("count sync_meta after reset: %v", err)
	}
	if metaRows != 1 {
		t.Fatalf("sync_meta rows after reset = %d, want 1", metaRows)
	}
	if err := pool.QueryRow(ctx, `SELECT pruned_before_seq FROM sync_meta`).Scan(&prunedBefore); err != nil {
		t.Fatalf("read sync_meta after reset: %v", err)
	}
	if prunedBefore != 0 {
		t.Fatalf("pruned_before_seq after reset = %d, want 0", prunedBefore)
	}

	if err := pool.QueryRow(ctx, `SELECT count(*) FROM goose_db_version`).Scan(&gooseRows); err != nil {
		t.Fatalf("count goose_db_version after reset: %v", err)
	}
	if gooseRows == 0 {
		t.Fatal("Reset truncated goose_db_version")
	}

	var nextSeq int64
	if err := pool.QueryRow(ctx, `SELECT nextval(pg_get_serial_sequence('change_log', 'seq'))`).Scan(&nextSeq); err != nil {
		t.Fatalf("read next change_log seq: %v", err)
	}
	if nextSeq != 1 {
		t.Fatalf("next change_log seq after reset = %d, want 1", nextSeq)
	}
}

func TestMigrationsStatusUpDownUp(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)

	statusByVersion := func() map[int64]goose.State {
		t.Helper()
		status, err := migrations.Status(ctx, pool)
		if err != nil {
			t.Fatalf("Status error = %v", err)
		}
		got := make(map[int64]goose.State, len(status))
		for _, st := range status {
			if st == nil || st.Source == nil {
				t.Fatalf("status entry missing source: %+v", st)
			}
			got[st.Source.Version] = st.State
		}
		if len(got) != 2 {
			t.Fatalf("status entries = %d, want 2 migrations", len(got))
		}
		return got
	}
	indexExists := func() bool {
		t.Helper()
		var count int
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM pg_indexes WHERE schemaname = current_schema() AND indexname = 'account_deletion_jobs_due_idx'`).Scan(&count); err != nil {
			t.Fatalf("query due index: %v", err)
		}
		return count == 1
	}
	profilesExist := func() bool {
		t.Helper()
		var count int
		if err := pool.QueryRow(ctx, `SELECT count(*) FROM information_schema.tables WHERE table_schema = current_schema() AND table_name = 'profiles'`).Scan(&count); err != nil {
			t.Fatalf("query profiles table: %v", err)
		}
		return count == 1
	}

	got := statusByVersion()
	if got[1] != goose.StateApplied || got[2] != goose.StateApplied {
		t.Fatalf("initial status = %+v, want both migrations applied", got)
	}
	if !indexExists() || !profilesExist() {
		t.Fatalf("initial schema index=%v profiles=%v, want both present", indexExists(), profilesExist())
	}

	if err := migrations.Down(ctx, pool); err != nil {
		t.Fatalf("Down error = %v", err)
	}
	got = statusByVersion()
	if got[1] != goose.StateApplied || got[2] != goose.StatePending {
		t.Fatalf("status after first down = %+v, want 00001 applied and 00002 pending", got)
	}
	if indexExists() {
		t.Fatal("account_deletion_jobs_due_idx still exists after Down of 00002")
	}
	if !profilesExist() {
		t.Fatal("profiles table disappeared after only 00002 was rolled back")
	}

	if err := migrations.Down(ctx, pool); err != nil {
		t.Fatalf("second Down error = %v", err)
	}
	got = statusByVersion()
	if got[1] != goose.StatePending || got[2] != goose.StatePending {
		t.Fatalf("status after second down = %+v, want both pending", got)
	}
	if profilesExist() {
		t.Fatal("profiles table still exists after Down of 00001")
	}

	if err := migrations.Up(ctx, pool); err != nil {
		t.Fatalf("Up error = %v", err)
	}
	got = statusByVersion()
	if got[1] != goose.StateApplied || got[2] != goose.StateApplied {
		t.Fatalf("status after up = %+v, want both migrations applied", got)
	}
	if !profilesExist() || !indexExists() {
		t.Fatalf("schema after up profiles=%v index=%v, want both present", profilesExist(), indexExists())
	}
	var prunedBefore int64
	if err := pool.QueryRow(ctx, `SELECT pruned_before_seq FROM sync_meta`).Scan(&prunedBefore); err != nil {
		t.Fatalf("read sync_meta after up: %v", err)
	}
	if prunedBefore != 0 {
		t.Fatalf("pruned_before_seq after up = %d, want 0", prunedBefore)
	}
}

func TestWithTxPanicRollsBackAndRepanics(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := ctxWithTimeout(t)
	insertedID := uuid.New()
	func() {
		defer func() {
			if rec := recover(); rec == nil {
				t.Fatal("WithTx did not re-panic on panic")
			}
		}()
		_ = store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			if _, err := tx.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'panic@example.com', 'Panic', 0, 'en')`, insertedID); err != nil {
				return err
			}
			panic("rollback and re-panic")
		})
	}()
	var count int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM profiles WHERE id = $1`, insertedID).Scan(&count); err != nil {
		t.Fatalf("count profile: %v", err)
	}
	if count != 0 {
		t.Fatalf("profile rows after panicked tx = %d, want 0", count)
	}
}
