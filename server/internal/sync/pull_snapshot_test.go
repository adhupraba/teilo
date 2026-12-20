package sync_test

import (
	"context"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestPullSnapshotConsistentUnderConcurrentPruneAndCommit(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	groupID := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedGroupRow(t, pool, groupID, alice, "Trip", false)
	seedMembershipRaw(t, pool, groupID, alice, "owner", false)

	var originalSeq int64
	runTx(t, pool, func(q *store.Queries) error {
		originalSeq = appendChange(t, q, groupID, "group", groupID, "upsert", 1, alice)
		return nil
	})
	preCursor := originalSeq

	concurrentExpenseID := idgen.NewUUIDv7()
	hookCalled := false
	hookCtx := syncpkg.WithPullPauseHook(ctx, func(innerCtx context.Context) {
		hookCalled = true
		// Prune every pre-snapshot change_log row and advance pruned_before_seq.
		if err := store.WithTx(innerCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := q.PruneChangeLog(innerCtx, pgtype.Timestamptz{Time: time.Now().UTC().Add(time.Hour), Valid: true})
			return err
		}); err != nil {
			t.Fatalf("concurrent prune: %v", err)
		}
		// Commit a new expense after the pull snapshot has started.
		if err := store.WithTx(innerCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := expenses.Create(innerCtx, q, alice, expenses.ExpenseInput{
				ID:          concurrentExpenseID,
				GroupID:     groupID,
				Description: "Concurrent pull expense",
				AmountMinor: 1500,
				Category:    "general",
				ExpenseDate: "2026-12-19",
				SplitMode:   "equal",
				Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1500}},
				Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 1500}},
			})
			return err
		}); err != nil {
			t.Fatalf("concurrent expense create: %v", err)
		}
	})

	snapshot, err := syncpkg.PullSnapshot(hookCtx, pool, alice, 0, 100)
	if err != nil {
		t.Fatalf("PullSnapshot: %v", err)
	}
	if !hookCalled {
		t.Fatal("pull pause hook was not called")
	}
	if snapshot.Cursor != preCursor {
		t.Fatalf("pull snapshot cursor = %d, want pre-snapshot %d", snapshot.Cursor, preCursor)
	}
	foundOriginal := false
	for _, change := range snapshot.Changes {
		if change.Seq > preCursor {
			t.Fatalf("pull snapshot leaked post-snapshot change %+v (seq > %d)", change, preCursor)
		}
		if change.Type == "group" && change.ID == groupID && change.Seq == originalSeq {
			foundOriginal = true
		}
	}
	if !foundOriginal {
		t.Fatalf("pull snapshot changes = %+v, missing pre-snapshot change seq %d (prune race skipped it)", snapshot.Changes, originalSeq)
	}

	next, err := syncpkg.PullSnapshot(ctx, pool, alice, snapshot.Cursor, 100)
	if err != nil {
		t.Fatalf("next PullSnapshot after cursor %d: %v", snapshot.Cursor, err)
	}
	foundConcurrent := false
	for _, change := range next.Changes {
		if change.Type == "expense" && change.ID == concurrentExpenseID {
			foundConcurrent = true
			if change.Seq <= snapshot.Cursor {
				t.Fatalf("concurrent expense seq = %d, want > snapshot cursor %d", change.Seq, snapshot.Cursor)
			}
		}
	}
	if !foundConcurrent {
		t.Fatalf("next PullSnapshot cursor %d missing concurrent expense %s: %+v", snapshot.Cursor, concurrentExpenseID, next.Changes)
	}
}
