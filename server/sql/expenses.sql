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

-- ReplaceExpensePayers deletes every existing payer row for the expense and
-- inserts the supplied arrays in one statement. Both arrays are matched by
-- position.
-- name: ReplaceExpensePayers :exec
WITH removed AS (
    DELETE FROM expense_payers WHERE expense_id = sqlc.arg(expense_id)
),
input AS (
    SELECT p.user_id, a.amount_minor
    FROM unnest(sqlc.arg(user_ids)::uuid[]) WITH ORDINALITY AS p(user_id, ord)
    JOIN unnest(sqlc.arg(amounts)::bigint[]) WITH ORDINALITY AS a(amount_minor, ord)
      ON a.ord = p.ord
)
INSERT INTO expense_payers (expense_id, user_id, amount_minor)
SELECT sqlc.arg(expense_id)::uuid, input.user_id, input.amount_minor
FROM input;

-- ReplaceExpenseSplits deletes every existing split row for the expense and
-- inserts the supplied arrays in one statement. Arrays are matched by
-- position; input_values uses -1 to represent SQL NULL (the schema CHECK
-- input_value >= 0 makes -1 impossible to store).
-- name: ReplaceExpenseSplits :exec
WITH removed AS (
    DELETE FROM expense_splits WHERE expense_id = sqlc.arg(expense_id)
),
input AS (
    SELECT p.user_id, a.amount_minor, v.input_value
    FROM unnest(sqlc.arg(user_ids)::uuid[]) WITH ORDINALITY AS p(user_id, ord)
    JOIN unnest(sqlc.arg(amounts)::bigint[]) WITH ORDINALITY AS a(amount_minor, ord)
      ON a.ord = p.ord
    JOIN unnest(sqlc.arg(input_values)::bigint[]) WITH ORDINALITY AS v(input_value, ord)
      ON v.ord = p.ord
)
INSERT INTO expense_splits (expense_id, user_id, amount_minor, input_value)
SELECT sqlc.arg(expense_id)::uuid,
       input.user_id,
       input.amount_minor,
       NULLIF(input.input_value, -1)
FROM input;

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
