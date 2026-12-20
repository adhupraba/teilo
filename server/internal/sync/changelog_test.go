package sync

import (
	"context"
	"encoding/json"
	"errors"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

func setupChangeFixtures(t *testing.T) (*pgxpool.Pool, uuid.UUID, uuid.UUID) {
	t.Helper()
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	groupID := idgen.NewUUIDv7()
	if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 0, 'en')`, userID, "alice@example.com", "Alice"); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, $2, 'EUR', '', 0, true, $3)`, groupID, "Trip", userID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	return pool, userID, groupID
}

func listenConn(t *testing.T, pool *pgxpool.Pool, channel string) *pgx.Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	cfg := pool.Config().ConnConfig.Copy()
	conn, err := pgx.ConnectConfig(ctx, cfg)
	if err != nil {
		t.Fatalf("connect listener: %v", err)
	}
	t.Cleanup(func() { _ = conn.Close(context.Background()) })
	if _, err := conn.Exec(ctx, "LISTEN "+channel); err != nil {
		t.Fatalf("listen %s: %v", channel, err)
	}
	return conn
}

func TestAppendChangeInsertsRowNotifiesAndCollects(t *testing.T) {
	pool, userID, groupID := setupChangeFixtures(t)
	ctx := context.Background()
	entityID := idgen.NewUUIDv7()
	collector := &CommitEvents{}
	ctx = WithCommitCollector(ctx, collector)

	listener := listenConn(t, pool, "teilo_changes")

	var seq int64
	err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		seq, err = AppendChange(ctx, q, ChangeParam{
			GroupID:       groupID,
			EntityType:    "expense",
			EntityID:      entityID,
			Op:            "upsert",
			EntityVersion: 3,
			ActorID:       userID,
		})
		return err
	})
	if err != nil {
		t.Fatalf("AppendChange tx: %v", err)
	}
	if seq <= 0 {
		t.Fatalf("seq = %d, want positive", seq)
	}

	events := collector.Events()
	if len(events) != 1 {
		t.Fatalf("collector events = %d, want 1", len(events))
	}
	if events[0].Seq != seq || events[0].GroupID != groupID {
		t.Fatalf("collector event = %+v, want seq=%d group=%s", events[0], seq, groupID)
	}

	var gotGroup, gotEntity, gotActor uuid.UUID
	var gotType, gotOp string
	var gotVersion int
	err = pool.QueryRow(ctx, `SELECT group_id, entity_type, entity_id, op, entity_version, actor_id FROM change_log WHERE seq = $1`, seq).
		Scan(&gotGroup, &gotType, &gotEntity, &gotOp, &gotVersion, &gotActor)
	if err != nil {
		t.Fatalf("query change_log: %v", err)
	}
	if gotGroup != groupID || gotType != "expense" || gotEntity != entityID || gotOp != "upsert" || gotVersion != 3 || gotActor != userID {
		t.Fatalf("change_log row = (%s,%s,%s,%s,%d,%s), want fixture values", gotGroup, gotType, gotEntity, gotOp, gotVersion, gotActor)
	}

	waitCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	var payload struct {
		Seq    int64    `json:"seq"`
		Groups []string `json:"groups"`
	}
	for {
		notification, err := listener.WaitForNotification(waitCtx)
		if err != nil {
			t.Fatalf("wait for teilo_changes notification: %v", err)
		}
		if notification.Channel != "teilo_changes" {
			t.Fatalf("channel = %q, want teilo_changes", notification.Channel)
		}
		if err := json.Unmarshal([]byte(notification.Payload), &payload); err != nil {
			t.Fatalf("unmarshal notification payload %q: %v", notification.Payload, err)
		}
		// The LISTEN/NOTIFY channel is database-wide; sibling test packages may
		// emit notifications concurrently. Keep waiting for this test's group.
		if len(payload.Groups) == 1 && payload.Groups[0] == groupID.String() {
			break
		}
	}
	if payload.Seq != seq {
		t.Fatalf("notification seq = %d, want %d", payload.Seq, seq)
	}
	if len(payload.Groups) != 1 || payload.Groups[0] != groupID.String() {
		t.Fatalf("notification groups = %v, want [%s]", payload.Groups, groupID)
	}
}

