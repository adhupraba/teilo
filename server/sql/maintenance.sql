-- name: DeleteExpiredIdempotencyKeys :execrows
DELETE FROM idempotency_keys WHERE expires_at < sqlc.arg(now)::timestamptz;

-- name: DeleteExpiredInvites :execrows
DELETE FROM group_invites
WHERE expires_at < sqlc.arg(now)::timestamptz - interval '24 hours'
   OR revoked_at < sqlc.arg(now)::timestamptz - interval '24 hours';

-- name: HasDueDeletionJobs :one
SELECT EXISTS (
    SELECT 1
    FROM account_deletion_jobs
    WHERE completed_at IS NULL AND available_at <= sqlc.arg(now)::timestamptz
) AS has_due;
