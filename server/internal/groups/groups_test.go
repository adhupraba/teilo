package groups

import (
	"context"
	"encoding/json"
	"errors"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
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

func assertAppError(t *testing.T, err error, status int, code string) *apperr.Error {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want status %d code %q", status, code)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error type = %T (%v), want *apperr.Error", err, err)
	}
	if ae.Status != status || ae.Code != code {
		t.Fatalf("error status/code = %d/%q, want %d/%q (detail=%q)", ae.Status, ae.Code, status, code, ae.Detail)
	}
	return ae
}

func withGroupsTx[T any](t *testing.T, ctx context.Context, pool *pgxpool.Pool, fn func(ctx context.Context, q *store.Queries) (T, error)) (T, error) {
	t.Helper()
	var out T
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		out, err = fn(ctx, q)
		return err
	})
	return out, err
}

func insertProfileFixture(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, name string) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`,
		id, email, name)
	requireNoError(t, err, "insert profile fixture")
}

func insertGroupFixture(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name string, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		 VALUES ($1, $2, 'EUR', '', 1, true, $3, CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, name, owner, deleted)
	requireNoError(t, err, "insert group fixture")
}

func insertMembershipFixture(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left)
	requireNoError(t, err, "insert membership fixture")
}

func insertExpenseFixture(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by, deleted_at)
		 VALUES ($1, $2, 'Secret Lunch Expense', 4200, 'EUR', 'food_drink', '2026-12-19', 'equal', $3,
		         CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, groupID, actor, deleted)
	requireNoError(t, err, "insert expense fixture")
}

func insertSettlementFixture(t *testing.T, pool *pgxpool.Pool, id, groupID, from, to uuid.UUID, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by, deleted_at)
		 VALUES ($1, $2, $3, $4, 5000, 'EUR', '2026-12-19', 'Secret settlement note', $3,
		         CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, groupID, from, to, deleted)
	requireNoError(t, err, "insert settlement fixture")
}

func countRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int64 {
	t.Helper()
	var n int64
	requireNoError(t, pool.QueryRow(context.Background(), query, args...).Scan(&n), "count rows")
	return n
}

func createGroupForTest(t *testing.T, pool *pgxpool.Pool, actor uuid.UUID, id uuid.UUID, name string) Group {
	t.Helper()
	group, err := withGroupsTx(t, context.Background(), pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Create(ctx, q, actor, CreateGroupInput{
			ID:            id,
			Name:          name,
			Currency:      "EUR",
			Icon:          "plane",
			Color:         1,
			SimplifyDebts: true,
		})
	})
	requireNoError(t, err, "create group fixture")
	return group
}

func latestSettingsPayload(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID) map[string]any {
	t.Helper()
	var raw []byte
	err := pool.QueryRow(context.Background(),
		`SELECT payload FROM activity WHERE group_id = $1 AND type = 'group_settings_changed'
		 ORDER BY created_at DESC, id DESC LIMIT 1`, groupID).Scan(&raw)
	requireNoError(t, err, "load latest group_settings_changed payload")
	var payload map[string]any
	requireNoError(t, json.Unmarshal(raw, &payload), "decode settings activity payload")
	return payload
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

func TestAllowedIcon(t *testing.T) {
	want := []string{"", "plane", "home", "food", "gift", "mountain", "briefcase", "heart", "sparkles"}
	if !reflect.DeepEqual(AllowedIcons, want) {
		t.Fatalf("AllowedIcons = %#v, want %#v", AllowedIcons, want)
	}
	for _, icon := range want {
		if !IsAllowedIcon(icon) {
			t.Errorf("IsAllowedIcon(%q) = false, want true", icon)
		}
	}
	for _, icon := range []string{"car", "Plane", "sparkle", " "} {
		if IsAllowedIcon(icon) {
			t.Errorf("IsAllowedIcon(%q) = true, want false", icon)
		}
	}
}

func TestAllowedColor(t *testing.T) {
	for c := int16(0); c <= 4; c++ {
		if !IsAllowedColor(c) {
			t.Errorf("IsAllowedColor(%d) = false, want true", c)
		}
	}
	for _, c := range []int16{-1, 5, 100} {
		if IsAllowedColor(c) {
			t.Errorf("IsAllowedColor(%d) = true, want false", c)
		}
	}
}

func TestCategories(t *testing.T) {
	want := []string{
		"general", "food_drink", "groceries", "transport", "lodging",
		"entertainment", "shopping", "utilities", "health", "travel",
		"fees", "other",
	}
	if !reflect.DeepEqual(CanonicalCategories, want) {
		t.Fatalf("CanonicalCategories = %#v, want %#v", CanonicalCategories, want)
	}
	for _, category := range want {
		if !IsCanonicalCategory(category) {
			t.Errorf("IsCanonicalCategory(%q) = false, want true", category)
		}
	}
	if IsCanonicalCategory("food") || IsCanonicalCategory("FOOD_DRINK") {
		t.Fatal("IsCanonicalCategory accepted an unknown category")
	}
	if MaxGroupMembers != 64 || MaxNameLength != 80 {
		t.Fatalf("limits = members:%d name:%d, want 64/80", MaxGroupMembers, MaxNameLength)
	}
}

func TestCreateGroupHappyPathWritesChangeLogActivityAndOwner(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	actor := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, actor, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()

	group, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Create(ctx, q, actor, CreateGroupInput{
			ID:            groupID,
			Name:          "Lisbon Trip",
			Currency:      "EUR",
			Icon:          "plane",
			Color:         2,
			SimplifyDebts: true,
		})
	})
	requireNoError(t, err, "Create group")
	if group.ID != groupID || group.Name != "Lisbon Trip" || group.Currency != "EUR" || group.Icon != "plane" || group.Color != 2 || !group.SimplifyDebts {
		t.Fatalf("created group = %+v", group)
	}
	if group.CreatedBy != actor || group.Version != 1 {
		t.Fatalf("created group created_by/version = %s/%d, want %s/1", group.CreatedBy, group.Version, actor)
	}
	assertUTCTimestamp(t, group.CreatedAt, "created_at")
	assertUTCTimestamp(t, group.UpdatedAt, "updated_at")

	var role string
	var muted bool
	var leftAt pgtype.Timestamptz
	var joinedAt pgtype.Timestamptz
	var memberVersion int
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT role, muted, left_at, joined_at, version FROM group_members WHERE group_id = $1 AND user_id = $2`,
		groupID, actor).Scan(&role, &muted, &leftAt, &joinedAt, &memberVersion), "load owner membership")
	if role != "owner" || muted || leftAt.Valid || !joinedAt.Valid || memberVersion != 1 {
		t.Fatalf("owner membership = role:%q muted:%v left:%v joined:%v version:%d", role, muted, leftAt, joinedAt, memberVersion)
	}

	rows, err := pool.Query(ctx,
		`SELECT entity_type, entity_id, op, entity_version, actor_id FROM change_log WHERE group_id = $1 ORDER BY seq`, groupID)
	requireNoError(t, err, "query change log")
	defer rows.Close()
	type changeRow struct {
		entityType string
		entityID   uuid.UUID
		op         string
		version    int
		actorID    uuid.UUID
	}
	var changes []changeRow
	for rows.Next() {
		var r changeRow
		requireNoError(t, rows.Scan(&r.entityType, &r.entityID, &r.op, &r.version, &r.actorID), "scan change row")
		changes = append(changes, r)
	}
	requireNoError(t, rows.Err(), "iterate change rows")
	if len(changes) != 3 {
		t.Fatalf("change_log rows = %d, want 3 (group, group_member, activity): %+v", len(changes), changes)
	}
	if changes[0].entityType != "group" || changes[0].entityID != groupID || changes[0].op != "upsert" || changes[0].version != 1 || changes[0].actorID != actor {
		t.Fatalf("group change row = %+v", changes[0])
	}
	if changes[1].entityType != "group_member" || changes[1].entityID != actor || changes[1].op != "upsert" || changes[1].version != 1 || changes[1].actorID != actor {
		t.Fatalf("owner membership change row = %+v", changes[1])
	}
	if changes[2].entityType != "activity" || changes[2].op != "upsert" || changes[2].version != 1 || changes[2].actorID != actor {
		t.Fatalf("activity change row = %+v", changes[2])
	}

	var activityID uuid.UUID
	var activityType string
	var activityActor uuid.UUID
	var payloadBytes []byte
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT id, type, actor_id, payload FROM activity WHERE group_id = $1`, groupID).Scan(&activityID, &activityType, &activityActor, &payloadBytes), "load activity")
	if activityID != changes[2].entityID {
		t.Fatalf("activity id = %s, change_log entity id = %s", activityID, changes[2].entityID)
	}
	if activityType != "group_created" || activityActor != actor {
		t.Fatalf("activity = type:%q actor:%s", activityType, activityActor)
	}
	var payload map[string]any
	requireNoError(t, json.Unmarshal(payloadBytes, &payload), "decode group_created payload")
	if payload["name"] != "Lisbon Trip" || payload["currency"] != "EUR" {
		t.Fatalf("group_created payload = %#v", payload)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("notification_outbox rows = %d, want 0", n)
	}
}

func TestCreateGroupValidationAndBoundaries(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	actor := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, actor, "alice@example.com", "Alice")

	type testCase struct {
		name   string
		mutate func(*CreateGroupInput)
		field  string
	}
	valid := func() CreateGroupInput {
		return CreateGroupInput{
			ID:            idgen.NewUUIDv7(),
			Name:          "Trip",
			Currency:      "EUR",
			Icon:          "home",
			Color:         0,
			SimplifyDebts: true,
		}
	}
	cases := []testCase{
		{name: "zero id", mutate: func(in *CreateGroupInput) { in.ID = uuid.Nil }, field: "id"},
		{name: "uuid v4 id", mutate: func(in *CreateGroupInput) { in.ID = uuid.MustParse("550e8400-e29b-41d4-a716-446655440000") }, field: "id"},
		{name: "empty name", mutate: func(in *CreateGroupInput) { in.Name = "" }, field: "name"},
		{name: "blank name", mutate: func(in *CreateGroupInput) { in.Name = "   " }, field: "name"},
		{name: "name too long", mutate: func(in *CreateGroupInput) { in.Name = strings.Repeat("a", 81) }, field: "name"},
		{name: "unknown currency", mutate: func(in *CreateGroupInput) { in.Currency = "ZZZ" }, field: "currency"},
		{name: "lowercase currency", mutate: func(in *CreateGroupInput) { in.Currency = "eur" }, field: "currency"},
		{name: "invalid icon", mutate: func(in *CreateGroupInput) { in.Icon = "rocket" }, field: "icon"},
		{name: "color too low", mutate: func(in *CreateGroupInput) { in.Color = -1 }, field: "color"},
		{name: "color too high", mutate: func(in *CreateGroupInput) { in.Color = 5 }, field: "color"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			req := valid()
			tc.mutate(&req)
			_, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
				return Create(ctx, q, actor, req)
			})
			ae := assertAppError(t, err, 400, "validation_error")
			found := false
			for _, fe := range ae.FieldErrors {
				if fe.Field == tc.field {
					found = true
				}
			}
			if !found {
				t.Fatalf("field errors = %+v, want field %q", ae.FieldErrors, tc.field)
			}
		})
	}
	if n := countRows(t, pool, `SELECT count(*) FROM groups`); n != 0 {
		t.Fatalf("groups created by invalid requests = %d, want 0", n)
	}

	// Exactly 80 runes is allowed and the empty icon is valid.
	req := valid()
	req.Name = strings.Repeat("é", 80)
	req.Icon = ""
	group, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Create(ctx, q, actor, req)
	})
	requireNoError(t, err, "Create boundary group")
	if group.Version != 1 || len([]rune(group.Name)) != 80 {
		t.Fatalf("boundary group = %+v", group)
	}
}

func TestCreateGroupDuplicateIDReturnsAlreadyExists(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	actor := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, actor, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, actor, groupID, "First")

	_, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Create(ctx, q, actor, CreateGroupInput{
			ID:            groupID,
			Name:          "Second",
			Currency:      "USD",
			Icon:          "home",
			Color:         3,
			SimplifyDebts: false,
		})
	})
	_ = assertAppError(t, err, 409, "already_exists")
	if n := countRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1`, groupID); n != 1 {
		t.Fatalf("group rows = %d, want 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("member rows = %d, want 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("activity rows = %d, want 1", n)
	}
}

