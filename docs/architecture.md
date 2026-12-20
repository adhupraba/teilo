# Architecture

Architecture overview seeded from the approved [design spec](superpowers/specs/2026-12-19-teilo-design.md)
(§6, §7) and implemented by the Phase 2 server core and the Phase 3 Flutter app foundation. The
full server DDL lives in `server/migrations/` and the OpenAPI contract in `api/openapi.yaml`; both
are authoritative and drift-checked (`make server-drift`).

## Repository layout

```
teilo/
├── AGENTS.md  CLAUDE.md  GEMINI.md  README.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md  LICENSE
├── .github/            workflows, dependabot.yml, CODEOWNERS, PR/issue templates, rulesets/
├── api/
│   ├── openapi.yaml    contract (OpenAPI 3.1)
│   └── fixtures/       currencies.json, ledger split vectors (shared by Dart and Go tests)
├── app/                Flutter app (lib/ design/ core/ features/; test/; integration_test/; android/; ios/; assets/ incl. third_party_notices.json)
├── server/             Go module (cmd/teilo/, internal/…, migrations/, sql/ (sqlc), sqlc.yaml, Dockerfile)
├── deploy/             docker-compose.yml (api + postgres:19 + migrate), .env.example
├── docs/               knowledge base (see docs/README.md)
├── tools/              scripts: currency fixture generator, licence/coverage/print checks for server and app, commit lint, docs/PII checks
├── Makefile            dev tasks: server-generate/drift/lint/test/cover/security/licences/build, app-get/format/analyze/generate/test/goldens/drift-check/licence-check/build-android/build-ios, e2e
└── .editorconfig  .gitattributes  .gitignore
```

Go module path is `github.com/adhupraba/teilo/server` (tracked in the
[verify register](verify-register.md)).

## Flutter app layers (`app/`)

- **`design/`** — tokens, components and motion (`lib/design/tokens/` is the single source of
  colours, radii, durations and curves; a lint rejects literals elsewhere).
- **`core/`** — local database, API client, sync engine, auth gateway, push, money, ids and
  connectivity.
- **`features/<name>/`** — screens/widgets (presentation), pure-Dart domain logic where a
  feature has rules, and repositories for data access.
- **State:** Riverpod 3.5; screens watch Drift queries through providers and rebuild only on
  selected values. Commands go through repositories: one Drift transaction writes the entity
  change plus the outbox row, then kicks the sync controller. No business state in widgets.
- **Navigation:** go_router 18 with `StatefulShellRoute.indexedStack` for the four tabs
  (Groups · Friends · Activity · Account); `app_links` for invites and auth deep links.
- **Local database:** Drift 2.36 / `drift_flutter` 0.3.1 (SQLite) with committed schema snapshots
  and migration tests. Every synced entity carries `server_version`, `updated_at`, `deleted`;
  plus `outbox`, `local_meta` and `cached_config`.
- **Sync client:** `SyncController` pushes then pulls in a single flight, exposes
  `idle | syncing | offline | retrying(reason)` and pending count, applies pull batches in one
  Drift transaction. Outbox pushing is strictly head-of-line in global `localSeq` order: a
  transient or rate-limited head blocks later rows until it succeeds or is rejected; applying a
  success response and advancing/deleting its outbox row happens in one Drift transaction so a
  concurrent coalesced edit is never overwritten. Terminal snapshot failures
  (`not_member`/`not_found`/`forbidden`) clear `resync_group_ids` and reconcile local group state
  (remove absent/rejected local creates or mark the caller left) instead of retrying forever.
  Triggers: local mutation, connectivity regained, app resume, FCM data message, SSE cursor
  event, 30 s foreground fallback only while SSE is disconnected, manual.
- **Identity:** `AuthGateway` with `SupabaseAuthGateway` (supabase_flutter 2.18.5,
  `flutter_secure_storage` adapter) and `FakeAuthGateway` for tests. Boot: server URL →
  `GET /v1/config` → initialise Supabase (`auth.url` + `auth.publishable_key`) → restore session.
  Server and auth URLs require `https`, except loopback `http` development hosts (`localhost`,
  `127.0.0.1`, `::1`). The Android main manifest declares the `INTERNET` permission for release
  builds; debug builds only allow cleartext HTTP to loopback hosts via a debug-only network
  security config.
- **API client:** Dio 5.11.1 with interceptors (bearer token, `Idempotency-Key` per mutation,
  redacted debug logging); typed DTOs (freezed + json_serializable); sealed `ApiFailure`.
- **Money and ledger:** `Money` (int minor units + `Currency` from pinned fixture), ledger
  functions in pure Dart (`SplitAllocator`, `BalanceCalculator`, `DebtSimplifier`, `GroupLedger`).
  The split allocator also exists in Go and both consume the same fixture vectors.
