package groups

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/adhupraba/teilo/server/internal/accounts"
	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

const (
	inviteTokenBytes = 32

	defaultInviteExpiryDays = 7
	minInviteExpiryDays     = 1
	maxInviteExpiryDays     = 30

	defaultInviteMaxUses = 10
	minInviteMaxUses     = 1
	maxInviteMaxUses     = 100
)

// InviteCreateInput is the invite creation payload. Nil expiry/max values use
// the defaults (7 days / 10 uses). PublicURL is the configured public base URL
// used to build the shareable /join/{token} link.
type InviteCreateInput struct {
	ExpiresInDays *int
	MaxUses       *int
	PublicURL     string
}

// InviteCreateResponse is returned only once at invite creation and carries
// the plaintext token and shareable URL.
type InviteCreateResponse struct {
	ID        uuid.UUID `json:"id"`
	Token     string    `json:"token"`
	URL       string    `json:"url"`
	ExpiresAt time.Time `json:"expires_at"`
	MaxUses   int       `json:"max_uses"`
	Uses      int       `json:"uses"`
}

// InviteListItem is invite metadata without token, hash or URL.
type InviteListItem struct {
	ID        uuid.UUID `json:"id"`
	ExpiresAt time.Time `json:"expires_at"`
	MaxUses   int       `json:"max_uses"`
	Uses      int       `json:"uses"`
	CreatedAt time.Time `json:"created_at"`
}

// InviteListResponse lists non-revoked invite metadata for a group.
type InviteListResponse struct {
	Invites []InviteListItem `json:"invites"`
}

// InvitePreview is the public group and member preview for an invite.
type InvitePreview struct {
	GroupID     uuid.UUID                `json:"group_id"`
	GroupName   string                   `json:"group_name"`
	Inviter     accounts.PublicProfile   `json:"inviter"`
	Members     []accounts.PublicProfile `json:"members"`
	MemberCount int                      `json:"member_count"`
	Currency    string                   `json:"currency"`
}

// InviteAcceptResponse is the membership created or returned by accepting an
// invite.
type InviteAcceptResponse struct {
	GroupID    uuid.UUID   `json:"group_id"`
	Membership GroupMember `json:"membership"`
}