func TestUpdateGroupRulesAndSettingsActivity(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	actor := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, actor, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, actor, groupID, "Trip")

	update := func(req UpdateGroupInput) (Group, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
			return Update(ctx, q, actor, groupID, req)
		})
	}

	// Name/icon/color only: version bumps but no settings activity is written.
	updated, err := update(UpdateGroupInput{
		Name: "Trip Renamed", Currency: "EUR", Icon: "home", Color: 4, SimplifyDebts: true, BaseVersion: 1,
	})
	requireNoError(t, err, "Update name only")
	if updated.Version != 2 || updated.Name != "Trip Renamed" || updated.Icon != "home" || updated.Color != 4 {
		t.Fatalf("updated group = %+v", updated)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("activity rows after name-only update = %d, want 1", n)
	}

	// Simplify change writes activity with only simplify_debts set.
	updated, err = update(UpdateGroupInput{
		Name: "Trip Renamed", Currency: "EUR", Icon: "home", Color: 4, SimplifyDebts: false, BaseVersion: 2,
	})
	requireNoError(t, err, "Update simplify")
	if updated.Version != 3 || updated.SimplifyDebts {
		t.Fatalf("updated group = %+v", updated)
	}
	payload := latestSettingsPayload(t, pool, groupID)
	if changed, ok := payload["changed"].([]any); !ok || len(changed) != 1 || changed[0] != "simplify_debts" {
		t.Fatalf("simplify payload changed = %#v", payload["changed"])
	}
	if v, ok := payload["simplify_debts"].(bool); !ok || v {
		t.Fatalf("simplify payload simplify_debts = %#v, want false", payload["simplify_debts"])
	}
	if _, ok := payload["currency"]; ok {
		t.Fatalf("simplify payload unexpectedly has currency: %#v", payload)
	}

	// Currency change writes activity with only currency set.
	updated, err = update(UpdateGroupInput{
		Name: "Trip Renamed", Currency: "USD", Icon: "home", Color: 4, SimplifyDebts: false, BaseVersion: 3,
	})
	requireNoError(t, err, "Update currency")
	if updated.Version != 4 || updated.Currency != "USD" {
		t.Fatalf("updated group = %+v", updated)
	}
	payload = latestSettingsPayload(t, pool, groupID)
	if changed, ok := payload["changed"].([]any); !ok || len(changed) != 1 || changed[0] != "currency" {
		t.Fatalf("currency payload changed = %#v", payload["changed"])
	}
	if payload["currency"] != "USD" {
		t.Fatalf("currency payload currency = %#v, want USD", payload["currency"])
	}
	if _, ok := payload["simplify_debts"]; ok {
		t.Fatalf("currency payload unexpectedly has simplify_debts: %#v", payload)
	}

	// Changing both fields records both values.
	updated, err = update(UpdateGroupInput{
		Name: "Trip Renamed", Currency: "GBP", Icon: "home", Color: 4, SimplifyDebts: true, BaseVersion: 4,
	})
	requireNoError(t, err, "Update currency and simplify")
	if updated.Version != 5 || updated.Currency != "GBP" || !updated.SimplifyDebts {
		t.Fatalf("updated group = %+v", updated)
	}
	payload = latestSettingsPayload(t, pool, groupID)
	changedAny, ok := payload["changed"].([]any)
	if !ok || len(changedAny) != 2 || changedAny[0] != "currency" || changedAny[1] != "simplify_debts" {
		t.Fatalf("both payload changed = %#v", payload["changed"])
	}
	if payload["currency"] != "GBP" {
		t.Fatalf("both payload currency = %#v, want GBP", payload["currency"])
	}
	if v, ok := payload["simplify_debts"].(bool); !ok || !v {
		t.Fatalf("both payload simplify_debts = %#v, want true", payload["simplify_debts"])
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'group_settings_changed'`, groupID); n != 3 {
		t.Fatalf("group_settings_changed rows = %d, want 3", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group' AND op = 'upsert'`, groupID); n != 5 {
		t.Fatalf("group change_log upserts = %d, want 5", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("notification_outbox rows = %d, want 0", n)
	}
}

