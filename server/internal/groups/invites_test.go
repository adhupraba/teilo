package groups

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

func hashInviteTokenForTest(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

func insertInviteFixture(t *testing.T, pool *pgxpool.Pool, id, groupID, createdBy uuid.UUID, token string, expiresAt time.Time, maxUses, uses int, revoked bool) {
	t.Helper()
	_, err := pool.Exec(context.Background(),
		`INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses, uses, revoked_at)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, CASE WHEN $8 THEN now() ELSE NULL END)`,
		id, groupID, hashInviteTokenForTest(token), createdBy, expiresAt, maxUses, uses, revoked)
	requireNoError(t, err, "insert invite fixture")
}

func testInviteToken(ch byte) string {
	return strings.Repeat(string(ch), 43)
}

func createInviteForTest(t *testing.T, pool *pgxpool.Pool, actor, groupID uuid.UUID, req InviteCreateInput) InviteCreateResponse {
	t.Helper()
	res, err := withGroupsTx(t, context.Background(), pool, func(ctx context.Context, q *store.Queries) (InviteCreateResponse, error) {
		return CreateInvite(ctx, q, actor, groupID, req)
	})
	requireNoError(t, err, "create invite fixture")
	return res
}

func TestCreateInviteDefaultsCustomValidationAndTokenHashOnly(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	leftMember := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	insertProfileFixture(t, pool, leftMember, "left@example.com", "Left")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Invite Create Secret Group")
	insertMembershipFixture(t, pool, groupID, leftMember, "member", true)

	create := func(actor, gid uuid.UUID, req InviteCreateInput) (InviteCreateResponse, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteCreateResponse, error) {
			return CreateInvite(ctx, q, actor, gid, req)
		})
	}

	before := time.Now().UTC()
	def, err := create(alice, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})
	requireNoError(t, err, "CreateInvite defaults")
	after := time.Now().UTC()

	if def.ID == uuid.Nil {
		t.Fatal("created invite id is nil")
	}
	if _, err := idgen.ParseUUIDv7(def.ID.String()); err != nil {
		t.Fatalf("created invite id %s is not UUIDv7: %v", def.ID, err)
	}
	if len(def.Token) != 43 {
		t.Fatalf("token length = %d, want 43", len(def.Token))
	}
	rawToken, err := base64.RawURLEncoding.DecodeString(def.Token)
	requireNoError(t, err, "decode token")
	if len(rawToken) != 32 {
		t.Fatalf("decoded token bytes = %d, want 32", len(rawToken))
	}
	if def.URL != "https://teilo.example.com/join/"+def.Token {
		t.Fatalf("url = %q, want public URL + /join/ + token", def.URL)
	}
	if def.MaxUses != 10 || def.Uses != 0 {
		t.Fatalf("default max_uses/uses = %d/%d, want 10/0", def.MaxUses, def.Uses)
	}
	assertUTCTimestamp(t, def.ExpiresAt, "expires_at")
	expiryBase := def.ExpiresAt.Add(-7 * 24 * time.Hour)
	if expiryBase.Before(before.Add(-time.Second)) || expiryBase.After(after.Add(time.Second)) {
		t.Fatalf("default expires_at = %v, want ~7 days from creation", def.ExpiresAt)
	}

	var (
		storedID      uuid.UUID
		storedGroup   uuid.UUID
		storedHash    []byte
		storedCreator uuid.UUID
		storedExpires pgtype.Timestamptz
		storedMax     int32
		storedUses    int32
		storedRevoked pgtype.Timestamptz
	)
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT id, group_id, token_hash, created_by, expires_at, max_uses, uses, revoked_at
		 FROM group_invites WHERE id = $1`, def.ID).Scan(
		&storedID, &storedGroup, &storedHash, &storedCreator, &storedExpires, &storedMax, &storedUses, &storedRevoked),
		"load stored invite")
	if storedID != def.ID || storedGroup != groupID || storedCreator != alice {
		t.Fatalf("stored invite identity = id:%s group:%s creator:%s", storedID, storedGroup, storedCreator)
	}
	if len(storedHash) != 32 || !bytes.Equal(storedHash, hashInviteTokenForTest(def.Token)) {
		t.Fatalf("stored token_hash = %x, want sha256(token)", storedHash)
	}
	if bytes.Equal(storedHash, []byte(def.Token)) || bytes.Contains(storedHash, []byte(def.Token)) {
		t.Fatal("stored token_hash contains plaintext token")
	}
	if storedMax != 10 || storedUses != 0 || storedRevoked.Valid {
		t.Fatalf("stored invite max/uses/revoked = %d/%d/%v", storedMax, storedUses, storedRevoked.Valid)
	}
	if !storedExpires.Valid || !storedExpires.Time.UTC().Equal(def.ExpiresAt) {
		t.Fatalf("stored expires_at = %v, want %v", storedExpires.Time, def.ExpiresAt)
	}
	// The plaintext token must not appear in any group_invites text/byte column.
	if n := countRows(t, pool,
		`SELECT count(*) FROM group_invites WHERE encode(token_hash, 'escape') = $1 OR token_hash = $2`,
		def.Token, []byte(def.Token)); n != 0 {
		t.Fatalf("plaintext token persisted in group_invites rows = %d", n)
	}

	custom, err := create(alice, groupID, InviteCreateInput{
		ExpiresInDays: intPtr(30),
		MaxUses:       intPtr(100),
		PublicURL:     "https://teilo.example.com/",
	})
	requireNoError(t, err, "CreateInvite custom")
	if custom.MaxUses != 100 || custom.Uses != 0 {
		t.Fatalf("custom max_uses/uses = %d/%d, want 100/0", custom.MaxUses, custom.Uses)
	}
	if !strings.HasSuffix(custom.URL, "/join/"+custom.Token) || strings.Contains(custom.URL, "//join/") {
		t.Fatalf("custom url = %q, want clean /join/ suffix", custom.URL)
	}
	customExpiryBase := custom.ExpiresAt.Add(-30 * 24 * time.Hour)
	if customExpiryBase.Before(before.Add(-time.Second)) || customExpiryBase.After(after.Add(time.Second)) {
		t.Fatalf("custom expires_at = %v, want ~30 days from creation", custom.ExpiresAt)
	}
	if custom.Token == def.Token {
		t.Fatal("two created invites reused the same token")
	}

	minCustom, err := create(alice, groupID, InviteCreateInput{
		ExpiresInDays: intPtr(1),
		MaxUses:       intPtr(1),
		PublicURL:     "https://teilo.example.com",
	})
	requireNoError(t, err, "CreateInvite minimum bounds")
	if minCustom.MaxUses != 1 || minCustom.Uses != 0 {
		t.Fatalf("minimum max_uses/uses = %d/%d, want 1/0", minCustom.MaxUses, minCustom.Uses)
	}

	rowsBefore := countRows(t, pool, `SELECT count(*) FROM group_invites`)
	validationCases := []struct {
		name  string
		field string
		req   InviteCreateInput
	}{
		{name: "days zero", field: "expires_in_days", req: InviteCreateInput{ExpiresInDays: intPtr(0)}},
		{name: "days negative", field: "expires_in_days", req: InviteCreateInput{ExpiresInDays: intPtr(-1)}},
		{name: "days too large", field: "expires_in_days", req: InviteCreateInput{ExpiresInDays: intPtr(31)}},
		{name: "uses zero", field: "max_uses", req: InviteCreateInput{MaxUses: intPtr(0)}},
		{name: "uses negative", field: "max_uses", req: InviteCreateInput{MaxUses: intPtr(-1)}},
		{name: "uses too large", field: "max_uses", req: InviteCreateInput{MaxUses: intPtr(101)}},
	}
	for _, tc := range validationCases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := create(alice, groupID, tc.req)
			ae := assertAppError(t, err, 400, "validation_error")
			found := false
			for _, fe := range ae.FieldErrors {
				if fe.Field == tc.field {
					found = true
				}
				if strings.Contains(fe.Message, "https://") || strings.Contains(fe.Message, "token") {
					t.Errorf("validation field message leaks details: %q", fe.Message)
				}
			}
			if !found {
				t.Fatalf("validation field errors = %+v, want field %q", ae.FieldErrors, tc.field)
			}
		})
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites`); n != rowsBefore {
		t.Fatalf("invalid creates inserted invite rows = %d, want unchanged %d", n, rowsBefore)
	}

	_, err = create(outsider, groupID, InviteCreateInput{})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = create(leftMember, groupID, InviteCreateInput{})
	_ = assertAppError(t, err, 404, "not_member")
	_, err = create(alice, uuid.Nil, InviteCreateInput{})
	_ = assertAppError(t, err, 404, "not_member")

	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, alice, "Deleted Invite Group", true)
	insertMembershipFixture(t, pool, deletedGroup, alice, "owner", false)
	_, err = create(alice, deletedGroup, InviteCreateInput{})
	_ = assertAppError(t, err, 404, "not_member")
}

