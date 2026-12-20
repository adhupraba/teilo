package activity

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
)

// listCursorID returns a deterministic UUIDv7 with a trailing counter so tests
// can control ordering when rows share created_at.
func listCursorID(n int) uuid.UUID {
	return uuid.MustParse(fmt.Sprintf("0190f5e0-7a3b-7c4d-8e5f-%012x", n))
}

func (f recordFixture) addMembership(t *testing.T, groupID, userID uuid.UUID, role string, left bool) {
	t.Helper()
	if _, err := f.pool.Exec(context.Background(), `
		INSERT INTO group_members (group_id, user_id, role, muted, left_at, version)
		VALUES ($1, $2, $3, false, CASE WHEN $4 THEN now() ELSE NULL END, 1)`,
		groupID, userID, role, left); err != nil {
		t.Fatalf("insert membership: %v", err)
	}
}

func (f recordFixture) deleteGroup(t *testing.T, groupID uuid.UUID) {
	t.Helper()
	if _, err := f.pool.Exec(context.Background(), `UPDATE groups SET deleted_at = now() WHERE id = $1`, groupID); err != nil {
		t.Fatalf("delete group: %v", err)
	}
}

func (f recordFixture) insertActivity(t *testing.T, id, groupID uuid.UUID, typ string, actorID uuid.UUID, expenseID *uuid.UUID, payload any, createdAt time.Time) {
	t.Helper()
	data, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("marshal payload: %v", err)
	}
	var exp any
	if expenseID != nil {
		exp = *expenseID
	}
	if _, err := f.pool.Exec(context.Background(), `
		INSERT INTO activity (id, group_id, type, actor_id, expense_id, payload, created_at)
		VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7)`,
		id, groupID, typ, actorID, exp, string(data), createdAt); err != nil {
		t.Fatalf("insert activity: %v", err)
	}
}

func assertActErr(t *testing.T, err error, status int, code string) {
	t.Helper()
	if err == nil {
		t.Fatalf("error = nil, want %d %s", status, code)
	}
	var ae *apperr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error = %T %v, want *apperr.Error", err, err)
	}
	if ae.Status != status || ae.Code != code {
		t.Fatalf("error = %d/%s, want %d/%s (detail=%q)", ae.Status, ae.Code, status, code, ae.Detail)
	}
}

func activityIDs(items []Activity) []uuid.UUID {
	ids := make([]uuid.UUID, 0, len(items))
	for _, item := range items {
		ids = append(ids, item.ID)
	}
	return ids
}

func assertActivityIDs(t *testing.T, items []Activity, want ...uuid.UUID) {
	t.Helper()
	got := activityIDs(items)
	if len(got) != len(want) {
		t.Fatalf("items = %v, want %v", got, want)
	}
	for i := range got {
		if got[i] != want[i] {
			t.Fatalf("item[%d] = %s, want %s (all=%v)", i, got[i], want[i], got)
		}
	}
}

