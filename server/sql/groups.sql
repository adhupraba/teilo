-- name: CreateGroup :one
INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by)
VALUES (
    sqlc.arg(id),
    sqlc.arg(name),
    sqlc.arg(currency),
    sqlc.arg(icon),
    sqlc.arg(color),
    sqlc.arg(simplify_debts),
    sqlc.arg(created_by)
)
RETURNING *;

-- name: GetGroup :one
SELECT * FROM groups WHERE id = sqlc.arg(id);

-- name: GetGroupForUpdate :one
SELECT * FROM groups WHERE id = sqlc.arg(id) FOR NO KEY UPDATE;

-- name: CountGroupExpensesAndSettlements :one
SELECT
    (SELECT count(*) FROM expenses e WHERE e.group_id = sqlc.arg(target_group_id))::bigint AS expense_count,
    (SELECT count(*) FROM settlements s WHERE s.group_id = sqlc.arg(target_group_id))::bigint AS settlement_count;

-- name: UpdateGroup :one
UPDATE groups
SET name = sqlc.arg(name),
    currency = sqlc.arg(currency),
    icon = sqlc.arg(icon),
    color = sqlc.arg(color),
    simplify_debts = sqlc.arg(simplify_debts),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: SoftDeleteGroup :one
UPDATE groups
SET deleted_at = now(),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: ListActiveGroupIDsForUser :many
SELECT g.id
FROM groups g
JOIN group_members gm ON gm.group_id = g.id
WHERE gm.user_id = sqlc.arg(user_id)
  AND gm.left_at IS NULL
  AND g.deleted_at IS NULL
ORDER BY g.id;
