package groups

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

// orderedUserID returns a deterministic UUIDv7-shaped id whose byte order
// matches n, so pairwise nested-loop tests can assert exact directions.
func orderedUserID(n byte) uuid.UUID {
	return uuid.UUID{0x01, 0x90, 0xf5, 0xe0, 0x00, 0x00, 0x70, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, n}
}

func insertLedgerExpense(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, deleted bool, payers, splits map[uuid.UUID]int64) {
	t.Helper()
	var total int64
	for _, amount := range payers {
		total += amount
	}
	if total == 0 {
		total = 1
	}
	_, err := pool.Exec(context.Background(),
		`INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by, deleted_at)
		 VALUES ($1, $2, 'Secret Pairwise Expense', $3, 'EUR', 'food_drink', '2026-12-19', 'exact', $4,
		         CASE WHEN $5 THEN now() ELSE NULL END)`,
		id, groupID, total, actor, deleted)
	requireNoError(t, err, "insert ledger expense fixture")
	for userID, amount := range payers {
		_, err := pool.Exec(context.Background(),
			`INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`,
			id, userID, amount)
		requireNoError(t, err, "insert expense payer fixture")
	}
	for userID, amount := range splits {
		_, err := pool.Exec(context.Background(),
			`INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`,
			id, userID, amount)
		requireNoError(t, err, "insert expense split fixture")
	}
}