func hashInviteToken(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

func generateInviteToken() (string, []byte, error) {
	raw := make([]byte, inviteTokenBytes)
	if _, err := rand.Read(raw); err != nil {
		return "", nil, err
	}
	token := base64.RawURLEncoding.EncodeToString(raw)
	return token, hashInviteToken(token), nil
}

func inviteURL(publicURL, token string) string {
	return strings.TrimRight(publicURL, "/") + "/join/" + token
}

func resolveInviteOptions(req InviteCreateInput) (int, int, error) {
	days := defaultInviteExpiryDays
	maxUses := defaultInviteMaxUses
	var fields []apperr.FieldError
	if req.ExpiresInDays != nil {
		days = *req.ExpiresInDays
		if days < minInviteExpiryDays || days > maxInviteExpiryDays {
			fields = append(fields, apperr.FieldError{
				Field:   "expires_in_days",
				Message: "must be between 1 and 30",
			})
		}
	}
	if req.MaxUses != nil {
		maxUses = *req.MaxUses
		if maxUses < minInviteMaxUses || maxUses > maxInviteMaxUses {
			fields = append(fields, apperr.FieldError{
				Field:   "max_uses",
				Message: "must be between 1 and 100",
			})
		}
	}
	if len(fields) > 0 {
		return 0, 0, apperr.Validation("The invite is invalid.", fields...)
	}
	return days, maxUses, nil
}

func validateInviteUsable(inv inviteRow, now time.Time) error {
	if inv.RevokedAt.Valid {
		return apperr.InviteExpired()
	}
	if !inv.ExpiresAt.Valid || !now.Before(inv.ExpiresAt.Time) {
		return apperr.InviteExpired()
	}
	if inv.Uses >= inv.MaxUses {
		return apperr.InviteExhausted()
	}
	return nil
}

// inviteRow aliases the generated invite model so validation helpers stay
// readable without depending on store internals at call sites.
type inviteRow = store.GroupInvite

func publicProfileFromParts(
	id uuid.UUID,
	displayName string,
	avatarColor int16,
	locale string,
	version int32,
	createdAt, updatedAt, deletedAt pgtype.Timestamptz,
) accounts.PublicProfile {
	if deletedAt.Valid {
		displayName = "Deleted user"
	}
	return accounts.PublicProfile{
		ID:          id,
		DisplayName: displayName,
		AvatarColor: int(avatarColor),
		Locale:      locale,
		Version:     int(version),
		CreatedAt:   utcTime(createdAt),
		UpdatedAt:   utcTime(updatedAt),
	}
}

// CreateInvite creates a multi-use invite link for an active member. The
// server generates the invite id (UUIDv7), stores only sha256(token), and
// returns the plaintext token and public URL exactly once.
func CreateInvite(ctx context.Context, q *store.Queries, actorID, groupID uuid.UUID, req InviteCreateInput) (InviteCreateResponse, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return InviteCreateResponse{}, fmt.Errorf("groups: nil queries")
	}
	if actorID == uuid.Nil {
		return InviteCreateResponse{}, apperr.Validation("An actor id is required.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if _, err := lockGroupAndRequireActiveMember(ctx, q, groupID, actorID); err != nil {
		return InviteCreateResponse{}, err
	}
	days, maxUses, err := resolveInviteOptions(req)
	if err != nil {
		return InviteCreateResponse{}, err
	}
	token, tokenHash, err := generateInviteToken()
	if err != nil {
		return InviteCreateResponse{}, fmt.Errorf("groups: generate invite token: %w", err)
	}
	expiresAt := time.Now().UTC().Add(time.Duration(days) * 24 * time.Hour)
	row, err := q.CreateInvite(ctx, store.CreateInviteParams{
		ID:        idgen.NewUUIDv7(),
		GroupID:   groupID,
		TokenHash: tokenHash,
		CreatedBy: actorID,
		ExpiresAt: pgtype.Timestamptz{Time: expiresAt, Valid: true},
		MaxUses:   int32(maxUses), // #nosec G115 -- resolveInviteOptions bounds maxUses to 1..100.
	})
	if err != nil {
		if isUniqueViolation(err) {
			return InviteCreateResponse{}, fmt.Errorf("groups: create invite: token collision")
		}
		return InviteCreateResponse{}, fmt.Errorf("groups: create invite: %w", err)
	}
	return InviteCreateResponse{
		ID:        row.ID,
		Token:     token,
		URL:       inviteURL(req.PublicURL, token),
		ExpiresAt: utcTime(row.ExpiresAt),
		MaxUses:   int(row.MaxUses),
		Uses:      int(row.Uses),
	}, nil
}

// ListInvites returns metadata for the group's non-revoked invites, newest
// first. Tokens, hashes and URLs are never returned here.
func ListInvites(ctx context.Context, q *store.Queries, actorID, groupID uuid.UUID) (InviteListResponse, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return InviteListResponse{}, fmt.Errorf("groups: nil queries")
	}
	if _, err := ensureActiveMember(ctx, q, groupID, actorID); err != nil {
		return InviteListResponse{}, err
	}
	rows, err := q.ListActiveInvitesByGroup(ctx, groupID)
	if err != nil {
		return InviteListResponse{}, fmt.Errorf("groups: list invites: %w", err)
	}
	out := InviteListResponse{Invites: make([]InviteListItem, 0, len(rows))}
	for _, row := range rows {
		out.Invites = append(out.Invites, InviteListItem{
			ID:        row.ID,
			ExpiresAt: utcTime(row.ExpiresAt),
			MaxUses:   int(row.MaxUses),
			Uses:      int(row.Uses),
			CreatedAt: utcTime(row.CreatedAt),
		})
	}
	return out, nil
}

