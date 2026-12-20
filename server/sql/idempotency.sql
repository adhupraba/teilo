-- name: GetIdempotencyKeyForUpdate :one
SELECT *
FROM idempotency_keys
WHERE user_id = sqlc.arg(user_id) AND key = sqlc.arg(key)
FOR UPDATE;

-- name: InsertIdempotencyKey :exec
INSERT INTO idempotency_keys (user_id, key, method, path, expires_at)
VALUES (
    sqlc.arg(user_id),
    sqlc.arg(key),
    sqlc.arg(method),
    sqlc.arg(path),
    sqlc.arg(expires_at)
);

-- name: FinishIdempotencyKey :exec
UPDATE idempotency_keys
SET status = sqlc.arg(status),
    body = sqlc.arg(body),
    expires_at = sqlc.arg(expires_at)
WHERE user_id = sqlc.arg(user_id) AND key = sqlc.arg(key);

-- name: GetIdempotencyKey :one
SELECT *
FROM idempotency_keys
WHERE user_id = sqlc.arg(user_id) AND key = sqlc.arg(key);

-- name: DeleteIdempotencyKey :exec
DELETE FROM idempotency_keys
WHERE user_id = sqlc.arg(user_id) AND key = sqlc.arg(key);

-- DeleteSensitiveIdempotencyKeysForUser removes stored response bodies for a
-- user during account deletion while retaining replayable DELETE /v1/me rows
-- (whose stored response is an empty 204 and contains no account PII).
-- name: DeleteSensitiveIdempotencyKeysForUser :exec
DELETE FROM idempotency_keys
WHERE user_id = sqlc.arg(user_id)
  AND NOT (method = 'DELETE' AND path = '/v1/me');