func insertLedgerSettlement(t *testing.T, pool *pgxpool.Pool, id, groupID, from, to uuid.UUID, amount int64, deleted bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by, deleted_at)
		 VALUES ($1, $2, $3, $4, $5, 'EUR', '2026-12-19', 'Secret settlement note', $3,
		         CASE WHEN $6 THEN now() ELSE NULL END)`,
		id, groupID, from, to, amount, deleted)
	requireNoError(t, err, "insert ledger settlement fixture")
}

func setJoinedAt(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, joined time.Time) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`UPDATE group_members SET joined_at = $3 WHERE group_id = $1 AND user_id = $2`,
		groupID, userID, joined)
	requireNoError(t, err, "set joined_at fixture")
}

type memberChangeRow struct {
	Seq        int64
	EntityType string
	EntityID   uuid.UUID
	Op         string
	Version    int
	ActorID    uuid.UUID
}

func queryMemberChanges(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID) []memberChangeRow {
	t.Helper()
	rows, err := pool.Query(context.Background(),
		`SELECT seq, entity_type, entity_id, op, entity_version, actor_id
		 FROM change_log WHERE group_id = $1 ORDER BY seq`, groupID)
	requireNoError(t, err, "query change log")
	defer rows.Close()
	var out []memberChangeRow
	for rows.Next() {
		var r memberChangeRow
		requireNoError(t, rows.Scan(&r.Seq, &r.EntityType, &r.EntityID, &r.Op, &r.Version, &r.ActorID), "scan change row")
		out = append(out, r)
	}
	requireNoError(t, rows.Err(), "iterate change rows")
	return out
}

func loadMembership(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID) (role string, muted bool, leftAt pgtype.Timestamptz, joinedAt pgtype.Timestamptz, version int) {
	t.Helper()
	requireNoError(t, pool.QueryRow(context.Background(),
		`SELECT role, muted, left_at, joined_at, version FROM group_members WHERE group_id = $1 AND user_id = $2`,
		groupID, userID).Scan(&role, &muted, &leftAt, &joinedAt, &version), "load membership")
	return role, muted, leftAt, joinedAt, version
}

func loadLatestOutbox(t *testing.T, pool *pgxpool.Pool, groupID uuid.UUID, typ string) (uuid.UUID, map[string]any) {
	t.Helper()
	var actorID uuid.UUID
	var raw []byte
	requireNoError(t, pool.QueryRow(context.Background(),
		`SELECT actor_id, payload FROM notification_outbox
		 WHERE group_id = $1 AND type = $2 ORDER BY id DESC LIMIT 1`,
		groupID, typ).Scan(&actorID, &raw), "load outbox row")
	var payload map[string]any
	requireNoError(t, json.Unmarshal(raw, &payload), "decode outbox payload")
	return actorID, payload
}

func makeSharedGroup(t *testing.T, pool *pgxpool.Pool, owner uuid.UUID, users ...uuid.UUID) uuid.UUID {
	t.Helper()
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Shared Active Group")
	for _, userID := range users {
		if userID == owner {
			continue
		}
		insertMembershipFixture(t, pool, groupID, userID, "member", false)
	}
	return groupID
}

func TestAddMemberRequiresSharedActiveGroup(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob Secretname")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")

	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Main Group")

	add := func(actor, gid, target uuid.UUID) (GroupMember, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
			return AddMember(ctx, q, actor, gid, target)
		})
	}

	// Bob shares no active group with Alice yet.
	_, err := add(alice, groupID, bob)
	_ = assertAppError(t, err, 404, "not_found")
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, bob); n != 0 {
		t.Fatalf("hidden target membership rows = %d, want 0", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_joined'`, groupID); n != 0 {
		t.Fatalf("rejected add activity rows = %d, want 0", n)
	}
	// Nonexistent target is also a generic not_found, not an internal error.
	_, err = add(alice, groupID, idgen.NewUUIDv7())
	_ = assertAppError(t, err, 404, "not_found")

	// A shared group only counts while both memberships are active and the
	// group is not soft-deleted.
	leftShared := makeSharedGroup(t, pool, alice, bob)
	if _, err := pool.Exec(ctx, `UPDATE group_members SET left_at = now() WHERE group_id = $1 AND user_id = $2`, leftShared, bob); err != nil {
		t.Fatalf("mark shared membership left: %v", err)
	}
	_, err = add(alice, groupID, bob)
	_ = assertAppError(t, err, 404, "not_found")

	deletedShared := makeSharedGroup(t, pool, alice, bob)
	if _, err := pool.Exec(ctx, `UPDATE groups SET deleted_at = now() WHERE id = $1`, deletedShared); err != nil {
		t.Fatalf("soft delete shared group: %v", err)
	}
	_, err = add(alice, groupID, bob)
	_ = assertAppError(t, err, 404, "not_found")

	// Active shared group allows the add.
	shared := makeSharedGroup(t, pool, alice, bob)
	_ = shared

	// A non-member caller cannot add anyone and gets not_member.
	_, err = add(outsider, groupID, bob)
	_ = assertAppError(t, err, 404, "not_member")

	member, err := add(alice, groupID, bob)
	requireNoError(t, err, "AddMember")
	if member.GroupID != groupID || member.UserID != bob || member.Role != "member" || member.Muted || member.LeftAt != nil || member.Version != 1 {
		t.Fatalf("added membership = %+v", member)
	}
	assertUTCTimestamp(t, member.JoinedAt, "joined_at")
	assertUTCTimestamp(t, member.UpdatedAt, "updated_at")

	role, muted, leftAt, joinAt, version := loadMembership(t, pool, groupID, bob)
	if role != "member" || muted || leftAt.Valid || !joinAt.Valid || version != 1 {
		t.Fatalf("stored membership = role:%q muted:%v left:%v joined:%v version:%d", role, muted, leftAt, joinAt, version)
	}

	changes := queryMemberChanges(t, pool, groupID)
	var memberChange, activityChange *memberChangeRow
	for i := range changes {
		switch changes[i].EntityType {
		case "group_member":
			if changes[i].EntityID == bob {
				memberChange = &changes[i]
			}
		case "activity":
			activityChange = &changes[i]
		}
	}
	if memberChange == nil || memberChange.Op != "upsert" || memberChange.Version != 1 || memberChange.ActorID != alice {
		t.Fatalf("group_member change row = %+v", memberChange)
	}
	if activityChange == nil || activityChange.Op != "upsert" || activityChange.Version != 1 || activityChange.ActorID != bob {
		t.Fatalf("activity change row = %+v, want actor = joined user", activityChange)
	}

	var activityID uuid.UUID
	var activityActor uuid.UUID
	var payloadBytes []byte
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT id, actor_id, payload FROM activity WHERE group_id = $1 AND type = 'member_joined'`,
		groupID).Scan(&activityID, &activityActor, &payloadBytes), "load member_joined activity")
	if activityID != activityChange.EntityID || activityActor != bob {
		t.Fatalf("activity = id:%s actor:%s, want id:%s actor:%s", activityID, activityActor, activityChange.EntityID, bob)
	}
	var activityPayload map[string]any
	requireNoError(t, json.Unmarshal(payloadBytes, &activityPayload), "decode member_joined payload")
	if len(activityPayload) != 1 || activityPayload["user_id"] != bob.String() {
		t.Fatalf("member_joined payload = %#v", activityPayload)
	}

	outboxActor, outboxPayload := loadLatestOutbox(t, pool, groupID, "member_joined")
	if outboxActor != bob {
		t.Fatalf("outbox actor_id = %s, want joined user %s", outboxActor, bob)
	}
	if outboxPayload["user_id"] != bob.String() || outboxPayload["group_id"] != groupID.String() {
		t.Fatalf("outbox payload = %#v", outboxPayload)
	}
	if seq, ok := outboxPayload["seq"].(float64); !ok || int64(seq) != activityChange.Seq {
		t.Fatalf("outbox seq = %#v, want %d", outboxPayload["seq"], activityChange.Seq)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != 1 {
		t.Fatalf("outbox rows = %d, want 1", n)
	}
}

func TestAddMemberExistingActiveReturnsUnchanged(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Trip")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	makeSharedGroup(t, pool, alice, bob)

	changesBefore := len(queryMemberChanges(t, pool, groupID))
	activityBefore := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBefore := countRows(t, pool, `SELECT count(*) FROM notification_outbox`)

	member, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return AddMember(ctx, q, alice, groupID, bob)
	})
	requireNoError(t, err, "AddMember existing")
	if member.UserID != bob || member.Role != "member" || member.Version != 1 || member.Muted {
		t.Fatalf("existing membership = %+v", member)
	}
	if n := len(queryMemberChanges(t, pool, groupID)); n != changesBefore {
		t.Fatalf("change_log rows = %d, want unchanged %d", n, changesBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBefore {
		t.Fatalf("activity rows = %d, want unchanged %d", n, activityBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != outboxBefore {
		t.Fatalf("outbox rows = %d, want unchanged %d", n, outboxBefore)
	}
	_, _, _, _, version := loadMembership(t, pool, groupID, bob)
	if version != 1 {
		t.Fatalf("existing membership version = %d, want 1", version)
	}
}

func TestAddMemberRejoinsLeftMembership(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Trip")
	makeSharedGroup(t, pool, alice, bob)

	// Previously left, muted membership with an older version.
	insertMembershipFixture(t, pool, groupID, bob, "member", true)
	if _, err := pool.Exec(ctx,
		`UPDATE group_members SET muted = true, version = 2 WHERE group_id = $1 AND user_id = $2`,
		groupID, bob); err != nil {
		t.Fatalf("prepare left membership fixture: %v", err)
	}
	var joinedBefore pgtype.Timestamptz
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT joined_at FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, bob).Scan(&joinedBefore), "load joined_at before")

	member, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return AddMember(ctx, q, alice, groupID, bob)
	})
	requireNoError(t, err, "rejoin AddMember")
	if member.GroupID != groupID || member.UserID != bob || member.Role != "member" || member.Muted || member.LeftAt != nil || member.Version != 3 {
		t.Fatalf("reactivated membership = %+v", member)
	}
	role, muted, leftAt, joinedAfter, version := loadMembership(t, pool, groupID, bob)
	if role != "member" || muted || leftAt.Valid || version != 3 {
		t.Fatalf("stored reactivation = role:%q muted:%v left:%v version:%d", role, muted, leftAt, version)
	}
	if joinedAfter.Valid != joinedBefore.Valid {
		t.Fatalf("joined_at validity changed: %v -> %v", joinedBefore.Valid, joinedAfter.Valid)
	}

	changes := queryMemberChanges(t, pool, groupID)
	foundNotify := false
	for _, ch := range changes {
		if ch.EntityType == "group_member" && ch.EntityID == bob && ch.Op == "upsert" && ch.Version == 3 && ch.ActorID == alice {
			foundNotify = true
		}
	}
	if !foundNotify {
		t.Fatalf("missing reactivation change row: %+v", changes)
	}
	var activityActor uuid.UUID
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT actor_id FROM activity WHERE group_id = $1 AND type = 'member_joined'`, groupID).Scan(&activityActor), "load rejoin activity")
	if activityActor != bob {
		t.Fatalf("rejoin activity actor = %s, want %s", activityActor, bob)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1 AND type = 'member_joined'`, groupID); n != 1 {
		t.Fatalf("rejoin outbox rows = %d, want 1", n)
	}
}

func TestAddMemberLimit64(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Crowded Trip")

	// Alice plus 62 fixtures = 63 active members.
	for i := 0; i < 62; i++ {
		userID := idgen.NewUUIDv7()
		insertProfileFixture(t, pool, userID, fmt.Sprintf("filler%d@example.com", i), "Filler")
		insertMembershipFixture(t, pool, groupID, userID, "member", false)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 63 {
		t.Fatalf("active members before add = %d, want 63", n)
	}

	target := idgen.NewUUIDv7()
	nextTarget := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, target, "target@example.com", "Target")
	insertProfileFixture(t, pool, nextTarget, "next@example.com", "Next")
	makeSharedGroup(t, pool, alice, target, nextTarget)

	add := func(userID uuid.UUID) (GroupMember, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
			return AddMember(ctx, q, alice, groupID, userID)
		})
	}

	member, err := add(target)
	requireNoError(t, err, "add 64th member")
	if member.Version != 1 || member.Role != "member" {
		t.Fatalf("64th member = %+v", member)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 64 {
		t.Fatalf("active members at limit = %d, want 64", n)
	}

	changesAtLimit := len(queryMemberChanges(t, pool, groupID))
	activityAtLimit := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxAtLimit := countRows(t, pool, `SELECT count(*) FROM notification_outbox`)

	_, err = add(nextTarget)
	_ = assertAppError(t, err, 409, "member_limit_reached")
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, nextTarget); n != 0 {
		t.Fatalf("rejected member row = %d, want 0", n)
	}
	if n := len(queryMemberChanges(t, pool, groupID)); n != changesAtLimit {
		t.Fatalf("change rows after limit rejection = %d, want %d", n, changesAtLimit)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityAtLimit {
		t.Fatalf("activity rows after limit rejection = %d, want %d", n, activityAtLimit)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != outboxAtLimit {
		t.Fatalf("outbox rows after limit rejection = %d, want %d", n, outboxAtLimit)
	}

	// Adding an already-active member at the limit remains a no-op.
	existing, err := add(alice)
	requireNoError(t, err, "add existing active at limit")
	if existing.UserID != alice || existing.Role != "owner" || existing.Version != 1 {
		t.Fatalf("existing active at limit = %+v", existing)
	}
}

func TestAddMemberConcurrentLimitRespected(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Race Trip")
	for i := 0; i < 62; i++ {
		userID := idgen.NewUUIDv7()
		insertProfileFixture(t, pool, userID, fmt.Sprintf("race%d@example.com", i), "Race")
		insertMembershipFixture(t, pool, groupID, userID, "member", false)
	}
	targetA := idgen.NewUUIDv7()
	targetB := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, targetA, "targeta@example.com", "Target A")
	insertProfileFixture(t, pool, targetB, "targetb@example.com", "Target B")
	makeSharedGroup(t, pool, alice, targetA, targetB)

	targets := []uuid.UUID{targetA, targetB}
	errs := make([]error, len(targets))
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range targets {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			<-start
			_, errs[i] = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
				return AddMember(ctx, q, alice, groupID, targets[i])
			})
		}(i)
	}
	close(start)
	wg.Wait()

	successes, limits := 0, 0
	for _, err := range errs {
		if err == nil {
			successes++
			continue
		}
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Status != 409 || ae.Code != "member_limit_reached" {
			t.Fatalf("concurrent add error = %v, want member_limit_reached", err)
		}
		limits++
	}
	if successes != 1 || limits != 1 {
		t.Fatalf("concurrent adds success=%d limited=%d, want 1/1 (errs=%v)", successes, limits, errs)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 64 {
		t.Fatalf("active members after concurrent adds = %d, want 64", n)
	}
}

func TestLeaveZeroBalanceAllowedAndChangeRows(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	carol := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	insertProfileFixture(t, pool, carol, "carol@example.com", "Carol")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Trip")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	insertMembershipFixture(t, pool, groupID, carol, "member", false)

	leave := func(actor, target uuid.UUID) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Leave(ctx, q, actor, groupID, target)
		})
	}

	// Non-owner removing another member is forbidden before touching rows.
	_, err := leave(bob, carol)
	_ = assertAppError(t, err, 403, "forbidden")
	role, _, leftAt, _, version := loadMembership(t, pool, groupID, carol)
	if role != "member" || leftAt.Valid || version != 1 {
		t.Fatalf("forbidden removal mutated target: role:%q left:%v version:%d", role, leftAt, version)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_left'`, groupID); n != 0 {
		t.Fatalf("forbidden removal activity rows = %d, want 0", n)
	}

	// Owner removing a non-member target returns generic not_member.
	_, err = leave(alice, idgen.NewUUIDv7())
	_ = assertAppError(t, err, 404, "not_member")

	// Bob leaves himself with zero balance.
	deleted, err := leave(bob, bob)
	requireNoError(t, err, "Leave self")
	if deleted.ID != bob || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("deleted entity = %+v", deleted)
	}
	role, muted, leftAt, _, version := loadMembership(t, pool, groupID, bob)
	if role != "member" || muted || !leftAt.Valid || version != 2 {
		t.Fatalf("left membership = role:%q muted:%v left:%v version:%d", role, muted, leftAt, version)
	}
	// Membership rows are never hard deleted.
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND user_id = $2`, groupID, bob); n != 1 {
		t.Fatalf("membership row count after leave = %d, want 1", n)
	}

	changes := queryMemberChanges(t, pool, groupID)
	var deleteChange *memberChangeRow
	var activityChangeSeq int64
	var activityID uuid.UUID
	for _, ch := range changes {
		if ch.EntityType == "group_member" && ch.EntityID == bob && ch.Op == "delete" {
			c := ch
			deleteChange = &c
		}
		if ch.EntityType == "activity" {
			activityChangeSeq = ch.Seq
			activityID = ch.EntityID
		}
	}
	if deleteChange == nil || deleteChange.Version != 2 || deleteChange.ActorID != bob {
		t.Fatalf("leave change row = %+v", deleteChange)
	}
	var activityActor uuid.UUID
	var activityType string
	var payloadBytes []byte
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT type, actor_id, payload FROM activity WHERE id = $1`, activityID).Scan(&activityType, &activityActor, &payloadBytes), "load leave activity")
	if activityType != "member_left" || activityActor != bob {
		t.Fatalf("leave activity = type:%q actor:%s", activityType, activityActor)
	}
	var payload map[string]any
	requireNoError(t, json.Unmarshal(payloadBytes, &payload), "decode member_left payload")
	if len(payload) != 1 || payload["user_id"] != bob.String() {
		t.Fatalf("member_left payload = %#v", payload)
	}
	if activityChangeSeq == 0 {
		t.Fatal("missing activity change row for member_left")
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != 0 {
		t.Fatalf("member_left outbox rows = %d, want 0", n)
	}

	// Left target is hidden: another leave is not_member.
	_, err = leave(bob, bob)
	_ = assertAppError(t, err, 404, "not_member")

	// Owner removes zero-balance Carol; change actor is the caller.
	deleted, err = leave(alice, carol)
	requireNoError(t, err, "owner remove carol")
	if deleted.ID != carol || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("removed carol = %+v", deleted)
	}
	if n := countRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'delete' AND entity_version = 2 AND actor_id = $3`,
		groupID, carol, alice); n != 1 {
		t.Fatalf("owner removal change rows = %d, want 1", n)
	}
	var carolLeftActor uuid.UUID
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT actor_id FROM activity WHERE group_id = $1 AND type = 'member_left' AND payload->>'user_id' = $2`,
		groupID, carol.String()).Scan(&carolLeftActor), "load owner removal activity")
	if carolLeftActor != alice {
		t.Fatalf("owner removal activity actor = %s, want %s", carolLeftActor, alice)
	}

	// A non-member caller cannot remove anyone from the group.
	outsider := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	_, err = leave(outsider, alice)
	_ = assertAppError(t, err, 404, "not_member")
}

