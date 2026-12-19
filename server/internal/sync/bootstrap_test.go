package sync_test

import (
	"context"
	"encoding/json"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/comments"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/settlements"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func strPtr(s string) *string { return &s }

func seedGroupRow(t *testing.T, pool *pgxpool.Pool, id, owner uuid.UUID, name string, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by, deleted_at)
		VALUES ($1, $2, 'EUR', 'plane', 2, true, $3, CASE WHEN $4 THEN now() ELSE NULL END)`,
		id, name, owner, deleted); err != nil {
		t.Fatalf("insert raw group fixture: %v", err)
	}
}

func seedExpenseRow(t *testing.T, pool *pgxpool.Pool, id, groupID, actor uuid.UUID, description string, amount int64, deleted bool) {
	t.Helper()
	ctx := context.Background()
	if _, err := pool.Exec(ctx, `
		INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, notes, split_mode, created_by, deleted_at)
		VALUES ($1, $2, $3, $4, 'EUR', 'food_drink', '2026-12-19', $5, 'equal', $6,
		        CASE WHEN $7 THEN now() ELSE NULL END)`,
		id, groupID, description, amount, description+" notes", actor, deleted); err != nil {
		t.Fatalf("insert raw expense fixture: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_payers (expense_id, user_id, amount_minor) VALUES ($1, $2, $3)`, id, actor, amount); err != nil {
		t.Fatalf("insert raw expense payer fixture: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO expense_splits (expense_id, user_id, amount_minor, input_value) VALUES ($1, $2, $3, NULL)`, id, actor, amount); err != nil {
		t.Fatalf("insert raw expense split fixture: %v", err)
	}
}

func seedSettlementRow(t *testing.T, pool *pgxpool.Pool, id, groupID, from, to uuid.UUID, amount int64, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO settlements (id, group_id, from_user_id, to_user_id, amount_minor, currency, settlement_date, note, created_by, deleted_at)
		VALUES ($1, $2, $3, $4, $5, 'EUR', '2026-12-19', $6, $3,
		        CASE WHEN $7 THEN now() ELSE NULL END)`,
		id, groupID, from, to, amount, "settlement "+id.String(), deleted); err != nil {
		t.Fatalf("insert raw settlement fixture: %v", err)
	}
}

func seedCommentRow(t *testing.T, pool *pgxpool.Pool, id, groupID, expenseID, author uuid.UUID, body string, deleted bool) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO comments (id, group_id, expense_id, author_id, body, deleted_at)
		VALUES ($1, $2, $3, $4, $5, CASE WHEN $6 THEN now() ELSE NULL END)`,
		id, groupID, expenseID, author, body, deleted); err != nil {
		t.Fatalf("insert raw comment fixture: %v", err)
	}
}

func seedActivityRow(t *testing.T, pool *pgxpool.Pool, id, groupID uuid.UUID, typ string, actor uuid.UUID, createdAt time.Time, payload any) {
	t.Helper()
	data, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal raw activity payload: %v", err)
	}
	if _, err := pool.Exec(context.Background(), `
		INSERT INTO activity (id, group_id, type, actor_id, payload, created_at)
		VALUES ($1, $2, $3, $4, $5::jsonb, $6)`,
		id, groupID, typ, actor, string(data), createdAt); err != nil {
		t.Fatalf("insert raw activity fixture: %v", err)
	}
}

