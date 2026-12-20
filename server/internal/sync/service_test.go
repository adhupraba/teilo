package sync_test

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/comments"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/groups"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/settlements"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

func runTx(t *testing.T, pool *pgxpool.Pool, fn func(q *store.Queries) error) {
	t.Helper()
	if err := store.WithTx(context.Background(), pool, func(tx pgx.Tx, q *store.Queries) error {
		return fn(q)
	}); err != nil {
		t.Fatalf("transaction failed: %v", err)
	}
}

func seedProfile(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, email, displayName string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, $3, 1, 'en')`,
		id, email, displayName); err != nil {
		t.Fatalf("insert profile fixture: %v", err)
	}
}

func seedGroup(t *testing.T, pool *pgxpool.Pool, owner uuid.UUID, name string) uuid.UUID {
	t.Helper()
	groupID := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := groups.Create(context.Background(), q, owner, groups.CreateGroupInput{
			ID:            groupID,
			Name:          name,
			Currency:      "EUR",
			Icon:          "plane",
			Color:         2,
			SimplifyDebts: true,
		})
		return err
	})
	return groupID
}

func seedMembershipRaw(t *testing.T, pool *pgxpool.Pool, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		 VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left); err != nil {
		t.Fatalf("insert membership fixture: %v", err)
	}
}

func appendChange(t *testing.T, q *store.Queries, groupID uuid.UUID, entityType string, entityID uuid.UUID, op string, version int, actorID uuid.UUID) int64 {
	t.Helper()
	seq, err := syncpkg.AppendChange(context.Background(), q, syncpkg.ChangeParam{
		GroupID:       groupID,
		EntityType:    entityType,
		EntityID:      entityID,
		Op:            op,
		EntityVersion: version,
		ActorID:       actorID,
	})
	if err != nil {
		t.Fatalf("append change %s/%s: %v", entityType, entityID, err)
	}
	return seq
}

func assertAppError(t *testing.T, err error, code string, status int) {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want %s (%d)", code, status)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error = %T %v, want *apperr.Error", err, err)
	}
	if ae.Code != code || ae.Status != status {
		t.Fatalf("error = %s/%d, want %s/%d", ae.Code, ae.Status, code, status)
	}
}

func changeMatches(c syncpkg.Change, typ string, id uuid.UUID) bool {
	return c.Type == typ && c.ID == id
}

func changesFor(changes []syncpkg.Change, typ string, id uuid.UUID) []syncpkg.Change {
	var out []syncpkg.Change
	for _, c := range changes {
		if changeMatches(c, typ, id) {
			out = append(out, c)
		}
	}
	return out
}

func assertDataKeys(t *testing.T, label string, data map[string]any, want ...string) {
	t.Helper()
	if len(data) != len(want) {
		t.Fatalf("%s data keys = %d (%v), want %d (%v)", label, len(data), data, len(want), want)
	}
	for _, key := range want {
		if _, ok := data[key]; !ok {
			t.Fatalf("%s data missing key %q in %v", label, key, data)
		}
	}
}

func assertRFC3339UTC(t *testing.T, label string, value any) {
	t.Helper()
	raw, ok := value.(string)
	if !ok {
		t.Fatalf("%s = %T %v, want RFC3339 string", label, value, value)
	}
	if !strings.HasSuffix(raw, "Z") {
		t.Fatalf("%s = %q, want UTC timestamp ending Z", label, raw)
	}
	if _, err := time.Parse(time.RFC3339Nano, raw); err != nil {
		t.Fatalf("%s = %q, not RFC3339: %v", label, raw, err)
	}
}

func assertMonotonicSeq(t *testing.T, changes []syncpkg.Change) {
	t.Helper()
	for i := 1; i < len(changes); i++ {
		if changes[i].Seq <= changes[i-1].Seq {
			t.Fatalf("changes not strictly ordered by seq at %d: %d <= %d", i, changes[i].Seq, changes[i-1].Seq)
		}
	}
}

func tableMaxSeq(t *testing.T, pool *pgxpool.Pool) int64 {
	t.Helper()
	var seq int64
	if err := pool.QueryRow(context.Background(), `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&seq); err != nil {
		t.Fatalf("query max seq: %v", err)
	}
	return seq
}