func TestLeaveRejectsNonZeroBalanceIncludingSoftDeletedRowsExcluded(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Balance Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)

	// Alice paid 1000 split equally: Bob owes Alice 500.
	insertLedgerExpense(t, pool, idgen.NewUUIDv7(), groupID, alice, false,
		map[uuid.UUID]int64{alice: 1000},
		map[uuid.UUID]int64{alice: 500, bob: 500})

	leave := func(actor, target uuid.UUID) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Leave(ctx, q, actor, groupID, target)
		})
	}
	_, err := leave(bob, bob)
	ae := assertAppError(t, err, 409, "balance_not_zero")
	for _, secret := range []string{"Secret Pairwise Expense", "Secret Lunch Expense", "500", "1000", "alice@example.com", "Bob"} {
		if strings.Contains(ae.Error(), secret) || strings.Contains(ae.Detail, secret) {
			t.Errorf("balance_not_zero leaked %q: %v / %q", secret, ae.Error(), ae.Detail)
		}
	}
	// Owner cannot remove a non-zero member either.
	_, err = leave(alice, bob)
	_ = assertAppError(t, err, 409, "balance_not_zero")
	role, _, leftAt, _, version := loadMembership(t, pool, groupID, bob)
	if role != "member" || leftAt.Valid || version != 1 {
		t.Fatalf("rejected leave mutated membership: role:%q left:%v version:%d", role, leftAt, version)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_left'`, groupID); n != 0 {
		t.Fatalf("rejected leave activity rows = %d, want 0", n)
	}

	// A soft-deleted settlement cannot clear the active balance, while a
	// soft-deleted expense cannot create one.
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, bob, alice, 500, true)
	_, err = leave(bob, bob)
	_ = assertAppError(t, err, 409, "balance_not_zero")

	// Active settlement clears the edge; soft-deleted expense is ignored.
	insertLedgerExpense(t, pool, idgen.NewUUIDv7(), groupID, alice, true,
		map[uuid.UUID]int64{alice: 900},
		map[uuid.UUID]int64{bob: 900})
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, bob, alice, 500, false)
	deleted, err := leave(bob, bob)
	requireNoError(t, err, "leave after settlement")
	if deleted.ID != bob || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("leave after settlement = %+v", deleted)
	}
}