func TestBootstrapEmptyAccount(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")

	res, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if res.Cursor != 0 {
		t.Fatalf("cursor = %d, want 0 for empty change log", res.Cursor)
	}
	if res.Me.ID != alice || res.Me.Email != "alice@example.com" || res.Me.DisplayName != "Alice" ||
		res.Me.AvatarColor != 1 || res.Me.Locale != "en" || res.Me.Version != 1 {
		t.Fatalf("me = %+v, want seeded self profile", res.Me)
	}
	wantPrefs := syncpkg.NotificationPrefs{
		ExpenseAdded: true, ExpenseUpdated: true, ExpenseDeleted: true,
		SettlementRecorded: true, CommentAdded: true, MemberJoined: true,
	}
	if res.Me.NotificationPrefs != wantPrefs {
		t.Fatalf("me notification_prefs = %+v, want %+v", res.Me.NotificationPrefs, wantPrefs)
	}
	if res.Me.CreatedAt.IsZero() || res.Me.CreatedAt.Location() != time.UTC ||
		res.Me.UpdatedAt.IsZero() || res.Me.UpdatedAt.Location() != time.UTC {
		t.Fatalf("me timestamps not UTC: created=%v updated=%v", res.Me.CreatedAt, res.Me.UpdatedAt)
	}
	if res.Groups == nil || len(res.Groups) != 0 {
		t.Fatalf("groups = %#v, want non-nil empty array", res.Groups)
	}
	if res.Profiles == nil || len(res.Profiles) != 1 || res.Profiles[0].ID != alice {
		t.Fatalf("profiles = %#v, want non-nil array with self public profile only", res.Profiles)
	}
	if res.Expenses == nil || len(res.Expenses) != 0 {
		t.Fatalf("expenses = %#v, want non-nil empty array", res.Expenses)
	}
	if res.Settlements == nil || len(res.Settlements) != 0 {
		t.Fatalf("settlements = %#v, want non-nil empty array", res.Settlements)
	}
	if res.Comments == nil || len(res.Comments) != 0 {
		t.Fatalf("comments = %#v, want non-nil empty array", res.Comments)
	}
	if res.Activity == nil || len(res.Activity) != 0 {
		t.Fatalf("activity = %#v, want non-nil empty array", res.Activity)
	}
	raw, err := json.Marshal(res.Profiles)
	if err != nil {
		t.Fatalf("marshal profiles: %v", err)
	}
	if strings.Contains(string(raw), `"email"`) {
		t.Fatalf("public profiles leaked email field: %s", raw)
	}
}