func loadInviteByToken(ctx context.Context, q *store.Queries, token string, forUpdate bool) (store.GroupInvite, error) {
	tokenHash := hashInviteToken(token)
	var (
		inv store.GroupInvite
		err error
	)
	if forUpdate {
		inv, err = q.GetInviteByTokenHashForUpdate(ctx, tokenHash)
	} else {
		inv, err = q.GetInviteByTokenHash(ctx, tokenHash)
	}
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.GroupInvite{}, apperr.NotFound("")
		}
		return store.GroupInvite{}, fmt.Errorf("groups: load invite: %w", err)
	}
	return inv, nil
}

// PreviewInvite returns public group and member preview data for an invite to
// any authenticated caller. Unknown tokens and deleted groups are 404;
// expired/revoked invites are 410 invite_expired; exhausted invites are 410
// invite_exhausted. Emails and tokens are never included.
func PreviewInvite(ctx context.Context, q *store.Queries, callerID uuid.UUID, token string) (InvitePreview, error) {
	_ = callerID
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return InvitePreview{}, fmt.Errorf("groups: nil queries")
	}
	inv, err := loadInviteByToken(ctx, q, token, false)
	if err != nil {
		return InvitePreview{}, err
	}
	if err := validateInviteUsable(inv, time.Now().UTC()); err != nil {
		return InvitePreview{}, err
	}
	group, err := q.GetGroup(ctx, inv.GroupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return InvitePreview{}, apperr.NotFound("")
		}
		return InvitePreview{}, fmt.Errorf("groups: load invite group: %w", err)
	}
	if group.DeletedAt.Valid {
		return InvitePreview{}, apperr.NotFound("")
	}
	var inviter accounts.PublicProfile
	creator, err := q.GetInviteCreatorProfile(ctx, inv.CreatedBy)
	switch {
	case err == nil:
		inviter = publicProfileFromParts(
			creator.ID, creator.DisplayName, creator.AvatarColor, creator.Locale,
			creator.Version, creator.CreatedAt, creator.UpdatedAt, creator.DeletedAt,
		)
	case errors.Is(err, pgx.ErrNoRows):
		inviter = accounts.PublicProfile{
			ID:          inv.CreatedBy,
			DisplayName: "Deleted user",
			Locale:      "en",
			Version:     1,
		}
	default:
		return InvitePreview{}, fmt.Errorf("groups: load invite creator: %w", err)
	}
	memberRows, err := q.ListActiveMemberPublicProfiles(ctx, inv.GroupID)
	if err != nil {
		return InvitePreview{}, fmt.Errorf("groups: list invite members: %w", err)
	}
	members := make([]accounts.PublicProfile, 0, len(memberRows))
	for _, row := range memberRows {
		members = append(members, publicProfileFromParts(
			row.ID, row.DisplayName, row.AvatarColor, row.Locale,
			row.Version, row.CreatedAt, row.UpdatedAt, row.DeletedAt,
		))
	}
	memberCount, err := q.CountActiveGroupMembers(ctx, inv.GroupID)
	if err != nil {
		return InvitePreview{}, fmt.Errorf("groups: count invite members: %w", err)
	}
	return InvitePreview{
		GroupID:     group.ID,
		GroupName:   group.Name,
		Inviter:     inviter,
		Members:     members,
		MemberCount: int(memberCount),
		Currency:    group.Currency,
	}, nil
}