func TestLeavePairwiseMultiPayerAndReversedSettlement(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	u1, u2, u3 := orderedUserID(1), orderedUserID(2), orderedUserID(3)
	insertProfileFixture(t, pool, u1, "u1@example.com", "User One")
	insertProfileFixture(t, pool, u2, "u2@example.com", "User Two")
	insertProfileFixture(t, pool, u3, "u3@example.com", "User Three")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, u1, groupID, "Pairwise Group")
	insertMembershipFixture(t, pool, groupID, u2, "member", false)
	insertMembershipFixture(t, pool, groupID, u3, "member", false)

	// Same pattern as the shared pairwise fixture: multi-payer nested loop.
	// Net: Pair{u1,u2}=-4 (u2 owes u1 4), Pair{u1,u3}=1 (u1 owes u3 1),
	// Pair{u2,u3}=-5 (u3 owes u2 5).
	insertLedgerExpense(t, pool, idgen.NewUUIDv7(), groupID, u1, false,
		map[uuid.UUID]int64{u1: 15, u2: 5},
		map[uuid.UUID]int64{u1: 10, u2: 5, u3: 5})
	insertLedgerExpense(t, pool, idgen.NewUUIDv7(), groupID, u1, false,
		map[uuid.UUID]int64{u1: 1, u2: 1, u3: 1},
		map[uuid.UUID]int64{u1: 3})

	leave := func(actor, target uuid.UUID) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Leave(ctx, q, actor, groupID, target)
		})
	}

	// u3 owes both u2 (5) and u1 (1).
	_, err := leave(u3, u3)
	_ = assertAppError(t, err, 409, "balance_not_zero")

	// Reversed settlement: u1 pays u3 2 even though u1 owed only 1, which
	// reverses the u1-u3 edge (u3 now owes u1 1).
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, u1, u3, 2, false)
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, u3, u2, 5, false)
	// Soft-deleted settlement must not clear u3's remaining debt.
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, u3, u1, 1, true)
	_, err = leave(u3, u3)
	_ = assertAppError(t, err, 409, "balance_not_zero")

	// Active u3 -> u1 settlement of 1 clears the reversed edge.
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, u3, u1, 1, false)
	deleted, err := leave(u3, u3)
	requireNoError(t, err, "leave u3 with reversed settlement")
	if deleted.ID != u3 || deleted.Version != 2 {
		t.Fatalf("u3 leave = %+v", deleted)
	}

	// u2 still owes u1 4; a soft-deleted settlement cannot clear that.
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, u2, u1, 4, true)
	_, err = leave(u2, u2)
	_ = assertAppError(t, err, 409, "balance_not_zero")
}