func TestListFiltersVisibilityAndMembership(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)

	g1 := fx.newGroup(t)
	g2 := fx.newGroup(t)
	gLeft := fx.newGroup(t)
	gHidden := fx.newGroup(t)
	gDeleted := fx.newGroup(t)
	fx.addMembership(t, g1, fx.alice, "owner", false)
	fx.addMembership(t, g1, fx.bob, "member", false)
	fx.addMembership(t, g2, fx.alice, "owner", false)
	fx.addMembership(t, gLeft, fx.alice, "owner", true)
	fx.addMembership(t, gHidden, fx.bob, "owner", false)
	fx.addMembership(t, gDeleted, fx.alice, "owner", false)
	fx.deleteGroup(t, gDeleted)

	e1 := fx.newExpense(t, g1)
	e2 := fx.newExpense(t, g1)
	eLeft := fx.newExpense(t, gLeft)
	eHidden := fx.newExpense(t, gHidden)
	eDeleted := fx.newExpense(t, gDeleted)

	a1 := listCursorID(1)
	a2 := listCursorID(2)
	a3 := listCursorID(3)
	a4 := listCursorID(4)
	a5 := listCursorID(5)
	a6 := listCursorID(6)
	a7 := listCursorID(7)
	a8 := listCursorID(8)

	fx.insertActivity(t, a1, g1, "group_created", fx.alice, nil, map[string]any{"name": "Trip", "currency": "EUR"}, base.Add(time.Second))
	fx.insertActivity(t, a2, g1, "expense_added", fx.alice, &e1, map[string]any{
		"description": "Dinner", "amount_minor": 4500, "currency": "EUR", "split_mode": "equal",
	}, base.Add(2*time.Second))
	fx.insertActivity(t, a3, g1, "expense_updated", fx.alice, &e1, map[string]any{
		"description": "Dinner updated", "amount_minor": 5200, "currency": "EUR", "split_mode": "equal",
	}, base.Add(3*time.Second))
	fx.insertActivity(t, a4, g1, "expense_added", fx.alice, &e2, map[string]any{
		"description": "Taxi", "amount_minor": 1800, "currency": "EUR", "split_mode": "equal",
	}, base.Add(4*time.Second))
	fx.insertActivity(t, a5, g2, "group_created", fx.alice, nil, map[string]any{"name": "Home", "currency": "EUR"}, base.Add(5*time.Second))
	fx.insertActivity(t, a6, gLeft, "expense_added", fx.alice, &eLeft, map[string]any{
		"description": "Left expense", "amount_minor": 100, "currency": "EUR", "split_mode": "equal",
	}, base.Add(6*time.Second))
	fx.insertActivity(t, a7, gHidden, "expense_added", fx.bob, &eHidden, map[string]any{
		"description": "Hidden expense", "amount_minor": 200, "currency": "EUR", "split_mode": "equal",
	}, base.Add(7*time.Second))
	fx.insertActivity(t, a8, gDeleted, "expense_added", fx.alice, &eDeleted, map[string]any{
		"description": "Deleted group expense", "amount_minor": 300, "currency": "EUR", "split_mode": "equal",
	}, base.Add(8*time.Second))

	t.Run("all active groups newest first", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{})
		if err != nil {
			t.Fatalf("List: %v", err)
		}
		assertActivityIDs(t, page.Items, a5, a4, a3, a2, a1)
		if page.NextBefore != nil {
			t.Fatalf("NextBefore = %s, want nil", *page.NextBefore)
		}
		for i, item := range page.Items {
			if item.CreatedAt.Location() != time.UTC {
				t.Fatalf("item[%d] created_at not UTC: %v", i, item.CreatedAt)
			}
		}
		a2Item := page.Items[3]
		if a2Item.ID != a2 || a2Item.GroupID != g1 || a2Item.Type != "expense_added" || a2Item.ActorID != fx.alice ||
			a2Item.ExpenseID == nil || *a2Item.ExpenseID != e1 || a2Item.SettlementID != nil || a2Item.CommentID != nil {
			t.Fatalf("a2 item = %+v", a2Item)
		}
		assertJSONEqual(t, a2Item.Payload, map[string]any{
			"description": "Dinner", "amount_minor": 4500, "currency": "EUR", "split_mode": "equal",
		})
	})

	t.Run("group filter", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1})
		if err != nil {
			t.Fatalf("List g1: %v", err)
		}
		assertActivityIDs(t, page.Items, a4, a3, a2, a1)
		page, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &g2})
		if err != nil {
			t.Fatalf("List g2: %v", err)
		}
		assertActivityIDs(t, page.Items, a5)
	})

	t.Run("inaccessible group filters collapse to not_member", func(t *testing.T) {
		for name, groupID := range map[string]uuid.UUID{
			"left":        gLeft,
			"hidden":      gHidden,
			"deleted":     gDeleted,
			"nonexistent": idgen.NewUUIDv7(),
		} {
			t.Run(name, func(t *testing.T) {
				_, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID})
				assertActErr(t, err, 404, "not_member")
			})
		}
	})

	t.Run("expense filter", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{ExpenseID: &e1})
		if err != nil {
			t.Fatalf("List e1: %v", err)
		}
		assertActivityIDs(t, page.Items, a3, a2)
		page, err = List(ctx, q, fx.alice, ActivityFilter{ExpenseID: &e2})
		if err != nil {
			t.Fatalf("List e2: %v", err)
		}
		assertActivityIDs(t, page.Items, a4)
	})

	t.Run("inaccessible expense filters collapse to not_member", func(t *testing.T) {
		for name, expenseID := range map[string]uuid.UUID{
			"left":        eLeft,
			"hidden":      eHidden,
			"deleted":     eDeleted,
			"nonexistent": idgen.NewUUIDv7(),
		} {
			t.Run(name, func(t *testing.T) {
				_, err := List(ctx, q, fx.alice, ActivityFilter{ExpenseID: &expenseID})
				assertActErr(t, err, 404, "not_member")
			})
		}
	})

	t.Run("group and expense filters combine", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, ExpenseID: &e1})
		if err != nil {
			t.Fatalf("List g1 e1: %v", err)
		}
		assertActivityIDs(t, page.Items, a3, a2)

		// Both groups are visible to Alice, but the expense belongs to g1, not g2.
		_, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &g2, ExpenseID: &e1})
		assertActErr(t, err, 404, "not_member")

		// Hidden group and hidden expense both collapse to not_member.
		_, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, ExpenseID: &eHidden})
		assertActErr(t, err, 404, "not_member")
		_, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &gHidden, ExpenseID: &e1})
		assertActErr(t, err, 404, "not_member")
	})
}