func TestUpdateGroupConflictReturnsMetadataAndHidesPII(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice Private")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob Private")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Secret Group Name")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)

	// Bob updates the group so version 2 is stored with Bob as the actor.
	_, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Update(ctx, q, bob, groupID, UpdateGroupInput{
			Name: "Bob Secret Rename", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
		})
	})
	requireNoError(t, err, "bob update")

	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Update(ctx, q, alice, groupID, UpdateGroupInput{
			Name: "Alice Rejected Secret", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
		})
	})
	ae := assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 2 {
		t.Fatalf("conflict current_version = %v, want 2", ae.CurrentVersion)
	}
	if ae.ActorID == nil || *ae.ActorID != bob {
		t.Fatalf("conflict actor_id = %v, want %s", ae.ActorID, bob)
	}
	if ae.CurrentDeleted != nil || len(ae.FieldErrors) != 0 {
		t.Fatalf("conflict unexpected metadata: %+v", ae)
	}
	for _, secret := range []string{"alice@example.com", "Alice Private", "Bob Private", "bob@example.com", "Bob Secret Rename", "Alice Rejected Secret", "Secret Group Name"} {
		if strings.Contains(ae.Error(), secret) || strings.Contains(ae.Detail, secret) {
			t.Errorf("conflict error leaked %q: %v / %q", secret, ae.Error(), ae.Detail)
		}
	}

	// A conflict with no change_log rows leaves actor_id unset.
	emptyGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, emptyGroup, alice, "Raw Group", false)
	insertMembershipFixture(t, pool, emptyGroup, alice, "owner", false)
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Update(ctx, q, alice, emptyGroup, UpdateGroupInput{
			Name: "New", Currency: "EUR", Icon: "", Color: 1, SimplifyDebts: true, BaseVersion: 9,
		})
	})
	ae = assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 1 || ae.ActorID != nil {
		t.Fatalf("raw conflict metadata = version:%v actor:%v", ae.CurrentVersion, ae.ActorID)
	}
}