- **Localisation, accessibility, motion, charts:** ARB/gen_l10n; WCAG AA, 200 % text scale,
  48 dp targets, reduced motion; `CustomPainter` charts from design tokens.
- **Quality gates and build checks:** a token-literal test rejects colour/duration/curve/geometry
  literals outside `lib/design/tokens/` and `lib/design/motion/`; generated Drift/freezed/riverpod,
  JSON and localization files are committed and checked by `make app-drift-check` (`dart run
  build_runner build --delete-conflicting-outputs`, `flutter gen-l10n`, `git diff --exit-code`).
  `tools/check_app_coverage.py` enforces 100 % line coverage on non-generated files under
  `lib/core/money/` and `lib/core/ledger/` plus `lib/core/sync/sync_policy.dart`, and ≥ 85 %
  overall `lib/` line coverage over the disk-walk universe of non-generated `lib/**/*.dart`
  sources represented in LCOV (missing executable source fails; reviewed zero-executable barrels,
  interfaces and constant tables are listed in `tools/app-coverage-zero-code.json`; generated
  `*.g.dart`, `*.freezed.dart`, `lib/l10n/generated/**` excluded). Golden tests render real
  bundled fonts at normal, reduced-motion, 200 % text-scale and phase variants for both platforms.
  `tools/check_app_licences.py` reads each resolved runtime package's `LICENSE`/`LICENSE.*` via
  `pubspec.lock` + the resolved package graph (dev-only packages excluded), checks bundled font
  OFL files and the Lucide ISC licence, enforces `tools/app-licence-allowlist.txt` (MIT,
  Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, OFL-1.1), uses `tools/app-licence-spdx.json` for
  Flutter SDK packages whose metadata is not package-local, and verifies the deterministic
  bundled `app/assets/third_party_notices.json` consumed by About. It never skips packages from
  pubspec `platforms:` metadata: the only approved platform-only exclusions are explicit reviewed
  Linux-only `nm` and `dbus` entries (MPL-2.0, not linked into Android/iOS) in
  `tools/app-licence-exclusions.json`, reported in output, excluded from mobile notices, with
  dependencies still checked; any unlisted non-allowlisted package fails. `make app-format
  app-analyze app-generate app-drift-check app-test app-goldens app-licence-check
  app-build-android` run in Linux CI `gate/app`; `make app-build-ios`
  (`flutter build ios --no-codesign`) runs in the macOS `gate/app-ios` CI job; `make app-get`
  installs dependencies.

## Go server (`server/`) — modular monolith

One binary `teilo` with subcommands `serve` (API + worker + SSE hub), `migrate up|down|status|create`
and `version`, graceful shutdown on SIGINT/SIGTERM. Standard-library `net/http` routing (Go 1.27
ServeMux patterns), `oapi-codegen` strict server from `api/openapi.yaml`, `kin-openapi`
validation, no web framework and no ORM; `pgx/v5` with `sqlc`-generated queries over hand-written
SQL inside explicit transactions. Middleware order: recover → request id → access log → body limit
(1 MiB) → rate limit → auth → idempotency → handler. Errors use RFC 9457
`application/problem+json` with stable `code` values; non-visible resources return 404.

Packages:

- `cmd/teilo` — CLI entrypoint (`serve`, `migrate up|down|status|create`, `version`)
- `internal/config` — `TEILO_*` env parsing (`caarlos0/env`), fail fast at startup
- `internal/httpapi` — generated glue, middleware, problem writer, routes, idempotent mutation helper (`tx.go`)
- `internal/auth` — JWKS-cached JWT verification (`lestrrat-go/jwx/v3`), principal, Supabase Admin client
- `internal/accounts` — profiles, settings, devices
- `internal/groups` — groups, memberships, invites, association files
- `internal/expenses`, `internal/settlements`, `internal/comments`, `internal/activity`
- `internal/sync` — change-log writers, bootstrap, pull, snapshot, SSE hub + Postgres listener
- `internal/money` — currency fixture, minor-unit rules, canonical split allocator (100 % line coverage gate)
- `internal/notifications` — outbox worker, FCM sender behind `PushSender`, templates, preferences
- `internal/ratelimit` — in-memory token buckets
- `internal/obs` — slog, OTel providers (no-op unless configured), `obs.Attr` PII allowlist, route templates
- `internal/store` — sqlc-generated queries over `pgxpool`, plus `WithTx`
- `internal/testdb` — isolated PostgreSQL test harness (testcontainers image override or `POSTGRES_TEST_DSN`)
- `internal/apperr` — typed domain errors mapped to RFC 9457 problem responses
- `internal/idempotency` — `Idempotency-Key` storage, replay and reuse checks
- `internal/maintenance` — change-log pruning, expired-key/invite cleanup and deletion retries
- `internal/idgen` — UUIDv7
- `migrations/` — goose SQL embedded in the binary

