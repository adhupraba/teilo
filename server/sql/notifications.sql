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
WHERE processed_at IS NULL AND available_at <= sqlc.arg(now)::timestamptz
ORDER BY available_at, id
LIMIT sqlc.arg(batch_size)::int
FOR UPDATE SKIP LOCKED;

-- name: MarkOutboxProcessed :exec
UPDATE notification_outbox
SET processed_at = sqlc.arg(processed_at)::timestamptz,
    last_error = COALESCE(sqlc.narg(last_error), last_error)
WHERE id = sqlc.arg(id);

-- name: MarkOutboxFailed :exec
UPDATE notification_outbox
SET attempts = attempts + 1,
    last_error = sqlc.arg(last_error),
    available_at = sqlc.arg(available_at)::timestamptz,
    processed_at = COALESCE(sqlc.narg(processed_at)::timestamptz, processed_at)
WHERE id = sqlc.arg(id);

-- name: GetNotificationActorName :one
SELECT COALESCE(
    (
        SELECT CASE
            WHEN deleted_at IS NULL AND display_name <> 'Deleted user' THEN display_name
            ELSE 'Someone'
        END
        FROM profiles
        WHERE id = sqlc.arg(id)::uuid
    ),
    'Someone'
)::text AS display_name;

-- name: ListOutboxRecipientDevices :many
SELECT d.id AS device_id,
       d.user_id,
       d.platform,
       d.push_token,
       p.locale
FROM group_members gm
JOIN profiles p ON p.id = gm.user_id
JOIN devices d ON d.user_id = p.id
WHERE gm.group_id = sqlc.arg(group_id)::uuid
  AND gm.left_at IS NULL
  AND gm.muted = false
  AND gm.user_id <> sqlc.arg(actor_id)::uuid
  AND p.deleted_at IS NULL
  AND COALESCE((p.notification_prefs ->> sqlc.arg(type)::text)::boolean, true) = true
ORDER BY d.id;