func TestPullCoalescesEditsOrdersChangesAndAdvancesCursor(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := seedGroup(t, pool, alice, "Trip")
	expenseID := idgen.NewUUIDv7()

	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     groupID,
			Description: "Dinner",
			AmountMinor: 4500,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			SplitMode:   "exact",
			Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 4500}},
			Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 4500}},
		})
		return err
	})
	for i, update := range []struct {
		description string
		amount      int64
		version     int
	}{
		{"Dinner Updated", 5000, 1},
		{"Dinner Final", 6000, 2},
	} {
		update := update
		runTx(t, pool, func(q *store.Queries) error {
			_, err := expenses.Update(ctx, q, alice, expenseID, expenses.ExpenseInput{
				GroupID:     groupID,
				Description: update.description,
				AmountMinor: update.amount,
				Category:    "food_drink",
				ExpenseDate: "2026-12-19",
				SplitMode:   "exact",
				Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: update.amount}},
				Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: update.amount}},
			}, update.version)
			if err != nil {
				return fmt.Errorf("update %d: %w", i, err)
			}
			return nil
		})
	}

	res, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("Pull: %v", err)
	}
	if res.HasMore {
		t.Fatal("HasMore = true, want false")
	}
	if len(res.Changes) == 0 {
		t.Fatal("Pull returned no changes")
	}
	assertMonotonicSeq(t, res.Changes)

	expenseChanges := changesFor(res.Changes, "expense", expenseID)
	if len(expenseChanges) != 1 {
		t.Fatalf("expense changes = %d, want 1 coalesced change", len(expenseChanges))
	}
	got := expenseChanges[0]
	var latestSeq int64
	if err := pool.QueryRow(ctx, `SELECT MAX(seq) FROM change_log WHERE entity_type = 'expense' AND entity_id = $1`, expenseID).Scan(&latestSeq); err != nil {
		t.Fatalf("query latest expense change seq: %v", err)
	}
	if got.Seq != latestSeq {
		t.Fatalf("coalesced expense seq = %d, want latest %d", got.Seq, latestSeq)
	}
	if got.GroupID != groupID || got.Op != "upsert" || got.Version != 3 {
		t.Fatalf("expense change = %+v, want group=%s op=upsert version=3", got, groupID)
	}
	assertDataKeys(t, "expense", got.Data,
		"id", "group_id", "description", "amount_minor", "currency", "category",
		"expense_date", "notes", "split_mode", "created_by", "version",
		"created_at", "updated_at", "payers", "splits")
	if got.Data["description"] != "Dinner Final" {
		t.Fatalf("expense description = %v, want Dinner Final", got.Data["description"])
	}
	if got.Data["amount_minor"] != float64(6000) {
		t.Fatalf("expense amount_minor = %v, want 6000", got.Data["amount_minor"])
	}
	if got.Data["version"] != float64(3) || got.Data["currency"] != "EUR" || got.Data["expense_date"] != "2026-12-19" {
		t.Fatalf("expense data = %v", got.Data)
	}
	if got.Data["notes"] != nil {
		t.Fatalf("expense notes = %v, want nil", got.Data["notes"])
	}
	assertRFC3339UTC(t, "expense created_at", got.Data["created_at"])
	assertRFC3339UTC(t, "expense updated_at", got.Data["updated_at"])
	payers, ok := got.Data["payers"].([]any)
	if !ok || len(payers) != 1 {
		t.Fatalf("expense payers = %#v, want one payer", got.Data["payers"])
	}
	payer, ok := payers[0].(map[string]any)
	if !ok || payer["user_id"] != alice.String() || payer["amount_minor"] != float64(6000) {
		t.Fatalf("expense payer = %#v", payers[0])
	}
	splits, ok := got.Data["splits"].([]any)
	if !ok || len(splits) != 1 {
		t.Fatalf("expense splits = %#v, want one split", got.Data["splits"])
	}
	split, ok := splits[0].(map[string]any)
	if !ok || split["user_id"] != alice.String() || split["amount_minor"] != float64(6000) || split["input_value"] != nil {
		t.Fatalf("expense split = %#v", splits[0])
	}

	currentMax := tableMaxSeq(t, pool)
	if res.Cursor != currentMax {
		t.Fatalf("Pull cursor = %d, want current max seq %d", res.Cursor, currentMax)
	}
	again, err := syncpkg.Pull(ctx, store.New(pool), alice, res.Cursor, 100)
	if err != nil {
		t.Fatalf("second Pull: %v", err)
	}
	if again.HasMore || len(again.Changes) != 0 || again.Cursor != currentMax {
		t.Fatalf("second Pull = %+v, want empty cursor %d", again, currentMax)
	}
}