func intPtr(v int) *int { return &v }

func TestListInvitesMetadataOrderingMembershipAndNoSecrets(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	leftMember := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	insertProfileFixture(t, pool, leftMember, "left@example.com", "Left")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Invite List Secret Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	insertMembershipFixture(t, pool, groupID, leftMember, "member", true)

	first := createInviteForTest(t, pool, alice, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})
	second := createInviteForTest(t, pool, alice, groupID, InviteCreateInput{MaxUses: intPtr(4), PublicURL: "https://teilo.example.com"})
	revoked := createInviteForTest(t, pool, alice, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})

	// Give the invites deterministic ordering and non-zero uses; the expired
	// non-revoked invite must still be listed.
	_, err := pool.Exec(ctx, `UPDATE group_invites SET created_at = now() - interval '2 hours', uses = 2, expires_at = now() - interval '1 minute' WHERE id = $1`, first.ID)
	requireNoError(t, err, "age first invite")
	_, err = pool.Exec(ctx, `UPDATE group_invites SET created_at = now() - interval '1 hour', uses = 1 WHERE id = $1`, second.ID)
	requireNoError(t, err, "age second invite")
	_, err = pool.Exec(ctx, `UPDATE group_invites SET created_at = now() WHERE id = $1`, revoked.ID)
	requireNoError(t, err, "age revoked invite")
	_, err = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (struct{}, error) {
		return struct{}{}, RevokeInvite(ctx, q, alice, groupID, revoked.ID)
	})
	requireNoError(t, err, "revoke third invite")

	list := func(actor, gid uuid.UUID) (InviteListResponse, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteListResponse, error) {
			return ListInvites(ctx, q, actor, gid)
		})
	}

	resp, err := list(alice, groupID)
	requireNoError(t, err, "ListInvites owner")
	if len(resp.Invites) != 2 {
		t.Fatalf("listed invites = %d, want 2 (non-revoked only)", len(resp.Invites))
	}
	if resp.Invites[0].ID != second.ID || resp.Invites[1].ID != first.ID {
		t.Fatalf("invite order = [%s, %s], want newest first [%s, %s]",
			resp.Invites[0].ID, resp.Invites[1].ID, second.ID, first.ID)
	}
	if resp.Invites[0].MaxUses != 4 || resp.Invites[0].Uses != 1 {
		t.Fatalf("second invite metadata = %+v, want max_uses 4 uses 1", resp.Invites[0])
	}
	if resp.Invites[1].MaxUses != 10 || resp.Invites[1].Uses != 2 {
		t.Fatalf("first invite metadata = %+v, want max_uses 10 uses 2", resp.Invites[1])
	}
	for _, item := range resp.Invites {
		assertUTCTimestamp(t, item.ExpiresAt, "expires_at")
		assertUTCTimestamp(t, item.CreatedAt, "created_at")
		if item.ID == uuid.Nil || item.MaxUses < 1 || item.Uses < 0 {
			t.Fatalf("invalid invite metadata = %+v", item)
		}
	}
	raw, err := json.Marshal(resp)
	requireNoError(t, err, "marshal invite list")
	listJSON := string(raw)
	for _, secret := range []string{first.Token, second.Token, revoked.Token, "/join/", "token_hash", "https://teilo.example.com"} {
		if strings.Contains(listJSON, secret) {
			t.Errorf("invite list leaked %q: %s", secret, listJSON)
		}
	}
	var decoded map[string]any
	requireNoError(t, json.Unmarshal(raw, &decoded), "decode invite list JSON")
	items, ok := decoded["invites"].([]any)
	if !ok || len(items) != 2 {
		t.Fatalf("invite list JSON invites = %#v", decoded["invites"])
	}
	for _, rawItem := range items {
		item := rawItem.(map[string]any)
		if len(item) != 5 {
			t.Fatalf("invite list item keys = %#v, want exactly id/expires_at/max_uses/uses/created_at", item)
		}
		for _, key := range []string{"id", "expires_at", "max_uses", "uses", "created_at"} {
			if _, ok := item[key]; !ok {
				t.Errorf("invite list item missing %q: %#v", key, item)
			}
		}
	}

	// Active member can list; empty list is a non-nil empty array.
	bobResp, err := list(bob, groupID)
	requireNoError(t, err, "ListInvites active member")
	if len(bobResp.Invites) != 2 {
		t.Fatalf("bob listed invites = %d, want 2", len(bobResp.Invites))
	}
	emptyGroup := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, emptyGroup, "Empty Invite Group")
	emptyResp, err := list(alice, emptyGroup)
	requireNoError(t, err, "ListInvites empty")
	if emptyResp.Invites == nil || len(emptyResp.Invites) != 0 {
		t.Fatalf("empty invite list = %#v, want non-nil empty slice", emptyResp.Invites)
	}

	_, err = list(outsider, groupID)
	_ = assertAppError(t, err, 404, "not_member")
	_, err = list(leftMember, groupID)
	_ = assertAppError(t, err, 404, "not_member")
	_, err = list(alice, uuid.Nil)
	_ = assertAppError(t, err, 404, "not_member")
	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, alice, "Deleted List Group", true)
	insertMembershipFixture(t, pool, deletedGroup, alice, "owner", false)
	_, err = list(alice, deletedGroup)
	_ = assertAppError(t, err, 404, "not_member")
}

