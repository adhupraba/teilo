package sync_test

import (
	"context"
	"encoding/json"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func TestSnapshotRequiresActiveMembershipAndShapes(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	dave := idgen.NewUUIDv7()
	carol := idgen.NewUUIDv7()
	erin := idgen.NewUUIDv7()
	for id, email := range map[uuid.UUID]string{
		alice: "alice@example.com", bob: "bob@example.com", dave: "dave@example.com",
		carol: "carol@example.com", erin: "erin@example.com",
	} {
		seedProfile(t, pool, id, email, "User "+id.String()[:8])
	}

	activeGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, activeGroup, alice, "Active Secret Group", false)
	seedMembershipRaw(t, pool, activeGroup, alice, "owner", false)
	seedMembershipRaw(t, pool, activeGroup, bob, "member", false)
	seedMembershipRaw(t, pool, activeGroup, dave, "member", true)

	leftGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, leftGroup, bob, "Left Secret Group", false)
	seedMembershipRaw(t, pool, leftGroup, bob, "owner", false)
	seedMembershipRaw(t, pool, leftGroup, alice, "member", true)

	deletedGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, deletedGroup, erin, "Deleted Secret Group", true)
	seedMembershipRaw(t, pool, deletedGroup, erin, "owner", false)
	seedMembershipRaw(t, pool, deletedGroup, alice, "owner", false)

	expenseID := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, expenseID, activeGroup, alice, "Visible expense", 4500, false)
	deletedExpenseID := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, deletedExpenseID, activeGroup, alice, "Deleted expense", 4600, true)
	settlementID := idgen.NewUUIDv7()
	seedSettlementRow(t, pool, settlementID, activeGroup, bob, alice, 1500, false)
	deletedSettlementID := idgen.NewUUIDv7()
	seedSettlementRow(t, pool, deletedSettlementID, activeGroup, bob, alice, 1600, true)
	commentID := idgen.NewUUIDv7()
	seedCommentRow(t, pool, commentID, activeGroup, expenseID, bob, "Visible comment", false)
	deletedCommentID := idgen.NewUUIDv7()
	seedCommentRow(t, pool, deletedCommentID, activeGroup, expenseID, bob, "Deleted comment", true)

	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	activityID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-000000000101")
	activityTieLower := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-000000000102")
	seedActivityRow(t, pool, activityID, activeGroup, "expense_added", alice, base.Add(2*time.Second), map[string]any{"description": "Visible expense"})
	seedActivityRow(t, pool, activityTieLower, activeGroup, "expense_updated", alice, base.Add(2*time.Second), map[string]any{"description": "Visible expense updated"})
	otherActivity := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-000000000103")
	seedActivityRow(t, pool, otherActivity, leftGroup, "group_created", bob, base.Add(3*time.Second), map[string]any{"name": "Left Secret Group"})

	runTx(t, pool, func(q *store.Queries) error {
		appendChange(t, q, activeGroup, "group", activeGroup, "upsert", 1, alice)
		appendChange(t, q, activeGroup, "expense", expenseID, "upsert", 1, alice)
		appendChange(t, q, leftGroup, "group", leftGroup, "upsert", 1, bob)
		return nil
	})
	wantCursor := tableMaxSeq(t, pool)

	t.Run("requires active membership of live group", func(t *testing.T) {
		for _, tc := range []struct {
			name    string
			caller  uuid.UUID
			groupID uuid.UUID
		}{
			{"non-member", carol, activeGroup},
			{"left member", alice, leftGroup},
			{"deleted group", alice, deletedGroup},
			{"missing group", alice, idgen.NewUUIDv7()},
		} {
			t.Run(tc.name, func(t *testing.T) {
				_, err := syncpkg.Snapshot(ctx, pool, tc.caller, tc.groupID)
				assertAppError(t, err, "not_member", 404)
			})
		}
		if _, err := syncpkg.Snapshot(ctx, pool, uuid.Nil, activeGroup); err == nil {
			t.Fatal("Snapshot(nil caller) error = nil, want unauthorized")
		} else {
			assertAppError(t, err, "unauthorized", 401)
		}
	})

	t.Run("shape visibility cursor and deleted exclusion", func(t *testing.T) {
		res, err := syncpkg.Snapshot(ctx, pool, alice, activeGroup)
		if err != nil {
			t.Fatalf("Snapshot: %v", err)
		}
		if res.Cursor != wantCursor {
			t.Fatalf("cursor = %d, want current max seq %d", res.Cursor, wantCursor)
		}
		if res.Group.ID != activeGroup || res.Group.Name != "Active Secret Group" || res.Group.CreatedBy != alice {
			t.Fatalf("group = %+v", res.Group)
		}
		if len(res.Group.Memberships) != 3 {
			t.Fatalf("memberships = %+v, want alice, bob, left dave", res.Group.Memberships)
		}
		members := map[uuid.UUID]syncpkg.GroupMember{}
		for _, m := range res.Group.Memberships {
			members[m.UserID] = m
		}
		if m := members[dave]; m.LeftAt == nil || m.LeftAt.Location() != time.UTC {
			t.Fatalf("dave membership = %+v, want left_at UTC", m)
		}
		if m := members[alice]; m.LeftAt != nil || m.Role != "owner" {
			t.Fatalf("alice membership = %+v", m)
		}
		if m := members[bob]; m.LeftAt != nil || m.Role != "member" {
			t.Fatalf("bob membership = %+v", m)
		}

		if len(res.Profiles) != 3 {
			t.Fatalf("profiles = %+v, want memberships alice, bob, dave only", res.Profiles)
		}
		profileIDs := map[uuid.UUID]bool{}
		for _, p := range res.Profiles {
			profileIDs[p.ID] = true
		}
		if !profileIDs[alice] || !profileIDs[bob] || !profileIDs[dave] || profileIDs[carol] || profileIDs[erin] {
			t.Fatalf("profiles ids = %v, want alice/bob/dave only", profileIDs)
		}
		profileJSON, err := json.Marshal(res.Profiles)
		if err != nil {
			t.Fatalf("marshal profiles: %v", err)
		}
		if strings.Contains(string(profileJSON), `"email"`) || strings.Contains(string(profileJSON), "@example.com") {
			t.Fatalf("snapshot profiles leaked email: %s", profileJSON)
		}

		if len(res.Expenses) != 1 || res.Expenses[0].ID != expenseID {
			t.Fatalf("expenses = %+v, want only non-deleted %s", res.Expenses, expenseID)
		}
		if res.Expenses[0].ID == deletedExpenseID {
			t.Fatal("snapshot included deleted expense")
		}
		if len(res.Expenses[0].Payers) != 1 || len(res.Expenses[0].Splits) != 1 {
			t.Fatalf("expense payers/splits = %+v/%+v", res.Expenses[0].Payers, res.Expenses[0].Splits)
		}

		if len(res.Settlements) != 1 || res.Settlements[0].ID != settlementID {
			t.Fatalf("settlements = %+v, want only non-deleted %s", res.Settlements, settlementID)
		}
		if len(res.Comments) != 1 || res.Comments[0].ID != commentID {
			t.Fatalf("comments = %+v, want only non-deleted %s", res.Comments, commentID)
		}
		if len(res.Activity) != 2 {
			t.Fatalf("activity = %+v, want 2 active group rows", res.Activity)
		}
		if res.Activity[0].ID != activityTieLower || res.Activity[1].ID != activityID {
			t.Fatalf("activity order = %s, %s; want %s then %s (created_at DESC, id DESC)", res.Activity[0].ID, res.Activity[1].ID, activityTieLower, activityID)
		}
		for _, act := range res.Activity {
			if act.GroupID != activeGroup || act.ID == otherActivity {
				t.Fatalf("snapshot activity leaked other group row: %+v", act)
			}
		}
	})
}