func TestPullPaginationValidationAndCursorBeyondMax(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := seedGroup(t, pool, alice, "Trip")
	runTx(t, pool, func(q *store.Queries) error {
		for i := 0; i < 3; i++ {
			_, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
				ID:          idgen.NewUUIDv7(),
				GroupID:     groupID,
				Description: fmt.Sprintf("Expense %d", i),
				AmountMinor: 1000 + int64(i),
				Category:    "general",
				ExpenseDate: "2026-12-19",
				SplitMode:   "exact",
				Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1000 + int64(i)}},
				Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 1000 + int64(i)}},
			})
			if err != nil {
				return err
			}
		}
		return nil
	})

	full, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 1000)
	if err != nil {
		t.Fatalf("full Pull: %v", err)
	}
	if full.HasMore || len(full.Changes) < 5 {
		t.Fatalf("full Pull = %+v, want no more and multiple changes", full)
	}
	var paged []int64
	cursor := int64(0)
	for page := 0; ; page++ {
		if page > 20 {
			t.Fatal("pagination did not terminate")
		}
		res, err := syncpkg.Pull(ctx, store.New(pool), alice, cursor, 2)
		if err != nil {
			t.Fatalf("page %d Pull: %v", page, err)
		}
		if len(res.Changes) > 2 {
			t.Fatalf("page %d returned %d changes, want <= 2", page, len(res.Changes))
		}
		assertMonotonicSeq(t, res.Changes)
		if res.HasMore {
			if len(res.Changes) != 2 {
				t.Fatalf("page %d HasMore with %d changes, want 2", page, len(res.Changes))
			}
			if res.Cursor != res.Changes[len(res.Changes)-1].Seq {
				t.Fatalf("page %d cursor = %d, want last returned seq %d", page, res.Cursor, res.Changes[len(res.Changes)-1].Seq)
			}
		}
		for _, c := range res.Changes {
			paged = append(paged, c.Seq)
		}
		cursor = res.Cursor
		if !res.HasMore {
			if res.Cursor != tableMaxSeq(t, pool) {
				t.Fatalf("final cursor = %d, want max seq %d", res.Cursor, tableMaxSeq(t, pool))
			}
			break
		}
	}
	if len(paged) != len(full.Changes) {
		t.Fatalf("paged changes = %d, want %d", len(paged), len(full.Changes))
	}
	for i, c := range full.Changes {
		if paged[i] != c.Seq {
			t.Fatalf("paged seq[%d] = %d, want %d", i, paged[i], c.Seq)
		}
	}

	beyond := tableMaxSeq(t, pool) + 50
	res, err := syncpkg.Pull(ctx, store.New(pool), alice, beyond, 100)
	if err != nil {
		t.Fatalf("Pull beyond max: %v", err)
	}
	if res.Cursor != beyond || res.HasMore || len(res.Changes) != 0 {
		t.Fatalf("Pull beyond max = %+v, want cursor %d empty", res, beyond)
	}

	_, err = syncpkg.Pull(ctx, store.New(pool), alice, -1, 100)
	assertAppError(t, err, "validation_error", 400)
	for _, limit := range []int{-1, 1001} {
		_, err = syncpkg.Pull(ctx, store.New(pool), alice, 0, limit)
		assertAppError(t, err, "validation_error", 400)
	}
	if res, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 0); err != nil {
		t.Fatalf("Pull default limit: %v", err)
	} else if res.HasMore {
		t.Fatal("Pull with default limit unexpectedly HasMore")
	}
	_, err = syncpkg.Pull(ctx, store.New(pool), uuid.Nil, 0, 100)
	assertAppError(t, err, "unauthorized", 401)
}