func TestRevokeInviteIdempotentAndMembershipRules(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	alice := idgen.NewUUIDv7()
	bob := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	leftMember := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, alice, "alice@example.com", "Alice")
	insertProfileFixture(t, pool, bob, "bob@example.com", "Bob")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider")
	insertProfileFixture(t, pool, leftMember, "left@example.com", "Left")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, groupID, "Revoke Invite Group")
	insertMembershipFixture(t, pool, groupID, bob, "member", false)
	insertMembershipFixture(t, pool, groupID, leftMember, "member", true)
	otherGroup := idgen.NewUUIDv7()
	createGroupForTest(t, pool, alice, otherGroup, "Other Revoke Group")

	inv := createInviteForTest(t, pool, alice, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})
	revoke := func(actor, gid, inviteID uuid.UUID) error {
		if _, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (struct{}, error) {
			return struct{}{}, RevokeInvite(ctx, q, actor, gid, inviteID)
		}); err != nil {
			return err
		}
		return nil
	}

	changesBefore := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID)
	activityBefore := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBefore := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)

	_ = assertAppError(t, revoke(outsider, groupID, inv.ID), 404, "not_member")
	_ = assertAppError(t, revoke(leftMember, groupID, inv.ID), 404, "not_member")
	_ = assertAppError(t, revoke(alice, otherGroup, inv.ID), 404, "not_found")
	_ = assertAppError(t, revoke(alice, groupID, idgen.NewUUIDv7()), 404, "not_found")
	_ = assertAppError(t, revoke(alice, idgen.NewUUIDv7(), inv.ID), 404, "not_member")
	var revokedAt pgtype.Timestamptz
	requireNoError(t, pool.QueryRow(ctx, `SELECT revoked_at FROM group_invites WHERE id = $1`, inv.ID).Scan(&revokedAt), "load revoked_at before")
	if revokedAt.Valid {
		t.Fatal("rejected revokes mutated invite revoked_at")
	}

	// An active non-owner member may revoke; revoking twice is a no-op.
	requireNoError(t, revoke(bob, groupID, inv.ID), "revoke by active member")
	requireNoError(t, pool.QueryRow(ctx, `SELECT revoked_at FROM group_invites WHERE id = $1`, inv.ID).Scan(&revokedAt), "load revoked_at")
	if !revokedAt.Valid {
		t.Fatal("RevokeInvite did not set revoked_at")
	}
	firstRevokedAt := revokedAt.Time.UTC()
	requireNoError(t, revoke(bob, groupID, inv.ID), "revoke twice")
	requireNoError(t, pool.QueryRow(ctx, `SELECT revoked_at FROM group_invites WHERE id = $1`, inv.ID).Scan(&revokedAt), "reload revoked_at")
	if !revokedAt.Valid || !revokedAt.Time.UTC().Equal(firstRevokedAt) {
		t.Fatalf("idempotent revoke changed revoked_at: %v -> %v", firstRevokedAt, revokedAt.Time)
	}

	if n := countRows(t, pool, `SELECT count(*) FROM change_log WHERE group_id = $1`, groupID); n != changesBefore {
		t.Fatalf("revoke wrote change_log rows = %d, want unchanged %d", n, changesBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBefore {
		t.Fatalf("revoke wrote activity rows = %d, want unchanged %d", n, activityBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != outboxBefore {
		t.Fatalf("revoke wrote outbox rows = %d, want unchanged %d", n, outboxBefore)
	}
}

func TestPreviewInvitePublicDataCapOrderingAndValidation(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	inviter := idgen.NewUUIDv7()
	outsider := idgen.NewUUIDv7()
	leftMember := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, inviter, "inviter@example.com", "Inviter Secretname")
	insertProfileFixture(t, pool, outsider, "outsider@example.com", "Outsider Secretname")
	insertProfileFixture(t, pool, leftMember, "left@example.com", "Left Secretname")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, inviter, groupID, "Preview Secret Group")
	insertMembershipFixture(t, pool, groupID, leftMember, "member", true)

	base := time.Date(2026, 12, 19, 10, 0, 0, 0, time.UTC)
	setJoinedAt(t, pool, groupID, inviter, base)
	// Left member joined earliest and must be excluded.
	setJoinedAt(t, pool, groupID, leftMember, base.Add(-time.Hour))
	memberIDs := make([]uuid.UUID, 0, 10)
	for i := 0; i < 10; i++ {
		id := idgen.NewUUIDv7()
		insertProfileFixture(t, pool, id, fmt.Sprintf("member%d@example.com", i), fmt.Sprintf("Member Secretname %d", i))
		insertMembershipFixture(t, pool, groupID, id, "member", false)
		setJoinedAt(t, pool, groupID, id, base.Add(time.Duration(i+1)*time.Minute))
		memberIDs = append(memberIDs, id)
	}
	inv := createInviteForTest(t, pool, inviter, groupID, InviteCreateInput{PublicURL: "https://teilo.example.com"})

	preview := func(caller uuid.UUID, token string) (InvitePreview, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InvitePreview, error) {
			return PreviewInvite(ctx, q, caller, token)
		})
	}

	got, err := preview(outsider, inv.Token)
	requireNoError(t, err, "PreviewInvite outsider")
	if got.GroupID != groupID || got.GroupName != "Preview Secret Group" || got.Currency != "EUR" {
		t.Fatalf("preview group = id:%s name:%q currency:%q", got.GroupID, got.GroupName, got.Currency)
	}
	if got.MemberCount != 11 {
		t.Fatalf("preview member_count = %d, want current active count 11", got.MemberCount)
	}
	if got.Inviter.ID != inviter || got.Inviter.DisplayName != "Inviter Secretname" || got.Inviter.AvatarColor != 1 || got.Inviter.Locale != "en" || got.Inviter.Version != 1 {
		t.Fatalf("preview inviter = %+v", got.Inviter)
	}
	assertUTCTimestamp(t, got.Inviter.CreatedAt, "inviter.created_at")
	assertUTCTimestamp(t, got.Inviter.UpdatedAt, "inviter.updated_at")
	if len(got.Members) != 8 {
		t.Fatalf("preview members = %d, want cap 8", len(got.Members))
	}
	wantFirstEight := append([]uuid.UUID{inviter}, memberIDs[:7]...)
	for i, wantID := range wantFirstEight {
		if got.Members[i].ID != wantID {
			t.Fatalf("preview member[%d] = %s, want %s (joined_at order)", i, got.Members[i].ID, wantID)
		}
	}
	for _, m := range got.Members {
		if m.ID == leftMember {
			t.Fatal("preview included left member")
		}
		assertUTCTimestamp(t, m.CreatedAt, "member.created_at")
		assertUTCTimestamp(t, m.UpdatedAt, "member.updated_at")
	}
	raw, err := json.Marshal(got)
	requireNoError(t, err, "marshal preview")
	previewJSON := string(raw)
	for _, secret := range []string{"@example.com", "inviter@example.com", "member0@example.com", `"email"`, "notification_prefs", inv.Token, "token_hash"} {
		if strings.Contains(previewJSON, secret) {
			t.Errorf("preview response leaked %q: %s", secret, previewJSON)
		}
	}

	// An active member can preview too.
	native, err := preview(inviter, inv.Token)
	requireNoError(t, err, "PreviewInvite active member")
	if native.GroupID != groupID || len(native.Members) != 8 {
		t.Fatalf("active member preview = %+v", native)
	}

	unknown := testInviteToken('Z')
	_, err = preview(outsider, unknown)
	_ = assertAppError(t, err, 404, "not_found")

	expiredID := idgen.NewUUIDv7()
	expiredToken := testInviteToken('B')
	insertInviteFixture(t, pool, expiredID, groupID, inviter, expiredToken, time.Now().UTC().Add(-time.Minute), 5, 0, false)
	_, err = preview(outsider, expiredToken)
	_ = assertAppError(t, err, 410, "invite_expired")

	revokedID := idgen.NewUUIDv7()
	revokedToken := testInviteToken('C')
	insertInviteFixture(t, pool, revokedID, groupID, inviter, revokedToken, time.Now().UTC().Add(time.Hour), 5, 0, true)
	_, err = preview(outsider, revokedToken)
	_ = assertAppError(t, err, 410, "invite_expired")

	exhaustedID := idgen.NewUUIDv7()
	exhaustedToken := testInviteToken('D')
	insertInviteFixture(t, pool, exhaustedID, groupID, inviter, exhaustedToken, time.Now().UTC().Add(time.Hour), 2, 2, false)
	_, err = preview(outsider, exhaustedToken)
	_ = assertAppError(t, err, 410, "invite_exhausted")
	overusedToken := testInviteToken('E')
	insertInviteFixture(t, pool, idgen.NewUUIDv7(), groupID, inviter, overusedToken, time.Now().UTC().Add(time.Hour), 2, 3, false)
	_, err = preview(outsider, overusedToken)
	_ = assertAppError(t, err, 410, "invite_exhausted")

	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, inviter, "Deleted Preview Secret Group", true)
	insertMembershipFixture(t, pool, deletedGroup, inviter, "owner", false)
	deletedToken := testInviteToken('F')
	insertInviteFixture(t, pool, idgen.NewUUIDv7(), deletedGroup, inviter, deletedToken, time.Now().UTC().Add(time.Hour), 5, 0, false)
	_, err = preview(outsider, deletedToken)
	_ = assertAppError(t, err, 404, "not_found")

	// A deleted inviter is shown as "Deleted user" even if the display name was
	// not rewritten by an anonymisation pass.
	deletedInviter := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, deletedInviter, "deleted-inviter@example.com", "Removed Secretname")
	deletedInviterGroup := idgen.NewUUIDv7()
	createGroupForTest(t, pool, deletedInviter, deletedInviterGroup, "Deleted Inviter Group")
	_, err = pool.Exec(ctx, `UPDATE profiles SET deleted_at = now() WHERE id = $1`, deletedInviter)
	requireNoError(t, err, "mark inviter deleted")
	deletedInviterInvite := createInviteForTest(t, pool, deletedInviter, deletedInviterGroup, InviteCreateInput{PublicURL: "https://teilo.example.com"})
	deletedPreview, err := preview(outsider, deletedInviterInvite.Token)
	requireNoError(t, err, "PreviewInvite deleted inviter")
	if deletedPreview.Inviter.DisplayName != "Deleted user" {
		t.Fatalf("deleted inviter display name = %q, want Deleted user", deletedPreview.Inviter.DisplayName)
	}
}