func TestUpdateGroupAccessValidationAndDeletedGroup(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Trip")

	update := func(actor uuid.UUID, gid uuid.UUID, req UpdateGroupInput) (Group, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
			return Update(ctx, q, actor, gid, req)
		})
	}
	base := UpdateGroupInput{Name: "Trip 2", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1}

	// Non-member keeps getting not_member even with an invalid body.
	bad := base
	bad.Name = ""
	if _, err := update(outsider, groupID, bad); err != nil {
		_ = assertAppError(t, err, 404, "not_member")
	}
	if _, err := update(outsider, groupID, base); err != nil {
		_ = assertAppError(t, err, 404, "not_member")
	}
	if _, err := update(alice, idgen.NewUUIDv7(), base); err != nil {
		_ = assertAppError(t, err, 404, "not_member")
	}

	// Left member is treated as absent.
	leftGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, leftGroup, alice, "Left Group", false)
	insertMembershipFixture(t, pool, leftGroup, alice, "member", true)
	if _, err := update(alice, leftGroup, base); err != nil {
		_ = assertAppError(t, err, 404, "not_member")
	}

	// Soft-deleted group is treated as absent even when membership is active.
	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, alice, "Deleted Group", true)
	insertMembershipFixture(t, pool, deletedGroup, alice, "owner", false)
	if _, err := update(alice, deletedGroup, base); err != nil {
		_ = assertAppError(t, err, 404, "not_member")
	}

	// Field validation errors do not mutate the group.
	invalidCases := []struct {
		name   string
		mutate func(*UpdateGroupInput)
		field  string
	}{
		{name: "empty name", mutate: func(in *UpdateGroupInput) { in.Name = "" }, field: "name"},
		{name: "long name", mutate: func(in *UpdateGroupInput) { in.Name = strings.Repeat("x", 81) }, field: "name"},
		{name: "bad currency", mutate: func(in *UpdateGroupInput) { in.Currency = "ZZZ" }, field: "currency"},
		{name: "bad icon", mutate: func(in *UpdateGroupInput) { in.Icon = "rocket" }, field: "icon"},
		{name: "bad color", mutate: func(in *UpdateGroupInput) { in.Color = 5 }, field: "color"},
		{name: "zero base version", mutate: func(in *UpdateGroupInput) { in.BaseVersion = 0 }, field: "base_version"},
	}
	for _, tc := range invalidCases {
		t.Run(tc.name, func(t *testing.T) {
			req := base
			tc.mutate(&req)
			_, err := update(alice, groupID, req)
			ae := assertAppError(t, err, 400, "validation_error")
			found := false
			for _, fe := range ae.FieldErrors {
				if fe.Field == tc.field {
					found = true
				}
			}
			if !found {
				t.Fatalf("field errors = %+v, want %q", ae.FieldErrors, tc.field)
			}
		})
	}
	if n := countRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND version = 1 AND deleted_at IS NULL`, groupID); n != 1 {
		t.Fatalf("invalid updates mutated the group")
	}
}

func TestUpdateGroupCurrencyLocked(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")

	update := func(actor, groupID uuid.UUID, req UpdateGroupInput) (Group, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
			return Update(ctx, q, actor, groupID, req)
		})
	}

	t.Run("soft-deleted expense locks currency", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, alice, groupID, "Expense Group")
		insertExpenseFixture(t, pool, idgen.NewUUIDv7(), groupID, alice, true)

		_, err := update(alice, groupID, UpdateGroupInput{
			Name: "Expense Group", Currency: "USD", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
		})
		_ = assertAppError(t, err, 422, "group_currency_locked")
		if n := countRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND currency = 'EUR' AND version = 1`, groupID); n != 1 {
			t.Fatal("locked currency update mutated group")
		}
		if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'group_settings_changed'`, groupID); n != 0 {
			t.Fatalf("settings activity rows = %d, want 0", n)
		}
		// Updating other fields without changing currency still succeeds.
		updated, err := update(alice, groupID, UpdateGroupInput{
			Name: "Renamed", Currency: "EUR", Icon: "home", Color: 2, SimplifyDebts: true, BaseVersion: 1,
		})
		requireNoError(t, err, "update non-currency field")
		if updated.Version != 2 || updated.Name != "Renamed" {
			t.Fatalf("updated = %+v", updated)
		}
	})

	t.Run("settlement row locks currency", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, alice, groupID, "Settlement Group")
		insertMembershipFixture(t, pool, groupID, bob, "member", false)
		insertSettlementFixture(t, pool, idgen.NewUUIDv7(), groupID, alice, bob, false)

		_, err := update(alice, groupID, UpdateGroupInput{
			Name: "Settlement Group", Currency: "GBP", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
		})
		_ = assertAppError(t, err, 422, "group_currency_locked")
	})

	t.Run("soft-deleted settlement row locks currency", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, alice, groupID, "Deleted Settlement Group")
		insertMembershipFixture(t, pool, groupID, bob, "member", false)
		insertSettlementFixture(t, pool, idgen.NewUUIDv7(), groupID, alice, bob, true)

		_, err := update(alice, groupID, UpdateGroupInput{
			Name: "Deleted Settlement Group", Currency: "GBP", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
		})
		_ = assertAppError(t, err, 422, "group_currency_locked")
	})
}

func TestDeleteGroupOwnerSoftDeletesAndTombstones(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	member := idgen.NewUUIDv7()
	leftMember := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	insertProfileFixture(t, pool, member, "member@example.com", "Member")
	insertProfileFixture(t, pool, leftMember, "left@example.com", "Left")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")

	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Delete Me")
	insertMembershipFixture(t, pool, groupID, member, "member", false)
	insertMembershipFixture(t, pool, groupID, leftMember, "member", true)

	del := func(actor uuid.UUID, gid uuid.UUID, base int) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, actor, gid, base)
		})
	}

	// Non-owner active member is forbidden.
	_, err := del(member, groupID, 1)
	_ = assertAppError(t, err, 403, "forbidden")

	// Outsider and nonexistent groups are not_member.
	_, err = del(outsider, groupID, 1)
	_ = assertAppError(t, err, 404, "not_member")
	_, err = del(owner, idgen.NewUUIDv7(), 1)
	_ = assertAppError(t, err, 404, "not_member")

	// Stale version is a conflict with current_version and latest actor.
	_, err = del(owner, groupID, 9)
	ae := assertAppError(t, err, 409, "conflict_version")
	if ae.CurrentVersion == nil || *ae.CurrentVersion != 1 {
		t.Fatalf("delete conflict current_version = %v, want 1", ae.CurrentVersion)
	}
	if ae.ActorID == nil || *ae.ActorID != owner {
		t.Fatalf("delete conflict actor_id = %v, want %s", ae.ActorID, owner)
	}

	// Invalid base_version is rejected for an active owner.
	_, err = del(owner, groupID, 0)
	ae = assertAppError(t, err, 400, "validation_error")
	found := false
	for _, fe := range ae.FieldErrors {
		if fe.Field == "base_version" {
			found = true
		}
	}
	if !found {
		t.Fatalf("base_version validation errors = %+v", ae.FieldErrors)
	}

	// Left member cannot delete even if they were owner.
	leftOwnerGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, leftOwnerGroup, leftMember, "Left Owner Group", false)
	insertMembershipFixture(t, pool, leftOwnerGroup, leftMember, "owner", true)
	_, err = del(leftMember, leftOwnerGroup, 1)
	_ = assertAppError(t, err, 404, "not_member")

	deleted, err := del(owner, groupID, 1)
	requireNoError(t, err, "Delete group")
	if deleted.ID != groupID || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("deleted entity = %+v", deleted)
	}

	var groupVersion int
	var groupDeleted pgtype.Timestamptz
	requireNoError(t, pool.QueryRow(ctx, `SELECT version, deleted_at FROM groups WHERE id = $1`, groupID).Scan(&groupVersion, &groupDeleted), "load deleted group")
	if groupVersion != 2 || !groupDeleted.Valid {
		t.Fatalf("deleted group = version:%d deleted:%v", groupVersion, groupDeleted)
	}

	for _, userID := range []uuid.UUID{owner, member} {
		var v int
		var leftAt pgtype.Timestamptz
		requireNoError(t, pool.QueryRow(ctx,
			`SELECT version, left_at FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, userID).Scan(&v, &leftAt), "load left membership")
		if v != 2 || !leftAt.Valid {
			t.Fatalf("membership %s = version:%d left_at:%v, want version 2 left", userID, v, leftAt)
		}
	}
	// Rows are never hard deleted; the previously-left member is untouched.
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1`, groupID); n != 3 {
		t.Fatalf("group_members rows = %d, want 3", n)
	}
	var leftVersion int
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT version FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, leftMember).Scan(&leftVersion), "load prior left member")
	if leftVersion != 1 {
		t.Fatalf("prior left member version = %d, want unchanged 1", leftVersion)
	}

	active, err := store.New(pool).ListActiveMemberIDs(ctx, groupID)
	requireNoError(t, err, "list active member ids")
	if len(active) != 0 {
		t.Fatalf("active member ids = %v, want empty (left rows are not visible)", active)
	}

	// Delete change rows: group + each active group_member; no activity rows.
	if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group' AND op = 'delete' AND entity_id = $2 AND entity_version = 2 AND actor_id = $3`, groupID, groupID, owner); n != 1 {
		t.Fatalf("group delete change rows = %d, want 1", n)
	}
	for _, userID := range []uuid.UUID{owner, member} {
		if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'delete' AND entity_version = 2 AND actor_id = $3`, groupID, userID, owner); n != 1 {
			t.Fatalf("group_member delete change rows for %s = %d, want 1", userID, n)
		}
	}
	if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'delete'`, groupID, leftMember); n != 0 {
		t.Fatalf("prior left member delete change rows = %d, want 0", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("activity rows after delete = %d, want only group_created", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type <> 'group_created'`, groupID); n != 0 {
		t.Fatalf("unexpected post-create activity rows = %d", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != 0 {
		t.Fatalf("notification_outbox rows = %d, want 0", n)
	}

	// Deleted group is invisible: update and delete return not_member.
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (Group, error) {
		return Update(ctx, q, owner, groupID, UpdateGroupInput{
			Name: "After Delete", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 2,
		})
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = del(owner, groupID, 2)
	_ = assertAppError(t, err, 404, "not_member")
}

func TestDeleteGroupRejectsNonEmptyIncludingSoftDeletedRows(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	other := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	insertProfileFixture(t, pool, other, "other@example.com", "Other")

	del := func(gid uuid.UUID) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Delete(ctx, q, owner, gid, 1)
		})
	}

	t.Run("soft-deleted expense blocks delete", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, owner, groupID, "Expense Group")
		insertExpenseFixture(t, pool, idgen.NewUUIDv7(), groupID, owner, true)
		_, err := del(groupID)
		_ = assertAppError(t, err, 409, "group_not_empty")
		if n := countRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND deleted_at IS NULL AND version = 1`, groupID); n != 1 {
			t.Fatal("non-empty group was deleted")
		}
		if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL AND version = 1`, groupID); n != 1 {
			t.Fatal("non-empty group membership was marked left")
		}
		if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND op = 'delete'`, groupID); n != 0 {
			t.Fatalf("delete change rows = %d, want 0", n)
		}
	})

	t.Run("settlement blocks delete", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, owner, groupID, "Settlement Group")
		insertMembershipFixture(t, pool, groupID, other, "member", false)
		insertSettlementFixture(t, pool, idgen.NewUUIDv7(), groupID, owner, other, false)
		_, err := del(groupID)
		_ = assertAppError(t, err, 409, "group_not_empty")
	})

	t.Run("soft-deleted settlement blocks delete", func(t *testing.T) {
		groupID := idgen.NewUUIDv7()
		createGroupForTest(t, pool, owner, groupID, "Deleted Settlement Group")
		insertMembershipFixture(t, pool, groupID, other, "member", false)
		insertSettlementFixture(t, pool, idgen.NewUUIDv7(), groupID, owner, other, true)
		_, err := del(groupID)
		_ = assertAppError(t, err, 409, "group_not_empty")
	})
}

func TestGroupSettingsHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	createReq := CreateGroupInput{ID: userID, Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true}
	if _, err := Create(nilCtx, nil, userID, createReq); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, createReq); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, groupID, UpdateGroupInput{BaseVersion: 1}); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, groupID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}
}

func TestGroupSettingsDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	createReq := CreateGroupInput{ID: groupID, Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true}
	updateReq := UpdateGroupInput{Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1}
	if _, err := Create(ctx, q, userID, createReq); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, groupID, updateReq); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, groupID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
}