func TestPullDeletedStubAndProfileAnonymisation(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob Secretname")
	groupID := seedGroup(t, pool, alice, "Trip")
	seedMembershipRaw(t, pool, groupID, bob, "member", false)

	expenseID := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     groupID,
			Description: "Dinner",
			AmountMinor: 1000,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			SplitMode:   "exact",
			Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1000}},
			Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 1000}},
		})
		return err
	})
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Delete(ctx, q, alice, expenseID, 1)
		return err
	})

	first, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("first Pull: %v", err)
	}
	deletedChanges := changesFor(first.Changes, "expense", expenseID)
	if len(deletedChanges) != 1 {
		t.Fatalf("deleted expense changes = %d, want 1", len(deletedChanges))
	}
	deleted := deletedChanges[0]
	if deleted.Op != "delete" || deleted.Version != 2 {
		t.Fatalf("deleted expense change = %+v, want op=delete version=2", deleted)
	}
	assertDataKeys(t, "delete stub", deleted.Data, "deleted", "version")
	if deleted.Data["deleted"] != true || deleted.Data["version"] != float64(2) {
		t.Fatalf("delete stub data = %v, want deleted=true version=2", deleted.Data)
	}
	cursor := first.Cursor

	prefs := accounts.NotificationPrefs{
		ExpenseAdded: true, ExpenseUpdated: true, ExpenseDeleted: true,
		SettlementRecorded: true, CommentAdded: true, MemberJoined: true,
	}
	runTx(t, pool, func(q *store.Queries) error {
		_, err := accounts.UpdateProfile(ctx, q, bob, accounts.UpdateInput{
			DisplayName:       "Bob Updated",
			AvatarColor:       2,
			Locale:            "fr",
			NotificationPrefs: prefs,
			BaseVersion:       1,
		})
		return err
	})
	updatedPull, err := syncpkg.Pull(ctx, store.New(pool), alice, cursor, 100)
	if err != nil {
		t.Fatalf("Pull after profile update: %v", err)
	}
	profileChanges := changesFor(updatedPull.Changes, "profile", bob)
	if len(profileChanges) != 1 {
		t.Fatalf("profile changes after update = %d, want 1 (changes=%+v)", len(profileChanges), updatedPull.Changes)
	}
	updated := profileChanges[0]
	if updated.Op != "upsert" || updated.Version != 2 || updated.GroupID != groupID {
		t.Fatalf("profile update change = %+v, want upsert/version2/group", updated)
	}
	assertDataKeys(t, "public profile", updated.Data,
		"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
	if _, ok := updated.Data["email"]; ok {
		t.Fatal("profile change data contains email")
	}
	if _, ok := updated.Data["notification_prefs"]; ok {
		t.Fatal("profile change data contains notification_prefs")
	}
	if updated.Data["display_name"] != "Bob Updated" || updated.Data["version"] != float64(2) {
		t.Fatalf("updated profile data = %v", updated.Data)
	}
	encoded, _ := json.Marshal(updated.Data)
	if strings.Contains(string(encoded), "bob@example.com") {
		t.Fatalf("profile change data leaked email: %s", encoded)
	}

	runTx(t, pool, func(q *store.Queries) error {
		_, err := accounts.DeleteAccount(ctx, q, bob)
		return err
	})
	deletedPull, err := syncpkg.Pull(ctx, store.New(pool), alice, updatedPull.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull after profile anonymisation: %v", err)
	}
	anonChanges := changesFor(deletedPull.Changes, "profile", bob)
	if len(anonChanges) != 1 {
		t.Fatalf("profile changes after anonymisation = %d, want 1 (changes=%+v)", len(anonChanges), deletedPull.Changes)
	}
	anon := anonChanges[0]
	if anon.Op != "upsert" || anon.Version != 3 {
		t.Fatalf("anonymised profile change = %+v, want upsert version=3", anon)
	}
	assertDataKeys(t, "anonymised public profile", anon.Data,
		"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
	if anon.Data["display_name"] != "Deleted user" || anon.Data["version"] != float64(3) {
		t.Fatalf("anonymised profile data = %v, want Deleted user version 3", anon.Data)
	}
	encoded, _ = json.Marshal(anon.Data)
	if strings.Contains(string(encoded), "bob@example.com") {
		t.Fatalf("anonymised profile data leaked email: %s", encoded)
	}
}

func TestPullCursorExpiredAfterPrune(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedGroup(t, pool, alice, "Trip")

	runTx(t, pool, func(q *store.Queries) error {
		_, err := q.PruneChangeLog(ctx, pgtype.Timestamptz{Time: time.Now().Add(time.Hour), Valid: true})
		return err
	})
	var prunedBefore int64
	if err := pool.QueryRow(ctx, `SELECT pruned_before_seq FROM sync_meta WHERE id = true`).Scan(&prunedBefore); err != nil {
		t.Fatalf("query pruned_before_seq: %v", err)
	}
	if prunedBefore <= 0 {
		t.Fatalf("pruned_before_seq = %d, want positive", prunedBefore)
	}

	_, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	assertAppError(t, err, "cursor_expired", 410)
	if prunedBefore > 1 {
		_, err = syncpkg.Pull(ctx, store.New(pool), alice, prunedBefore-1, 100)
		assertAppError(t, err, "cursor_expired", 410)
	}
	// A cursor exactly at pruned_before_seq is not older than the retained
	// history; with no rows left it is beyond the current sequence.
	res, err := syncpkg.Pull(ctx, store.New(pool), alice, prunedBefore, 100)
	if err != nil {
		t.Fatalf("Pull at pruned_before_seq: %v", err)
	}
	if !res.HasMore && len(res.Changes) == 0 && res.Cursor == prunedBefore {
		// expected
	} else {
		t.Fatalf("Pull at pruned_before_seq = %+v, want empty cursor %d", res, prunedBefore)
	}
}

func TestPullInvisibleGroupsSkippedAndCursorAdvanced(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	charlie := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob")
	seedProfile(t, pool, charlie, "charlie@example.com", "Charlie")

	aliceGroup := seedGroup(t, pool, alice, "Alice Group")
	initial, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("initial Pull: %v", err)
	}
	if len(initial.Changes) == 0 || initial.HasMore {
		t.Fatalf("initial Pull = %+v, want visible changes", initial)
	}
	for _, c := range initial.Changes {
		if c.GroupID != aliceGroup {
			t.Fatalf("initial Pull included foreign group change %+v", c)
		}
	}
	cursor := initial.Cursor

	hiddenGroup := seedGroup(t, pool, bob, "Hidden Group")
	hiddenExpense := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, bob, expenses.ExpenseInput{
			ID:          hiddenExpense,
			GroupID:     hiddenGroup,
			Description: "Hidden Expense",
			AmountMinor: 777,
			Category:    "general",
			ExpenseDate: "2026-12-19",
			SplitMode:   "exact",
			Payers:      []expenses.PayerInput{{UserID: bob, AmountMinor: 777}},
			Splits:      []expenses.SplitInput{{UserID: bob, AmountMinor: 777}},
		})
		return err
	})
	globalMax := tableMaxSeq(t, pool)
	if globalMax <= cursor {
		t.Fatalf("global max seq %d did not advance past %d", globalMax, cursor)
	}

	afterHidden, err := syncpkg.Pull(ctx, store.New(pool), alice, cursor, 100)
	if err != nil {
		t.Fatalf("Pull after hidden writes: %v", err)
	}
	if len(afterHidden.Changes) != 0 || afterHidden.HasMore {
		t.Fatalf("Pull after hidden writes = %+v, want no visible changes", afterHidden)
	}
	if afterHidden.Cursor != globalMax {
		t.Fatalf("cursor after invisible rows = %d, want current max seq %d", afterHidden.Cursor, globalMax)
	}
	again, err := syncpkg.Pull(ctx, store.New(pool), alice, afterHidden.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull rescan check: %v", err)
	}
	if len(again.Changes) != 0 || again.Cursor != globalMax {
		t.Fatalf("second Pull after hidden writes = %+v, want empty cursor %d", again, globalMax)
	}

	charliePull, err := syncpkg.Pull(ctx, store.New(pool), charlie, 0, 100)
	if err != nil {
		t.Fatalf("Pull with no memberships: %v", err)
	}
	if len(charliePull.Changes) != 0 || charliePull.HasMore || charliePull.Cursor != globalMax {
		t.Fatalf("Pull with no memberships = %+v, want empty cursor %d", charliePull, globalMax)
	}
}