func TestAppendChangeWithoutCollectorDoesNotPanic(t *testing.T) {
	pool, userID, groupID := setupChangeFixtures(t)
	ctx := context.Background()
	entityID := idgen.NewUUIDv7()
	if err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
		_, err := AppendChange(ctx, q, ChangeParam{
			GroupID:       groupID,
			EntityType:    "group",
			EntityID:      entityID,
			Op:            "upsert",
			EntityVersion: 1,
			ActorID:       userID,
		})
		return err
	}); err != nil {
		t.Fatalf("AppendChange without collector: %v", err)
	}
}

func TestAppendChangeRejectsNilQueries(t *testing.T) {
	if _, err := AppendChange(context.Background(), nil, ChangeParam{}); err == nil {
		t.Fatal("AppendChange(nil) error = nil, want error")
	}
}

// TestAppendChangeSerializesTransactions proves the transaction-scoped
// advisory lock prevents sequence allocation order from inverting relative to
// commit order: a second transaction calling AppendChange blocks until the
// first transaction holding the lock commits.
func TestAppendChangeSerializesTransactions(t *testing.T) {
	pool, userID, groupID := setupChangeFixtures(t)
	baseCtx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	tx1, err := pool.Begin(baseCtx)
	if err != nil {
		t.Fatalf("begin tx1: %v", err)
	}
	defer func() { _ = tx1.Rollback(context.Background()) }()

	seq1, err := AppendChange(baseCtx, store.New(tx1), ChangeParam{
		GroupID:       groupID,
		EntityType:    "group",
		EntityID:      idgen.NewUUIDv7(),
		Op:            "upsert",
		EntityVersion: 1,
		ActorID:       userID,
	})
	if err != nil {
		t.Fatalf("AppendChange tx1: %v", err)
	}

	type result struct {
		seq int64
		err error
		tx  pgx.Tx
	}
	started := make(chan struct{})
	done := make(chan result, 1)
	go func() {
		tx2, err := pool.Begin(baseCtx)
		if err != nil {
			done <- result{err: err}
			return
		}
		close(started)
		seq2, err := AppendChange(baseCtx, store.New(tx2), ChangeParam{
			GroupID:       groupID,
			EntityType:    "group",
			EntityID:      idgen.NewUUIDv7(),
			Op:            "upsert",
			EntityVersion: 1,
			ActorID:       userID,
		})
		if err != nil {
			_ = tx2.Rollback(context.Background())
			done <- result{err: err}
			return
		}
		done <- result{seq: seq2, tx: tx2}
	}()

	select {
	case <-started:
	case <-time.After(3 * time.Second):
		t.Fatal("second transaction did not begin")
	}

	select {
	case got := <-done:
		t.Fatalf("second AppendChange completed before first transaction committed: seq=%d err=%v", got.seq, got.err)
	case <-time.After(250 * time.Millisecond):
	}

	if err := tx1.Commit(baseCtx); err != nil {
		t.Fatalf("commit tx1: %v", err)
	}

	var got result
	select {
	case got = <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("second AppendChange did not resume after first commit")
	}
	if got.err != nil {
		if errors.Is(got.err, context.DeadlineExceeded) {
			t.Fatalf("second AppendChange timed out: %v", got.err)
		}
		t.Fatalf("AppendChange tx2: %v", got.err)
	}
	if got.tx == nil {
		t.Fatal("second transaction missing")
	}
	if err := got.tx.Commit(baseCtx); err != nil {
		t.Fatalf("commit tx2: %v", err)
	}
	if got.seq <= seq1 {
		t.Fatalf("seq2 = %d, want > seq1 = %d", got.seq, seq1)
	}
}

