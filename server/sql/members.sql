-- name: ListActiveMemberIDs :many
SELECT user_id
FROM group_members
WHERE group_id = sqlc.arg(group_id) AND left_at IS NULL
ORDER BY user_id;

-- name: InsertGroupMember :one
INSERT INTO group_members (group_id, user_id, role, muted)
VALUES (
    sqlc.arg(group_id),
    sqlc.arg(user_id),
    sqlc.arg(role),
    sqlc.arg(muted)
)
RETURNING *;

-- name: UpdateGroupMember :one
UPDATE group_members
SET role = sqlc.arg(role),
    muted = sqlc.arg(muted),
    version = version + 1,
    updated_at = now()
WHERE group_id = sqlc.arg(group_id) AND user_id = sqlc.arg(user_id)
RETURNING *;

-- name: SetGroupMemberLeftAt :one
UPDATE group_members
SET left_at = now(),
    version = version + 1,
    updated_at = now()
WHERE group_id = sqlc.arg(group_id)
  AND user_id = sqlc.arg(user_id)
  AND left_at IS NULL
RETURNING *;

-- name: SetActiveGroupMembersLeftAt :many
UPDATE group_members
SET left_at = now(),
    version = version + 1,
    updated_at = now()
WHERE group_id = sqlc.arg(group_id)
  AND left_at IS NULL
RETURNING *;

-- name: GetGroupMembership :one
SELECT *
FROM group_members
WHERE group_id = sqlc.arg(group_id) AND user_id = sqlc.arg(user_id);

-- name: GetActiveGroupMembership :one
SELECT gm.group_id,
       gm.user_id,
       gm.role,
       gm.muted,
       gm.joined_at,
       gm.left_at,
       gm.version,
       gm.updated_at
FROM group_members gm
JOIN groups g ON g.id = gm.group_id
WHERE gm.group_id = sqlc.arg(group_id)
  AND gm.user_id = sqlc.arg(user_id)
  AND gm.left_at IS NULL
  AND g.deleted_at IS NULL;

-- name: CountActiveGroupMembers :one
SELECT count(*)::bigint
FROM group_members
WHERE group_id = sqlc.arg(group_id) AND left_at IS NULL;