func TestPullLeftMemberGetsOwnDeleteOnceAndNothingElse(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob")
	groupID := seedGroup(t, pool, bob, "Shared Trip")
	seedMembershipRaw(t, pool, groupID, alice, "member", false)
	runTx(t, pool, func(q *store.Queries) error {
		appendChange(t, q, groupID, "group_member", alice, "upsert", 1, bob)
		return nil
	})

	initial, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("initial Pull: %v", err)
	}
	if len(changesFor(initial.Changes, "group", groupID)) != 1 {
		t.Fatalf("active member did not see group change: %+v", initial.Changes)
	}
	if len(changesFor(initial.Changes, "group_member", bob)) != 1 {
		t.Fatalf("active member did not see owner membership change: %+v", initial.Changes)
	}
	if len(changesFor(initial.Changes, "group_member", alice)) != 1 {
		t.Fatalf("active member did not see own membership change: %+v", initial.Changes)
	}
	cursorBeforeLeave := initial.Cursor

	expenseID := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, bob, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     groupID,
			Description: "Bob Dinner",
			AmountMinor: 1500,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			SplitMode:   "exact",
			Payers:      []expenses.PayerInput{{UserID: bob, AmountMinor: 1500}},
			Splits:      []expenses.SplitInput{{UserID: bob, AmountMinor: 1500}},
		})
		return err
	})
	runTx(t, pool, func(q *store.Queries) error {
		_, err := groups.Leave(ctx, q, bob, groupID, alice)
		return err
	})

	afterLeave, err := syncpkg.Pull(ctx, store.New(pool), alice, cursorBeforeLeave, 100)
	if err != nil {
		t.Fatalf("Pull after leave: %v", err)
	}
	if len(afterLeave.Changes) != 1 {
		t.Fatalf("left user changes = %d (%+v), want exactly own group_member delete", len(afterLeave.Changes), afterLeave.Changes)
	}
	got := afterLeave.Changes[0]
	if got.Type != "group_member" || got.ID != alice || got.GroupID != groupID || got.Op != "delete" || got.Version != 2 {
		t.Fatalf("left user change = %+v, want own group_member delete version 2", got)
	}
	assertDataKeys(t, "group_member delete", got.Data, "deleted", "version")
	if got.Data["deleted"] != true || got.Data["version"] != float64(2) {
		t.Fatalf("group_member delete data = %v, want deleted=true version=2", got.Data)
	}
	if afterLeave.HasMore {
		t.Fatal("after leave HasMore = true, want false")
	}
	globalMax := tableMaxSeq(t, pool)
	if afterLeave.Cursor != globalMax {
		t.Fatalf("after leave cursor = %d, want max seq %d", afterLeave.Cursor, globalMax)
	}
	encoded, _ := json.Marshal(afterLeave.Changes)
	if strings.Contains(string(encoded), "Bob Dinner") || strings.Contains(string(encoded), expenseID.String()) {
		t.Fatalf("left user received group expense data: %s", encoded)
	}
	again, err := syncpkg.Pull(ctx, store.New(pool), alice, afterLeave.Cursor, 100)
	if err != nil {
		t.Fatalf("second Pull after leave: %v", err)
	}
	if len(again.Changes) != 0 || again.Cursor != globalMax {
		t.Fatalf("second Pull after leave = %+v, want empty cursor %d", again, globalMax)
	}
}

