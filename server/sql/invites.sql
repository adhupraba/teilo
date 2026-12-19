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

-- name: GetInviteByTokenHashForUpdate :one
SELECT * FROM group_invites WHERE token_hash = sqlc.arg(token_hash) FOR UPDATE;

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