func TestBootstrapPopulatedFixtureConsistency(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	dave := idgen.NewUUIDv7()
	carol := idgen.NewUUIDv7()
	erin := idgen.NewUUIDv7()
	frank := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob Secretname")
	seedProfile(t, pool, dave, "dave@example.com", "Dave Secretname")
	seedProfile(t, pool, carol, "carol@example.com", "Carol Secretname")
	seedProfile(t, pool, erin, "erin@example.com", "Erin Secretname")
	seedProfile(t, pool, frank, "frank@example.com", "Frank Secretname")

	activeGroup := seedGroup(t, pool, alice, "Active Secret Trip")
	seedMembershipRaw(t, pool, activeGroup, bob, "member", false)
	seedMembershipRaw(t, pool, activeGroup, dave, "member", true)

	leftGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, leftGroup, carol, "Left Secret Trip", false)
	seedMembershipRaw(t, pool, leftGroup, carol, "owner", false)
	seedMembershipRaw(t, pool, leftGroup, alice, "member", true)

	deletedGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, deletedGroup, erin, "Deleted Secret Trip", true)
	seedMembershipRaw(t, pool, deletedGroup, erin, "owner", false)
	seedMembershipRaw(t, pool, deletedGroup, alice, "owner", false)

	hiddenGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, hiddenGroup, frank, "Hidden Secret Trip", false)
	seedMembershipRaw(t, pool, hiddenGroup, frank, "owner", false)

	expenseID := idgen.NewUUIDv7()
	settlementID := idgen.NewUUIDv7()
	commentID := idgen.NewUUIDv7()
	var recorded activity.Activity
	runTx(t, pool, func(q *store.Queries) error {
		if _, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     activeGroup,
			Description: "Secret Dinner",
			AmountMinor: 4500,
			Category:    "food_drink",
			ExpenseDate: "2026-12-19",
			Notes:       strPtr("Secret notes"),
			SplitMode:   "exact",
			Payers: []expenses.PayerInput{
				{UserID: alice, AmountMinor: 3000},
				{UserID: bob, AmountMinor: 1500},
			},
			Splits: []expenses.SplitInput{
				{UserID: alice, AmountMinor: 2250},
				{UserID: bob, AmountMinor: 2250},
			},
		}); err != nil {
			return err
		}
		if _, err := settlements.Create(ctx, q, alice, settlements.SettlementInput{
			ID:             settlementID,
			GroupID:        activeGroup,
			FromUserID:     bob,
			ToUserID:       alice,
			AmountMinor:    1500,
			SettlementDate: "2026-12-19",
			Note:           strPtr("Secret settlement"),
		}); err != nil {
			return err
		}
		if _, err := comments.Create(ctx, q, bob, expenseID, comments.CreateCommentInput{
			ID:   commentID,
			Body: "Secret comment",
		}); err != nil {
			return err
		}
		var err error
		recorded, err = activity.Record(ctx, q, activity.Event{
			GroupID: activeGroup,
			Type:    "group_settings_changed",
			ActorID: alice,
			Payload: map[string]any{"changed": []string{"simplify_debts"}, "simplify_debts": true},
		})
		return err
	})

	deletedExpenseID := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, deletedExpenseID, activeGroup, bob, "Deleted Secret Expense", 1111, true)
	deletedSettlementID := idgen.NewUUIDv7()
	seedSettlementRow(t, pool, deletedSettlementID, activeGroup, bob, alice, 2222, true)
	deletedCommentID := idgen.NewUUIDv7()
	seedCommentRow(t, pool, deletedCommentID, activeGroup, expenseID, bob, "Deleted Secret Comment", true)

	excludedActivityIDs := []uuid.UUID{idgen.NewUUIDv7(), idgen.NewUUIDv7(), idgen.NewUUIDv7()}
	base := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	seedActivityRow(t, pool, excludedActivityIDs[0], leftGroup, "group_created", carol, base, map[string]any{"name": "Left Secret Trip"})
	seedActivityRow(t, pool, excludedActivityIDs[1], deletedGroup, "group_created", erin, base.Add(time.Second), map[string]any{"name": "Deleted Secret Trip"})
	seedActivityRow(t, pool, excludedActivityIDs[2], hiddenGroup, "group_created", frank, base.Add(2*time.Second), map[string]any{"name": "Hidden Secret Trip"})

	excludedExpenseID := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, excludedExpenseID, hiddenGroup, frank, "Hidden Secret Expense", 3333, false)
	excludedSettlementID := idgen.NewUUIDv7()
	seedSettlementRow(t, pool, excludedSettlementID, leftGroup, carol, alice, 4444, false)
	excludedCommentID := idgen.NewUUIDv7()
	seedCommentRow(t, pool, excludedCommentID, hiddenGroup, excludedExpenseID, frank, "Hidden Secret Comment", false)

	wantCursor := tableMaxSeq(t, pool)
	res, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if res.Cursor != wantCursor {
		t.Fatalf("cursor = %d, want max seq %d", res.Cursor, wantCursor)
	}
	if res.Me.Email != "alice@example.com" || res.Me.DisplayName != "Alice" {
		t.Fatalf("me = %+v", res.Me)
	}

	if len(res.Groups) != 1 {
		t.Fatalf("groups = %+v, want only active group", res.Groups)
	}
	group := res.Groups[0]
	if group.ID != activeGroup || group.Name != "Active Secret Trip" || group.Currency != "EUR" ||
		group.Icon != "plane" || group.Color != 2 || !group.SimplifyDebts || group.CreatedBy != alice || group.Version != 1 {
		t.Fatalf("group = %+v, want active group fixture", group)
	}
	if len(group.Memberships) != 3 {
		t.Fatalf("memberships = %+v, want alice, bob, left dave", group.Memberships)
	}
	members := map[uuid.UUID]syncpkg.GroupMember{}
	for _, m := range group.Memberships {
		members[m.UserID] = m
		if m.GroupID != activeGroup {
			t.Fatalf("membership group_id = %s, want %s", m.GroupID, activeGroup)
		}
		if m.JoinedAt.Location() != time.UTC || m.UpdatedAt.Location() != time.UTC {
			t.Fatalf("membership timestamps not UTC: %+v", m)
		}
	}
	if m := members[alice]; m.Role != "owner" || m.LeftAt != nil {
		t.Fatalf("alice membership = %+v", m)
	}
	if m := members[bob]; m.Role != "member" || m.LeftAt != nil {
		t.Fatalf("bob membership = %+v", m)
	}
	if m := members[dave]; m.Role != "member" || m.LeftAt == nil || m.LeftAt.Location() != time.UTC {
		t.Fatalf("dave left membership = %+v, want left_at UTC", m)
	}

	if len(res.Profiles) != 3 {
		t.Fatalf("profiles = %+v, want alice, bob, left dave only", res.Profiles)
	}
	profiles := map[uuid.UUID]syncpkg.PublicProfile{}
	for _, p := range res.Profiles {
		profiles[p.ID] = p
		if p.CreatedAt.Location() != time.UTC || p.UpdatedAt.Location() != time.UTC {
			t.Fatalf("profile timestamps not UTC: %+v", p)
		}
	}
	for _, id := range []uuid.UUID{alice, bob, dave} {
		if _, ok := profiles[id]; !ok {
			t.Fatalf("profiles missing %s: %+v", id, res.Profiles)
		}
	}
	for _, id := range []uuid.UUID{carol, erin, frank} {
		if _, ok := profiles[id]; ok {
			t.Fatalf("profiles must exclude %s: %+v", id, res.Profiles)
		}
	}
	profileJSON, err := json.Marshal(res.Profiles)
	if err != nil {
		t.Fatalf("marshal profiles: %v", err)
	}
	for _, secretEmail := range []string{"alice@example.com", "bob@example.com", "dave@example.com", "carol@example.com", "erin@example.com", "frank@example.com"} {
		if strings.Contains(string(profileJSON), secretEmail) {
			t.Fatalf("profiles leaked email %q: %s", secretEmail, profileJSON)
		}
	}

	if len(res.Expenses) != 1 {
		t.Fatalf("expenses = %+v, want only non-deleted active expense", res.Expenses)
	}
	exp := res.Expenses[0]
	if exp.ID != expenseID || exp.GroupID != activeGroup || exp.Description != "Secret Dinner" ||
		exp.AmountMinor != 4500 || exp.Currency != "EUR" || exp.Category != "food_drink" ||
		exp.ExpenseDate != "2026-12-19" || exp.Notes == nil || *exp.Notes != "Secret notes" ||
		exp.SplitMode != "exact" || exp.CreatedBy != alice || exp.Version != 1 {
		t.Fatalf("expense = %+v", exp)
	}
	if len(exp.Payers) != 2 || len(exp.Splits) != 2 {
		t.Fatalf("expense payers/splits = %+v/%+v, want 2/2", exp.Payers, exp.Splits)
	}
	payerByUser := map[uuid.UUID]int64{}
	for _, p := range exp.Payers {
		payerByUser[p.UserID] = p.AmountMinor
	}
	if payerByUser[alice] != 3000 || payerByUser[bob] != 1500 {
		t.Fatalf("payers = %+v, want alice 3000 bob 1500", exp.Payers)
	}
	splitByUser := map[uuid.UUID]int64{}
	for _, s := range exp.Splits {
		splitByUser[s.UserID] = s.AmountMinor
		if s.InputValue != nil {
			t.Fatalf("split input_value = %v, want nil", *s.InputValue)
		}
	}
	if splitByUser[alice] != 2250 || splitByUser[bob] != 2250 {
		t.Fatalf("splits = %+v, want 2250/2250", exp.Splits)
	}
	if exp.CreatedAt.Location() != time.UTC || exp.UpdatedAt.Location() != time.UTC {
		t.Fatalf("expense timestamps not UTC: %+v", exp)
	}
	if exp.ID == deletedExpenseID || exp.ID == excludedExpenseID {
		t.Fatalf("bootstrap included excluded expense %s", exp.ID)
	}

	if len(res.Settlements) != 1 {
		t.Fatalf("settlements = %+v, want only non-deleted active settlement", res.Settlements)
	}
	settlement := res.Settlements[0]
	if settlement.ID != settlementID || settlement.GroupID != activeGroup ||
		settlement.FromUserID != bob || settlement.ToUserID != alice || settlement.AmountMinor != 1500 ||
		settlement.Currency != "EUR" || settlement.SettlementDate != "2026-12-19" ||
		settlement.Note == nil || *settlement.Note != "Secret settlement" ||
		settlement.CreatedBy != alice || settlement.Version != 1 {
		t.Fatalf("settlement = %+v", settlement)
	}
	if settlement.CreatedAt.Location() != time.UTC || settlement.UpdatedAt.Location() != time.UTC {
		t.Fatalf("settlement timestamps not UTC: %+v", settlement)
	}
	if settlement.ID == deletedSettlementID || settlement.ID == excludedSettlementID {
		t.Fatalf("bootstrap included excluded settlement %s", settlement.ID)
	}

	if len(res.Comments) != 1 {
		t.Fatalf("comments = %+v, want only non-deleted active comment", res.Comments)
	}
	comment := res.Comments[0]
	if comment.ID != commentID || comment.GroupID != activeGroup || comment.ExpenseID != expenseID ||
		comment.AuthorID != bob || comment.Body != "Secret comment" || comment.Version != 1 {
		t.Fatalf("comment = %+v", comment)
	}
	if comment.CreatedAt.Location() != time.UTC || comment.UpdatedAt.Location() != time.UTC {
		t.Fatalf("comment timestamps not UTC: %+v", comment)
	}
	if comment.ID == deletedCommentID || comment.ID == excludedCommentID {
		t.Fatalf("bootstrap included excluded comment %s", comment.ID)
	}

	if len(res.Activity) == 0 {
		t.Fatal("activity is empty, want active group activity")
	}
	foundRecorded := false
	excludedActivity := map[uuid.UUID]bool{}
	for _, id := range excludedActivityIDs {
		excludedActivity[id] = true
	}
	for i, act := range res.Activity {
		if act.GroupID != activeGroup {
			t.Fatalf("activity group_id = %s, want %s", act.GroupID, activeGroup)
		}
		if excludedActivity[act.ID] {
			t.Fatalf("bootstrap included excluded activity %s", act.ID)
		}
		if act.CreatedAt.Location() != time.UTC {
			t.Fatalf("activity created_at not UTC: %v", act.CreatedAt)
		}
		if i > 0 {
			prev := res.Activity[i-1]
			if act.CreatedAt.After(prev.CreatedAt) ||
				(act.CreatedAt.Equal(prev.CreatedAt) && act.ID.String() > prev.ID.String()) {
				t.Fatalf("activity not ordered created_at DESC, id DESC at %d: %+v then %+v", i, prev, act)
			}
		}
		if act.ID == recorded.ID {
			foundRecorded = true
			var payload map[string]any
			if err := json.Unmarshal(act.Payload, &payload); err != nil {
				t.Fatalf("decode recorded activity payload: %v", err)
			}
			if payload["simplify_debts"] != true {
				t.Fatalf("recorded activity payload = %v", payload)
			}
		}
	}
	if !foundRecorded {
		t.Fatalf("activity missing recorded activity %s: %+v", recorded.ID, res.Activity)
	}
}