func TestAcceptInviteAddsMemberActivityOutboxAndChangeLog(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	joined := idgen.NewUUIDv7()
	rejoiner := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	insertProfileFixture(t, pool, joined, "joined@example.com", "Joined Secretname")
	insertProfileFixture(t, pool, rejoiner, "rejoiner@example.com", "Rejoiner")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Accept Secret Group")

	inv := createInviteForTest(t, pool, owner, groupID, InviteCreateInput{
		MaxUses:   intPtr(3),
		PublicURL: "https://teilo.example.com",
	})
	accept := func(caller uuid.UUID, token string) (InviteAcceptResponse, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteAcceptResponse, error) {
			return AcceptInvite(ctx, q, caller, token)
		})
	}

	accepted, err := accept(joined, inv.Token)
	requireNoError(t, err, "AcceptInvite")
	if accepted.GroupID != groupID {
		t.Fatalf("accepted group_id = %s, want %s", accepted.GroupID, groupID)
	}
	member := accepted.Membership
	if member.GroupID != groupID || member.UserID != joined || member.Role != "member" || member.Muted || member.LeftAt != nil || member.Version != 1 {
		t.Fatalf("accepted membership = %+v", member)
	}
	assertUTCTimestamp(t, member.JoinedAt, "joined_at")
	assertUTCTimestamp(t, member.UpdatedAt, "updated_at")
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 1`, inv.ID); n != 1 {
		t.Fatal("accept did not increment invite uses")
	}
	role, muted, leftAt, _, version := loadMembership(t, pool, groupID, joined)
	if role != "member" || muted || leftAt.Valid || version != 1 {
		t.Fatalf("stored accepted membership = role:%q muted:%v left:%v version:%d", role, muted, leftAt.Valid, version)
	}

	changes := queryMemberChanges(t, pool, groupID)
	var memberChange, activityChange *memberChangeRow
	for i := range changes {
		switch changes[i].EntityType {
		case "group_member":
			if changes[i].EntityID == joined {
				memberChange = &changes[i]
			}
		case "activity":
			activityChange = &changes[i]
		}
	}
	if memberChange == nil || memberChange.Op != "upsert" || memberChange.Version != 1 || memberChange.ActorID != joined {
		t.Fatalf("accepted group_member change = %+v", memberChange)
	}
	if activityChange == nil || activityChange.Op != "upsert" || activityChange.Version != 1 || activityChange.ActorID != joined {
		t.Fatalf("accepted activity change = %+v", activityChange)
	}

	var activityID uuid.UUID
	var activityActor uuid.UUID
	var activityPayloadBytes []byte
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT id, actor_id, payload FROM activity WHERE group_id = $1 AND type = 'member_joined'`,
		groupID).Scan(&activityID, &activityActor, &activityPayloadBytes), "load accepted member_joined activity")
	if activityID != activityChange.EntityID || activityActor != joined {
		t.Fatalf("accepted activity = id:%s actor:%s, want id:%s actor:%s", activityID, activityActor, activityChange.EntityID, joined)
	}
	var activityPayload map[string]any
	requireNoError(t, json.Unmarshal(activityPayloadBytes, &activityPayload), "decode member_joined payload")
	if len(activityPayload) != 1 || activityPayload["user_id"] != joined.String() {
		t.Fatalf("accepted member_joined payload = %#v", activityPayload)
	}
	outboxActor, outboxPayload := loadLatestOutbox(t, pool, groupID, "member_joined")
	if outboxActor != joined {
		t.Fatalf("accepted outbox actor = %s, want joined user %s", outboxActor, joined)
	}
	if outboxPayload["user_id"] != joined.String() || outboxPayload["group_id"] != groupID.String() {
		t.Fatalf("accepted outbox payload = %#v", outboxPayload)
	}
	if seq, ok := outboxPayload["seq"].(float64); !ok || int64(seq) != activityChange.Seq {
		t.Fatalf("accepted outbox seq = %#v, want %d", outboxPayload["seq"], activityChange.Seq)
	}

	// Already active member: no use increment, no version bump, no new rows.
	changesBefore := len(changes)
	activityBefore := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID)
	outboxBefore := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID)
	again, err := accept(joined, inv.Token)
	requireNoError(t, err, "AcceptInvite already active")
	if again.GroupID != groupID || again.Membership.UserID != joined || again.Membership.Role != "member" || again.Membership.Version != 1 {
		t.Fatalf("already-active accept membership = %+v", again.Membership)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 1`, inv.ID); n != 1 {
		t.Fatal("already-active accept incremented invite uses")
	}
	if n := len(queryMemberChanges(t, pool, groupID)); n != changesBefore {
		t.Fatalf("already-active accept wrote change rows = %d, want %d", n, changesBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM activity WHERE group_id = $1`, groupID); n != activityBefore {
		t.Fatalf("already-active accept wrote activity rows = %d, want %d", n, activityBefore)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM notification_outbox WHERE group_id = $1`, groupID); n != outboxBefore {
		t.Fatalf("already-active accept wrote outbox rows = %d, want %d", n, outboxBefore)
	}

	// Previously left membership is reactivated as member with mute cleared.
	insertMembershipFixture(t, pool, groupID, rejoiner, "member", true)
	_, err = pool.Exec(ctx, `UPDATE group_members SET muted = true, version = 2 WHERE group_id = $1 AND user_id = $2`, groupID, rejoiner)
	requireNoError(t, err, "prepare left rejoiner")
	secondInvite := createInviteForTest(t, pool, owner, groupID, InviteCreateInput{MaxUses: intPtr(2), PublicURL: "https://teilo.example.com"})
	rejoined, err := accept(rejoiner, secondInvite.Token)
	requireNoError(t, err, "AcceptInvite reactivation")
	if rejoined.Membership.UserID != rejoiner || rejoined.Membership.Role != "member" || rejoined.Membership.Muted || rejoined.Membership.LeftAt != nil || rejoined.Membership.Version != 3 {
		t.Fatalf("reactivated membership = %+v", rejoined.Membership)
	}
	role, muted, leftAt, _, version = loadMembership(t, pool, groupID, rejoiner)
	if role != "member" || muted || leftAt.Valid || version != 3 {
		t.Fatalf("stored reactivation = role:%q muted:%v left:%v version:%d", role, muted, leftAt.Valid, version)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 1`, secondInvite.ID); n != 1 {
		t.Fatal("reactivation accept did not increment invite uses")
	}
	var rejoinerActivityActor uuid.UUID
	requireNoError(t, pool.QueryRow(ctx,
		`SELECT actor_id FROM activity WHERE group_id = $1 AND type = 'member_joined' AND payload->>'user_id' = $2`,
		groupID, rejoiner.String()).Scan(&rejoinerActivityActor), "load reactivation activity")
	if rejoinerActivityActor != rejoiner {
		t.Fatalf("reactivation activity actor = %s, want %s", rejoinerActivityActor, rejoiner)
	}
}

