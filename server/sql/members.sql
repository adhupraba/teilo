-- name: ListActiveMemberIDs :many
SELECT user_id
FROM group_members
WHERE group_id = sqlc.arg(group_id) AND left_at IS NULL
ORDER BY user_id;

-- name: ListActiveMemberIDsForGroups :many
SELECT DISTINCT user_id
FROM group_members
WHERE group_id = ANY(sqlc.arg(group_ids)::uuid[])
  AND left_at IS NULL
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

-- name: ShareActiveGroupWithMember :one
SELECT EXISTS (
    SELECT 1
    FROM group_members actor_member
    JOIN group_members target_member ON target_member.group_id = actor_member.group_id
    JOIN groups g ON g.id = actor_member.group_id
    WHERE actor_member.user_id = sqlc.arg(actor_id)
      AND target_member.user_id = sqlc.arg(target_id)
      AND actor_member.left_at IS NULL
      AND target_member.left_at IS NULL
      AND g.deleted_at IS NULL
);

-- name: ReactivateGroupMember :one
UPDATE group_members
SET left_at = NULL,
    role = 'member',
    muted = false,
    version = version + 1,
    updated_at = now()
WHERE group_id = sqlc.arg(group_id)
  AND user_id = sqlc.arg(user_id)
  AND left_at IS NOT NULL
RETURNING *;

-- name: SetGroupMemberMuted :one
UPDATE group_members
SET muted = sqlc.arg(muted),
    version = version + 1,
    updated_at = now()
WHERE group_id = sqlc.arg(group_id)
  AND user_id = sqlc.arg(user_id)
  AND left_at IS NULL
RETURNING *;

-- name: PromoteEarliestActiveMember :one
UPDATE group_members AS target
SET role = 'owner',
    version = target.version + 1,
    updated_at = now()
WHERE target.group_id = sqlc.arg(group_id)
  AND target.user_id = (
      SELECT gm.user_id
      FROM group_members gm
      WHERE gm.group_id = sqlc.arg(group_id)
        AND gm.left_at IS NULL
      ORDER BY gm.joined_at ASC, gm.user_id ASC
      LIMIT 1
  )
  AND target.left_at IS NULL
RETURNING target.*;
