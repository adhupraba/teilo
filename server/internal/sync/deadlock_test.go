package sync_test

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/expenses"
	"github.com/adhupraba/teilo/server/internal/groups"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

type deadlockFixture struct {
	pool    *pgxpool.Pool
	alice   uuid.UUID
	bob     uuid.UUID
	groupID uuid.UUID
}

func newDeadlockFixture(t *testing.T) deadlockFixture {
	t.Helper()
	pool := testdb.NewPool(t)
	ctx := context.Background()
	f := deadlockFixture{
		pool:    pool,
		alice:   idgen.NewUUIDv7(),
		bob:     idgen.NewUUIDv7(),
		groupID: idgen.NewUUIDv7(),
	}
	if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'alice@example.com', 'Alice', 1, 'en')`, f.alice); err != nil {
		t.Fatalf("insert alice: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'bob@example.com', 'Bob', 2, 'en')`, f.bob); err != nil {
		t.Fatalf("insert bob: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', 'plane', 1, true, $2)`, f.groupID, f.alice); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'owner', false)`, f.groupID, f.alice); err != nil {
		t.Fatalf("insert owner membership: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted) VALUES ($1, $2, 'member', false)`, f.groupID, f.bob); err != nil {
		t.Fatalf("insert member membership: %v", err)
	}
	return f
}

func accountPrefs() accounts.NotificationPrefs {
	return accounts.NotificationPrefs{
		ExpenseAdded:       true,
		ExpenseUpdated:     true,
		ExpenseDeleted:     true,
		SettlementRecorded: true,
		CommentAdded:       true,
		MemberJoined:       true,
	}
}

func assertNoDeadlockError(t *testing.T, err error, label string) {
	t.Helper()
	if err == nil {
		return
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "40P01" {
		t.Fatalf("%s hit SQLSTATE 40P01 deadlock: %v", label, err)
	}
	t.Fatalf("%s error = %v", label, err)
}

func waitResult(t *testing.T, ch <-chan error, label string) {
	t.Helper()
	select {
	case err := <-ch:
		assertNoDeadlockError(t, err, label)
	case <-time.After(15 * time.Second):
		t.Fatalf("timed out waiting for %s", label)
	}
}

func TestAdvisoryLockRowLockDeadlockProfileAndDeleteFanout(t *testing.T) {
	cases := []struct {
		name     string
		holder   func(ctx context.Context, q *store.Queries, f deadlockFixture) error
		mutation func(ctx context.Context, q *store.Queries, f deadlockFixture) error
	}{
		{
			name: "profile update vs group update",
			holder: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := accounts.UpdateProfile(ctx, q, f.bob, accounts.UpdateInput{
					DisplayName: "Bob Updated", AvatarColor: 2, Locale: "en",
					NotificationPrefs: accountPrefs(), BaseVersion: 1,
				})
				return err
			},
			mutation: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := groups.Update(ctx, q, f.alice, f.groupID, groups.UpdateGroupInput{
					Name: "Trip Renamed", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
				})
				return err
			},
		},
		{
			name: "profile update vs expense create",
			holder: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := accounts.UpdateProfile(ctx, q, f.bob, accounts.UpdateInput{
					DisplayName: "Bob Updated", AvatarColor: 2, Locale: "en",
					NotificationPrefs: accountPrefs(), BaseVersion: 1,
				})
				return err
			},
			mutation: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := expenses.Create(ctx, q, f.alice, expenses.ExpenseInput{
					ID: idgen.NewUUIDv7(), GroupID: f.groupID, Description: "Deadlock expense",
					AmountMinor: 1000, Category: "general", ExpenseDate: "2026-12-19", SplitMode: "equal",
					Payers: []expenses.PayerInput{{UserID: f.alice, AmountMinor: 1000}},
					Splits: []expenses.SplitInput{{UserID: f.alice, AmountMinor: 1000}},
				})
				return err
			},
		},
		{
			name: "account deletion vs group update",
			holder: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := accounts.DeleteAccount(ctx, q, f.bob)
				return err
			},
			mutation: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := groups.Update(ctx, q, f.alice, f.groupID, groups.UpdateGroupInput{
					Name: "Trip Renamed", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
				})
				return err
			},
		},
		{
			name: "account deletion vs expense create",
			holder: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := accounts.DeleteAccount(ctx, q, f.bob)
				return err
			},
			mutation: func(ctx context.Context, q *store.Queries, f deadlockFixture) error {
				_, err := expenses.Create(ctx, q, f.alice, expenses.ExpenseInput{
					ID: idgen.NewUUIDv7(), GroupID: f.groupID, Description: "Deadlock expense",
					AmountMinor: 1000, Category: "general", ExpenseDate: "2026-12-19", SplitMode: "equal",
					Payers: []expenses.PayerInput{{UserID: f.alice, AmountMinor: 1000}},
					Splits: []expenses.SplitInput{{UserID: f.alice, AmountMinor: 1000}},
				})
				return err
			},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f := newDeadlockFixture(t)
			baseCtx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
			defer cancel()

			holderAtLock := make(chan struct{})
			releaseHolder := make(chan struct{})
			var releaseHolderOnce sync.Once
			releaseHolderFn := func() { releaseHolderOnce.Do(func() { close(releaseHolder) }) }
			defer releaseHolderFn()
			var holderOnce sync.Once
			holderCtx := syncpkg.WithAppendChangeHooks(baseCtx, syncpkg.AppendChangeHooks{
				AfterLock: func(context.Context) {
					holderOnce.Do(func() {
						close(holderAtLock)
						<-releaseHolder
					})
				},
			})
			holderErr := make(chan error, 1)
			go func() {
				holderErr <- store.WithTx(holderCtx, f.pool, func(tx pgx.Tx, q *store.Queries) error {
					return tc.holder(holderCtx, q, f)
				})
			}()
			select {
			case <-holderAtLock:
			case <-time.After(5 * time.Second):
				t.Fatal("holder did not reach advisory lock")
			}

			mutationAtLock := make(chan struct{})
			var mutationOnce sync.Once
			mutationCtx := syncpkg.WithAppendChangeHooks(baseCtx, syncpkg.AppendChangeHooks{
				BeforeLock: func(context.Context) {
					mutationOnce.Do(func() { close(mutationAtLock) })
				},
			})
			mutationErr := make(chan error, 1)
			go func() {
				mutationErr <- store.WithTx(mutationCtx, f.pool, func(tx pgx.Tx, q *store.Queries) error {
					return tc.mutation(mutationCtx, q, f)
				})
			}()
			select {
			case <-mutationAtLock:
			case <-time.After(5 * time.Second):
				t.Fatal("mutation did not acquire its row lock and reach AppendChange")
			}

			releaseHolderFn()
			waitResult(t, holderErr, "holder")
			waitResult(t, mutationErr, "mutation")
		})
	}
}

