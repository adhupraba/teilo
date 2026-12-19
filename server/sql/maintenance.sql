-- name: DeleteExpiredIdempotencyKeys :execrows
DELETE FROM idempotency_keys WHERE expires_at < now();

-- name: DeleteExpiredInvites :execrows
DELETE FROM group_invites
WHERE expires_at < now() - interval '24 hours'
   OR revoked_at < now() - interval '24 hours';

-- name: HasDueDeletionJobs :one
SELECT EXISTS (
    SELECT 1
    FROM account_deletion_jobs
    WHERE completed_at IS NULL AND available_at <= now()
) AS has_due;