func TestBootstrapExcludesLeftDeletedAndHiddenGroups(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	dave := idgen.NewUUIDv7()
	carol := idgen.NewUUIDv7()
	erin := idgen.NewUUIDv7()
	frank := idgen.NewUUIDv7()
	for id, email := range map[uuid.UUID]string{
		alice: "alice@example.com", bob: "bob@example.com", dave: "dave@example.com",
		carol: "carol@example.com", erin: "erin@example.com", frank: "frank@example.com",
	} {
		seedProfile(t, pool, id, email, "User "+id.String()[:8])
	}

	activeGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, activeGroup, alice, "Active", false)
	seedMembershipRaw(t, pool, activeGroup, alice, "owner", false)
	seedMembershipRaw(t, pool, activeGroup, bob, "member", false)
	seedMembershipRaw(t, pool, activeGroup, dave, "member", true)

	leftGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, leftGroup, carol, "Left", false)
	seedMembershipRaw(t, pool, leftGroup, carol, "owner", false)
	seedMembershipRaw(t, pool, leftGroup, alice, "member", true)
	leftExpense := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, leftExpense, leftGroup, carol, "Left expense", 1001, false)

	deletedGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, deletedGroup, erin, "Deleted", true)
	seedMembershipRaw(t, pool, deletedGroup, erin, "owner", false)
	seedMembershipRaw(t, pool, deletedGroup, alice, "owner", false)
	deletedExpense := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, deletedExpense, deletedGroup, erin, "Deleted expense", 1002, false)

	hiddenGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, hiddenGroup, frank, "Hidden", false)
	seedMembershipRaw(t, pool, hiddenGroup, frank, "owner", false)
	hiddenExpense := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, hiddenExpense, hiddenGroup, frank, "Hidden expense", 1003, false)

	activeExpense := idgen.NewUUIDv7()
	seedExpenseRow(t, pool, activeExpense, activeGroup, alice, "Active expense", 1004, false)

	res, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if len(res.Groups) != 1 || res.Groups[0].ID != activeGroup {
		t.Fatalf("groups = %+v, want only %s", res.Groups, activeGroup)
	}
	if len(res.Expenses) != 1 || res.Expenses[0].ID != activeExpense {
		t.Fatalf("expenses = %+v, want only active %s", res.Expenses, activeExpense)
	}
	profileIDs := map[uuid.UUID]bool{}
	for _, p := range res.Profiles {
		profileIDs[p.ID] = true
	}
	if !profileIDs[alice] || !profileIDs[bob] || !profileIDs[dave] {
		t.Fatalf("profiles missing active group user/self: %+v", res.Profiles)
	}
	if profileIDs[carol] || profileIDs[erin] || profileIDs[frank] {
		t.Fatalf("profiles include left-only/deleted/hidden users: %+v", res.Profiles)
	}
}

