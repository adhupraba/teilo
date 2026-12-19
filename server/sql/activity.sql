-- name: InsertActivity :one
INSERT INTO activity (
    id, group_id, type, actor_id, expense_id, settlement_id, comment_id, payload
)
VALUES (
    sqlc.arg(id),
    sqlc.arg(group_id),
    sqlc.arg(type),
    sqlc.arg(actor_id),
    sqlc.narg(expense_id),
    sqlc.narg(settlement_id),
    sqlc.narg(comment_id),
    sqlc.arg(payload)
)
RETURNING *;

-- name: GetActivity :one
SELECT * FROM activity WHERE id = sqlc.arg(id);

-- name: ListVisibleActivity :many
SELECT a.id,
       a.group_id,
       a.type,
       a.actor_id,
       a.expense_id,
       a.settlement_id,
       a.comment_id,
       a.payload,
       a.created_at
FROM activity a
JOIN group_members gm
  ON gm.group_id = a.group_id
 AND gm.user_id = sqlc.arg(caller_id)::uuid
 AND gm.left_at IS NULL
JOIN groups g
  ON g.id = a.group_id
 AND g.deleted_at IS NULL
WHERE a.group_id = COALESCE(sqlc.narg(group_id)::uuid, a.group_id)
  AND a.expense_id IS NOT DISTINCT FROM COALESCE(sqlc.narg(expense_id)::uuid, a.expense_id)
  AND (a.created_at, a.id) < (
      COALESCE(sqlc.narg(before_at)::timestamptz, 'infinity'::timestamptz),
      COALESCE(sqlc.narg(before_id)::uuid, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
  )
ORDER BY a.created_at DESC, a.id DESC
LIMIT sqlc.arg(row_limit)::int;

-- name: GetVisibleActivityCursor :one
SELECT a.id, a.created_at
FROM activity a
JOIN group_members gm
  ON gm.group_id = a.group_id
 AND gm.user_id = sqlc.arg(caller_id)::uuid
 AND gm.left_at IS NULL
JOIN groups g
  ON g.id = a.group_id
 AND g.deleted_at IS NULL
WHERE a.id = sqlc.arg(id)::uuid;

-- name: GetVisibleExpenseGroup :one
SELECT e.group_id
FROM expenses e
JOIN group_members gm
  ON gm.group_id = e.group_id
 AND gm.user_id = sqlc.arg(caller_id)::uuid
 AND gm.left_at IS NULL
JOIN groups g
  ON g.id = e.group_id
 AND g.deleted_at IS NULL
WHERE e.id = sqlc.arg(id)::uuid;