func TestPullEntityDataShapes(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob Secretname")
	groupID := seedGroup(t, pool, alice, "Trip")
	seedMembershipRaw(t, pool, groupID, bob, "member", false)
	runTx(t, pool, func(q *store.Queries) error {
		appendChange(t, q, groupID, "group_member", bob, "upsert", 1, alice)
		return nil
	})

	prefs := accounts.NotificationPrefs{
		ExpenseAdded: true, ExpenseUpdated: true, ExpenseDeleted: true,
		SettlementRecorded: true, CommentAdded: true, MemberJoined: true,
	}
	runTx(t, pool, func(q *store.Queries) error {
		_, err := accounts.UpdateProfile(ctx, q, bob, accounts.UpdateInput{
			DisplayName:       "Bob Public",
			AvatarColor:       3,
			Locale:            "de",
			NotificationPrefs: prefs,
			BaseVersion:       1,
		})
		return err
	})

	expenseID := idgen.NewUUIDv7()
	settlementID := idgen.NewUUIDv7()
	commentID := idgen.NewUUIDv7()
	var recorded activity.Activity
	runTx(t, pool, func(q *store.Queries) error {
		if _, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     groupID,
			Description: "Dinner",
			AmountMinor: 1000,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			SplitMode:   "equal",
			Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1000}},
			Splits: []expenses.SplitInput{
				{UserID: alice, AmountMinor: 500},
				{UserID: bob, AmountMinor: 500},
			},
		}); err != nil {
			return err
		}
		if _, err := settlements.Create(ctx, q, alice, settlements.SettlementInput{
			ID:             settlementID,
			GroupID:        groupID,
			FromUserID:     bob,
			ToUserID:       alice,
			AmountMinor:    500,
			SettlementDate: "2026-12-19",
			Note:           nil,
		}); err != nil {
			return err
		}
		if _, err := comments.Create(ctx, q, bob, expenseID, comments.CreateCommentInput{
			ID:   commentID,
			Body: "Thanks",
		}); err != nil {
			return err
		}
		act, err := activity.Record(ctx, q, activity.Event{
			GroupID: groupID,
			Type:    "group_settings_changed",
			ActorID: alice,
			Payload: map[string]any{"changed": []string{"simplify_debts"}, "simplify_debts": true},
		})
		if err != nil {
			return err
		}
		recorded = act
		return nil
	})

	res, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 1000)
	if err != nil {
		t.Fatalf("Pull: %v", err)
	}
	assertMonotonicSeq(t, res.Changes)

	groupChanges := changesFor(res.Changes, "group", groupID)
	if len(groupChanges) != 1 {
		t.Fatalf("group changes = %d, want 1", len(groupChanges))
	}
	groupChange := groupChanges[0]
	if groupChange.Op != "upsert" || groupChange.Version != 1 || groupChange.GroupID != groupID {
		t.Fatalf("group change = %+v", groupChange)
	}
	assertDataKeys(t, "group", groupChange.Data,
		"id", "name", "currency", "icon", "color", "simplify_debts", "created_by",
		"version", "created_at", "updated_at")
	if groupChange.Data["name"] != "Trip" || groupChange.Data["currency"] != "EUR" ||
		groupChange.Data["icon"] != "plane" || groupChange.Data["color"] != float64(2) ||
		groupChange.Data["simplify_debts"] != true || groupChange.Data["created_by"] != alice.String() ||
		groupChange.Data["version"] != float64(1) {
		t.Fatalf("group data = %v", groupChange.Data)
	}
	assertRFC3339UTC(t, "group created_at", groupChange.Data["created_at"])

	aliceMember := changesFor(res.Changes, "group_member", alice)
	if len(aliceMember) != 1 {
		t.Fatalf("alice group_member changes = %d, want 1", len(aliceMember))
	}
	memberChange := aliceMember[0]
	if memberChange.ID != alice || memberChange.GroupID != groupID || memberChange.Op != "upsert" || memberChange.Version != 1 {
		t.Fatalf("group member change = %+v, want entity id = user id", memberChange)
	}
	assertDataKeys(t, "group_member", memberChange.Data,
		"group_id", "user_id", "role", "muted", "joined_at", "left_at", "version", "updated_at")
	if memberChange.Data["group_id"] != groupID.String() || memberChange.Data["user_id"] != alice.String() ||
		memberChange.Data["role"] != "owner" || memberChange.Data["muted"] != false ||
		memberChange.Data["left_at"] != nil || memberChange.Data["version"] != float64(1) {
		t.Fatalf("group_member data = %v", memberChange.Data)
	}
	assertRFC3339UTC(t, "group_member joined_at", memberChange.Data["joined_at"])
	assertRFC3339UTC(t, "group_member updated_at", memberChange.Data["updated_at"])

	profileChanges := changesFor(res.Changes, "profile", bob)
	if len(profileChanges) != 1 {
		t.Fatalf("profile changes = %d, want 1", len(profileChanges))
	}
	profileChange := profileChanges[0]
	assertDataKeys(t, "profile", profileChange.Data,
		"id", "display_name", "avatar_color", "locale", "version", "created_at", "updated_at")
	if profileChange.Data["display_name"] != "Bob Public" || profileChange.Data["avatar_color"] != float64(3) ||
		profileChange.Data["locale"] != "de" || profileChange.Data["version"] != float64(2) {
		t.Fatalf("profile data = %v", profileChange.Data)
	}

	expenseChanges := changesFor(res.Changes, "expense", expenseID)
	if len(expenseChanges) != 1 {
		t.Fatalf("expense changes = %d, want 1", len(expenseChanges))
	}
	expenseChange := expenseChanges[0]
	assertDataKeys(t, "expense", expenseChange.Data,
		"id", "group_id", "description", "amount_minor", "currency", "category",
		"expense_date", "notes", "split_mode", "created_by", "version",
		"created_at", "updated_at", "payers", "splits")
	splits, ok := expenseChange.Data["splits"].([]any)
	if !ok || len(splits) != 2 {
		t.Fatalf("expense splits = %#v, want 2", expenseChange.Data["splits"])
	}

	settlementChanges := changesFor(res.Changes, "settlement", settlementID)
	if len(settlementChanges) != 1 {
		t.Fatalf("settlement changes = %d, want 1", len(settlementChanges))
	}
	settlementChange := settlementChanges[0]
	if settlementChange.Op != "upsert" || settlementChange.Version != 1 {
		t.Fatalf("settlement change = %+v", settlementChange)
	}
	assertDataKeys(t, "settlement", settlementChange.Data,
		"id", "group_id", "from_user_id", "to_user_id", "amount_minor", "currency",
		"settlement_date", "note", "created_by", "version", "created_at", "updated_at")
	if settlementChange.Data["from_user_id"] != bob.String() || settlementChange.Data["to_user_id"] != alice.String() ||
		settlementChange.Data["amount_minor"] != float64(500) || settlementChange.Data["currency"] != "EUR" ||
		settlementChange.Data["settlement_date"] != "2026-12-19" || settlementChange.Data["note"] != nil ||
		settlementChange.Data["version"] != float64(1) {
		t.Fatalf("settlement data = %v", settlementChange.Data)
	}
	assertRFC3339UTC(t, "settlement created_at", settlementChange.Data["created_at"])

	commentChanges := changesFor(res.Changes, "comment", commentID)
	if len(commentChanges) != 1 {
		t.Fatalf("comment changes = %d, want 1", len(commentChanges))
	}
	commentChange := commentChanges[0]
	if commentChange.Op != "upsert" || commentChange.Version != 1 {
		t.Fatalf("comment change = %+v", commentChange)
	}
	assertDataKeys(t, "comment", commentChange.Data,
		"id", "group_id", "expense_id", "author_id", "body", "version", "created_at", "updated_at")
	if commentChange.Data["expense_id"] != expenseID.String() || commentChange.Data["author_id"] != bob.String() ||
		commentChange.Data["body"] != "Thanks" || commentChange.Data["version"] != float64(1) {
		t.Fatalf("comment data = %v", commentChange.Data)
	}
	assertRFC3339UTC(t, "comment created_at", commentChange.Data["created_at"])

	actChanges := changesFor(res.Changes, "activity", recorded.ID)
	if len(actChanges) != 1 {
		t.Fatalf("activity changes = %d, want 1", len(actChanges))
	}
	actChange := actChanges[0]
	if actChange.Op != "upsert" || actChange.Version != 1 || actChange.GroupID != groupID {
		t.Fatalf("activity change = %+v, want op=upsert version=1", actChange)
	}
	assertDataKeys(t, "activity", actChange.Data,
		"id", "group_id", "type", "actor_id", "expense_id", "settlement_id",
		"comment_id", "payload", "created_at")
	if actChange.Data["id"] != recorded.ID.String() || actChange.Data["group_id"] != groupID.String() ||
		actChange.Data["type"] != "group_settings_changed" || actChange.Data["actor_id"] != alice.String() ||
		actChange.Data["expense_id"] != nil || actChange.Data["settlement_id"] != nil ||
		actChange.Data["comment_id"] != nil {
		t.Fatalf("activity data = %v", actChange.Data)
	}
	payload, ok := actChange.Data["payload"].(map[string]any)
	if !ok || payload["simplify_debts"] != true {
		t.Fatalf("activity payload = %#v, want object with simplify_debts true", actChange.Data["payload"])
	}
	assertRFC3339UTC(t, "activity created_at", actChange.Data["created_at"])
}

