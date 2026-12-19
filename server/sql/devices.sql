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

-- AcquireDevicePushTokenLock serializes reassignment/upsert of a push token so
-- concurrent installations claiming the same token cannot race the unique
-- devices.push_token constraint. Uses the two-int4 advisory lock namespace.
-- name: AcquireDevicePushTokenLock :exec
SELECT pg_advisory_xact_lock(1718518884, hashtext(sqlc.arg(push_token)::text));
