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
