package groups

import (
	"context"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func waitForGroupsBackendBlockedBy(t *testing.T, pool *pgxpool.Pool, blockerPID int32) {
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
	t.Fatalf("timed out waiting for operation blocked by pid %d", blockerPID)
}

func waitGroupsOperationError(t *testing.T, errCh <-chan error, label string) error {
	t.Helper()
	select {
	case err := <-errCh:
		return err
	case <-time.After(5 * time.Second):
		t.Fatalf("timed out waiting for %s", label)
		return nil
	}
}

func lockGroupRawForTest(t *testing.T, ctx context.Context, tx pgx.Tx, groupID uuid.UUID) int32 {
	t.Helper()
	var id uuid.UUID
	if err := tx.QueryRow(ctx, `SELECT id FROM groups WHERE id = $1 FOR UPDATE`, groupID).Scan(&id); err != nil {
		t.Fatalf("lock group raw: %v", err)
	}
	var pid int32
	if err := tx.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&pid); err != nil {
		t.Fatalf("read blocker pid: %v", err)
	}
	return pid
}

func TestUpdateRechecksMembershipAfterGroupLock(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice, bob := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Locked Update Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)

	blocker, err := pool.Begin(ctx)
	requireNoError(t, err, "begin blocker")
	defer func() { _ = blocker.Rollback(context.Background()) }()
	blockerPID := lockGroupRawForTest(t, ctx, blocker, groupID)
	blockerQ := store.New(blocker)

	errCh := make(chan error, 1)
	started := make(chan struct{})
	go func() {
		close(started)
		errCh <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := Update(ctx, q, bob, groupID, UpdateGroupInput{
				Name: "Renamed by removed member", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
			})
			return err
		})
	}()
	<-started
	waitForGroupsBackendBlockedBy(t, pool, blockerPID)
	if _, err := Leave(ctx, blockerQ, bob, groupID, bob); err != nil {
		t.Fatalf("blocker Leave(bob): %v", err)
	}
	requireNoError(t, blocker.Commit(ctx), "commit blocker")

	err = waitGroupsOperationError(t, errCh, "update")
	_ = assertAppError(t, err, 404, "not_member")
	var name string
	var version int
	var deleted bool
	requireNoError(t, pool.QueryRow(ctx, `SELECT name, version, deleted_at IS NOT NULL FROM groups WHERE id = $1`, groupID).Scan(&name, &version, &deleted), "query group")
	if name != "Locked Update Group" || version != 1 || deleted {
		t.Fatalf("group after rejected update = name:%q version:%d deleted:%v, want unchanged", name, version, deleted)
	}
}

func TestDeleteRechecksOwnerMembershipAfterGroupLock(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Locked Delete Group")

	blocker, err := pool.Begin(ctx)
	requireNoError(t, err, "begin blocker")
	defer func() { _ = blocker.Rollback(context.Background()) }()
	blockerPID := lockGroupRawForTest(t, ctx, blocker, groupID)
	blockerQ := store.New(blocker)

	errCh := make(chan error, 1)
	started := make(chan struct{})
	go func() {
		close(started)
		errCh <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := Delete(ctx, q, alice, groupID, 1)
			return err
		})
	}()
	<-started
	waitForGroupsBackendBlockedBy(t, pool, blockerPID)
	if _, err := Leave(ctx, blockerQ, alice, groupID, alice); err != nil {
		t.Fatalf("blocker Leave(alice): %v", err)
	}
	requireNoError(t, blocker.Commit(ctx), "commit blocker")

	err = waitGroupsOperationError(t, errCh, "delete")
	_ = assertAppError(t, err, 404, "not_member")
	var version int
	var deleted bool
	requireNoError(t, pool.QueryRow(ctx, `SELECT version, deleted_at IS NOT NULL FROM groups WHERE id = $1`, groupID).Scan(&version, &deleted), "query group")
	if version != 1 || deleted {
		t.Fatalf("group after rejected delete = version:%d deleted:%v, want live version 1", version, deleted)
	}
}

func TestCreateInviteRechecksMembershipAfterGroupLock(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice, bob := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Locked Invite Create Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)

	blocker, err := pool.Begin(ctx)
	requireNoError(t, err, "begin blocker")
	defer func() { _ = blocker.Rollback(context.Background()) }()
	blockerPID := lockGroupRawForTest(t, ctx, blocker, groupID)
	blockerQ := store.New(blocker)

	errCh := make(chan error, 1)
	go func() {
		errCh <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := CreateInvite(ctx, q, bob, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})
			return err
		})
	}()
	waitForGroupsBackendBlockedBy(t, pool, blockerPID)
	if _, err := Leave(ctx, blockerQ, bob, groupID, bob); err != nil {
		t.Fatalf("blocker Leave(bob): %v", err)
	}
	requireNoError(t, blocker.Commit(ctx), "commit blocker")

	err = waitGroupsOperationError(t, errCh, "create invite")
	_ = assertAppError(t, err, 404, "not_member")
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE group_id = $1`, groupID); n != 0 {
		t.Fatalf("invites after rejected create = %d, want 0", n)
	}
}

func TestRevokeInviteRechecksMembershipUnderInviteAndGroupLocks(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice, bob := idgen.NewUUIDv7(), idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Locked Invite Revoke Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	inviteID := idgen.NewUUIDv7()
	insertInviteFixture(t, pool, inviteID, groupID, alice, "revoke-lock-token", time.Now().Add(time.Hour), 1, 0, false)

	blocker, err := pool.Begin(ctx)
	requireNoError(t, err, "begin blocker")
	defer func() { _ = blocker.Rollback(context.Background()) }()
	var lockedInvite uuid.UUID
	requireNoError(t, blocker.QueryRow(ctx, `SELECT id FROM group_invites WHERE id = $1 FOR UPDATE`, inviteID).Scan(&lockedInvite), "lock invite raw")
	var blockerPID int32
	requireNoError(t, blocker.QueryRow(ctx, `SELECT pg_backend_pid()`).Scan(&blockerPID), "read blocker pid")
	blockerQ := store.New(blocker)

	errCh := make(chan error, 1)
	go func() {
		errCh <- store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			return RevokeInvite(ctx, q, bob, groupID, inviteID)
		})
	}()
	waitForGroupsBackendBlockedBy(t, pool, blockerPID)
	if _, err := Leave(ctx, blockerQ, bob, groupID, bob); err != nil {
		t.Fatalf("blocker Leave(bob): %v", err)
	}
	requireNoError(t, blocker.Commit(ctx), "commit blocker")

	err = waitGroupsOperationError(t, errCh, "revoke invite")
	_ = assertAppError(t, err, 404, "not_member")
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND revoked_at IS NULL`, inviteID); n != 1 {
		t.Fatalf("invite revoked row count = %d, want invite still unrevoked", n)
	}
}
