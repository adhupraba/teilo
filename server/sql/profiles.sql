-- name: InsertProfileOnConflict :one
WITH inserted AS (
    INSERT INTO profiles (id, email, display_name, avatar_color, locale, notification_prefs)
    VALUES (
        sqlc.arg(id),
        sqlc.arg(email),
        sqlc.arg(display_name),
        sqlc.arg(avatar_color),
        sqlc.arg(locale),
        sqlc.arg(notification_prefs)
    )
    ON CONFLICT (id) DO NOTHING
    RETURNING *
)
SELECT * FROM inserted
UNION ALL
SELECT * FROM profiles WHERE id = sqlc.arg(id)
LIMIT 1;

-- name: GetProfile :one
SELECT * FROM profiles WHERE id = sqlc.arg(id);

-- name: UpdateProfile :one
UPDATE profiles
SET display_name = sqlc.arg(display_name),
    avatar_color = sqlc.arg(avatar_color),
    locale = sqlc.arg(locale),
    notification_prefs = sqlc.arg(notification_prefs),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;

-- name: GetProfileForUpdate :one
SELECT * FROM profiles WHERE id = sqlc.arg(id) FOR NO KEY UPDATE;

-- name: AnonymiseProfile :one
UPDATE profiles
SET display_name = 'Deleted user',
    email = '',
    notification_prefs = '{"expense_added":true,"expense_updated":true,"expense_deleted":true,"settlement_recorded":true,"comment_added":true,"member_joined":true}'::jsonb,
    deleted_at = now(),
    version = version + 1,
    updated_at = now()
WHERE id = sqlc.arg(id) AND deleted_at IS NULL
RETURNING *;