// AcceptInvite joins the caller to the invite's group. It locks the invite row
// then the group row so concurrent accepts, member mutations and the 64-member
// cap serialize under READ COMMITTED. Already active members receive their
// existing membership without consuming a use. Successful joins increment the
// invite uses, write the group_member change row and record member_joined with
// the joined user as actor.
func AcceptInvite(ctx context.Context, q *store.Queries, callerID uuid.UUID, token string) (InviteAcceptResponse, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return InviteAcceptResponse{}, fmt.Errorf("groups: nil queries")
	}
	if callerID == uuid.Nil {
		return InviteAcceptResponse{}, apperr.Validation("An actor id is required.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	inv, err := loadInviteByToken(ctx, q, token, true)
	if err != nil {
		return InviteAcceptResponse{}, err
	}
	if err := validateInviteUsable(inv, time.Now().UTC()); err != nil {
		return InviteAcceptResponse{}, err
	}
	group, err := q.GetGroupForUpdate(ctx, inv.GroupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return InviteAcceptResponse{}, apperr.NotFound("")
		}
		return InviteAcceptResponse{}, fmt.Errorf("groups: lock invite group: %w", err)
	}
	if group.DeletedAt.Valid {
		return InviteAcceptResponse{}, apperr.NotFound("")
	}

	existing, err := q.GetGroupMembership(ctx, store.GetGroupMembershipParams{GroupID: group.ID, UserID: callerID})
	exists := err == nil
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return InviteAcceptResponse{}, fmt.Errorf("groups: load accepted membership: %w", err)
	}
	if exists && !existing.LeftAt.Valid {
		return InviteAcceptResponse{
			GroupID:    group.ID,
			Membership: groupMemberFromStore(existing),
		}, nil
	}

	activeCount, err := q.CountActiveGroupMembers(ctx, group.ID)
	if err != nil {
		return InviteAcceptResponse{}, fmt.Errorf("groups: count active members: %w", err)
	}
	if activeCount >= int64(MaxGroupMembers) {
		return InviteAcceptResponse{}, apperr.MemberLimitReached()
	}

	var member store.GroupMember
	if exists {
		member, err = q.ReactivateGroupMember(ctx, store.ReactivateGroupMemberParams{GroupID: group.ID, UserID: callerID})
	} else {
		member, err = q.InsertGroupMember(ctx, store.InsertGroupMemberParams{
			GroupID: group.ID,
			UserID:  callerID,
			Role:    "member",
			Muted:   false,
		})
	}
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return InviteAcceptResponse{}, apperr.NotFound("")
		}
		return InviteAcceptResponse{}, fmt.Errorf("groups: save accepted membership: %w", err)
	}
	if _, err := q.ConsumeInviteUse(ctx, inv.ID); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return InviteAcceptResponse{}, apperr.InviteExhausted()
		}
		return InviteAcceptResponse{}, fmt.Errorf("groups: consume invite use: %w", err)
	}
	if err := appendGroupChange(ctx, q, group.ID, "group_member", callerID, "upsert", int(member.Version), callerID); err != nil {
		return InviteAcceptResponse{}, err
	}
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID: group.ID,
		Type:    "member_joined",
		ActorID: callerID,
		Payload: memberActivityPayload{UserID: callerID},
	}); err != nil {
		return InviteAcceptResponse{}, fmt.Errorf("groups: record member_joined activity: %w", err)
	}
	return InviteAcceptResponse{
		GroupID:    group.ID,
		Membership: groupMemberFromStore(member),
	}, nil
}

// RevokeInvite revokes an invite belonging to the group. Any active member may
// revoke; revoking an already revoked invite is a no-op. No change_log row is
// written. The invite row is locked before the group row to match AcceptInvite
// lock ordering, then membership is rechecked under the group lock.
func RevokeInvite(ctx context.Context, q *store.Queries, actorID, groupID, inviteID uuid.UUID) error {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return fmt.Errorf("groups: nil queries")
	}
	if _, err := q.LockInviteForRevoke(ctx, inviteID); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.NotFound("")
		}
		return fmt.Errorf("groups: lock invite: %w", err)
	}
	if _, err := lockGroupAndRequireActiveMember(ctx, q, groupID, actorID); err != nil {
		return err
	}
	if _, err := q.RevokeInvite(ctx, store.RevokeInviteParams{ID: inviteID, GroupID: groupID}); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.NotFound("")
		}
		return fmt.Errorf("groups: revoke invite: %w", err)
	}
	return nil
}
