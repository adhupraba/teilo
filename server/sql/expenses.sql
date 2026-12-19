-- name: InsertExpense :one
INSERT INTO expenses (
    id, group_id, description, amount_minor, currency, category,
    expense_date, notes, split_mode, created_by
)
VALUES (
    sqlc.arg(id),
    sqlc.arg(group_id),
    sqlc.arg(description),
    sqlc.arg(amount_minor),
    sqlc.arg(currency),
    sqlc.arg(category),
    sqlc.arg(expense_date),
    sqlc.narg(notes),
    sqlc.arg(split_mode),
    sqlc.arg(created_by)
)
RETURNING *;

-- name: UpdateExpense :one
UPDATE expenses
SET description = sqlc.arg(description),
    amount_minor = sqlc.arg(amount_minor),
    currency = sqlc.arg(currency),
    category = sqlc.arg(category),
    expense_date = sqlc.arg(expense_date),
    notes = sqlc.narg(notes),
    split_mode = sqlc.arg(split_mode),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: SoftDeleteExpense :one
UPDATE expenses
SET deleted_at = now(),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- DeleteExpensePayers and InsertExpensePayers replace payer rows together in
-- the caller's transaction. Insert takes a JSON array of {user_id,
-- amount_minor} objects, avoiding positional-array truncation or misalignment.
-- name: DeleteExpensePayers :exec
DELETE FROM expense_payers WHERE expense_id = sqlc.arg(expense_id);

-- name: InsertExpensePayers :exec
INSERT INTO expense_payers (expense_id, user_id, amount_minor)
SELECT sqlc.arg(expense_id)::uuid,
       (elem->>'user_id')::uuid,
       (elem->>'amount_minor')::bigint
FROM jsonb_array_elements(sqlc.arg(payers)::jsonb) AS t(elem);

-- DeleteExpenseSplits and InsertExpenseSplits replace split rows together in
-- the caller's transaction. Insert takes a JSON array of {user_id,
-- amount_minor, input_value} objects; a JSON null input_value is stored as SQL
-- NULL, unlike a sentinel this preserves genuine zero input values safely.
-- name: DeleteExpenseSplits :exec
DELETE FROM expense_splits WHERE expense_id = sqlc.arg(expense_id);

-- name: InsertExpenseSplits :exec
INSERT INTO expense_splits (expense_id, user_id, amount_minor, input_value)
SELECT sqlc.arg(expense_id)::uuid,
       (elem->>'user_id')::uuid,
       (elem->>'amount_minor')::bigint,
       (elem->>'input_value')::bigint
FROM jsonb_array_elements(sqlc.arg(splits)::jsonb) AS t(elem);

-- name: GetExpense :one
SELECT * FROM expenses WHERE id = sqlc.arg(id);

-- name: GetExpenseForUpdate :one
SELECT * FROM expenses WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: GetLatestExpenseChangeActor :one
SELECT actor_id
FROM change_log
WHERE group_id = sqlc.arg(group_id)
  AND entity_type = 'expense'
  AND entity_id = sqlc.arg(entity_id)
ORDER BY seq DESC
LIMIT 1;

-- name: GetExpenseWithChildren :one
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
       e.deleted_at,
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
WHERE e.id = sqlc.arg(id);

-- ListGroupExpensePayers and ListGroupExpenseSplits return the payer and split
-- allocations of non-deleted expenses for the canonical pairwise balance
-- calculation. Soft-deleted expenses are excluded here.
-- name: ListGroupExpensePayers :many
SELECT ep.expense_id,
       ep.user_id,
       ep.amount_minor
FROM expense_payers ep
JOIN expenses e ON e.id = ep.expense_id
WHERE e.group_id = sqlc.arg(group_id)
  AND e.deleted_at IS NULL
ORDER BY ep.expense_id, ep.user_id;

-- name: ListGroupExpenseSplits :many
SELECT es.expense_id,
       es.user_id,
       es.amount_minor
FROM expense_splits es
JOIN expenses e ON e.id = es.expense_id
WHERE e.group_id = sqlc.arg(group_id)
  AND e.deleted_at IS NULL
ORDER BY es.expense_id, es.user_id;