// TestConcurrentOverlappingChangesNotSkipped proves the advisory lock also
// protects pull cursors when two multi-statement mutation transactions overlap:
// the second transaction's change_log allocation waits for the first to commit,
// so a cursor derived from a pull after the first commit can never skip an
// earlier sequence that commits later.
func TestConcurrentOverlappingChangesNotSkipped(t *testing.T) {
	pool, userID, groupID := setupChangeFixtures(t)
	baseCtx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if _, err := pool.Exec(baseCtx, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`, groupID, userID); err != nil {
		t.Fatalf("insert membership: %v", err)
	}

	insertExpense := func(ctx context.Context, tx pgx.Tx, id uuid.UUID, description string) error {
		if _, err := tx.Exec(ctx, `
			INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
			VALUES ($1, $2, $3, 1000, 'EUR', 'food_drink', '2026-12-19', 'equal', $4)`,
			id, groupID, description, userID); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 1000)`, id, userID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, 1000)`, id, userID)
		return err
	}

	tx1, err := pool.Begin(baseCtx)
	if err != nil {
		t.Fatalf("begin tx1: %v", err)
	}
	defer func() { _ = tx1.Rollback(context.Background()) }()
	expense1 := idgen.NewUUIDv7()
	if err := insertExpense(baseCtx, tx1, expense1, "First concurrent expense"); err != nil {
		t.Fatalf("tx1 multi-statement write: %v", err)
	}
	seq1, err := AppendChange(baseCtx, store.New(tx1), ChangeParam{
		GroupID:       groupID,
		EntityType:    "expense",
		EntityID:      expense1,
		Op:            "upsert",
		EntityVersion: 1,
		ActorID:       userID,
	})
	if err != nil {
		t.Fatalf("AppendChange tx1: %v", err)
	}

	type tx2Result struct {
		seq int64
		err error
	}
	aboutToAppend := make(chan struct{})
	allocated := make(chan tx2Result, 1)
	commitDone := make(chan error, 1)
	allowCommit := make(chan struct{})
	go func() {
		tx2, err := pool.Begin(baseCtx)
		if err != nil {
			commitDone <- err
			return
		}
		defer func() { _ = tx2.Rollback(context.Background()) }()
		expense2 := idgen.NewUUIDv7()
		if err := insertExpense(baseCtx, tx2, expense2, "Second concurrent expense"); err != nil {
			commitDone <- err
			return
		}
		close(aboutToAppend)
		seq2, err := AppendChange(baseCtx, store.New(tx2), ChangeParam{
			GroupID:       groupID,
			EntityType:    "expense",
			EntityID:      expense2,
			Op:            "upsert",
			EntityVersion: 1,
			ActorID:       userID,
		})
		if err != nil {
			commitDone <- err
			return
		}
		allocated <- tx2Result{seq: seq2}
		select {
		case <-allowCommit:
		case <-baseCtx.Done():
			commitDone <- baseCtx.Err()
			return
		}
		commitDone <- tx2.Commit(baseCtx)
	}()

	select {
	case <-aboutToAppend:
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not reach AppendChange")
	}
	select {
	case got := <-allocated:
		t.Fatalf("tx2 allocated change_log seq %d before tx1 committed (err=%v)", got.seq, got.err)
	case <-time.After(250 * time.Millisecond):
	}

	// No pull can observe uncommitted rows while tx1 holds the lock.
	visibleBeforeCommit, err := store.New(pool).GetChangeLogVisible(baseCtx, store.GetChangeLogVisibleParams{
		Cursor: 0, UserID: userID, RowLimit: 100,
	})
	if err != nil {
		t.Fatalf("pull while tx1 open: %v", err)
	}
	if len(visibleBeforeCommit) != 0 {
		t.Fatalf("visible rows before commit = %d, want 0", len(visibleBeforeCommit))
	}

	if err := tx1.Commit(baseCtx); err != nil {
		t.Fatalf("commit tx1: %v", err)
	}

	var seq2 int64
	select {
	case got := <-allocated:
		if got.err != nil {
			t.Fatalf("AppendChange tx2: %v", got.err)
		}
		seq2 = got.seq
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not allocate seq after tx1 committed")
	}
	if seq2 <= seq1 {
		t.Fatalf("seq2 = %d, want > seq1 = %d", seq2, seq1)
	}

	// Pull after tx1 commits but before tx2 commits: only seq1 is visible,
	// and the cursor advances to seq1 (not seq2).
	firstPull, err := store.New(pool).GetChangeLogVisible(baseCtx, store.GetChangeLogVisibleParams{
		Cursor: 0, UserID: userID, RowLimit: 100,
	})
	if err != nil {
		t.Fatalf("pull after tx1 commit: %v", err)
	}
	if len(firstPull) != 1 || firstPull[0].Seq != seq1 {
		t.Fatalf("pull after tx1 commit = %+v, want only seq %d", firstPull, seq1)
	}
	cursor := firstPull[0].Seq

	close(allowCommit)
	select {
	case err := <-commitDone:
		if err != nil {
			t.Fatalf("tx2 commit: %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not commit")
	}

	// The next pull from the first cursor receives the later-allocated tx2 row;
	// the earlier-committing row was never skipped.
	secondPull, err := store.New(pool).GetChangeLogVisible(baseCtx, store.GetChangeLogVisibleParams{
		Cursor: cursor, UserID: userID, RowLimit: 100,
	})
	if err != nil {
		t.Fatalf("pull from cursor after tx2 commit: %v", err)
	}
	if len(secondPull) != 1 || secondPull[0].Seq != seq2 {
		t.Fatalf("second pull = %+v, want only seq %d", secondPull, seq2)
	}
	allPull, err := store.New(pool).GetChangeLogVisible(baseCtx, store.GetChangeLogVisibleParams{
		Cursor: 0, UserID: userID, RowLimit: 100,
	})
	if err != nil {
		t.Fatalf("pull all rows: %v", err)
	}
	if len(allPull) != 2 || allPull[0].Seq != seq1 || allPull[1].Seq != seq2 {
		t.Fatalf("all pull = %+v, want seq %d then %d", allPull, seq1, seq2)
	}
}

func TestSyncHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")

	var nilEvents *CommitEvents
	nilEvents.Append(CommitEvent{Seq: 1})
	if nilEvents.Events() != nil {
		t.Fatal("nil CommitEvents.Events() != nil")
	}
	if CommitCollectorFromContext(nilCtx) != nil {
		t.Fatal("CommitCollectorFromContext(nil) != nil")
	}
	if got := WithCommitCollector(nilCtx, nil); got == nil {
		t.Fatal("WithCommitCollector(nilCtx, nil) = nil")
	}
	events := &CommitEvents{}
	if events.Events() != nil {
		t.Fatal("empty CommitEvents.Events() != nil")
	}
	events.Append(CommitEvent{Seq: 2, GroupID: groupID})
	if got := events.Events(); len(got) != 1 || got[0].Seq != 2 {
		t.Fatalf("Events() = %+v", got)
	}

	if WithBootstrapPauseHook(nilCtx, nil) == nil {
		t.Fatal("WithBootstrapPauseHook(nilCtx, nil) = nil")
	}
	if WithSnapshotPauseHook(nilCtx, nil) == nil {
		t.Fatal("WithSnapshotPauseHook(nilCtx, nil) = nil")
	}
	runBootstrapPauseHook(ctx)
	runSnapshotPauseHook(ctx)

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	if got := dateString(pgtype.Date{}); got != "" {
		t.Fatalf("dateString(invalid) = %q, want empty", got)
	}
	if _, err := dataMap(make(chan int)); err == nil {
		t.Fatal("dataMap(chan) error = nil")
	}
	if _, err := dataMap([]int{1, 2}); err == nil {
		t.Fatal("dataMap(array) error = nil")
	}
	if _, err := decodeSyncNotificationPrefs([]byte("{invalid")); err == nil {
		t.Fatal("decodeSyncNotificationPrefs(invalid) error = nil")
	}
	if prefs, err := decodeSyncNotificationPrefs(nil); err != nil || prefs != defaultSyncNotificationPrefs() {
		t.Fatalf("decodeSyncNotificationPrefs(nil) = %+v, %v", prefs, err)
	}
	if _, err := profileFromStore(store.Profile{NotificationPrefs: []byte("{invalid")}); err == nil {
		t.Fatal("profileFromStore(invalid prefs) error = nil")
	}
	if _, err := expensesFromRows([]store.ListSyncExpensesRow{{Payers: []byte("{invalid")}}); err == nil {
		t.Fatal("expensesFromRows(invalid payers) error = nil")
	}
	if _, err := expensesFromRows([]store.ListSyncExpensesRow{{Splits: []byte("{invalid")}}); err == nil {
		t.Fatal("expensesFromRows(invalid splits) error = nil")
	}
	emptyExpenses, err := expensesFromRows([]store.ListSyncExpensesRow{{Payers: []byte("null"), Splits: []byte("null")}})
	if err != nil || len(emptyExpenses) != 1 || emptyExpenses[0].Payers == nil || emptyExpenses[0].Splits == nil {
		t.Fatalf("expensesFromRows(null) = %+v, %v", emptyExpenses, err)
	}
	activities := activitiesFromRows([]store.Activity{{ID: userID, Payload: nil}})
	if len(activities) != 1 || string(activities[0].Payload) != "{}" {
		t.Fatalf("activitiesFromRows(empty payload) = %+v", activities)
	}
	rows := groupWithMembershipsFromRows([]store.Group{{ID: groupID}}, nil)
	if len(rows) != 1 || rows[0].Memberships == nil {
		t.Fatalf("groupWithMembershipsFromRows(no members) = %+v", rows)
	}

	if _, err := Pull(nilCtx, nil, uuid.Nil, 0, 0); err == nil {
		t.Fatal("Pull(nil caller) error = nil")
	}
	if _, err := Pull(ctx, nil, userID, 0, 0); err == nil {
		t.Fatal("Pull(nil queries) error = nil")
	}
	if err := withReadSnapshot(ctx, nil, func(*store.Queries) error { return nil }); err == nil {
		t.Fatal("withReadSnapshot(nil pool) error = nil")
	}
	if _, err := Bootstrap(nilCtx, nil, uuid.Nil); err == nil {
		t.Fatal("Bootstrap(nil caller) error = nil")
	}
	if _, err := Bootstrap(nilCtx, nil, userID); err == nil {
		t.Fatal("Bootstrap(nil pool) error = nil")
	}
	if _, err := Snapshot(nilCtx, nil, userID, groupID); err == nil {
		t.Fatal("Snapshot(nil pool) error = nil")
	}
	if _, err := buildChange(ctx, store.New(nil), store.ListVisibleChangesRow{
		EntityType: "unsupported", EntityID: userID, GroupID: groupID, Op: "upsert",
	}); err == nil {
		t.Fatal("buildChange(unsupported type) error = nil")
	}

	// A panic inside a read-snapshot rolls back the transaction and propagates.
	pool := testdb.NewPool(t)
	func() {
		defer func() {
			if rec := recover(); rec == nil {
				t.Fatal("withReadSnapshot did not propagate panic")
			}
		}()
		_ = withReadSnapshot(ctx, pool, func(*store.Queries) error {
			panic("snapshot panic")
		})
	}()
}