func TestBootstrapCursorAndLaterWritesAppearInPull(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := seedGroup(t, pool, alice, "Trip")

	beforeCursor := tableMaxSeq(t, pool)
	res, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if res.Cursor != beforeCursor {
		t.Fatalf("Bootstrap cursor = %d, want %d", res.Cursor, beforeCursor)
	}

	expenseID := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          expenseID,
			GroupID:     groupID,
			Description: "After bootstrap",
			AmountMinor: 1200,
			Category:    "general",
			ExpenseDate: "2026-12-19",
			SplitMode:   "equal",
			Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1200}},
			Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 1200}},
		})
		return err
	})
	afterCursor := tableMaxSeq(t, pool)
	if afterCursor <= res.Cursor {
		t.Fatalf("after write max seq = %d, want > bootstrap cursor %d", afterCursor, res.Cursor)
	}

	pulled, err := syncpkg.Pull(ctx, store.New(pool), alice, res.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull after bootstrap: %v", err)
	}
	expenseChanges := changesFor(pulled.Changes, "expense", expenseID)
	if len(expenseChanges) != 1 || expenseChanges[0].Seq <= res.Cursor {
		t.Fatalf("pull after cursor = %+v, want new expense seq > %d", pulled.Changes, res.Cursor)
	}
	if pulled.Cursor != afterCursor {
		t.Fatalf("pull cursor = %d, want %d", pulled.Cursor, afterCursor)
	}

	second, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("second Bootstrap: %v", err)
	}
	if second.Cursor != afterCursor || len(second.Expenses) != 1 || second.Expenses[0].ID != expenseID {
		t.Fatalf("second bootstrap = cursor %d expenses %+v, want cursor %d with new expense", second.Cursor, second.Expenses, afterCursor)
	}
}

