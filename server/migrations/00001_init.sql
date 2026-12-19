-- +goose Up
CREATE TABLE profiles (
    id uuid PRIMARY KEY,
    email text NOT NULL DEFAULT '',
    display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 80 OR display_name = 'Deleted user'),
    avatar_color smallint NOT NULL,
    locale text NOT NULL DEFAULT 'en',
    notification_prefs jsonb NOT NULL DEFAULT '{"expense_added":true,"expense_updated":true,"expense_deleted":true,"settlement_recorded":true,"comment_added":true,"member_joined":true}'::jsonb,
    version int NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE devices (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES profiles (id),
    platform text NOT NULL CHECK (platform IN ('android', 'ios')),
    push_token text NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE groups (
    id uuid PRIMARY KEY,
    name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 80),
    currency char(3) NOT NULL,
    icon text NOT NULL DEFAULT '',
    color smallint NOT NULL,
    simplify_debts boolean NOT NULL DEFAULT true,
    created_by uuid NOT NULL REFERENCES profiles (id),
    version int NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE group_members (
    group_id uuid NOT NULL REFERENCES groups (id),
    user_id uuid NOT NULL REFERENCES profiles (id),
    role text NOT NULL CHECK (role IN ('owner', 'member')),
    muted boolean NOT NULL DEFAULT false,
    joined_at timestamptz NOT NULL DEFAULT now(),
    left_at timestamptz,
    version int NOT NULL DEFAULT 1,
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (group_id, user_id)
);

CREATE TABLE group_invites (
    id uuid PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    token_hash bytea NOT NULL UNIQUE,
    created_by uuid NOT NULL REFERENCES profiles (id),
    expires_at timestamptz NOT NULL,
    max_uses int NOT NULL DEFAULT 1 CHECK (max_uses > 0),
    uses int NOT NULL DEFAULT 0 CHECK (uses >= 0),
    revoked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE expenses (
    id uuid PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    description text NOT NULL CHECK (char_length(description) BETWEEN 1 AND 200),
    amount_minor bigint NOT NULL CHECK (amount_minor BETWEEN 1 AND 999999999999),
    currency char(3) NOT NULL,
    category text NOT NULL CHECK (category IN (
        'general', 'food_drink', 'groceries', 'transport', 'lodging',
        'entertainment', 'shopping', 'utilities', 'health', 'travel',
        'fees', 'other'
    )),
    expense_date date NOT NULL,
    notes text CHECK (notes IS NULL OR char_length(notes) <= 2000),
    split_mode text NOT NULL CHECK (split_mode IN ('equal', 'exact', 'percent', 'shares')),
    created_by uuid NOT NULL REFERENCES profiles (id),
    version int NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE INDEX expenses_group_expense_date_idx ON expenses (group_id, expense_date DESC);

CREATE TABLE expense_payers (
    expense_id uuid NOT NULL REFERENCES expenses (id),
    user_id uuid NOT NULL REFERENCES profiles (id),
    amount_minor bigint NOT NULL CHECK (amount_minor > 0),
    PRIMARY KEY (expense_id, user_id)
);

CREATE TABLE expense_splits (
    expense_id uuid NOT NULL REFERENCES expenses (id),
    user_id uuid NOT NULL REFERENCES profiles (id),
    amount_minor bigint NOT NULL CHECK (amount_minor >= 0),
    input_value bigint CHECK (input_value IS NULL OR input_value >= 0),
    PRIMARY KEY (expense_id, user_id)
);

CREATE TABLE settlements (
    id uuid PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    from_user_id uuid NOT NULL REFERENCES profiles (id),
    to_user_id uuid NOT NULL REFERENCES profiles (id),
    amount_minor bigint NOT NULL CHECK (amount_minor > 0),
    currency char(3) NOT NULL,
    settlement_date date NOT NULL,
    note text CHECK (note IS NULL OR char_length(note) <= 200),
    created_by uuid NOT NULL REFERENCES profiles (id),
    version int NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz,
    CHECK (from_user_id <> to_user_id)
);

CREATE TABLE comments (
    id uuid PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    expense_id uuid NOT NULL REFERENCES expenses (id),
    author_id uuid NOT NULL REFERENCES profiles (id),
    body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
    version int NOT NULL DEFAULT 1,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE activity (
    id uuid PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    type text NOT NULL CHECK (type IN (
        'group_created', 'member_joined', 'member_left', 'expense_added',
        'expense_updated', 'expense_deleted', 'settlement_recorded',
        'comment_added', 'group_settings_changed'
    )),
    actor_id uuid NOT NULL REFERENCES profiles (id),
    expense_id uuid REFERENCES expenses (id),
    settlement_id uuid REFERENCES settlements (id),
    comment_id uuid REFERENCES comments (id),
    payload jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE change_log (
    seq bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    group_id uuid NOT NULL REFERENCES groups (id),
    entity_type text NOT NULL CHECK (entity_type IN (
        'profile', 'group', 'group_member', 'expense', 'settlement', 'comment', 'activity'
    )),
    entity_id uuid NOT NULL,
    op text NOT NULL CHECK (op IN ('upsert', 'delete')),
    entity_version int NOT NULL,
    actor_id uuid NOT NULL REFERENCES profiles (id),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX change_log_group_seq_idx ON change_log (group_id, seq);
CREATE INDEX change_log_seq_idx ON change_log (seq);

CREATE TABLE sync_meta (
    id boolean PRIMARY KEY DEFAULT true CHECK (id),
    pruned_before_seq bigint NOT NULL DEFAULT 0,
    pruned_at timestamptz
);

INSERT INTO sync_meta (id, pruned_before_seq) VALUES (true, 0);

CREATE TABLE idempotency_keys (
    user_id uuid NOT NULL REFERENCES profiles (id),
    key text NOT NULL,
    method text NOT NULL,
    path text NOT NULL,
    status smallint,
    body jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    PRIMARY KEY (user_id, key)
);

CREATE TABLE account_deletion_jobs (
    user_id uuid PRIMARY KEY REFERENCES profiles (id),
    requested_at timestamptz NOT NULL DEFAULT now(),
    attempts int NOT NULL DEFAULT 0,
    last_error text,
    completed_at timestamptz,
    available_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE notification_outbox (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    type text NOT NULL,
    group_id uuid NOT NULL REFERENCES groups (id),
    actor_id uuid NOT NULL REFERENCES profiles (id),
    payload jsonb NOT NULL DEFAULT '{}'::jsonb,
    available_at timestamptz NOT NULL DEFAULT now(),
    attempts int NOT NULL DEFAULT 0,
    last_error text,
    created_at timestamptz NOT NULL DEFAULT now(),
    processed_at timestamptz
);

CREATE INDEX notification_outbox_processed_available_idx ON notification_outbox (processed_at, available_at);

-- +goose Down
DROP TABLE IF EXISTS
    notification_outbox,
    account_deletion_jobs,
    idempotency_keys,
    sync_meta,
    change_log,
    activity,
    comments,
    settlements,
    expense_splits,
    expense_payers,
    expenses,
    group_invites,
    group_members,
    groups,
    devices,
    profiles
CASCADE;