**Quality gates:** `server/.golangci.yml` configures golangci-lint v2 (formatters plus
`govet`, `staticcheck`, `errcheck`, `ineffassign`, `unused`, `bodyclose`, `rowserrcheck`),
`tools/check_go_prints.py` bans `fmt.Print*`/`log.Print*` in `internal/`, and
`tools/check_server_coverage.sh` enforces line coverage (≥ 90 % on non-generated `internal/…`,
100 % on `internal/money`). `make server-drift server-lint server-test server-cover
server-security server-licences server-build` run the same checks as `gate/server`;
`tools/licence-allowlist.txt` limits shipped Go dependencies to MIT, Apache-2.0, BSD-2-Clause,
BSD-3-Clause and ISC.

**Write path:** handlers are thin; domain services open one SQL transaction that writes the
entity, bumps `version`, appends `activity` and `change_log` rows, inserts a
`notification_outbox` row, then calls `pg_notify('teilo_changes', …)` (delivered on commit).

**Idempotency:** every mutation carries `Idempotency-Key`, scoped to `(user_id, key)` and bound
to method + route template; the key row is inserted in the same transaction. Only committed 2xx
outcomes are stored (status + body, 24 h) and replayed verbatim; rejections are never cached.

**Worker and SSE:** notification-driven, no idle tickers. A dedicated LISTEN session on
`teilo_jobs` wakes the worker; `FOR UPDATE SKIP LOCKED` claims outbox rows and due
`account_deletion_jobs`. Sweeps run opportunistically after their interval when a request has
already woken the DB. `GET /v1/sync/watch` is an authenticated SSE stream carrying only cursor
events; the listener re-arms lazily after Neon scale-to-zero. `TEILO_WORKER_ENABLED=false`
disables the worker.

## Data model

Authoritative DDL lives in `server/migrations/`. UUIDv7 primary keys; every synced entity has
`version` (starts at 1, increments server-side), `created_at`, `updated_at`; mutable entities use
soft deletes (`deleted_at`) so tombstones sync.

| Table | Purpose |
|---|---|
| `profiles` | User profile (`id` = Supabase `sub`), email, display name, avatar colour, locale, notification prefs, version, timestamps, anonymisation `deleted_at` |
| `devices` | Installation id, user, platform, unique push token |
| `groups` | Name, currency (char(3)), icon, colour, `simplify_debts`, creator, version, timestamps, soft delete |
| `group_members` | PK(group_id, user_id), role, muted, joined_at, left_at, version; never hard-deleted |
| `group_invites` | Not synced; token hash, expiry, max uses, uses, revoked_at |
| `expenses` | Group, description, `amount_minor` bigint, currency, category, date, notes, split_mode, version, timestamps |
| `expense_payers` | PK(expense_id, user_id), positive `amount_minor` |
| `expense_splits` | PK(expense_id, user_id), non-negative `amount_minor`, optional `input_value` (basis points/shares) |
| `settlements` | from/to users, positive `amount_minor`, currency, date, note, version |
| `comments` | Group, expense, author, plain-text body, version |
| `activity` | Immutable events (group/member/expense/settlement/comment/settings), actor, payload jsonb |
| `change_log` | Identity `seq`, group, entity type/id, op, entity_version, actor, created_at; indexes (group_id, seq) and (seq) |
| `sync_meta` | Singleton `pruned_before_seq`, `pruned_at` |
| `idempotency_keys` | PK(user_id, key), method, path, status, body, expiry |
| `account_deletion_jobs` | Not synced; retry queue for Supabase identity deletion |
| `notification_outbox` | Event type, group, actor, payload, availability, attempts, processed_at |

## Sync protocol summary

- **Cursor:** one integer per user — the highest `change_log.seq` applied on the device.
- **Pull:** `GET /v1/sync?cursor=N&limit=500` returns `{cursor, has_more, changes: [{seq, type,
  id, group_id, op, version, data?}]}`. Rows are visible only for groups where the caller is an
  active member, plus the single `group_member` delete row ending a membership; rows coalesce
  per entity (latest seq wins); `data` is current state or `{deleted: true, version}`. A cursor
  older than `pruned_before_seq` gets 410 `cursor_expired` (wipe and bootstrap).