func TestBootstrapConsistentUnderConcurrentWrite(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	seedProfile(t, pool, bob, "bob@example.com", "Bob")
	groupID := seedGroup(t, pool, alice, "Trip")
	seedMembershipRaw(t, pool, groupID, bob, "member", false)

	initialExpense := idgen.NewUUIDv7()
	runTx(t, pool, func(q *store.Queries) error {
		_, err := expenses.Create(ctx, q, alice, expenses.ExpenseInput{
			ID:          initialExpense,
			GroupID:     groupID,
			Description: "Before snapshot",
			AmountMinor: 1000,
			Category:    "general",
			ExpenseDate: "2026-12-19",
			SplitMode:   "equal",
			Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 1000}},
			Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 1000}},
		})
		return err
	})
	preCursor := tableMaxSeq(t, pool)

	concurrentExpense := idgen.NewUUIDv7()
	var hookErr error
	var committedSeq int64
	hookCtx := syncpkg.WithBootstrapPauseHook(ctx, func(innerCtx context.Context) {
		hookErr = store.WithTx(innerCtx, pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := expenses.Create(innerCtx, q, alice, expenses.ExpenseInput{
				ID:          concurrentExpense,
				GroupID:     groupID,
				Description: "Concurrent committed expense",
				AmountMinor: 2500,
				Category:    "general",
				ExpenseDate: "2026-12-19",
				SplitMode:   "equal",
				Payers:      []expenses.PayerInput{{UserID: alice, AmountMinor: 2500}},
				Splits:      []expenses.SplitInput{{UserID: alice, AmountMinor: 2500}},
			})
			return err
		})
		if hookErr == nil {
			if err := pool.QueryRow(innerCtx, `SELECT COALESCE(MAX(seq), 0)::bigint FROM change_log`).Scan(&committedSeq); err != nil {
				hookErr = err
			}
		}
	})

	res, err := syncpkg.Bootstrap(hookCtx, pool, alice)
	if hookErr != nil {
		t.Fatalf("concurrent write hook: %v", hookErr)
	}
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if committedSeq <= preCursor {
		t.Fatalf("concurrent write seq = %d, want > pre-snapshot seq %d", committedSeq, preCursor)
	}
	if res.Cursor != preCursor {
		t.Fatalf("bootstrap cursor = %d, want pre-snapshot seq %d after concurrent commit %d", res.Cursor, preCursor, committedSeq)
	}
	if len(res.Expenses) != 1 || res.Expenses[0].ID != initialExpense {
		t.Fatalf("bootstrap expenses = %+v, want only pre-snapshot expense %s", res.Expenses, initialExpense)
	}
	for _, act := range res.Activity {
		if act.ExpenseID != nil && *act.ExpenseID == concurrentExpense {
			t.Fatalf("bootstrap activity leaked concurrent expense activity: %+v", act)
		}
	}

	pulled, err := syncpkg.Pull(ctx, store.New(pool), alice, res.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull after snapshot: %v", err)
	}
	found := false
	for _, change := range pulled.Changes {
		if change.Type == "expense" && change.ID == concurrentExpense {
			found = true
			if change.Seq <= res.Cursor {
				t.Fatalf("concurrent expense seq = %d, want > bootstrap cursor %d", change.Seq, res.Cursor)
			}
		}
	}
	if !found {
		t.Fatalf("pull after bootstrap cursor %d missing concurrent expense: %+v", res.Cursor, pulled.Changes)
	}
}