func TestSnapshotLatestActivityLimitAndConsistency(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := seedGroup(t, pool, alice, "Trip")

	base := time.Now().UTC().Add(24 * time.Hour)
	ids := make([]uuid.UUID, 0, 505)
	for i := 1; i <= 505; i++ {
		id := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-" + leftPadHex(i))
		ids = append(ids, id)
		seedActivityRow(t, pool, id, groupID, "expense_added", alice, base.Add(time.Duration(i/2)*time.Second), map[string]any{"description": "Activity"})
	}

	res, err := syncpkg.Snapshot(ctx, pool, alice, groupID)
	if err != nil {
		t.Fatalf("Snapshot: %v", err)
	}
	if len(res.Activity) != 500 {
		t.Fatalf("activity len = %d, want 500", len(res.Activity))
	}
	if res.Activity[0].ID != ids[504] || res.Activity[len(res.Activity)-1].ID != ids[5] {
		t.Fatalf("activity bounds = %s..%s, want %s..%s", res.Activity[0].ID, res.Activity[len(res.Activity)-1].ID, ids[504], ids[5])
	}
	for i := 1; i < len(res.Activity); i++ {
		prev := res.Activity[i-1]
		cur := res.Activity[i]
		if cur.CreatedAt.After(prev.CreatedAt) ||
			(cur.CreatedAt.Equal(prev.CreatedAt) && cur.ID.String() > prev.ID.String()) {
			t.Fatalf("activity not ordered created_at DESC, id DESC at %d: %+v then %+v", i, prev, cur)
		}
	}

	// Snapshot consistency under a concurrent commit between the cursor read
	// and the entity queries.
	preCursor := tableMaxSeq(t, pool)
	concurrentExpense := idgen.NewUUIDv7()
	var hookErr error
	hookCtx := syncpkg.WithSnapshotPauseHook(ctx, func(innerCtx context.Context) {
		hookErr = store.WithTx(innerCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
			seed := func() error {
				if _, err := tx.Exec(innerCtx, `
					INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
					VALUES ($1, $2, 'Concurrent snapshot expense', 999, 'EUR', 'general', '2026-12-19', 'equal', $3)`,
					concurrentExpense, groupID, alice); err != nil {
					return err
				}
				if _, err := tx.Exec(innerCtx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 999)`, concurrentExpense, alice); err != nil {
					return err
				}
				if _, err := tx.Exec(innerCtx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, 999)`, concurrentExpense, alice); err != nil {
					return err
				}
				return nil
			}
			if err := seed(); err != nil {
				return err
			}
			_, err := syncpkg.AppendChange(innerCtx, q, syncpkg.ChangeParam{
				GroupID: groupID, EntityType: "expense", EntityID: concurrentExpense, Op: "upsert", EntityVersion: 1, ActorID: alice,
			})
			return err
		})
	})
	consistent, err := syncpkg.Snapshot(hookCtx, pool, alice, groupID)
	if hookErr != nil {
		t.Fatalf("concurrent write hook: %v", hookErr)
	}
	if err != nil {
		t.Fatalf("Snapshot with hook: %v", err)
	}
	if consistent.Cursor != preCursor {
		t.Fatalf("snapshot cursor = %d, want pre-snapshot %d", consistent.Cursor, preCursor)
	}
	if len(consistent.Expenses) != 0 {
		t.Fatalf("snapshot expenses = %+v, want none from concurrent commit", consistent.Expenses)
	}
	pulled, err := syncpkg.Pull(ctx, store.New(pool), alice, consistent.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull after snapshot: %v", err)
	}
	found := false
	for _, change := range pulled.Changes {
		if change.Type == "expense" && change.ID == concurrentExpense {
			found = true
		}
	}
	if !found {
		t.Fatalf("pull after snapshot cursor %d missing concurrent expense: %+v", consistent.Cursor, pulled.Changes)
	}
}
