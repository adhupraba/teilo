package sync_test

import (
	"context"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestBootstrapAndSnapshotCursorAtLeastPrunedBeforeSeq(t *testing.T) {
	cases := []struct {
		name     string
		seedRows func(t *testing.T, q *store.Queries, groupID, aliceID interface{})
	}{}
	_ = cases
	for _, tc := range []string{"all rows pruned", "partial prune surviving max seq below pruned_before_seq"} {
		t.Run(tc, func(t *testing.T) {
			pool := testdb.NewPool(t)
			ctx := context.Background()
			alice := idgen.NewUUIDv7()
			groupID := idgen.NewUUIDv7()
			seedProfile(t, pool, alice, "alice@example.com", "Alice")
			seedGroupRow(t, pool, groupID, alice, "Trip", false)
			seedMembershipRaw(t, pool, groupID, alice, "owner", false)

			if tc == "all rows pruned" {
				if _, err := pool.Exec(ctx, `
					INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id, created_at)
					VALUES ($1, 'group', $1, 'upsert', 1, $2, now() - interval '3 hours')`, groupID, alice); err != nil {
					t.Fatalf("insert old change row 1: %v", err)
				}
				if _, err := pool.Exec(ctx, `
					INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id, created_at)
					VALUES ($1, 'group', $1, 'upsert', 2, $2, now() - interval '2 hours')`, groupID, alice); err != nil {
					t.Fatalf("insert old change row 2: %v", err)
				}
			} else {
				// Older-seq row is fresh and survives; newer-seq row is old and
				// pruned. pruned_before_seq therefore exceeds the surviving max.
				if _, err := pool.Exec(ctx, `
					INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id, created_at)
					VALUES ($1, 'group', $1, 'upsert', 1, $2, clock_timestamp())`, groupID, alice); err != nil {
					t.Fatalf("insert surviving change row: %v", err)
				}
				if _, err := pool.Exec(ctx, `
					INSERT INTO change_log (group_id, entity_type, entity_id, op, entity_version, actor_id, created_at)
					VALUES ($1, 'group', $1, 'upsert', 2, $2, now() - interval '2 hours')`, groupID, alice); err != nil {
					t.Fatalf("insert pruned change row: %v", err)
				}
			}

			cutoff := time.Now().UTC().Add(-time.Hour)
			runTx(t, pool, func(q *store.Queries) error {
				_, err := q.PruneChangeLog(ctx, pgtype.Timestamptz{Time: cutoff, Valid: true})
				return err
			})
			var prunedBefore int64
			if err := pool.QueryRow(ctx, `SELECT pruned_before_seq FROM sync_meta WHERE id = true`).Scan(&prunedBefore); err != nil {
				t.Fatalf("query pruned_before_seq: %v", err)
			}
			if prunedBefore <= 0 {
				t.Fatalf("pruned_before_seq = %d, want positive", prunedBefore)
			}
			if tc != "all rows pruned" {
				var survivingMax int64
				if err := pool.QueryRow(ctx, `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&survivingMax); err != nil {
					t.Fatalf("query surviving max seq: %v", err)
				}
				if survivingMax >= prunedBefore {
					t.Fatalf("test setup: surviving max seq %d >= pruned_before_seq %d", survivingMax, prunedBefore)
				}
			}

			boot, err := syncpkg.Bootstrap(ctx, pool, alice)
			if err != nil {
				t.Fatalf("Bootstrap: %v", err)
			}
			if boot.Cursor < prunedBefore {
				t.Fatalf("bootstrap cursor = %d, want >= pruned_before_seq %d", boot.Cursor, prunedBefore)
			}
			if boot.Cursor != prunedBefore {
				t.Fatalf("bootstrap cursor = %d, want %d", boot.Cursor, prunedBefore)
			}
			pulled, err := syncpkg.Pull(ctx, store.New(pool), alice, boot.Cursor, 100)
			if err != nil {
				t.Fatalf("Pull after bootstrap cursor %d: %v", boot.Cursor, err)
			}
			if pulled.Cursor < boot.Cursor {
				t.Fatalf("pull cursor = %d, want >= bootstrap cursor %d", pulled.Cursor, boot.Cursor)
			}

			snap, err := syncpkg.Snapshot(ctx, pool, alice, groupID)
			if err != nil {
				t.Fatalf("Snapshot: %v", err)
			}
			if snap.Cursor != prunedBefore {
				t.Fatalf("snapshot cursor = %d, want %d", snap.Cursor, prunedBefore)
			}
			pulled, err = syncpkg.Pull(ctx, store.New(pool), alice, snap.Cursor, 100)
			if err != nil {
				t.Fatalf("Pull after snapshot cursor %d: %v", snap.Cursor, err)
			}
			if pulled.Cursor < snap.Cursor {
				t.Fatalf("pull cursor = %d, want >= snapshot cursor %d", pulled.Cursor, snap.Cursor)
			}
		})
	}
}
