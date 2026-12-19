package groups

import (
	"context"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
)

func TestGroupHelpersAndNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	inviteID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")

	if got := utcTime(pgtype.Timestamptz{}); !got.IsZero() {
		t.Fatalf("utcTime(invalid) = %v", got)
	}
	leftAt := time.Date(2026, 12, 19, 12, 34, 56, 0, time.UTC)
	member := groupMemberFromStore(store.GroupMember{
		GroupID: groupID, UserID: userID, Role: "member",
		JoinedAt: pgtype.Timestamptz{Time: time.Date(2026, 12, 18, 0, 0, 0, 0, time.UTC), Valid: true},
		LeftAt:   pgtype.Timestamptz{Time: leftAt, Valid: true},
	})
	if member.LeftAt == nil || !member.LeftAt.Equal(leftAt) || member.LeftAt.Location() != time.UTC {
		t.Fatalf("groupMemberFromStore leftAt = %v, want %v UTC", member.LeftAt, leftAt)
	}

	createReq := CreateGroupInput{ID: userID, Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true}
	if _, err := Create(nilCtx, nil, userID, createReq); err == nil {
		t.Fatal("Create(nil queries) error = nil")
	}
	if _, err := Create(ctx, store.New(nil), uuid.Nil, createReq); err == nil {
		t.Fatal("Create(nil actor) error = nil")
	}
	if _, err := Update(nilCtx, nil, userID, groupID, UpdateGroupInput{BaseVersion: 1}); err == nil {
		t.Fatal("Update(nil queries) error = nil")
	}
	if _, err := Delete(nilCtx, nil, userID, groupID, 1); err == nil {
		t.Fatal("Delete(nil queries) error = nil")
	}

	if _, err := AddMember(nilCtx, nil, userID, groupID, otherID); err == nil {
		t.Fatal("AddMember(nil queries) error = nil")
	}
	if _, err := Leave(nilCtx, nil, userID, groupID, otherID); err == nil {
		t.Fatal("Leave(nil queries) error = nil")
	}
	if _, err := SetMuted(nilCtx, nil, userID, groupID, true); err == nil {
		t.Fatal("SetMuted(nil queries) error = nil")
	}
	if _, err := CreateInvite(nilCtx, nil, userID, groupID, InviteCreateInput{}); err == nil {
		t.Fatal("CreateInvite(nil queries) error = nil")
	}
	if _, err := CreateInvite(ctx, store.New(nil), uuid.Nil, groupID, InviteCreateInput{}); err == nil {
		t.Fatal("CreateInvite(nil actor) error = nil")
	}
	if _, err := ListInvites(nilCtx, nil, userID, groupID); err == nil {
		t.Fatal("ListInvites(nil queries) error = nil")
	}
	if _, err := PreviewInvite(nilCtx, nil, userID, "token"); err == nil {
		t.Fatal("PreviewInvite(nil queries) error = nil")
	}
	if _, err := AcceptInvite(nilCtx, nil, userID, "token"); err == nil {
		t.Fatal("AcceptInvite(nil queries) error = nil")
	}
	if _, err := AcceptInvite(ctx, store.New(nil), uuid.Nil, "token"); err == nil {
		t.Fatal("AcceptInvite(nil caller) error = nil")
	}
	if err := RevokeInvite(nilCtx, nil, userID, groupID, inviteID); err == nil {
		t.Fatal("RevokeInvite(nil queries) error = nil")
	}
}

func TestGroupDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	otherID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e2f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	inviteID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")
	createReq := CreateGroupInput{ID: groupID, Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true}
	updateReq := UpdateGroupInput{Name: "Trip", Currency: "EUR", Icon: "plane", Color: 1, SimplifyDebts: true, BaseVersion: 1}
	if _, err := Create(ctx, q, userID, createReq); err == nil {
		t.Fatal("Create(closed pool) error = nil")
	}
	if _, err := Update(ctx, q, userID, groupID, updateReq); err == nil {
		t.Fatal("Update(closed pool) error = nil")
	}
	if _, err := Delete(ctx, q, userID, groupID, 1); err == nil {
		t.Fatal("Delete(closed pool) error = nil")
	}
	if _, err := AddMember(ctx, q, userID, groupID, otherID); err == nil {
		t.Fatal("AddMember(closed pool) error = nil")
	}
	if _, err := Leave(ctx, q, userID, groupID, otherID); err == nil {
		t.Fatal("Leave(closed pool) error = nil")
	}
	if _, err := SetMuted(ctx, q, userID, groupID, true); err == nil {
		t.Fatal("SetMuted(closed pool) error = nil")
	}
	if _, err := CreateInvite(ctx, q, userID, groupID, InviteCreateInput{}); err == nil {
		t.Fatal("CreateInvite(closed pool) error = nil")
	}
	if _, err := ListInvites(ctx, q, userID, groupID); err == nil {
		t.Fatal("ListInvites(closed pool) error = nil")
	}
	if _, err := PreviewInvite(ctx, q, userID, "token"); err == nil {
		t.Fatal("PreviewInvite(closed pool) error = nil")
	}
	if _, err := AcceptInvite(ctx, q, userID, "token"); err == nil {
		t.Fatal("AcceptInvite(closed pool) error = nil")
	}
	if err := RevokeInvite(ctx, q, userID, groupID, inviteID); err == nil {
		t.Fatal("RevokeInvite(closed pool) error = nil")
	}
}