func TestAcceptInviteRejectsInvalidInvitesAndGroupDeleted(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	target := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	insertProfileFixture(t, pool, target, "target@example.com", "Target")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Rejected Accept Group")
	accept := func(token string) (InviteAcceptResponse, error) {
		return withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteAcceptResponse, error) {
			return AcceptInvite(ctx, q, target, token)
		})
	}

	_, err := accept(testInviteToken('X'))
	_ = assertAppError(t, err, 404, "not_found")

	expiredToken := testInviteToken('Y')
	expiredGroup := idgen.NewUUIDv7()
	expiredID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, expiredGroup, "Expired Accept Group")
	insertInviteFixture(t, pool, expiredID, expiredGroup, owner, expiredToken, time.Now().UTC().Add(-time.Minute), 5, 0, false)
	_, err = accept(expiredToken)
	_ = assertAppError(t, err, 410, "invite_expired")

	revokedToken := testInviteToken('W')
	revokedID := idgen.NewUUIDv7()
	revokedGroup := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, revokedGroup, "Revoked Accept Group")
	insertInviteFixture(t, pool, revokedID, revokedGroup, owner, revokedToken, time.Now().UTC().Add(time.Hour), 5, 0, true)
	_, err = accept(revokedToken)
	_ = assertAppError(t, err, 410, "invite_expired")

	exhaustedToken := testInviteToken('V')
	exhaustedID := idgen.NewUUIDv7()
	exhaustedGroup := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, exhaustedGroup, "Exhausted Accept Group")
	insertInviteFixture(t, pool, exhaustedID, exhaustedGroup, owner, exhaustedToken, time.Now().UTC().Add(time.Hour), 2, 2, false)
	_, err = accept(exhaustedToken)
	_ = assertAppError(t, err, 410, "invite_exhausted")

	deletedGroup := idgen.NewUUIDv7()
	insertGroupFixture(t, pool, deletedGroup, owner, "Deleted Accept Group", true)
	insertMembershipFixture(t, pool, deletedGroup, owner, "owner", false)
	deletedToken := testInviteToken('U')
	insertInviteFixture(t, pool, idgen.NewUUIDv7(), deletedGroup, owner, deletedToken, time.Now().UTC().Add(time.Hour), 5, 0, false)
	_, err = accept(deletedToken)
	_ = assertAppError(t, err, 404, "not_found")

	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE user_id = $1`, target); n != 0 {
		t.Fatalf("rejected accepts created memberships = %d, want 0", n)
	}
	for _, id := range []uuid.UUID{expiredID, revokedID} {
		if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 0`, id); n != 1 {
			t.Fatalf("rejected accept incremented invite %s uses", id)
		}
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 2`, exhaustedID); n != 1 {
		t.Fatal("rejected accept changed exhausted invite uses")
	}
}

func TestAcceptInviteMemberLimitAndConcurrentAccepts(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	owner := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, owner, "owner@example.com", "Owner")
	groupID := idgen.NewUUIDv7()
	createGroupForTest(t, pool, owner, groupID, "Accept Limit Group")
	for i := 0; i < 62; i++ {
		id := idgen.NewUUIDv7()
		insertProfileFixture(t, pool, id, fmt.Sprintf("acceptfiller%d@example.com", i), "Filler")
		insertMembershipFixture(t, pool, groupID, id, "member", false)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 63 {
		t.Fatalf("active members before accepts = %d, want 63", n)
	}
	targetA := idgen.NewUUIDv7()
	targetB := idgen.NewUUIDv7()
	targetC := idgen.NewUUIDv7()
	insertProfileFixture(t, pool, targetA, "targeta@example.com", "Target A")
	insertProfileFixture(t, pool, targetB, "targetb@example.com", "Target B")
	insertProfileFixture(t, pool, targetC, "targetc@example.com", "Target C")
	inviteA := createInviteForTest(t, pool, owner, groupID, InviteCreateInput{MaxUses: intPtr(5), PublicURL: "https://teilo.example.com"})
	inviteB := createInviteForTest(t, pool, owner, groupID, InviteCreateInput{MaxUses: intPtr(5), PublicURL: "https://teilo.example.com"})

	callers := []struct {
		user  uuid.UUID
		token string
	}{{targetA, inviteA.Token}, {targetB, inviteB.Token}}
	errs := make([]error, len(callers))
	start := make(chan struct{})
	var wg sync.WaitGroup
	for i := range callers {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			<-start
			_, errs[i] = withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteAcceptResponse, error) {
				return AcceptInvite(ctx, q, callers[i].user, callers[i].token)
			})
		}(i)
	}
	close(start)
	wg.Wait()

	successes, limits := 0, 0
	for _, err := range errs {
		if err == nil {
			successes++
			continue
		}
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Status != 409 || ae.Code != "member_limit_reached" {
			t.Fatalf("concurrent accept error = %v, want member_limit_reached", err)
		}
		limits++
	}
	if successes != 1 || limits != 1 {
		t.Fatalf("concurrent accepts success=%d limited=%d, want 1/1 (errs=%v)", successes, limits, errs)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_members WHERE group_id = $1 AND left_at IS NULL`, groupID); n != 64 {
		t.Fatalf("active members after concurrent accepts = %d, want 64", n)
	}
	if n := countRows(t, pool, `SELECT sum(uses) FROM group_invites WHERE id = ANY($1)`, []uuid.UUID{inviteA.ID, inviteB.ID}); n != 1 {
		t.Fatalf("sum invite uses after concurrent accepts = %d, want 1", n)
	}

	// A fresh invite is rejected at the 64-member cap without incrementing uses.
	inviteC := createInviteForTest(t, pool, owner, groupID, InviteCreateInput{MaxUses: intPtr(5), PublicURL: "https://teilo.example.com"})
	_, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteAcceptResponse, error) {
		return AcceptInvite(ctx, q, targetC, inviteC.Token)
	})
	_ = assertAppError(t, err, 409, "member_limit_reached")
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 0`, inviteC.ID); n != 1 {
		t.Fatal("limit-rejected accept incremented invite uses")
	}

	// An already active member at the cap still succeeds without using the invite.
	existing, err := withGroupsTx(t, ctx, pool, func(ctx context.Context, q *store.Queries) (InviteAcceptResponse, error) {
		return AcceptInvite(ctx, q, owner, inviteC.Token)
	})
	requireNoError(t, err, "already active member at limit")
	if existing.GroupID != groupID || existing.Membership.UserID != owner || existing.Membership.Role != "owner" || existing.Membership.Version != 1 {
		t.Fatalf("existing active member accept = %+v", existing)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM group_invites WHERE id = $1 AND uses = 0`, inviteC.ID); n != 1 {
		t.Fatal("already active member at limit incremented invite uses")
	}
}

func TestInviteNilInputs(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	inviteID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")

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

func TestInviteDatabaseErrorBranches(t *testing.T) {
	pool := testdb.NewPool(t)
	pool.Close()
	q := store.New(pool)
	ctx := context.Background()
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	groupID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e3f")
	inviteID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e4f")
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