func TestPullConcurrentOverlappingChangesNotSkipped(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	alice := idgen.NewUUIDv7()
	groupID := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	if _, err := pool.Exec(ctx,
		`INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`,
		groupID, alice); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	seedMembershipRaw(t, pool, groupID, alice, "owner", false)

	insertExpense := func(tx pgx.Tx, id uuid.UUID, description string) error {
		if _, err := tx.Exec(ctx, `
			INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
			VALUES ($1, $2, $3, 1000, 'EUR', 'food_drink', '2026-12-19', 'equal', $4)`,
			id, groupID, description, alice); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, 1000)`, id, alice); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor) VALUES ($1, $2, 1000)`, id, alice)
		return err
	}

	tx1, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin tx1: %v", err)
	}
	defer func() { _ = tx1.Rollback(context.Background()) }()
	expense1 := idgen.NewUUIDv7()
	if err := insertExpense(tx1, expense1, "First concurrent expense"); err != nil {
		t.Fatalf("tx1 writes: %v", err)
	}
	seq1, err := syncpkg.AppendChange(ctx, store.New(tx1), syncpkg.ChangeParam{
		GroupID: groupID, EntityType: "expense", EntityID: expense1, Op: "upsert", EntityVersion: 1, ActorID: alice,
	})
	if err != nil {
		t.Fatalf("tx1 AppendChange: %v", err)
	}

	type result struct {
		seq int64
		err error
	}
	aboutToAppend := make(chan struct{})
	allocated := make(chan result, 1)
	commitDone := make(chan error, 1)
	allowCommit := make(chan struct{})
	go func() {
		tx2, err := pool.Begin(ctx)
		if err != nil {
			commitDone <- err
			return
		}
		defer func() { _ = tx2.Rollback(context.Background()) }()
		expense2 := idgen.NewUUIDv7()
		if err := insertExpense(tx2, expense2, "Second concurrent expense"); err != nil {
			commitDone <- err
			return
		}
		close(aboutToAppend)
		seq2, err := syncpkg.AppendChange(ctx, store.New(tx2), syncpkg.ChangeParam{
			GroupID: groupID, EntityType: "expense", EntityID: expense2, Op: "upsert", EntityVersion: 1, ActorID: alice,
		})
		if err != nil {
			commitDone <- err
			return
		}
		allocated <- result{seq: seq2}
		select {
		case <-allowCommit:
		case <-ctx.Done():
			commitDone <- ctx.Err()
			return
		}
		commitDone <- tx2.Commit(ctx)
	}()

	select {
	case <-aboutToAppend:
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not reach AppendChange")
	}
	select {
	case got := <-allocated:
		t.Fatalf("tx2 allocated seq %d before tx1 committed (err=%v)", got.seq, got.err)
	case <-time.After(250 * time.Millisecond):
	}

	before, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("Pull while tx1 open: %v", err)
	}
	if len(before.Changes) != 0 {
		t.Fatalf("Pull while tx1 open = %+v, want no visible changes", before)
	}

	if err := tx1.Commit(ctx); err != nil {
		t.Fatalf("commit tx1: %v", err)
	}
	var seq2 int64
	select {
	case got := <-allocated:
		if got.err != nil {
			t.Fatalf("tx2 AppendChange: %v", got.err)
		}
		seq2 = got.seq
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not allocate seq after tx1 committed")
	}
	if seq2 <= seq1 {
		t.Fatalf("seq2 = %d, want > seq1 = %d", seq2, seq1)
	}

	first, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("Pull after tx1 commit: %v", err)
	}
	if len(first.Changes) != 1 || first.Changes[0].Seq != seq1 || first.Changes[0].ID != expense1 {
		t.Fatalf("Pull after tx1 commit = %+v, want only seq %d", first.Changes, seq1)
	}
	cursor := first.Cursor
	if cursor != seq1 {
		t.Fatalf("cursor after tx1 commit = %d, want %d", cursor, seq1)
	}

	close(allowCommit)
	select {
	case err := <-commitDone:
		if err != nil {
			t.Fatalf("tx2 commit: %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("tx2 did not commit")
	}

	second, err := syncpkg.Pull(ctx, store.New(pool), alice, cursor, 100)
	if err != nil {
		t.Fatalf("Pull after tx2 commit: %v", err)
	}
	if len(second.Changes) != 1 || second.Changes[0].Seq != seq2 {
		t.Fatalf("Pull after tx2 commit = %+v, want only seq %d", second.Changes, seq2)
	}
	all, err := syncpkg.Pull(ctx, store.New(pool), alice, 0, 100)
	if err != nil {
		t.Fatalf("Pull all: %v", err)
	}
	if len(all.Changes) != 2 || all.Changes[0].Seq != seq1 || all.Changes[1].Seq != seq2 {
		t.Fatalf("Pull all = %+v, want seq %d then %d", all.Changes, seq1, seq2)
	}
}
