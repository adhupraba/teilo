-- name: CreateInvite :one
INSERT INTO group_invites (id, group_id, token_hash, created_by, expires_at, max_uses)
VALUES (
    sqlc.arg(id),
    sqlc.arg(group_id),
    sqlc.arg(token_hash),
    sqlc.arg(created_by),
    sqlc.arg(expires_at),
    sqlc.arg(max_uses)
)
RETURNING *;

-- name: GetInviteByTokenHash :one
SELECT * FROM group_invites WHERE token_hash = sqlc.arg(token_hash);

-- name: GetInviteByTokenHashForUpdate :one
SELECT * FROM group_invites WHERE token_hash = sqlc.arg(token_hash) FOR UPDATE;

-- name: ListActiveInvitesByGroup :many
SELECT *
FROM group_invites
WHERE group_id = sqlc.arg(group_id)
  AND revoked_at IS NULL
ORDER BY created_at DESC, id DESC;

-- name: GetInviteCreatorProfile :one
SELECT id, display_name, avatar_color, locale, version, created_at, updated_at, deleted_at
FROM profiles
WHERE id = sqlc.arg(id);

-- name: ListActiveMemberPublicProfiles :many
SELECT p.id,
       p.display_name,
       p.avatar_color,
       p.locale,
       p.version,
       p.created_at,
       p.updated_at,
       p.deleted_at
FROM group_members gm
JOIN profiles p ON p.id = gm.user_id
WHERE gm.group_id = sqlc.arg(group_id)
  AND gm.left_at IS NULL
ORDER BY gm.joined_at ASC, gm.user_id ASC
LIMIT 8;

-- name: LockInviteForRevoke :one
SELECT id FROM group_invites WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: RevokeInvite :one
UPDATE group_invites
SET revoked_at = COALESCE(revoked_at, now())
WHERE id = sqlc.arg(id) AND group_id = sqlc.arg(group_id)
RETURNING *;

-- name: ConsumeInviteUse :one
UPDATE group_invites
SET uses = uses + 1
WHERE id = sqlc.arg(id)
  AND revoked_at IS NULL
  AND uses < max_uses
RETURNING *;
