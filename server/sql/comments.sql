-- name: InsertComment :one
INSERT INTO comments (id, group_id, expense_id, author_id, body)
VALUES (
    sqlc.arg(id),
    sqlc.arg(group_id),
    sqlc.arg(expense_id),
    sqlc.arg(author_id),
    sqlc.arg(body)
)
RETURNING *;

-- name: UpdateComment :one
UPDATE comments
SET body = sqlc.arg(body),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: SoftDeleteComment :one
UPDATE comments
SET deleted_at = now(),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: GetComment :one
SELECT * FROM comments WHERE id = sqlc.arg(id);

-- name: GetCommentForUpdate :one
SELECT * FROM comments WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: GetLatestCommentChangeActor :one
SELECT actor_id
FROM change_log
WHERE group_id = sqlc.arg(group_id)
  AND entity_type = 'comment'
  AND entity_id = sqlc.arg(entity_id)
ORDER BY seq DESC
LIMIT 1;
