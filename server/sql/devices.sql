-- name: UpsertDevice :one
INSERT INTO devices (id, user_id, platform, push_token)
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(platform), sqlc.arg(push_token))
ON CONFLICT (id) DO UPDATE SET
    user_id = EXCLUDED.user_id,
    platform = EXCLUDED.platform,
    push_token = EXCLUDED.push_token,
    updated_at = now()
RETURNING *;

-- name: DeleteDevice :exec
DELETE FROM devices WHERE id = sqlc.arg(id) AND user_id = sqlc.arg(user_id);

-- name: DeleteDeviceByPushToken :exec
DELETE FROM devices
WHERE push_token = sqlc.arg(push_token)
  AND id <> sqlc.arg(id);

-- name: DeleteDevicesForUser :exec
DELETE FROM devices WHERE user_id = sqlc.arg(user_id);

-- name: DeleteDeviceByID :exec
DELETE FROM devices WHERE id = sqlc.arg(id);

-- AcquireDeviceReassignLock serializes device reassignment/upsert mutations
-- in one transaction-scoped advisory lock namespace so same-token claims and
-- cross-device token swaps cannot race unique constraints or lock device rows
-- in opposite order.
-- name: AcquireDeviceReassignLock :exec
SELECT pg_advisory_xact_lock(1718518884, 0);
