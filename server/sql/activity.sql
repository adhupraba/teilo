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