func TestListPaginationNoDuplicatesOrGapsWithEqualCreatedAt(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	groupID := fx.newGroup(t)
	fx.addMembership(t, groupID, fx.alice, "owner", false)

	same := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	for n := 1; n <= 7; n++ {
		fx.insertActivity(t, listCursorID(n), groupID, "group_created", fx.alice, nil,
			map[string]any{"name": "Trip", "currency": "EUR"}, same)
	}

	t.Run("walk with limit 2", func(t *testing.T) {
		var before *uuid.UUID
		var got []uuid.UUID
		pageSizes := []int{2, 2, 2, 1}
		wantNextIDs := []uuid.UUID{listCursorID(6), listCursorID(4), listCursorID(2), uuid.Nil}
		for i, size := range pageSizes {
			page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Before: before, Limit: 2})
			if err != nil {
				t.Fatalf("page %d: %v", i, err)
			}
			if len(page.Items) != size {
				t.Fatalf("page %d size = %d, want %d", i, len(page.Items), size)
			}
			got = append(got, activityIDs(page.Items)...)
			if i < 3 {
				if page.NextBefore == nil || *page.NextBefore != wantNextIDs[i] {
					t.Fatalf("page %d NextBefore = %v, want %s", i, page.NextBefore, wantNextIDs[i])
				}
				before = page.NextBefore
			} else if page.NextBefore != nil {
				t.Fatalf("last page NextBefore = %s, want nil", *page.NextBefore)
			}
		}
		want := []uuid.UUID{
			listCursorID(7), listCursorID(6), listCursorID(5), listCursorID(4),
			listCursorID(3), listCursorID(2), listCursorID(1),
		}
		if len(got) != len(want) {
			t.Fatalf("collected %d items, want %d: %v", len(got), len(want), got)
		}
		seen := map[uuid.UUID]bool{}
		for i := range want {
			if got[i] != want[i] {
				t.Fatalf("collected[%d] = %s, want %s (all=%v)", i, got[i], want[i], got)
			}
			if seen[got[i]] {
				t.Fatalf("duplicate id %s", got[i])
			}
			seen[got[i]] = true
		}
	})

	t.Run("exact page size returns nil next_before", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Limit: 7})
		if err != nil {
			t.Fatalf("List: %v", err)
		}
		if len(page.Items) != 7 || page.NextBefore != nil {
			t.Fatalf("items=%d next=%v, want 7/nil", len(page.Items), page.NextBefore)
		}
	})

	t.Run("created_at sorts before id", func(t *testing.T) {
		// Newer timestamp with a lower id must sort first.
		newerID := listCursorID(0)
		fx.insertActivity(t, newerID, groupID, "group_created", fx.alice, nil,
			map[string]any{"name": "Trip", "currency": "EUR"}, same.Add(time.Second))
		page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Limit: 2})
		if err != nil {
			t.Fatalf("List: %v", err)
		}
		assertActivityIDs(t, page.Items, newerID, listCursorID(7))
		if page.NextBefore == nil || *page.NextBefore != listCursorID(7) {
			t.Fatalf("NextBefore = %v, want %s", page.NextBefore, listCursorID(7))
		}
	})
}