func TestLeaveAllowsSuccessiveZeroBalanceLeavesWithDepartedPayer(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice, bob, carol := idgen.NewUUIDv7(), idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	insertProfileFixture(t, pool, carol, "carol@example.com", "Carol")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Successive Leave Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	insertMembershipFixture(t, pool, groupID, carol, "member", false)

	// Bob pays 100 split evenly between Alice and Carol; Alice and Carol each
	// settle their 50 share to Bob, leaving every pairwise balance at zero.
	insertLedgerExpense(t, pool, idgen.NewUUIDv7(), groupID, bob, false,
		map[uuid.UUID]int64{bob: 100},
		map[uuid.UUID]int64{alice: 50, carol: 50})
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, alice, bob, 50, false)
	insertLedgerSettlement(t, pool, idgen.NewUUIDv7(), groupID, carol, bob, 50, false)

	leave := func(actor, target uuid.UUID) (DeletedEntity, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
			return Leave(ctx, q, actor, groupID, target)
		})
	}

	if _, err := leave(bob, bob); err != nil {
		t.Fatalf("Leave(bob) error = %v, want nil", err)
	}
	deleted, err := leave(carol, carol)
	requireNoError(t, err, "Leave(carol) after departed payer")
	if deleted.ID != carol || !deleted.Deleted {
		t.Fatalf("Leave(carol) = %+v, want deleted carol", deleted)
	}
	_, _, bobLeft, _, _ := loadMembership(t, pool, groupID, bob)
	_, _, carolLeft, _, _ := loadMembership(t, pool, groupID, carol)
	if !bobLeft.Valid || !carolLeft.Valid {
		t.Fatalf("left_at bob=%v carol=%v, want both left", bobLeft.Valid, carolLeft.Valid)
	}
}

