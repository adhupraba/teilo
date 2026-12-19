-- name: InsertNotificationOutbox :exec
INSERT INTO notification_outbox (type, group_id, actor_id, payload)
VALUES (
    sqlc.arg(type),
    sqlc.arg(group_id),
    sqlc.arg(actor_id),
    sqlc.arg(payload)
);

-- name: ClaimNotificationOutbox :many
SELECT *
FROM notification_outbox
WHERE processed_at IS NULL AND available_at <= now()
ORDER BY available_at, id
LIMIT sqlc.arg(batch_size)::int
FOR UPDATE SKIP LOCKED;

-- name: MarkOutboxProcessed :exec
UPDATE notification_outbox
SET processed_at = now(),
    last_error = COALESCE(sqlc.narg(last_error), last_error)
WHERE id = sqlc.arg(id);

-- name: MarkOutboxFailed :exec
UPDATE notification_outbox
SET attempts = attempts + 1,
    last_error = sqlc.arg(last_error),
    available_at = sqlc.arg(available_at),
    processed_at = COALESCE(sqlc.narg(processed_at), processed_at)
WHERE id = sqlc.arg(id);