func TestListLimitDefaultAndValidation(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	groupID := fx.newGroup(t)
	fx.addMembership(t, groupID, fx.alice, "owner", false)

	base := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	for n := 1; n <= 55; n++ {
		fx.insertActivity(t, listCursorID(n), groupID, "group_created", fx.alice, nil,
			map[string]any{"name": "Trip", "currency": "EUR"}, base.Add(time.Duration(n)*time.Second))
	}

	page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID})
	if err != nil {
		t.Fatalf("List default: %v", err)
	}
	if len(page.Items) != 50 {
		t.Fatalf("default items = %d, want 50", len(page.Items))
	}
	if page.Items[0].ID != listCursorID(55) || page.Items[49].ID != listCursorID(6) {
		t.Fatalf("default page bounds = %s..%s, want id55..id6", page.Items[0].ID, page.Items[49].ID)
	}
	if page.NextBefore == nil || *page.NextBefore != listCursorID(6) {
		t.Fatalf("default NextBefore = %v, want last returned id6", page.NextBefore)
	}

	rest, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Before: page.NextBefore})
	if err != nil {
		t.Fatalf("List rest: %v", err)
	}
	if len(rest.Items) != 5 || rest.Items[0].ID != listCursorID(5) || rest.Items[4].ID != listCursorID(1) {
		t.Fatalf("rest = %v", activityIDs(rest.Items))
	}
	if rest.NextBefore != nil {
		t.Fatalf("rest NextBefore = %s, want nil", *rest.NextBefore)
	}

	page, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Limit: 1})
	if err != nil {
		t.Fatalf("List limit 1: %v", err)
	}
	if len(page.Items) != 1 || page.NextBefore == nil || *page.NextBefore != listCursorID(55) {
		t.Fatalf("limit 1 = items %v next %v", activityIDs(page.Items), page.NextBefore)
	}

	page, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Limit: 200})
	if err != nil {
		t.Fatalf("List limit 200: %v", err)
	}
	if len(page.Items) != 55 || page.NextBefore != nil {
		t.Fatalf("limit 200 = %d items next %v, want 55/nil", len(page.Items), page.NextBefore)
	}

	for _, limit := range []int{-1, -50, 201, 1000} {
		_, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &groupID, Limit: limit})
		assertActErr(t, err, 400, "validation_error")
	}
}

