-- AcquireChangeLogLock serializes change-producing transactions so
-- change_log.seq allocation order matches commit order. The argument is
-- 0x7465696c6f ("teilo" in hex).
-- name: AcquireChangeLogLock :exec
SELECT pg_advisory_xact_lock(499917614191);

-- name: InsertChangeLog :one
INSERT INTO change_log (
    group_id, entity_type, entity_id, op, entity_version, actor_id
)
VALUES (
    sqlc.arg(group_id),
    sqlc.arg(entity_type),
    sqlc.arg(entity_id),
    sqlc.arg(op),
    sqlc.arg(entity_version),
    sqlc.arg(actor_id)
)
RETURNING seq;

-- name: NotifyTeiloChanges :exec
SELECT pg_notify('teilo_changes', sqlc.arg(payload)::text);

-- name: NotifyTeiloJobs :exec
SELECT pg_notify('teilo_jobs', sqlc.arg(payload)::text);

-- name: GetCurrentSeq :one
SELECT COALESCE(MAX(seq), 0)::bigint AS seq FROM change_log;

-- name: GetSyncMeta :one
SELECT * FROM sync_meta WHERE id = true;

-- name: GetLatestGroupChangeActor :one
SELECT actor_id
FROM change_log
WHERE group_id = sqlc.arg(group_id)
ORDER BY seq DESC
LIMIT 1;

-- name: PruneChangeLog :one
WITH removed AS (
    DELETE FROM change_log
    WHERE created_at < sqlc.arg(cutoff)
    RETURNING seq
),
max_removed AS (
    SELECT COALESCE(MAX(seq), 0)::bigint AS seq FROM removed
)
UPDATE sync_meta
SET pruned_before_seq = GREATEST(sync_meta.pruned_before_seq, (SELECT seq FROM max_removed)),
    pruned_at = CASE
        WHEN (SELECT seq FROM max_removed) > 0 THEN now()
        ELSE sync_meta.pruned_at
    END
WHERE id = true
RETURNING pruned_before_seq,
          pruned_at,
          (SELECT seq FROM max_removed)::bigint AS removed_max_seq;

-- name: GetChangeLogVisible :many
SELECT cl.seq,
       cl.group_id,
       cl.entity_type,
       cl.entity_id,
       cl.op,
       cl.entity_version,
       cl.actor_id,
       cl.created_at
FROM change_log cl
WHERE cl.seq > sqlc.arg(cursor)::bigint
  AND (
      EXISTS (
          SELECT 1
          FROM group_members gm
          WHERE gm.group_id = cl.group_id
            AND gm.user_id = sqlc.arg(user_id)::uuid
            AND gm.left_at IS NULL
      )
      OR (
          cl.entity_type = 'group_member'
          AND cl.op = 'delete'
          AND cl.entity_id = sqlc.arg(user_id)::uuid
          AND cl.seq = (
              SELECT MAX(cl2.seq)
              FROM change_log cl2
              WHERE cl2.group_id = cl.group_id
                AND cl2.entity_type = 'group_member'
                AND cl2.entity_id = sqlc.arg(user_id)::uuid
                AND cl2.op = 'delete'
          )
      )
  )
ORDER BY cl.seq ASC
LIMIT sqlc.arg(row_limit)::int;

-- name: ListVisibleChanges :many
WITH visible AS (
    SELECT cl.seq,
           cl.group_id,
           cl.entity_type,
           cl.entity_id,
           cl.op,
           cl.entity_version,
           cl.actor_id,
           cl.created_at
    FROM change_log cl
    WHERE cl.seq > sqlc.arg(cursor)::bigint
      AND (
          EXISTS (
              SELECT 1
              FROM group_members gm
              WHERE gm.group_id = cl.group_id
                AND gm.user_id = sqlc.arg(user_id)::uuid
                AND gm.left_at IS NULL
          )
          OR (
              cl.entity_type = 'group_member'
              AND cl.op = 'delete'
              AND cl.entity_id = sqlc.arg(user_id)::uuid
              AND cl.seq = (
                  SELECT MAX(cl2.seq)
                  FROM change_log cl2
                  WHERE cl2.group_id = cl.group_id
                    AND cl2.entity_type = 'group_member'
                    AND cl2.entity_id = sqlc.arg(user_id)::uuid
                    AND cl2.op = 'delete'
              )
          )
      )
),
coalesced AS (
    SELECT DISTINCT ON (v.entity_type, v.group_id, v.entity_id)
           v.seq,
           v.group_id,
           v.entity_type,
           v.entity_id,
           v.op,
           v.entity_version,
           v.actor_id,
           v.created_at
    FROM visible v
    ORDER BY v.entity_type, v.group_id, v.entity_id, v.seq DESC
)
SELECT seq,
       group_id,
       entity_type,
       entity_id,
       op,
       entity_version,
       actor_id,
       created_at
FROM coalesced
ORDER BY seq ASC
LIMIT sqlc.arg(row_limit)::int;

-- name: GetBootstrapRows :many
SELECT g.*
FROM groups g
JOIN group_members gm ON gm.group_id = g.id
WHERE gm.user_id = sqlc.arg(user_id)
  AND gm.left_at IS NULL
  AND g.deleted_at IS NULL
ORDER BY g.id;

-- name: GetSnapshotRows :one
SELECT * FROM groups WHERE id = sqlc.arg(id) AND deleted_at IS NULL;
