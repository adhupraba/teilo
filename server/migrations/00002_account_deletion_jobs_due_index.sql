-- +goose Up
-- Partial index backing the per-request HasDueDeletionJobs check and due
-- deletion job claims. Completed rows are excluded from the index.
CREATE INDEX account_deletion_jobs_due_idx
    ON account_deletion_jobs (available_at)
    WHERE completed_at IS NULL;

-- +goose Down
DROP INDEX IF EXISTS account_deletion_jobs_due_idx;
