// Package comments owns expense comment creation, author-only body updates
// and soft deletion. Mutations lock the group row (and the target expense or
// comment row) before writing, validate plain-text bodies, and write
// change-log/activity/outbox rows in the caller's transaction.
package comments

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/adhupraba/teilo/server/internal/activity"
	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
)

// MaxBodyLength bounds comment bodies in Unicode code points.
const MaxBodyLength = 2000

// CreateCommentInput is the client-created comment payload with its UUIDv7 id.
type CreateCommentInput struct {
	ID   uuid.UUID
	Body string
}

// Comment is the wire-shaped comment entity.
type Comment struct {
	ID        uuid.UUID `json:"id"`
	GroupID   uuid.UUID `json:"group_id"`
	ExpenseID uuid.UUID `json:"expense_id"`
	AuthorID  uuid.UUID `json:"author_id"`
	Body      string    `json:"body"`
	Version   int       `json:"version"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

// DeletedEntity is the tombstone returned by Delete.
type DeletedEntity struct {
	ID      uuid.UUID `json:"id"`
	Deleted bool      `json:"deleted"`
	Version int       `json:"version"`
}

type commentActivityPayload struct {
	ExpenseID uuid.UUID `json:"expense_id"`
	Body      string    `json:"body"`
}

func utcTime(ts pgtype.Timestamptz) time.Time {
	if !ts.Valid {
		return time.Time{}
	}
	return ts.Time.UTC()
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr != nil && pgErr.Code == "23505"
}

func commentFromStore(row store.Comment) Comment {
	return Comment{
		ID:        row.ID,
		GroupID:   row.GroupID,
		ExpenseID: row.ExpenseID,
		AuthorID:  row.AuthorID,
		Body:      row.Body,
		Version:   int(row.Version),
		CreatedAt: utcTime(row.CreatedAt),
		UpdatedAt: utcTime(row.UpdatedAt),
	}
}

// lockLiveGroup locks the group row and collapses missing or soft-deleted
// groups to 404 not_member. Comment mutations lock the group row first so they
// share lock ordering with membership, invite and expense mutations.
func lockLiveGroup(ctx context.Context, q *store.Queries, groupID uuid.UUID) (store.Group, error) {
	group, err := q.GetGroupForUpdate(ctx, groupID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return store.Group{}, apperr.NotMember()
		}
		return store.Group{}, fmt.Errorf("comments: lock group: %w", err)
	}
	if group.DeletedAt.Valid {
		return store.Group{}, apperr.NotMember()
	}
	return group, nil
}

func ensureActiveMember(ctx context.Context, q *store.Queries, groupID, userID uuid.UUID) error {
	_, err := q.GetActiveGroupMembership(ctx, store.GetActiveGroupMembershipParams{
		GroupID: groupID,
		UserID:  userID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return apperr.NotMember()
		}
		return fmt.Errorf("comments: load active membership: %w", err)
	}
	return nil
}

func latestCommentChangeActor(ctx context.Context, q *store.Queries, groupID, commentID uuid.UUID) (*uuid.UUID, error) {
	actorID, err := q.GetLatestCommentChangeActor(ctx, store.GetLatestCommentChangeActorParams{
		GroupID:  groupID,
		EntityID: commentID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		return nil, fmt.Errorf("comments: load latest comment change actor: %w", err)
	}
	return &actorID, nil
}

func appendCommentChange(ctx context.Context, q *store.Queries, groupID, commentID uuid.UUID, op string, version int, actorID uuid.UUID) error {
	if _, err := syncpkg.AppendChange(ctx, q, syncpkg.ChangeParam{
		GroupID:       groupID,
		EntityType:    "comment",
		EntityID:      commentID,
		Op:            op,
		EntityVersion: version,
		ActorID:       actorID,
	}); err != nil {
		return fmt.Errorf("comments: append comment change: %w", err)
	}
	return nil
}

func validateCommentID(commentID uuid.UUID) error {
	if commentID == uuid.Nil {
		return apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	if _, err := idgen.ParseUUIDv7(commentID.String()); err != nil {
		return apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "id", Message: "must be a UUIDv7"})
	}
	return nil
}

// validateCommentBody accepts 1..2000 Unicode code points and rejects empty or
// whitespace-only bodies. Messages name fields and limits only.
func validateCommentBody(body string) error {
	if strings.TrimSpace(body) == "" {
		return apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "body", Message: "must not be blank"})
	}
	length := utf8.RuneCountInString(body)
	if length < 1 || length > MaxBodyLength {
		return apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "body", Message: "must be between 1 and 2000 characters"})
	}
	return nil
}

// Create adds a comment to a non-deleted expense in a live group where the
// caller is an active member. It writes the comment change-log row and records
// comment_added activity with its outbox row, resolving the expense
// description for the notification payload.
func Create(ctx context.Context, q *store.Queries, actorID, expenseID uuid.UUID, req CreateCommentInput) (Comment, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Comment{}, fmt.Errorf("comments: nil queries")
	}
	if actorID == uuid.Nil {
		return Comment{}, apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateCommentID(req.ID); err != nil {
		return Comment{}, err
	}

	existingExpense, err := q.GetExpense(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Comment{}, apperr.NotMember()
		}
		return Comment{}, fmt.Errorf("comments: load expense: %w", err)
	}
	if _, err := lockLiveGroup(ctx, q, existingExpense.GroupID); err != nil {
		return Comment{}, err
	}
	if err := ensureActiveMember(ctx, q, existingExpense.GroupID, actorID); err != nil {
		return Comment{}, err
	}
	lockedExpense, err := q.GetExpenseForUpdate(ctx, expenseID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Comment{}, apperr.NotMember()
		}
		return Comment{}, fmt.Errorf("comments: lock expense: %w", err)
	}
	if lockedExpense.GroupID != existingExpense.GroupID || lockedExpense.DeletedAt.Valid {
		return Comment{}, apperr.NotMember()
	}
	if err := validateCommentBody(req.Body); err != nil {
		return Comment{}, err
	}

	row, err := q.InsertComment(ctx, store.InsertCommentParams{
		ID:        req.ID,
		GroupID:   lockedExpense.GroupID,
		ExpenseID: lockedExpense.ID,
		AuthorID:  actorID,
		Body:      req.Body,
	})
	if err != nil {
		if isUniqueViolation(err) {
			return Comment{}, apperr.AlreadyExists("The comment already exists.")
		}
		return Comment{}, fmt.Errorf("comments: insert comment: %w", err)
	}
	if err := appendCommentChange(ctx, q, row.GroupID, row.ID, "upsert", int(row.Version), actorID); err != nil {
		return Comment{}, err
	}
	expenseIDValue := lockedExpense.ID
	commentID := row.ID
	if _, err := activity.Record(ctx, q, activity.Event{
		GroupID:            row.GroupID,
		Type:               "comment_added",
		ActorID:            actorID,
		ExpenseID:          &expenseIDValue,
		CommentID:          &commentID,
		Payload:            commentActivityPayload{ExpenseID: row.ExpenseID, Body: row.Body},
		ExpenseDescription: lockedExpense.Description,
	}); err != nil {
		return Comment{}, fmt.Errorf("comments: record comment_added activity: %w", err)
	}
	return commentFromStore(row), nil
}

// Update replaces a comment body. Only the author may edit, an already
// soft-deleted comment returns 409 conflict_version with current_deleted=true,
// and edits write only change_log (no activity or push).
func Update(ctx context.Context, q *store.Queries, actorID, commentID uuid.UUID, body string, baseVersion int) (Comment, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return Comment{}, fmt.Errorf("comments: nil queries")
	}
	if actorID == uuid.Nil {
		return Comment{}, apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateCommentID(commentID); err != nil {
		return Comment{}, err
	}

	existing, err := q.GetComment(ctx, commentID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Comment{}, apperr.NotMember()
		}
		return Comment{}, fmt.Errorf("comments: load comment: %w", err)
	}
	if _, err := lockLiveGroup(ctx, q, existing.GroupID); err != nil {
		return Comment{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return Comment{}, err
	}
	locked, err := q.GetCommentForUpdate(ctx, commentID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Comment{}, apperr.NotMember()
		}
		return Comment{}, fmt.Errorf("comments: lock comment: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return Comment{}, apperr.NotMember()
	}
	if locked.AuthorID != actorID {
		return Comment{}, apperr.Forbidden("Only the author can edit this comment.")
	}
	if locked.DeletedAt.Valid {
		latestActor, err := latestCommentChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Comment{}, err
		}
		currentDeleted := true
		return Comment{}, apperr.ConflictVersion(int(locked.Version), &currentDeleted, latestActor)
	}
	if baseVersion < 1 {
		return Comment{}, apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestCommentChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return Comment{}, err
		}
		return Comment{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}
	if err := validateCommentBody(body); err != nil {
		return Comment{}, err
	}

	updated, err := q.UpdateComment(ctx, store.UpdateCommentParams{
		Body: body,
		ID:   commentID,
	})
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Comment{}, apperr.NotMember()
		}
		return Comment{}, fmt.Errorf("comments: update comment: %w", err)
	}
	if err := appendCommentChange(ctx, q, updated.GroupID, updated.ID, "upsert", int(updated.Version), actorID); err != nil {
		return Comment{}, err
	}
	return commentFromStore(updated), nil
}

// Delete soft-deletes a comment. Only the author may delete, deleting an
// already soft-deleted comment succeeds with the current version and writes
// nothing, and deletes write only change_log (no activity or push).
func Delete(ctx context.Context, q *store.Queries, actorID, commentID uuid.UUID, baseVersion int) (DeletedEntity, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return DeletedEntity{}, fmt.Errorf("comments: nil queries")
	}
	if actorID == uuid.Nil {
		return DeletedEntity{}, apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "actor_id", Message: "required"})
	}
	if err := validateCommentID(commentID); err != nil {
		return DeletedEntity{}, err
	}

	existing, err := q.GetComment(ctx, commentID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("comments: load comment: %w", err)
	}
	if _, err := lockLiveGroup(ctx, q, existing.GroupID); err != nil {
		return DeletedEntity{}, err
	}
	if err := ensureActiveMember(ctx, q, existing.GroupID, actorID); err != nil {
		return DeletedEntity{}, err
	}
	locked, err := q.GetCommentForUpdate(ctx, commentID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("comments: lock comment: %w", err)
	}
	if locked.GroupID != existing.GroupID {
		return DeletedEntity{}, apperr.NotMember()
	}
	if locked.AuthorID != actorID {
		return DeletedEntity{}, apperr.Forbidden("Only the author can delete this comment.")
	}
	if locked.DeletedAt.Valid {
		return DeletedEntity{ID: commentID, Deleted: true, Version: int(locked.Version)}, nil
	}
	if baseVersion < 1 {
		return DeletedEntity{}, apperr.Validation("The comment is invalid.",
			apperr.FieldError{Field: "base_version", Message: "must be at least 1"})
	}
	if int(locked.Version) != baseVersion {
		latestActor, err := latestCommentChangeActor(ctx, q, locked.GroupID, locked.ID)
		if err != nil {
			return DeletedEntity{}, err
		}
		return DeletedEntity{}, apperr.ConflictVersion(int(locked.Version), nil, latestActor)
	}

	deleted, err := q.SoftDeleteComment(ctx, commentID)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return DeletedEntity{}, apperr.NotMember()
		}
		return DeletedEntity{}, fmt.Errorf("comments: soft delete comment: %w", err)
	}
	if err := appendCommentChange(ctx, q, deleted.GroupID, deleted.ID, "delete", int(deleted.Version), actorID); err != nil {
		return DeletedEntity{}, err
	}
	return DeletedEntity{ID: commentID, Deleted: true, Version: int(deleted.Version)}, nil
}