func TestBootstrapLatestActivityLimitAndOrder(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := seedGroup(t, pool, alice, "Trip")

	base := time.Now().UTC().Add(24 * time.Hour)
	ids := make([]uuid.UUID, 0, 506)
	for i := 1; i <= 505; i++ {
		id := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-" + leftPadHex(i))
		ids = append(ids, id)
		// Adjacent pairs share created_at so id DESC breaks the tie.
		seedActivityRow(t, pool, id, groupID, "expense_added", alice, base.Add(time.Duration(i/2)*time.Second), map[string]any{"description": "Activity"})
	}
	hiddenGroup := idgen.NewUUIDv7()
	seedGroupRow(t, pool, hiddenGroup, alice, "Hidden", false)
	hiddenActivity := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-000000000fff")
	seedActivityRow(t, pool, hiddenActivity, hiddenGroup, "group_created", alice, base.Add(24*time.Hour), map[string]any{"name": "Hidden"})

	res, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap: %v", err)
	}
	if len(res.Activity) != 500 {
		t.Fatalf("activity len = %d, want 500", len(res.Activity))
	}
	if res.Activity[0].ID != ids[504] {
		t.Fatalf("activity[0] = %s, want latest %s", res.Activity[0].ID, ids[504])
	}
	if res.Activity[len(res.Activity)-1].ID != ids[5] {
		t.Fatalf("activity[499] = %s, want oldest retained %s", res.Activity[len(res.Activity)-1].ID, ids[5])
	}
	for i := 1; i < len(res.Activity); i++ {
		prev := res.Activity[i-1]
		cur := res.Activity[i]
		if cur.CreatedAt.After(prev.CreatedAt) ||
			(cur.CreatedAt.Equal(prev.CreatedAt) && cur.ID.String() > prev.ID.String()) {
			t.Fatalf("activity not ordered created_at DESC, id DESC at %d: %+v then %+v", i, prev, cur)
		}
		if cur.ID == hiddenActivity {
			t.Fatalf("bootstrap included activity from non-member hidden group")
		}
	}
}

