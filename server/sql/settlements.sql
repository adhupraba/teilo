-- name: InsertSettlement :one
INSERT INTO settlements (
    id, group_id, from_user_id, to_user_id, amount_minor, currency,
    settlement_date, note, created_by
)
VALUES (
    sqlc.arg(id),
    sqlc.arg(group_id),
    sqlc.arg(from_user_id),
    sqlc.arg(to_user_id),
    sqlc.arg(amount_minor),
    sqlc.arg(currency),
    sqlc.arg(settlement_date),
    sqlc.narg(note),
    sqlc.arg(created_by)
)
RETURNING *;

-- name: UpdateSettlement :one
UPDATE settlements
SET from_user_id = sqlc.arg(from_user_id),
    to_user_id = sqlc.arg(to_user_id),
    amount_minor = sqlc.arg(amount_minor),
    currency = sqlc.arg(currency),
    settlement_date = sqlc.arg(settlement_date),
    note = sqlc.narg(note),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: SoftDeleteSettlement :one
UPDATE settlements
SET deleted_at = now(),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: ListGroupNonDeletedSettlements :many
SELECT from_user_id,
       to_user_id,
       amount_minor
FROM settlements
WHERE group_id = sqlc.arg(group_id)
  AND deleted_at IS NULL
ORDER BY id;

-- name: GetSettlement :one
SELECT * FROM settlements WHERE id = sqlc.arg(id);

-- name: GetSettlementForUpdate :one
SELECT * FROM settlements WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: GetLatestSettlementChangeActor :one
SELECT actor_id
FROM change_log
WHERE group_id = sqlc.arg(group_id)
  AND entity_type = 'settlement'
  AND entity_id = sqlc.arg(entity_id)
ORDER BY seq DESC
LIMIT 1;
