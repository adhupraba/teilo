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