func TestBootstrapConcurrentOverlappingChangesNotSkipped(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	alice := idgen.NewUUIDv7()
	seedProfile(t, pool, alice, "alice@example.com", "Alice")
	groupID := idgen.NewUUIDv7()
	seedGroupRow(t, pool, groupID, alice, "Trip", false)
	seedMembershipRaw(t, pool, groupID, alice, "owner", false)

	insertExpense := func(tx pgx.Tx, id uuid.UUID, description string) error {
		if _, err := tx.Exec(ctx, `
			INSERT INTO expenses (id, group_id, description, amount_minor, currency, category, expense_date, split_mode, created_by)
			VALUES ($1, $2, $3, 1000, 'EUR', 'general', '2026-12-19', 'equal', $4)`,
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
	if err := insertExpense(tx1, expense1, "First overlapping expense"); err != nil {
		t.Fatalf("tx1 writes: %v", err)
	}
	seq1, err := syncpkg.AppendChange(ctx, store.New(tx1), syncpkg.ChangeParam{
		GroupID: groupID, EntityType: "expense", EntityID: expense1, Op: "upsert", EntityVersion: 1, ActorID: alice,
	})
	if err != nil {
		t.Fatalf("tx1 AppendChange: %v", err)
	}

	type tx2Result struct {
		seq int64
		err error
	}
	aboutToAppend := make(chan struct{})
	allocated := make(chan tx2Result, 1)
	commitDone := make(chan error, 1)
	allowCommit := make(chan struct{})
	expense2 := idgen.NewUUIDv7()
	go func() {
		tx2, err := pool.Begin(ctx)
		if err != nil {
			commitDone <- err
			return
		}
		defer func() { _ = tx2.Rollback(context.Background()) }()
		if err := insertExpense(tx2, expense2, "Second overlapping expense"); err != nil {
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
		allocated <- tx2Result{seq: seq2}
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

	before, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap while tx1 uncommitted: %v", err)
	}
	if before.Cursor != 0 || len(before.Expenses) != 0 {
		t.Fatalf("bootstrap while tx1 uncommitted = cursor %d expenses %+v, want empty", before.Cursor, before.Expenses)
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

	mid, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap after tx1 commit: %v", err)
	}
	if mid.Cursor != seq1 || len(mid.Expenses) != 1 || mid.Expenses[0].ID != expense1 {
		t.Fatalf("bootstrap after tx1 commit = cursor %d expenses %+v, want cursor %d expense %s", mid.Cursor, mid.Expenses, seq1, expense1)
	}
	midSnap, err := syncpkg.Snapshot(ctx, pool, alice, groupID)
	if err != nil {
		t.Fatalf("Snapshot after tx1 commit: %v", err)
	}
	if midSnap.Cursor != seq1 || len(midSnap.Expenses) != 1 || midSnap.Expenses[0].ID != expense1 {
		t.Fatalf("snapshot after tx1 commit = cursor %d expenses %+v, want cursor %d expense %s", midSnap.Cursor, midSnap.Expenses, seq1, expense1)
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

	pulled, err := syncpkg.Pull(ctx, store.New(pool), alice, mid.Cursor, 100)
	if err != nil {
		t.Fatalf("Pull after tx2 commit: %v", err)
	}
	found := false
	for _, change := range pulled.Changes {
		if change.Type == "expense" && change.ID == expense2 {
			found = true
			if change.Seq != seq2 {
				t.Fatalf("expense2 change seq = %d, want %d", change.Seq, seq2)
			}
		}
	}
	if !found {
		t.Fatalf("pull from bootstrap cursor %d missing overlapping expense2 (seq %d): %+v", mid.Cursor, seq2, pulled.Changes)
	}
	if pulled.Cursor < seq2 {
		t.Fatalf("pull cursor = %d, want >= seq2 %d", pulled.Cursor, seq2)
	}
	after, err := syncpkg.Bootstrap(ctx, pool, alice)
	if err != nil {
		t.Fatalf("Bootstrap after tx2 commit: %v", err)
	}
	if after.Cursor != seq2 || len(after.Expenses) != 2 {
		t.Fatalf("bootstrap after tx2 commit = cursor %d expenses %d, want cursor %d and 2 expenses", after.Cursor, len(after.Expenses), seq2)
	}
}

func leftPadHex(n int) string {
	const hex = "0123456789abcdef"
	out := make([]byte, 12)
	for i := 11; i >= 0; i-- {
		out[i] = hex[n&0xf]
		n >>= 4
	}
	return string(out)
}

func TestBootstrapRejectsNilCaller(t *testing.T) {
	pool := testdb.NewPool(t)
	_, err := syncpkg.Bootstrap(context.Background(), pool, uuid.Nil)
	assertAppError(t, err, "unauthorized", 401)
}