func TestLeaveOwnerTransfersToEarliestJoinedActiveMember(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	// Fixed ids make the joined_at tie-break deterministic.
	memberEarlyLow := orderedUserID(0x11)
	memberEarlyHigh := orderedUserID(0x22)
	memberLate := orderedUserID(0x33)
	memberLeft := orderedUserID(0x01)
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	insertProfileFixture(t, pool, memberEarlyLow, "low@example.com", "Low")
	insertProfileFixture(t, pool, memberEarlyHigh, "high@example.com", "High")
	insertProfileFixture(t, pool, memberLate, "late@example.com", "Late")
	insertProfileFixture(t, pool, memberLeft, "left@example.com", "Left")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Owner Transfer Group")
	insertMembershipFixture(t, pool, groupID, memberLate, "member", false)
	insertMembershipFixture(t, pool, groupID, memberEarlyLow, "member", false)
	insertMembershipFixture(t, pool, groupID, memberEarlyHigh, "member", false)
	insertMembershipFixture(t, pool, groupID, memberLeft, "member", true)

	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	setJoinedAt(t, pool, groupID, owner, base)
	setJoinedAt(t, pool, groupID, memberLeft, base.Add(-time.Hour)) // ignored: left
	setJoinedAt(t, pool, groupID, memberLate, base.Add(3*time.Hour))
	setJoinedAt(t, pool, groupID, memberEarlyLow, base.Add(time.Hour))
	setJoinedAt(t, pool, groupID, memberEarlyHigh, base.Add(time.Hour))

	activityBefore := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBefore := countRows(t, pool, `SELECT count(*) FROM notification_outbox`)

	deleted, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Leave(ctx, q, owner, groupID, owner)
	})
	requireNoError(t, err, "owner leaves")
	if deleted.ID != owner || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("owner leave = %+v", deleted)
	}

	role, _, leftAt, _, version := loadMembership(t, pool, groupID, owner)
	if role != "owner" || !leftAt.Valid || version != 2 {
		t.Fatalf("former owner membership = role:%q left:%v version:%d", role, leftAt, version)
	}
	role, _, leftAt, _, version = loadMembership(t, pool, groupID, memberEarlyLow)
	if role != "owner" || leftAt.Valid || version != 2 {
		t.Fatalf("promoted member = role:%q left:%v version:%d, want owner v2", role, leftAt, version)
	}
	for _, untouched := range []uuid.UUID{memberEarlyHigh, memberLate} {
		role, _, _, _, version = loadMembership(t, pool, groupID, untouched)
		if role != "member" || version != 1 {
			t.Fatalf("other member %s = role:%q version:%d, want member v1", untouched, role, version)
		}
	}
	role, _, leftAt, _, version = loadMembership(t, pool, groupID, memberLeft)
	if role != "member" || !leftAt.Valid || version != 1 {
		t.Fatalf("prior left member = role:%q left:%v version:%d", role, leftAt, version)
	}

	// Promotion writes a group_member upsert change row and no extra activity.
	if n := countRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'upsert' AND entity_version = 2 AND actor_id = $3`,
		groupID, memberEarlyLow, owner); n != 1 {
		t.Fatalf("promotion change rows = %d, want 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBefore+1 {
		t.Fatalf("activity rows after owner leave = %d, want %d", n, activityBefore+1)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1 AND type = 'member_left'`, groupID); n != 1 {
		t.Fatalf("member_left activity rows = %d, want 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != outboxBefore {
		t.Fatalf("outbox rows after owner leave = %d, want %d", n, outboxBefore)
	}

	// The new owner can now remove/add; the old owner is not_member.
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return SetMuted(ctx, q, owner, groupID, true)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return SetMuted(ctx, q, memberEarlyLow, groupID, true)
	})
	requireNoError(t, err, "new owner muted")
}

