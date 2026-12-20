-- name: InsertAccountDeletionJob :one
INSERT INTO account_deletion_jobs (user_id, requested_at, attempts, last_error, completed_at, available_at)
VALUES (sqlc.arg(user_id), now(), 0, NULL, NULL, now())
ON CONFLICT (user_id) DO UPDATE SET
    requested_at = LEAST(account_deletion_jobs.requested_at, EXCLUDED.requested_at),
    attempts = 0,
    last_error = NULL,
    completed_at = NULL,
    available_at = now()
RETURNING *;

-- name: ClaimDeletionJobs :many
SELECT *
FROM account_deletion_jobs
WHERE completed_at IS NULL AND available_at <= sqlc.arg(now)::timestamptz
ORDER BY available_at, user_id
LIMIT sqlc.arg(batch_size)::int
FOR UPDATE SKIP LOCKED;

-- name: CompleteDeletionJob :exec
UPDATE account_deletion_jobs
SET completed_at = sqlc.arg(completed_at)::timestamptz
WHERE user_id = sqlc.arg(user_id);

-- name: FailDeletionJob :exec
UPDATE account_deletion_jobs
SET attempts = attempts + 1,
    last_error = sqlc.arg(last_error),
    available_at = sqlc.arg(available_at)
WHERE user_id = sqlc.arg(user_id) AND completed_at IS NULL;
