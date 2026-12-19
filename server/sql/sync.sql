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
SELECT GREATEST(
    COALESCE((SELECT MAX(seq) FROM change_log), 0)::bigint,
    COALESCE((SELECT pruned_before_seq FROM sync_meta WHERE id = true), 0)::bigint
)::bigint AS seq;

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

-- ListSyncMemberships returns every membership row (including left members
-- for history) in live groups where caller_id is an active member. When
-- group_id is provided, results are limited to that group.
-- name: ListSyncMemberships :many
SELECT gm.group_id,
       gm.user_id,
       gm.role,
       gm.muted,
       gm.joined_at,
       gm.left_at,
       gm.version,
       gm.updated_at
FROM group_members gm
JOIN groups g ON g.id = gm.group_id
WHERE g.deleted_at IS NULL
  AND gm.group_id = COALESCE(sqlc.narg(group_id)::uuid, gm.group_id)
  AND EXISTS (
      SELECT 1
      FROM group_members me
      WHERE me.group_id = gm.group_id
        AND me.user_id = sqlc.arg(caller_id)::uuid
        AND me.left_at IS NULL
  )
ORDER BY gm.group_id, gm.user_id;

-- ListSyncProfiles returns public profile projections for the caller and for
-- every user with any membership row in visible live groups (optionally one
-- group). It never selects email or notification preferences.
-- name: ListSyncProfiles :many
SELECT p.id,
       p.display_name,
       p.avatar_color,
       p.locale,
       p.version,
       p.created_at,
       p.updated_at
FROM profiles p
WHERE p.id = sqlc.arg(caller_id)::uuid
   OR EXISTS (
       SELECT 1
       FROM group_members gm
       JOIN groups g ON g.id = gm.group_id
       WHERE gm.user_id = p.id
         AND g.deleted_at IS NULL
         AND gm.group_id = COALESCE(sqlc.narg(group_id)::uuid, gm.group_id)
         AND EXISTS (
             SELECT 1
             FROM group_members me
             WHERE me.group_id = gm.group_id
               AND me.user_id = sqlc.arg(caller_id)::uuid
               AND me.left_at IS NULL
         )
   )
ORDER BY p.id;

-- ListSyncExpenses returns non-deleted expenses in visible live groups
-- (optionally one group) with payers and splits aggregated as JSON.
-- name: ListSyncExpenses :many
SELECT e.id,
       e.group_id,
       e.description,
       e.amount_minor,
       e.currency,
       e.category,
       e.expense_date,
       e.notes,
       e.split_mode,
       e.created_by,
       e.version,
       e.created_at,
       e.updated_at,
       COALESCE((
           SELECT jsonb_agg(jsonb_build_object(
               'user_id', p.user_id,
               'amount_minor', p.amount_minor
           ) ORDER BY p.user_id)
           FROM expense_payers p
           WHERE p.expense_id = e.id
       ), '[]'::jsonb)::jsonb AS payers,
       COALESCE((
           SELECT jsonb_agg(jsonb_build_object(
               'user_id', s.user_id,
               'amount_minor', s.amount_minor,
               'input_value', s.input_value
           ) ORDER BY s.user_id)
           FROM expense_splits s
           WHERE s.expense_id = e.id
       ), '[]'::jsonb)::jsonb AS splits
FROM expenses e
WHERE e.deleted_at IS NULL
  AND e.group_id = COALESCE(sqlc.narg(group_id)::uuid, e.group_id)
  AND EXISTS (
      SELECT 1
      FROM group_members me
      JOIN groups g ON g.id = me.group_id
      WHERE me.group_id = e.group_id
        AND me.user_id = sqlc.arg(caller_id)::uuid
        AND me.left_at IS NULL
        AND g.deleted_at IS NULL
  )
ORDER BY e.id;

-- ListSyncSettlements returns non-deleted settlements in visible live groups
-- (optionally one group).
-- name: ListSyncSettlements :many
SELECT s.id,
       s.group_id,
       s.from_user_id,
       s.to_user_id,
       s.amount_minor,
       s.currency,
       s.settlement_date,
       s.note,
       s.created_by,
       s.version,
       s.created_at,
       s.updated_at
FROM settlements s
WHERE s.deleted_at IS NULL
  AND s.group_id = COALESCE(sqlc.narg(group_id)::uuid, s.group_id)
  AND EXISTS (
      SELECT 1
      FROM group_members me
      JOIN groups g ON g.id = me.group_id
      WHERE me.group_id = s.group_id
        AND me.user_id = sqlc.arg(caller_id)::uuid
        AND me.left_at IS NULL
        AND g.deleted_at IS NULL
  )
ORDER BY s.id;

-- ListSyncComments returns non-deleted comments in visible live groups
-- (optionally one group).
-- name: ListSyncComments :many
SELECT c.id,
       c.group_id,
       c.expense_id,
       c.author_id,
       c.body,
       c.version,
       c.created_at,
       c.updated_at
FROM comments c
WHERE c.deleted_at IS NULL
  AND c.group_id = COALESCE(sqlc.narg(group_id)::uuid, c.group_id)
  AND EXISTS (
      SELECT 1
      FROM group_members me
      JOIN groups g ON g.id = me.group_id
      WHERE me.group_id = c.group_id
        AND me.user_id = sqlc.arg(caller_id)::uuid
        AND me.left_at IS NULL
        AND g.deleted_at IS NULL
  )
ORDER BY c.id;

-- ListSyncActivity returns the latest 500 activity rows across visible live
-- groups (optionally one group), newest first with id DESC tie-break.
-- name: ListSyncActivity :many
SELECT a.id,
       a.group_id,
       a.type,
       a.actor_id,
       a.expense_id,
       a.settlement_id,
       a.comment_id,
       a.payload,
       a.created_at
FROM activity a
JOIN group_members me
  ON me.group_id = a.group_id
 AND me.user_id = sqlc.arg(caller_id)::uuid
 AND me.left_at IS NULL
JOIN groups g
  ON g.id = a.group_id
 AND g.deleted_at IS NULL
WHERE a.group_id = COALESCE(sqlc.narg(group_id)::uuid, a.group_id)
ORDER BY a.created_at DESC, a.id DESC
LIMIT 500;