- **Bootstrap:** `GET /v1/sync/bootstrap` in read-only REPEATABLE READ returns `{cursor, me,
  groups (+memberships), profiles, expenses (+payers+splits), settlements, comments, activity
  (latest 500)}` at one consistent point in time.
- **Snapshot:** `GET /v1/groups/{id}/snapshot` returns the same shape for one group; applying is
  idempotent. Used when a change references a missing group.
- **Mutations:** contract-first REST; create returns version 1, update is full replacement with
  `base_version`, delete is `DELETE …?base_version=`; mismatch → 409 `conflict_version`. Conflict
  `Problem` bodies carry only `actor_id`, `current_version` and `current_deleted`; entity state is
  fetched over sync/snapshot and never embedded in errors. Every mutation requires
  `Idempotency-Key`; accepted mutations bump version and write entity, activity, change_log and
  outbox in one transaction.
- **Client outbox:** one row per changed entity with latest full payload, `base_version`,
  `op_id`, `local_seq`, attempts/backoff; edits coalesce in place; in-flight ops keep their
  `op_id`; deletes replace pending upserts.
- **Conflict policy:** server wins. On 409/validation/membership rejection the outbox row is
  dropped, the server state applied, and a non-blocking notice names the actor where known
  ("Expense changed by Bob; your edit was not applied"). Rejected text is discarded, never
  kept; no automatic merge. Deleting an already-deleted item succeeds.
- **Leaving / removed:** the caller's `group_member` delete marks the group `left`; local rows
  stay read-only under Left groups until sign-out/wipe, with no further pulls or pushes.
- **Order and triggers:** push sequentially in `local_seq` order, then pull; triggers arriving
  during a run coalesce. Status: `idle | syncing | offline | retrying(reason)` + pending count.

## API surface (`/v1`)

| Method & path | Auth | Purpose |
|---|---|---|
| `GET /healthz`, `GET /readyz` | – | Liveness, readiness |
| `GET /v1/config` | – | Public client config (auth URL + publishable key, limits) |
| `GET /.well-known/apple-app-site-association`, `/.well-known/assetlinks.json`, `GET /join/{token}` | – | Universal/App Link files and static fallback page |
| `GET /v1/me`, `PATCH /v1/me`, `DELETE /v1/me` | ✓ | Profile, preferences; delete account |
| `PUT /v1/devices/{installationId}`, `DELETE /v1/devices/{installationId}` | ✓ | Register / unregister push token |
| `POST /v1/groups`, `PATCH /v1/groups/{id}`, `DELETE /v1/groups/{id}` | ✓ | Create, update settings, delete empty group |
| `POST /v1/groups/{id}/members`, `DELETE /v1/groups/{id}/members/{userId}`, `PATCH /v1/groups/{id}/members/me` | ✓ | Add known connection; leave / remove zero-balance member; set own mute flag |
| `GET /v1/groups/{id}/invites`, `POST /v1/groups/{id}/invites`, `DELETE /v1/groups/{id}/invites/{inviteId}` | ✓ | List invite metadata (no token), create / revoke invite links |
| `GET /v1/invites/{token}`, `POST /v1/invites/{token}/accept` | ✓ | Preview and accept an invite |
| `POST /v1/expenses`, `PATCH /v1/expenses/{id}`, `DELETE /v1/expenses/{id}?base_version=` | ✓ | Expense create / full update / soft delete |
| `POST /v1/settlements`, `PATCH /v1/settlements/{id}`, `DELETE /v1/settlements/{id}?base_version=` | ✓ | Settlement create / update / delete |
| `POST /v1/expenses/{id}/comments`, `PATCH /v1/comments/{id}`, `DELETE /v1/comments/{id}?base_version=` | ✓ | Comments (author edits/deletes own) |
| `GET /v1/sync?cursor=&limit=`, `GET /v1/sync/bootstrap`, `GET /v1/groups/{id}/snapshot` | ✓ | Pull changes, full bootstrap, one-group snapshot |
| `GET /v1/activity?group_id=&expense_id=&before=&limit=` | ✓ | Paginated older activity history (read-through, cached locally) |
| `GET /v1/sync/watch` | ✓ | SSE cursor wake-ups |

All entity reads happen from the local database; there are no entity GET endpoints (activity
history is the one read-through exception). State-replacement mutations require `base_version`;
command mutations (add/remove/leave member, invite accept, mute toggle, device register/
unregister) are not version-gated and enforce live invariants in the transaction.

## Related docs

- [Requirements](requirements.md)
- [Testing strategy](testing/strategy.md)
- [Observability](observability.md)
- [Self-hosting](self-hosting.md)
- [Verify register](verify-register.md)

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §6, §7, §8.
- [ADR index](adr/README.md).