func TestLeaveLastOwnerLeavesGroupWithoutActiveOwner(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Solo Group")

	deleted, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Leave(ctx, q, owner, groupID, owner)
	})
	requireNoError(t, err, "last member leaves")
	if deleted.ID != owner || !deleted.Deleted || deleted.Version != 2 {
		t.Fatalf("solo leave = %+v", deleted)
	}
	// Group still exists and is not soft-deleted, but has no active owner and
	// every subsequent member call returns not_member.
	if n := countRows(t, pool, `SELECT count(*) FROM groups WHERE id = $1 AND deleted_at IS NULL`, groupID); n != 1 {
		t.Fatalf("group rows after final leave = %d, want 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 0 {
		t.Fatalf("active members after final leave = %d, want 0", n)
	}
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (DeletedEntity, error) {
		return Leave(ctx, q, owner, groupID, owner)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return SetMuted(ctx, q, owner, groupID, false)
	})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
		return AddMember(ctx, q, owner, groupID, owner)
	})
	_ = assertAppError(t, err, 404, "not_member")
	if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'upsert' AND entity_version = 2`, groupID, owner); n != 0 {
		t.Fatalf("unexpected owner promotion change rows = %d, want 0", n)
	}
}

func TestSetMutedToggleVersionBumpAndNoActivity(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Mute Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	insertMembershipFixture(t, pool, groupID, outsider, "member", true)

	activityBefore := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBefore := countRows(t, pool, `SELECT count(*) FROM notification_outbox`)

	setMuted := func(actor uuid.UUID, gid uuid.UUID, muted bool) (GroupMember, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (GroupMember, error) {
			return SetMuted(ctx, q, actor, gid, muted)
		})
	}

	member, err := setMuted(bob, groupID, true)
	requireNoError(t, err, "mute true")
	if member.GroupID != groupID || member.UserID != bob || member.Role != "member" || !member.Muted || member.LeftAt != nil || member.Version != 2 {
		t.Fatalf("muted membership = %+v", member)
	}
	assertUTCTimestamp(t, member.JoinedAt, "joined_at")
	assertUTCTimestamp(t, member.UpdatedAt, "updated_at")
	_, muted, _, _, version := loadMembership(t, pool, groupID, bob)
	if !muted || version != 2 {
		t.Fatalf("stored muted membership = muted:%v version:%d", muted, version)
	}
	if n := countRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND op = 'upsert' AND entity_version = 2 AND actor_id = $2`,
		groupID, bob); n != 1 {
		t.Fatalf("mute change rows = %d, want 1", n)
	}

	// Toggling back (and even setting the same value) bumps the version.
	member, err = setMuted(bob, groupID, false)
	requireNoError(t, err, "mute false")
	if member.Muted || member.Version != 3 {
		t.Fatalf("unmuted membership = %+v", member)
	}
	member, err = setMuted(bob, groupID, false)
	requireNoError(t, err, "mute same value")
	if member.Muted || member.Version != 4 {
		t.Fatalf("repeat muted membership = %+v", member)
	}
	if n := countRows(t, pool,
		`SELECT count(*) FROM change_log WHERE group_id = $1 AND entity_type = 'group_member' AND entity_id = $2 AND entity_version = 4`,
		groupID, bob); n != 1 {
		t.Fatalf("repeat mute change rows = %d, want 1", n)
	}

	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBefore {
		t.Fatalf("activity rows after mute = %d, want unchanged %d", n, activityBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox`); n != outboxBefore {
		t.Fatalf("outbox rows after mute = %d, want unchanged %d", n, outboxBefore)
	}

	// Non-member, left member, deleted and nonexistent groups are 404 not_member.
	_, err = setMuted(outsider, groupID, true)
	_ = assertAppError(t, err, 404, "not_member")
	_, err = setMuted(idgen.NewUUIDv7(), groupID, true)
	_ = assertAppError(t, err, 404, "not_member")
	_, err = setMuted(bob, idgen.NewUUIDv7(), true)
	_ = assertAppError(t, err, 404, "not_member")
	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, alice, "Deleted Group", true)
	insertMembershipFixture(t, pool, deletedGroup, bob, "member", false)
	_, err = setMuted(bob, deletedGroup, true)
	_ = assertAppError(t, err, 404, "not_member")
	leftGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, leftGroup, alice, "Left Group", false)
	insertMembershipFixture(t, pool, leftGroup, bob, "member", true)
	_, err = setMuted(bob, leftGroup, true)
	_ = assertAppError(t, err, 404, "not_member")
}

func TestGroupMemberHelpersAndNilInputs(t *testing.T) {
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	leftAt := time.Date(2026, 12, 19, 12, 34, 56, 0, time.UTC)
	member := groupMemberFromStore(store.GroupMember{
		GroupID: groupID, UserID: userID, Role: "member",
		JoinedAt: pgtype.Timestamptz{Time: time.Date(2026, 12, 18, 0, 0, 0, 0, time.UTC), Valid: true},
		LeftAt:   pgtype.Timestamptz{Time: leftAt, Valid: true},
	})
	if member.LeftAt == nil || !member.LeftAt.Equal(leftAt) || member.LeftAt.Location() != time.UTC {
		t.Fatalf("groupMemberFromStore leftAt = %v, want %v UTC", member.LeftAt, leftAt)
	}
	if _, err := AddMember(nilCtx, nil, userID, groupID, otherID); err == nil {
		t.Fatal("AddMember(nil queries) error = nil")
	}
	if _, err := Leave(nilCtx, nil, userID, groupID, otherID); err == nil {
		t.Fatal("Leave(nil queries) error = nil")
	}
	if _, err := SetMuted(nilCtx, nil, userID, groupID, true); err == nil {
		t.Fatal("SetMuted(nil queries) error = nil")
	}
}

func TestGroupMemberDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	if _, err := AddMember(ctx, q, userID, groupID, otherID); err == nil {
		t.Fatal("AddMember(closed pool) error = nil")
	}
	if _, err := Leave(ctx, q, userID, groupID, otherID); err == nil {
		t.Fatal("Leave(closed pool) error = nil")
	}
	if _, err := SetMuted(ctx, q, userID, groupID, true); err == nil {
		t.Fatal("SetMuted(closed pool) error = nil")
	}
}