func TestAdvisoryLockRowLockDeadlockSameUserProfileUpdate(t *testing.T) {
	f := newDeadlockFixture(t)
	baseCtx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	// Another mutation holds the change-log advisory lock after updating group
	// settings but before inserting the change_log/activity rows that
	// reference the same actor profile.
	mutationAtLock := make(chan struct{})
	releaseMutation := make(chan struct{})
	var releaseMutationOnce sync.Once
	releaseMutationFn := func() { releaseMutationOnce.Do(func() { close(releaseMutation) }) }
	defer releaseMutationFn()
	var mutationOnce sync.Once
	mutationCtx := syncpkg.WithAppendChangeHooks(baseCtx, syncpkg.AppendChangeHooks{
		AfterLock: func(context.Context) {
			mutationOnce.Do(func() {
				close(mutationAtLock)
				<-releaseMutation
			})
		},
	})
	mutationErr := make(chan error, 1)
	go func() {
		mutationErr <- store.WithTx(mutationCtx, f.pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := groups.Update(mutationCtx, q, f.alice, f.groupID, groups.UpdateGroupInput{
				Name: "Same user group rename", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1,
			})
			return err
		})
	}()
	select {
	case <-mutationAtLock:
	case <-time.After(5 * time.Second):
		t.Fatal("mutation did not reach advisory lock")
	}

	profileLocked := make(chan struct{})
	var profileOnce sync.Once
	profileCtx := syncpkg.WithAppendChangeHooks(baseCtx, syncpkg.AppendChangeHooks{
		BeforeLock: func(context.Context) {
			profileOnce.Do(func() { close(profileLocked) })
		},
	})
	profileErr := make(chan error, 1)
	go func() {
		profileErr <- store.WithTx(profileCtx, f.pool, func(tx pgx.Tx, q *store.Queries) error {
			_, err := accounts.UpdateProfile(profileCtx, q, f.alice, accounts.UpdateInput{
				DisplayName: "Alice Updated", AvatarColor: 1, Locale: "en",
				NotificationPrefs: accountPrefs(), BaseVersion: 1,
			})
			return err
		})
	}()
	select {
	case <-profileLocked:
	case <-time.After(5 * time.Second):
		t.Fatal("profile update did not acquire its profile lock")
	}

	releaseMutationFn()
	waitResult(t, mutationErr, "mutation")
	waitResult(t, profileErr, "profile update")

	var version int
	if err := f.pool.QueryRow(context.Background(), `SELECT version FROM profiles WHERE id = $1`, f.alice).Scan(&version); err != nil {
		t.Fatalf("query profile version: %v", err)
	}
	if version != 2 {
		t.Fatalf("alice profile version = %d, want 2", version)
	}
	var groupVersion int
	if err := f.pool.QueryRow(context.Background(), `SELECT version FROM groups WHERE id = $1`, f.groupID).Scan(&groupVersion); err != nil {
		t.Fatalf("query group version: %v", err)
	}
	if groupVersion != 2 {
		t.Fatalf("group version = %d, want 2", groupVersion)
	}
}