func TestListBeforeCursorValidation(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)
	base := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)

	g1 := fx.newGroup(t)
	gLeft := fx.newGroup(t)
	gHidden := fx.newGroup(t)
	gDeleted := fx.newGroup(t)
	fx.addMembership(t, g1, fx.alice, "owner", false)
	fx.addMembership(t, gLeft, fx.alice, "owner", true)
	fx.addMembership(t, gHidden, fx.bob, "owner", false)
	fx.addMembership(t, gDeleted, fx.alice, "owner", false)
	fx.deleteGroup(t, gDeleted)

	aOld := listCursorID(1)
	aVis := listCursorID(2)
	aNew := listCursorID(3)
	aLeft := listCursorID(4)
	aHidden := listCursorID(5)
	aDeleted := listCursorID(6)
	payload := map[string]any{"name": "Trip", "currency": "EUR"}
	fx.insertActivity(t, aOld, g1, "group_created", fx.alice, nil, payload, base.Add(time.Second))
	fx.insertActivity(t, aVis, g1, "group_created", fx.alice, nil, payload, base.Add(2*time.Second))
	fx.insertActivity(t, aNew, g1, "group_created", fx.alice, nil, payload, base.Add(3*time.Second))
	fx.insertActivity(t, aLeft, gLeft, "group_created", fx.alice, nil, payload, base.Add(4*time.Second))
	fx.insertActivity(t, aHidden, gHidden, "group_created", fx.bob, nil, payload, base.Add(5*time.Second))
	fx.insertActivity(t, aDeleted, gDeleted, "group_created", fx.alice, nil, payload, base.Add(6*time.Second))

	t.Run("unknown before is 422 validation_error", func(t *testing.T) {
		unknown := idgen.NewUUIDv7()
		_, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, Before: &unknown})
		assertActErr(t, err, 422, "validation_error")
	})

	t.Run("non-v7 before is 422 validation_error", func(t *testing.T) {
		for name, cursor := range map[string]uuid.UUID{
			"v4":  uuid.MustParse("550e8400-e29b-41d4-a716-446655440000"),
			"nil": uuid.Nil,
		} {
			t.Run(name, func(t *testing.T) {
				c := cursor
				_, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, Before: &c})
				assertActErr(t, err, 422, "validation_error")
			})
		}
	})

	t.Run("before not visible in caller groups is 422 validation_error", func(t *testing.T) {
		for name, cursor := range map[string]uuid.UUID{
			"left":    aLeft,
			"hidden":  aHidden,
			"deleted": aDeleted,
		} {
			t.Run(name, func(t *testing.T) {
				c := cursor
				_, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, Before: &c})
				assertActErr(t, err, 422, "validation_error")
			})
		}
	})

	t.Run("visible before returns strictly older rows", func(t *testing.T) {
		page, err := List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, Before: &aVis})
		if err != nil {
			t.Fatalf("List before visible: %v", err)
		}
		assertActivityIDs(t, page.Items, aOld)
		if page.NextBefore != nil {
			t.Fatalf("NextBefore = %s, want nil", *page.NextBefore)
		}

		page, err = List(ctx, q, fx.alice, ActivityFilter{GroupID: &g1, Before: &aOld})
		if err != nil {
			t.Fatalf("List before oldest: %v", err)
		}
		if page.Items == nil || len(page.Items) != 0 {
			t.Fatalf("items = %#v, want empty non-nil slice", page.Items)
		}
		if page.NextBefore != nil {
			t.Fatalf("NextBefore = %s, want nil", *page.NextBefore)
		}
	})
}

func TestListRequiresCallerAndQueries(t *testing.T) {
	fx := setupRecordFixture(t)
	ctx := context.Background()
	q := store.New(fx.pool)

	if _, err := List(ctx, q, uuid.Nil, ActivityFilter{}); err == nil {
		t.Fatal("List with nil caller error = nil, want error")
	} else {
		assertActErr(t, err, 401, "unauthorized")
	}
	if _, err := List(ctx, nil, fx.alice, ActivityFilter{}); err == nil {
		t.Fatal("List with nil queries error = nil, want error")
	}
	groupID := fx.newGroup(t)
	fx.addMembership(t, groupID, fx.alice, "owner", false)
	var nilCtx context.Context
	if _, err := List(nilCtx, q, fx.alice, ActivityFilter{GroupID: &groupID}); err != nil {
		t.Fatalf("List with nil ctx: %v", err)
	}
}
