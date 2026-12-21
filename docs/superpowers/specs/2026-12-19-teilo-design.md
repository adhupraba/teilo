# Teilo — design

- **Status:** Approved by the owner (2026-12-19). Visual direction: **Kern Glass** (round-2 candidate D, refined)
  with a **groups-first** information architecture modelled on Splitser's flow (owner, 2026-12-19 review 3);
  mock-up on the claude.ai design canvas "Teilo — Kern Glass", page *v2 · Groups-first* (v1 home-hub page kept
  for reference). Full design source written 2026-12-19 at `docs/design/` and **approved by the
  owner (2026-12-19)** as the basis for the detailed implementation plan.
- **Date:** 2026-12-19
- **Repo file (after plan mode):** `docs/superpowers/specs/2026-12-19-teilo-design.md`
- **Design source:** written 2026-12-19 — `docs/design/` (`README.md`, `ui-spec.md`, `theme-tokens.md`,
  `mockup/`, `screens/`) covering every screen, sheet, state and transition including auth, friend detail,
  group settings, members & invites, notification settings, left groups and empty/offline/error states
- **Decisions:** ADRs created with the implementation, starting at ADR-0001

Legend: **[Owner]** = decided by the owner. **[Call]** = the designer's call (revisable by the owner).
**[Verify]** = assumption to confirm at implementation time. **[Ext]** = external fact checked on the date noted
(re-verify at implementation).

---

## 1. Intent

Teilo is an open-source (MIT) expense-splitting app for Android and iOS — a premium, trustworthy
alternative to Splitwise. The UI is Flutter, the backend is Go, the server database is PostgreSQL 19, and
identity is provided by Supabase Auth.

What makes it special:
- **Money that is always right.** Integer minor-unit arithmetic, explicit splits and honest ledgers. A group
  has exactly one currency; nothing is ever silently converted.
- **Instant.** Every screen reads local data. Saves never wait on the network. Sync runs in the background
  and works fully offline.
- **Craft.** A deliberate dark-only visual identity, typography, layout, meaningful at-a-glance numbers and a
  motion system defined in a design source with an interactive HTML mock-up — with measurable performance
  budgets as gates.
- **Open and self-hostable.** MIT, no telemetry. One Go binary plus PostgreSQL. Identity through Supabase
  Auth (managed cloud or self-hosted), push through free FCM.

## 2. Goals, non-goals, anti-goals

### Goals
1. Core split engine: accounts, groups, members, expenses (equal, exact amounts, percentages, shares),
   multiple payers, categories, dates, notes; settle-up records; comments; activity feed; balances; debt
   simplification per group; friends derived from shared groups. **[Owner]**
2. One ISO 4217 currency per group. Different groups may use different currencies; totals are shown per
   currency; no conversion and no exchange rates anywhere. **[Owner]**
3. Offline support: full read and write offline, a durable outbox, deterministic sync and an explicit
   conflict policy. **[Owner]**
4. Push notifications: free FCM for Android and iOS; per-type preferences and per-group mute; tapping opens
   the item. **[Owner]**
5. Identity through Supabase Auth (open source, managed or self-hosted): email + password, Google, Apple.
   **[Owner]**
6. Groups-first home with meaningful, honest metrics: the list of your groups, each showing your balance
   in that group's own currency, plus currency-free counts (groups that owe you / you owe / all square);
   spending stats live inside each group, in its currency. Money is never summed across groups of
   different currencies on any screen. **[Owner, revised 2026-12-19 review 3]**
7. Premium dark UI/UX with high-quality animation and transitions — budgets in §8. **[Owner]**
8. Open-source engineering standards at the koma bar: docs-first knowledge base, ADRs, design source +
   mock-up as the visual contract, strict gates, conventional commits. **[Owner]**
9. Self-hosting: one Go binary + PostgreSQL, Docker Compose reference, written setup docs. **[Owner]**

### Non-goals (first release)
- Multi-currency inside a group, FX rates or conversion. **[Owner: dropped]**
- Cross-group money totals on Home ("you are owed X in total") and a global, cross-group Insights screen —
  a user can belong to many groups in many currencies, so such totals are either misleading or need FX.
  Per-currency totals are not shown either. **[Owner, 2026-12-19 review 3]**
- Adding an expense or settling up outside a group (no global add button). **[Owner, 2026-12-19 review 3]**
- Direct 1:1 ledgers outside groups — use a two-person group. **[Call]**
- Recurring expenses, receipts/photos, CSV export, payment/bank integrations, reminders/nudges, itemised
  receipt splitting, expense search across groups.
- Web or desktop app; admin dashboard (operations use Supabase dashboard and SQL/CLI).
- Light theme or theme switcher — dark only. **[Owner]**
- Uploaded avatars (initials + colour avatars); custom categories.
- Languages other than English at launch. Every string is localised through ARB from day one and push text
  is keyed for translation, but only `en` ships.
- Telemetry, analytics, crash reporting.
- Encryption at rest for the local database file (it stays in the app sandbox; tokens are in Keychain /
  Keystore).

### Anti-goals (failure even if it works)
- A money bug: rounding drift, a split that does not sum to the total, a lost or duplicated expense, or two
  phones showing different balances for the same data.
- Silent data loss: an offline edit discarded without telling the user, or sync stuck with no visible state.
- Jank, blocking spinners, or any screen that waits on the network.
- A leak: group data visible to a non-member, or tokens/emails in logs.
- Depending on a paid service to run or self-host.
- Copying Splitwise's name, logo, icons or assets — in the app, repo, commits or release notes.

## 3. Constraints

- **Latest stable stacks, verified 2026-12-19 [Ext]:** Flutter 3.50.3 / Dart 3.14.3, Go 1.27.5,
  PostgreSQL 19.0 (released 2026-11-19). Toolchains pinned in the repo (`go.mod` toolchain, Flutter version
  file used by CI and FVM, pinned Docker image tags).
- **Platforms:** Android and iOS only, built from Flutter 3.50.3's default minimum platform versions
  **[Verify]**. Phone-first portrait; layouts adapt to larger screens and landscape.
- **Identity:** Supabase Auth (MIT, managed cloud or self-hosted) via `supabase_flutter` 2.18.5. The Go
  server verifies Supabase JWTs against the project's JWKS; it never handles passwords or auth email tokens.
- **Server state:** PostgreSQL 19 is the only stateful dependency. No Redis, no message broker. Push uses
  FCM and is optional at runtime (config unset ⇒ server runs with push disabled). Auth emails are sent by
  Supabase; the server sends no email.
- **Money:** int64 minor units with ISO 4217 exponent. Currency metadata is one checked-in fixture
  generated from Unicode CLDR (`api/fixtures/currencies.json`).
- **Zero-cost development [Owner]:** everything must run for free now. Verified today **[Ext]**: Supabase
  Free Auth (50,000 MAU, unlimited users, 2 active projects, projects pause after a week of inactivity,
  custom SMTP included); FCM is no-cost; Resend Free (3,000 emails/month, 100/day) for Supabase custom SMTP;
  Neon Free Postgres (1 GB storage/project and 20 GB/account, 100 projects, 5 GB egress/project, 100
  compute-hours/project/month, never paused for inactivity, Postgres 19 available) or local Docker. Store
  publishing later costs Apple Developer Program $99/year (also required for iOS remote push) and a
  one-time Google Play $25.
- **Hosting split (2026-12-19 review) [Owner].** The hosted free instance uses **Neon Free for PostgreSQL**
  and **Supabase Auth** for identity (two free accounts, $0): Neon because its Postgres free tier is the
  more generous (1 GB vs 500 MB, 100 projects, no inactivity pause, Postgres 19) and Supabase Auth because
  it is the managed *and* self-hostable option with an official Flutter SDK. The server stays
  provider-neutral (`DATABASE_URL`, JWKS verification), so Supabase Postgres, any other Postgres or local
  Docker work unchanged. Neon Free's 100 CU-hour compute budget allows ~400 active hours/month at the 0.25
  CU minimum (≈16.7 days of 24/7 activity — ample when idle time scales to zero, exhausted if anything polls
  the database around the clock), so the server's worker is notification-driven and never touches the
  database while idle (§6.3), foreground fallback polling runs only while SSE is disconnected, and compute
  autoscaling is capped at 0.25 CU **[Call]**. Neon Managed Better Auth was evaluated and **not** adopted:
  it is managed-only (not self-hostable), JS/TS-first with no Flutter SDK (native apps must hand-roll
  REST/session handling), and its 60k vs 50k free-MAU headroom is irrelevant at this scale **[Ext]**.
- **Licence:** MIT for the project. Shipped dependencies restricted to permissive licences (§9.3).
- **Privacy:** no personal data in the repo; demo data is synthetic.

## 4. Approaches considered

| Decision | Chosen | Rejected and why |
|---|---|---|
| Offline & speed | **Local-first**: Drift/SQLite on device is the source of truth the UI reads; writes go to an outbox; sync engine pushes and pulls by cursor | Network-first + cache (reads wait, offline edits not honest); CRDT sync (heavy machinery for a centrally validated ledger) |
| Backend shape | **Modular monolith**: one Go binary — HTTP API + in-process worker; PostgreSQL transactional outbox for jobs; Docker Compose dev stack (Postgres + Mailpit) | Microservices (operational cost, no benefit at this size); managed BaaS (not Go, not self-hostable) |
| API | **Contract-first REST**: `api/openapi.yaml` (OpenAPI 3.1) generates Go server interfaces (`oapi-codegen`); REST mutations with `Idempotency-Key`; `GET /v1/sync?cursor=` pulls; SSE wake-up channel | GraphQL / gRPC (tooling weight, no gain for this client) |
| Identity | **Supabase Auth [Owner]**: MIT, managed free tier, official Flutter SDK, native Google/Apple ID-token sign-in, self-hostable | Built-in auth (more security surface, owner chose managed); Logto (50k tokens/month metering hurts mobile); Zitadel (AGPL, 100 DAU free, heavy); auth SaaS (not open source) |
| Server database | **PostgreSQL 19 [Owner]**: ACID transactions, `SKIP LOCKED` job queue, `LISTEN/NOTIFY`, JSONB, full-text, pgx/sqlc, free managed tiers, one-container self-host | SQLite server (single writer, no multi-instance); MySQL/MariaDB (no advantage); MongoDB (ledger integrity, joins, replica-set needed); CockroachDB (overkill); DynamoDB/Firestore (lock-in, not self-hostable) |
| Hosted Postgres (free) | **Neon Free** recommended (1 GB/project, 100 projects, Postgres 19, never paused, scale-to-zero; 100 CU-hours/project/month) | Supabase Free Postgres (500 MB, pauses after 1 week idle, new cloud projects still on Postgres 17); always-on VPS (cost, ops) |
| Money model | **One currency per group [Owner]**: the group picks an ISO 4217 currency; every expense and settlement is in it; no rates, no conversion | Per-expense currency ledgers (more complexity, rates provider); convert-at-date (bakes in a rate nobody transacted at) |
| Push / email | **FCM** everywhere (free, official; iOS via APNs key) behind a `PushSender` interface; auth email via **Supabase SMTP** (Resend free tier for the hosted project) | ntfy (iOS still needs APNs; separate app); own mail server (deliverability burden); mail code in our server (unnecessary) |
| Go HTTP layer | **`net/http` (Go 1.27 ServeMux patterns) + `oapi-codegen` strict server** + a short hand-written middleware chain | chi (small, but ServeMux patterns cover routing now); Gin/Echo (own context/binding layer, less stdlib-native); Fiber (fasthttp-based, not `net/http`-compatible); gRPC (heavier clients; REST + OpenAPI better for mobile and self-hosters) |
| Go data access | **`pgx/v5` + `sqlc`**: hand-written SQL, compile-time-checked params/results, explicit transactions; no ORM | GORM (reflection/hooks/soft-delete conventions hide ledger SQL); ent (schema DSL + heavy codegen); sqlx (manual scanning, weaker types); Bun / go-jet (query builders; same objection) |
| Observability | **OpenTelemetry, no-op by default**: in-process Prometheus `/metrics` + `slog` always on; OTLP export only when `TEILO_OTEL_OTLP_ENDPOINT` is set; SigNoz documented as the optional self-hosted/Cloud backend | Always-on hosted APM (fails self-hosters, costs money); proprietary SDKs (lock-in); auto-instrumentation defaults (leak URLs/tokens) |

## 5. Product scope

### 5.1 Features

**Accounts and identity**
- Welcome → Sign in / Sign up with email + password, Continue with Google, Continue with Apple.
  A quiet "Server" entry lets self-hosters point the app at another server.
- Email verification when the Supabase project requires it ("Check your email" screen, deep link back into
  the app); password reset by email link → reset screen.
- First authenticated request creates the profile: display name from identity claims (fallback: email local
  part), deterministic avatar colour, locale from the device.
- One signed-in account per device. Sign out (Settings or server change) first tries to drain the outbox;
  if changes remain unsynced a sheet shows the count and offers Sync now / Sign out and discard N changes /
  Cancel. Signed-out state unregisters this device (best effort) and wipes the local database, outbox
  included (§6.5). Changing the server address always signs out and wipes first **[Call]**.
- Delete account in-app (irreversible): in one transaction the server anonymises the profile to "Deleted
  user", clears the email, removes devices and preferences, keeps historical expenses and memberships so
  other members' ledgers stay correct, and writes an `account_deletion_jobs` row; the worker deletes the
  Supabase identity through the Admin API with retries **[Call]** (§6.3).

**Groups**
- Create: name, currency (searchable ISO list; defaults to the last currency used, first run USD
  **[Call]**), icon + colour from a curated set, `simplify debts` on by default. Creator is `owner`.
- Invite by link: a member creates a link (default expiry 7 days, multi-use, max uses 10, revocable). The
  link opens the app (App Link / Universal Link) or a small fallback page; the invitee signs in, sees the
  group name and inviter, and joins. Every active member may create invites **[Call]**.
- Add a known person directly: pick someone you already share a group with — no directory search, no email
  lookup **[Call]**.
- Group detail **[Owner, 2026-12-19 review 3]**: header with the group's icon/colour, name, members and
  your balance in the group currency; three sections — **Expenses** (by day, search by description, each
  row showing your effect `+€30.00` / `−€15.00`), **Balances** (net per member, spent by you, total spent,
  Settle up button) and **Payments** (recorded settlements, newest first). An add-expense button floats
  over the group (the only place an expense is created); a Stats button opens group stats; a menu opens
  group settings. A new group with only its creator shows an invite empty state.
- Group stats (replaces global Insights): total spent, your share, spend by category and paid-by-member,
  all in the group currency, computed locally.
- Group settings: name, icon, colour, currency (changeable only while the group has no expense or
  settlement rows at all, soft-deleted ones included; otherwise `group_currency_locked`), `simplify debts`
  toggle, members, invite links (create/revoke), mute notifications, leave group, delete group.
- Roles **[Call]**: `owner` may edit settings, invite, remove a zero-balance member and delete a group that
  has no expenses/settlements. Any active member may also edit settings, invite, add expenses/settlements
  and comments. A member may leave (or be removed) only when their pairwise balance with every other member
  is zero. Membership rows are never hard-deleted (left_at set) so history stays intact.
- Leaving or being removed **[Call]**: the group leaves the Groups home, Friends balances and Activity and moves to a
  read-only "Left groups" list in Settings, keeping the history already on the device; the server sends no
  further changes for that group (§6.5).
- Limits **[Call]**: 64 members per group; names 1–80 chars.

**Expenses**
- Fields: description (1–200 chars), amount in the group currency, category, date, optional notes (≤ 2000
  chars), payers (one or more active members with amounts summing to the total; default: you paid all),
  split mode and participants.
- Split modes:
  - **Equally** among selected members.
  - **Exact amounts** per person (non-negative minor units summing to the total).
  - **Percentages** with two decimals (basis points 0–10000, summing to 10000).
  - **Shares** (integers 0–1,000,000, proportional; this is the native representation of 2:1:1 splits).
- Live per-person preview while editing; amounts are always computed in integer minor units with the
  largest-remainder method (§6.6) so the sum is exact. Validation is inline.
- Any active member can be payer or participant (zero-amount split shares allowed; payers > 0).
- Any active member may edit or delete any expense **[Call]**; the activity feed records who did what.
  Editing sends the full new state with the base version; delete is soft.
- Expense detail: amount hero, paid-by and split breakdown, category, date, notes, comments, change history,
  pending-sync indicator when local changes have not been acknowledged.
- Categories (fixed; icons and colours in the design source) **[Call]**: general, food & drink, groceries,
  transport, lodging, entertainment, shopping, utilities, health, travel, fees, other.
- Limits **[Call]**: amount 1 … 999,999,999,999 minor units.

**Settle up**
- Only from a group: Balances → **Settle up** opens a settle screen showing the payment plan with a
  Simplified ↔ Direct toggle (e.g. "2 payments · saves 1"), the plan as from→to payment lanes, and a
  "who stands where" card per member (gets back / pays, with the individual payments). Tap one payment to
  record it alone, or **Record all N payments** to record the whole plan at once (one settlement row per
  payment). "Record a payment" with from, to, amount, date, optional note (≤ 200 chars) stays available for
  partial or custom payments. Changing the toggle here also sets the group's `simplify debts` flag.
- Creates a settlement row in the group currency; reduces pairwise edges; appears in activity and triggers
  notifications. Editable and deletable like expenses with version checks.

**Friends**
- Everyone you share at least one active group with **[Call]**. Shows your pairwise balance with each
  person per currency (pairwise edges across all shared groups) and shared groups — one balance chip per
  currency, never combined (e.g. `+€32.00` and `−¥3,050` side by side); search by name. Tap a person for
  detail and the shared groups; adding an expense or settling up always happens by opening one of those
  groups.

**Activity**
- Events with actor and payload: group created, member joined, member left, expense added, expense updated,
  expense deleted, settlement recorded, comment added, group settings changed (only when `simplify debts`
  or currency changes; name/icon/colour edits sync without an event) **[Call]**.
- Global feed tab, per-group filter, and per-expense history. Server keeps all events; bootstrap seeds the
  latest 500 globally and the `change_log` stream appends every later event **[Call]**. Older history is
  fetched on demand (`GET /v1/activity`, §6.3) and cached locally, so an old expense still shows its full
  timeline.

**Groups (home tab) [Owner, revised 2026-12-19 review 3]**
- Date, "Groups" title, sync/offline status pill, and a **New group** button (name, currency, colour,
  simplify debts).
- Currency-free counts: groups that owe you, groups you owe, groups all square. No money totals across
  groups — each group has its own currency and nothing is converted or added up across currencies.
- **Open** groups list, latest activity first: icon/colour tile, name, last activity line ("Bob paid €18.90
  for Tram 28 tickets"), currency · member count · date, and your balance in the group currency with
  "Owed to you" / "You owe". A group is open while your balance is non-zero or it has no expenses yet.
- **Settled** groups list below (balance zero, history kept), so finished trips stay reachable without
  crowding the open ones.
- Spending insights are per group (Group stats, above); there is no global Insights tab.

**Notifications**
- Push types and recipients (all group members except the actor, respecting group mute and per-type
  preferences): `expense_added`, `expense_updated`, `expense_deleted`, `settlement_recorded`,
  `comment_added`, `member_joined`. No push for settings changes; activity only.
- Settings: a toggle per push type (all six on by default **[Call]**) and the list of muted groups. Group
  mute is a per-member flag (`group_members.muted`).
- Foreground: in-app banner + list refresh; no system notification. Background/terminated: system
  notification; tap opens the expense/group after syncing.
- Device registration: keyed by an app-generated installation id, token refreshed on change, removed on
  sign-out. Permission is requested at a deliberate moment in onboarding (design source), never at cold
  start.

**Account (tab; settings)**
- Profile card (avatar, name, email), then rows: Profile (display name, avatar colour; email read-only), notifications, sync status (last synced, pending
  count, Sync now), server address (change ⇒ confirm, sign out, wipe), About (version, licences for Flutter,
  fonts, icons and packages, source/issue links), account (sign out, delete account).

### 5.2 Screen inventory (layouts, states and motion live in the UI spec and mock-up)

Boot/splash · Welcome · Sign in · Sign up · Check email · Forgot password · Reset password · Server address ·
Groups tab (home) · New group sheet · Group detail (Expenses · Balances · Payments) · Group stats · Add expense
· Edit expense · Expense detail · Settle up (plan + who stands where) · Record a payment sheet · Friends tab ·
Friend detail · Activity tab · Account tab · Profile edit · Notification settings · Left groups ·
Group settings · Members & invites · Join group preview · Share/invite sheet · Sync status sheet · plus
loading, empty, offline and error states for every list/detail screen.

### 5.3 Offline behaviour (user-visible)

- Every write (create/edit/delete expense, settlement, comment, group changes) lands locally at once and
  shows a subtle pending marker; pending markers clear when the server acknowledges.
- Offline pill says "Offline — changes are saved on this device". When connectivity returns, sync runs
  automatically.
- If the server rejects an edit (version conflict, validation rejection, or membership no longer valid),
  the local version is replaced by the server version and a non-blocking notice explains who changed it and
  that the edit was not applied (§6.5). The rejected text is discarded, not kept — the notice is the only
  trace (owner decision, 2026-12-19).

## 6. Architecture

### 6.1 Repository layout

```
teilo/
├── AGENTS.md  CLAUDE.md  GEMINI.md  README.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md  LICENSE
├── .github/            workflows, dependabot.yml, CODEOWNERS, PULL_REQUEST_TEMPLATE.md, ISSUE_TEMPLATE/, rulesets/
├── api/
│   ├── openapi.yaml    the contract (OpenAPI 3.1)
│   └── fixtures/       currencies.json, ledger split vectors (shared by Dart and Go tests)
├── app/                Flutter app (package `teilo`; lib/ design/ core/ features/; test/; integration_test/; android/; ios/; assets/)
├── server/             Go module (cmd/teilo/, internal/…, migrations/, sql/ (sqlc), sqlc.yaml, Dockerfile)
├── deploy/             docker-compose.yml (api + postgres:19 + migrate), .env.example
├── docs/               knowledge base (see below)
├── tools/              scripts: currency fixture generator, licence check, commit lint
├── Makefile            dev tasks: server-dev, app-run, test-server, test-app, lint, e2e
└── .editorconfig  .gitattributes  .gitignore
```

Docs knowledge base, mirroring koma: `docs/README.md` (start here) → requirements → design doc → ADR index
→ architecture overview (data model, sync protocol, API) → design source (`docs/design/README.md`,
`ui-spec.md`, `theme-tokens.md`, `mockup/index.html`, `screens/`) → testing (strategy, performance) →
observability (OTel, SigNoz profile, PII rules) → privacy, accessibility, i18n → release/self-hosting →
`progress.md`, `roadmap.md`, `glossary.md`, `verify-register.md`. Specs and plans live in
`docs/superpowers/specs/` and `docs/superpowers/plans/`.
Go module path is the repository URL + `/server` (placeholder `github.com/OWNER/teilo/server` until the
remote exists **[Verify]**).

### 6.2 Mobile app architecture (Flutter)

- **Layers.** `design/` (tokens, components, motion) · `core/` (database, API client, sync engine, auth
  gateway, push, money, ids, connectivity) · `features/<name>/` with screens and widgets (presentation),
  pure-Dart domain logic where a feature has rules, and data access through repositories.
- **State.** Riverpod 3.5 (`flutter_riverpod`, `riverpod_annotation`, `riverpod_generator`, `riverpod_lint`).
  Screens watch Drift queries through providers and rebuild only on selected values. Commands go through
  repositories: one Drift transaction writes the entity change plus the outbox row, then kicks the sync
  controller. No business state lives in widgets.
- **Navigation.** go_router 18 with `StatefulShellRoute.indexedStack` for the four bottom tabs (Groups,
  Friends, Activity, Account); group → expense / settle up / stats are pushed routes inside the Groups
  branch (Activity rows deep-link into them); add expense and new group are modal sheets; detail routes with
  motion tokens; `app_links` for invite links and Supabase auth deep links. Deep link map documented in the
  UI spec.
- **Local database.** Drift 2.36 through `drift_flutter` 0.3.1 (sqlite3 3.x with native-asset bundling,
  background isolate by default **[Verify]**). Committed schema snapshots + migration tests with `drift_dev`.
  Tables: every synced entity (with `server_version`, `updated_at`, `deleted`), `outbox`, `local_meta`
  (cursor, server url, installation id, last sync), `cached_config`.
- **Sync client.** `SyncController`: triggers are post-mutation, connectivity regained
  (`connectivity_plus`), app resume, FCM data message, SSE cursor event (when available), a 30 s foreground
  fallback **only while the SSE stream is not connected**, and manual. With SSE connected an open app does
  no recurring database queries, so an idle instance can scale to zero (§6.3). It runs push-then-pull in a
  single flight, exposes
  `idle | syncing | offline | retrying(reason)` plus pending count, and applies every pull batch in one
  Drift transaction. Details in §6.5.
- **Identity.** `AuthGateway` interface: `SupabaseAuthGateway` (supabase_flutter 2.18.5; session persisted
  through a `flutter_secure_storage` 11.2 adapter **[Verify]**) and `FakeAuthGateway` for tests. Boot order:
  read saved server URL (or the built-in default) → `GET /v1/config` (cached last answer) →
  initialise Supabase with `auth.url` + `auth.publishable_key` → restore session → sign in or enter the app.
  Email + password, Google (`google_sign_in` 7.2.0 → ID token → `signInWithIdToken`) and Apple
  (`sign_in_with_apple` 8.2.0 → identity token + nonce → `signInWithIdToken`) **[Verify]**. API calls carry
  the Supabase access token; a 401 triggers one refresh attempt, a second 401 signs the user out.
- **API client.** Dio 5.11.1 with interceptors (bearer token, `Idempotency-Key` per mutation, debug-only
  logging that redacts headers/bodies). Hand-written typed methods per resource over freezed +
  json_serializable DTOs (no generated Dart client **[Call]**). Failures map to a sealed `ApiFailure`
  (network/offline, timeout, conflict, validation, auth, not-found, server).
- **Money.** `Money` value type (int minor units + `Currency`); `Currency` from the fixture; formatter and
  parser built on `intl` 0.20.3 using the currency's exponent (0, 2, 3 or 4 decimals), locale grouping and
  symbol; input accepts the locale's decimal separator. No floating point anywhere in the money path.
- **Ledger (pure Dart).** `SplitAllocator`, `BalanceCalculator`, `DebtSimplifier`, `GroupLedger` view
  models (§6.6). The split allocator is also implemented in Go for server validation; both run the same
  `api/fixtures/ledger` vectors. Balance and simplify logic are client-side only and covered by property
  tests plus vectors (conservation, determinism, ≤ n−1 transfers).
- **Push.** `firebase_core` 5.3.0 + `firebase_messaging` 17.2.0. Token registered after sign-in and on
  refresh (`PUT /v1/devices/{installationId}`). Foreground messages (`FirebaseMessaging.onMessage`) show
  the in-app banner and call sync — iOS foreground presentation options are set to none so no system
  banner appears over the app; background/terminated notifications are displayed by the OS from the FCM
  notification payload (no `flutter_local_notifications` needed). Taps (`onMessageOpenedApp` /
  `getInitialMessage`) deep-link into the app after sync. **[Verify iOS foreground options at
  implementation.]**
- **Localisation.** `flutter_localizations` + `gen_l10n` ARB files, `en` first; all user-facing strings;
  ICU plurals for "X owes you"/"you owe"; server push text keyed by type and translated from the recipient's
  `locale`. RTL-safe widgets.
- **Accessibility and motion.** Semantics on every interactive element and every money figure; WCAG AA
  contrast on the dark palette; text scaling to 200% tested; 48 dp targets; reduced-motion (platform
  `disableAnimations`) zeroes motion tokens. Design source owns the details.
- **Charts.** Group stats charts are drawn with `CustomPainter` from design tokens (no chart package
  **[Call]**, revisit if cost exceeds value).

### 6.3 Server architecture (Go)

- **Binary.** `teilo` with subcommands `serve` (API + worker + SSE hub), `migrate up|down|status|create`,
  `version`. Graceful shutdown on SIGINT/SIGTERM; readiness flips before draining.
- **HTTP.** Standard-library `net/http` routing (Go 1.27 ServeMux patterns) with handlers generated as an
  `oapi-codegen` strict server from `api/openapi.yaml`. Request validation via `kin-openapi` middleware.
  The spec is served at `/api/openapi.yaml` with a static docs page at `/docs` **[Verify]**. JSON UTF-8
  only; timestamps RFC 3339 UTC; ids UUIDv7 strings; amounts integer minor units.
- **No web framework, no ORM [Call].** Routing is standard-library `net/http`; the contract is enforced by
  generated handlers + `kin-openapi` validation; cross-cutting concerns are the short middleware chain
  below; DI is explicit constructors wired in `cmd/teilo` (no container library); the three CLI subcommands
  use the standard `flag` package (no cobra). Database access is `pgx/v5` (driver + pool) with
  `sqlc`-generated functions over hand-written SQL in `server/sql/`, called inside explicit `pgx.Tx`
  transactions (`q.WithTx(tx)`). The hard parts are ledger-safe SQL — `UPDATE … WHERE version = $n
  RETURNING`, `FOR UPDATE SKIP LOCKED` outbox claims, change-log joins/coalescing, `INSERT … ON CONFLICT`
  idempotency — where an ORM's hidden queries, hooks and soft-delete magic get in the way; generated code
  gives compile-time type safety without runtime reflection. Raw pgx is used directly where sqlc is too
  rigid. `sqlc` is a build tool (generated code is committed and drift-checked in CI, never linked as a
  runtime dependency).
- **Errors.** RFC 9457 `application/problem+json` with stable `code` values (`conflict_version`,
  `group_currency_locked`, `group_not_empty`, `allocation_mismatch`, `not_member`, `invite_expired`,
  `invite_exhausted`, `balance_not_zero`, `idempotency_key_reused`, `cursor_expired`, `rate_limited`, …).
  Resources the caller cannot see return 404.
- **Middleware order.** recover → request id → access log → body limit (1 MiB) → rate limit → auth (public
  routes exempt) → idempotency (mutations) → handler.
- **Packages.**
  - `cmd/teilo`
  - `internal/config` — `TEILO_*` env parsing and validation (`caarlos0/env`), fail fast at startup
  - `internal/httpapi` — generated glue, middleware, problem writer, routes
  - `internal/auth` — JWKS-cached JWT verification (`lestrrat-go/jwx/v3`), principal, Supabase Admin client
    for identity deletion
  - `internal/accounts` — profiles, settings, devices
  - `internal/groups` — groups, memberships, invites, association files
  - `internal/expenses`, `internal/settlements`, `internal/comments`, `internal/activity`
  - `internal/sync` — change log writers, bootstrap, pull, snapshot, SSE hub + Postgres listener
  - `internal/money` — currency fixture, minor-unit rules, canonical split allocator
  - `internal/notifications` — outbox worker, FCM sender behind a `PushSender` interface, message
    templates, preference filtering
  - `internal/ratelimit` — in-memory token buckets
  - `internal/obs` — slog setup, OpenTelemetry providers (no-op unless configured), `obs.Attr` PII
    allowlist, OTLP exporter wiring, route-template naming
  - `internal/store` — sqlc-generated queries over `pgxpool`
  - `internal/idgen` — UUIDv7
  - `migrations/` — goose SQL embedded in the binary
- **Write path.** Handlers are thin; domain services open one SQL transaction (pgx) that writes the entity,
  bumps `version`, appends `activity` and `change_log` rows and inserts a `notification_outbox` row, then
  calls `pg_notify('teilo_changes', …)` inside the transaction (delivered on commit).
- **Idempotency.** Every mutation carries `Idempotency-Key`; the key is scoped to `(user_id, key)` and bound
  to the request's method + route template (reuse on another route → 422 `idempotency_key_reused`). The key
  row is inserted in the same transaction as the mutation, so a concurrent identical retry blocks on the
  unique index until the first commits. Only committed 2xx outcomes are stored (status + body, 24 h) and
  replayed verbatim; failed transactions roll back and store nothing, so a 409/422 is never cached and the
  client's next attempt with a fresh key executes normally.
- **Identity flow.** `Authorization: Bearer <Supabase access token>`. The verifier caches signing keys from
  the JWKS URL, refreshes on an unknown `kid`, checks signature, `iss`, `aud`, `exp`, and rejects
  `role=anon` **[Verify claims]**. `ensureProfile` inserts the profile on first sight from token claims.
  Admin call: `DELETE` the Supabase user on account deletion (secret key, server-side only).
- **Public config.** `GET /v1/config` → `{api_version, auth: {provider: "supabase", url, publishable_key},
  limits: {…}}`. URL and publishable key are client-safe **[Ext: publishable key replaces anon key]**; this
  is how a self-hoster points the unmodified app at their own server and Supabase project.
- **Rate limits.** In-memory token bucket per user (and per IP for public routes): default 600/min,
  mutations 120/min, invite accept 20/min, config 120/min. Approximate across multiple instances by design;
  documented.
- **Background worker (notification-driven, no idle tickers).** Same process; `TEILO_WORKER_ENABLED=false`
  disables. A dedicated LISTEN session on `teilo_jobs` wakes it when a write commits (`pg_notify` inside
  the transaction). It then claims notification-outbox rows and due `account_deletion_jobs` (Supabase
  Admin API delete, backoff via `available_at`; 404 counts as done) with `FOR UPDATE SKIP LOCKED` and
  drains until empty. There are **no periodic DB queries while idle**: idempotency-key cleanup (hourly),
  change-log pruning (daily; retention 90 days default), expired-invite cleanup (daily) and due deletion
  retries are swept opportunistically on the first request/notification after their interval has elapsed
  (when a request has already woken the DB), never by a timer that would keep the database awake. Because
  the profile is anonymised in the delete request's own transaction, a delayed Supabase identity delete is
  harmless. Neon Free scales compute to zero after 5 min idle and drops LISTEN sessions; a notification
  cannot wake a suspended compute, so the listener **re-arms lazily when the next request wakes the DB**
  (never in a background reconnect loop — each reconnect attempt would itself wake the compute). When the
  process handles the waking request, it also kicks its own SSE hub and worker in-process after commit;
  `pg_notify` covers other instances. Integration test: no SQL is issued while idle (fake clock).
- **Live updates (SSE).** `GET /v1/sync/watch` is an authenticated stream. One dedicated Postgres listener
  connection per instance receives `teilo_changes` notifications; each notification carries the seq and
  the affected group ids. The hub wakes each connected user who is an active member of any affected group
  at most once per notification batch with `event: cursor\ndata: {"seq": N}`; 25 s heartbeat comments are
  written in-process (no DB); the listener follows the lazy re-arm rule above; clients reconnect with
  backoff and work unchanged without SSE (foreground fallback poll only while disconnected). **[Call: in
  scope for the first release, last phase.]**
- **Observability [Owner 2026-12-19: no-op by default, PII-masked].** Three layers:
  - **Always on, in-process only:** `slog` structured logs (JSON in production, text in dev), Prometheus
    `/metrics`, `/healthz` (liveness) and `/readyz` (DB ping) on the main port. Nothing leaves the process;
    pprof is optional and only bound at `TEILO_ADMIN_ADDR` (unset ⇒ no admin listener).
  - **Vendor-neutral OpenTelemetry, optional:** the OTel Go SDK instruments traces, metrics and logs
    (`otelhttp`, `otelpgx`, `otelslog`), but the tracer/meter/logger providers are **no-ops unless
    `TEILO_OTEL_OTLP_ENDPOINT` is set** — self-hosters run the same binary and it opens no outbound
    observability connection. When set, OTLP/HTTP exports to any OpenTelemetry backend: SigNoz (self-hosted
    or Cloud — OTel-native, core MIT-Expat, `ee/` + `cmd/enterprise/` under a separate licence) or any
    other OTLP receiver (Grafana stack, Collector). An optional `deploy/compose.observability.yml` profile
    starts self-hosted SigNoz for those who want it; the default Compose stack does not include it.
    Exporter failures must never affect requests (bounded queue, drop on full, async export).
  - **What is instrumented:** server spans named by route template (`POST /v1/expenses/{id}` — never the
    raw path, since `/join/{token}` and `/v1/invites/{token}` contain secrets); DB spans with sanitised
    statements (placeholders, no args); W3C trace context propagated in/out; worker job spans; outbound
    FCM/Admin API spans; metrics for RED by route + status, sync pull latency and batch size, change-log
    lag, outbox age/failures, DB pool usage, rate-limit hits, SSE connections.
- **PII rules for telemetry (enforced in code + tests).** Logs, span attributes, metric labels, error
  strings and `problem+json` must never contain emails, display names, tokens/JWTs, invite tokens, push
  tokens, descriptions, notes, comments or amounts; request/response bodies and query strings are never
  recorded. Span attributes go through an allowlisting helper (`obs.Attr`), metric labels are bounded
  enums, routes are templates. A pseudonymous `user_id` is allowed; client IP stays in memory for rate
  limiting and is not logged. Unit tests scan captured log and span data for fixture secrets (email, token,
  description). For defence in depth, the documented OTel Collector configuration for the SigNoz profile
  also deletes/hashes disallowed attributes (`transform` / `redaction` processors) before they reach the
  backend, so SigNoz only ever receives the already-safe stream. `docs/observability.md` documents the
  sink, the Collector filters and the SigNoz dashboards.
- **Config (env, `TEILO_*`).** `ADDR`, `DATABASE_URL`, `PUBLIC_URL`, `AUTH_ISSUER`, `AUTH_JWKS_URL`,
  `AUTH_AUDIENCE`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `FCM_CREDENTIALS_FILE`,
  `WORKER_ENABLED`, `LOG_LEVEL`, `LOG_FORMAT`, `ADMIN_ADDR`, `RATE_LIMIT_*`, `CHANGE_LOG_RETENTION_DAYS`,
  `TRUSTED_PROXY_HEADERS`, `TEILO_OTEL_OTLP_ENDPOINT` (unset ⇒ OpenTelemetry no-op), and the
  association-file values (`ANDROID_PACKAGE_NAME`, `ANDROID_SHA256_CERT_FINGERPRINT`, `IOS_BUNDLE_ID`,
  `IOS_TEAM_ID`).
- **Deployment.** Multi-stage Dockerfile → small non-root image with CA certificates. `deploy/docker-compose.yml`:
  `migrate` (one-shot `teilo migrate up`) → `api` + `postgres:19` (healthcheck, named volume). Supabase Auth
  is external: a hosted Supabase project or self-hosted Supabase (documented). For the **hosted free
  instance** the recommended topology is Neon Free Postgres (`DATABASE_URL`, sslmode=require, autoscaling
  capped at 0.25 CU) + a free Supabase project for Auth; the Go server runs on a small always-on host.
  Supabase Postgres, Neon and Docker are interchangeable for the database; only the auth config pins
  Supabase. `deploy/.env.example` explains every value. Reverse proxy terminates TLS; the server speaks
  plain HTTP internally.

#### API surface (`/v1`)

| Method & path | Auth | Purpose |
|---|---|---|
| `GET /healthz`, `GET /readyz` | – | Liveness, readiness |
| `GET /v1/config` | – | Public client config (auth URL + publishable key, limits) |
| `GET /.well-known/apple-app-site-association`, `/.well-known/assetlinks.json`, `GET /join/{token}` | – | Universal/App Link files and fallback page |
| `GET /v1/me`, `PATCH /v1/me`, `DELETE /v1/me` | ✓ | Profile, preferences; delete account |
| `PUT /v1/devices/{installationId}`, `DELETE /v1/devices/{installationId}` | ✓ | Register / unregister push token |
| `POST /v1/groups`, `PATCH /v1/groups/{id}`, `DELETE /v1/groups/{id}` | ✓ | Create, update settings, delete empty group |
| `POST /v1/groups/{id}/members`, `DELETE /v1/groups/{id}/members/{userId}`, `PATCH /v1/groups/{id}/members/me` | ✓ | Add a known connection; leave / remove zero-balance member; set own mute flag |
| `GET /v1/groups/{id}/invites`, `POST /v1/groups/{id}/invites`, `DELETE /v1/groups/{id}/invites/{inviteId}` | ✓ | List invite metadata (no token), create / revoke invite links |
| `GET /v1/invites/{token}`, `POST /v1/invites/{token}/accept` | ✓ | Preview and accept an invite |
| `POST /v1/expenses`, `PATCH /v1/expenses/{id}`, `DELETE /v1/expenses/{id}?base_version=` | ✓ | Expense create / full update / soft delete |
| `POST /v1/settlements`, `PATCH /v1/settlements/{id}`, `DELETE /v1/settlements/{id}?base_version=` | ✓ | Settlement create / update / delete |
| `POST /v1/expenses/{id}/comments`, `PATCH /v1/comments/{id}`, `DELETE /v1/comments/{id}?base_version=` | ✓ | Comments (author edits/deletes own **[Call]**) |
| `GET /v1/sync?cursor=&limit=`, `GET /v1/sync/bootstrap`, `GET /v1/groups/{id}/snapshot` | ✓ | Pull changes, full bootstrap, one-group snapshot |
| `GET /v1/activity?group_id=&expense_id=&before=&limit=` | ✓ | Paginated older activity history (read-through, cached locally) |
| `GET /v1/sync/watch` | ✓ | SSE cursor wake-ups |

All entity reads happen from the local database; there are no entity GET endpoints (activity history is
the one read-through exception). Every mutation requires `Idempotency-Key: <uuidv7>` and returns the
resulting entity with its `version`. State-replacement mutations (profile, group settings + group delete,
expense, settlement, comment) require `base_version` and answer 409 `conflict_version` on mismatch.
Command mutations (add/remove/leave member, invite accept, mute toggle, device register/unregister) are
not version-gated; they enforce their live invariants (membership, member limit, zero-balance rule) in the
transaction and answer with the matching problem code when violated.

### 6.4 Data model

Authoritative DDL lives in `server/migrations/`. Shared rules: UUIDv7 primary keys (clients generate ids for
user-created entities); every synced entity carries `version int` (starts at 1, increments server-side on
every accepted change), `created_at`, `updated_at`; soft deletes via `deleted_at` on mutable entities so
tombstones can be synced.

- `profiles` — `id` (= Supabase `sub`), `email`, `display_name`, `avatar_color smallint`, `locale`,
  `notification_prefs jsonb`, `version`, `created_at`, `updated_at`, `deleted_at` (set when anonymised).
- `devices` — `id` (installation id), `user_id`, `platform (android|ios)`, `push_token` unique,
  `created_at`, `updated_at`.
- `groups` — `id`, `name`, `currency char(3)`, `icon`, `color smallint`, `simplify_debts bool default true`,
  `created_by`, `version`, `created_at`, `updated_at`, `deleted_at`.
- `group_members` — PK(`group_id`,`user_id`), `role (owner|member)`, `muted bool`, `joined_at`,
  `left_at nullable`, `version`, `updated_at`. Rows are never hard-deleted.
- `group_invites` (not synced) — `id`, `group_id`, `token_hash bytea unique`, `created_by`, `expires_at`,
  `max_uses`, `uses`, `revoked_at`, `created_at`.
- `expenses` — `id`, `group_id`, `description`, `amount_minor bigint CHECK > 0`, `currency char(3)`,
  `category`, `expense_date date`, `notes nullable`, `split_mode (equal|exact|percent|shares)`,
  `created_by`, `version`, `created_at`, `updated_at`, `deleted_at`; index (`group_id`,
  `expense_date desc`).
- `expense_payers` — PK(`expense_id`,`user_id`), `amount_minor > 0`.
- `expense_splits` — PK(`expense_id`,`user_id`), `amount_minor >= 0`, `input_value bigint nullable`
  (basis points for percent, units for shares, null otherwise). Replaced together with the expense in one
  transaction.
- `settlements` — `id`, `group_id`, `from_user_id`, `to_user_id` (distinct), `amount_minor > 0`, `currency`,
  `settlement_date date`, `note nullable`, `created_by`, `version`, `created_at`, `updated_at`,
  `deleted_at`.
- `comments` — `id`, `group_id`, `expense_id`, `author_id`, `body` (1–2000 chars, plain text), `version`,
  `created_at`, `updated_at`, `deleted_at`.
- `activity` (immutable) — `id`, `group_id`, `type`, `actor_id`, `expense_id`, `settlement_id`,
  `comment_id`, `payload jsonb`, `created_at`.
- `change_log` — `seq bigint generated always as identity PK`, `group_id`, `entity_type (profile|group|
  group_member|expense|settlement|comment|activity)`, `entity_id`, `op (upsert|delete)`,
  `entity_version`, `actor_id`, `created_at`; indexes (`group_id`,`seq`) and (`seq`). Entity payloads are not
  stored here; the pull query reads current state.
- `sync_meta` — singleton: `pruned_before_seq`, `pruned_at`.
- `idempotency_keys` — PK(`user_id`,`key`), `method`, `path`, `status smallint`, `body jsonb`, `created_at`,
  `expires_at`.
- `account_deletion_jobs` (not synced) — `user_id PK`, `requested_at`, `attempts`, `last_error`,
  `completed_at`; retried by the worker until the Supabase identity is deleted.
- `notification_outbox` — `id bigint identity PK`, `type`, `group_id`, `actor_id`, `payload jsonb`,
  `available_at`, `attempts`, `last_error`, `created_at`, `processed_at`; index (`processed_at`,
  `available_at`).

Profile updates are fanned out into `change_log` rows for each group the user belongs to (so co-members see
name/avatar changes); the hub dedupes the wake-up per user. Every entity change row always carries a
`group_id`. `expense_date` and `settlement_date` are plain calendar dates with no timezone: Group stats group
by the stored date and "this month" is the device's local calendar month. Activity `created_at` and all
other timestamps are UTC. `change_log` pruning removes rows past the retention window and advances
`sync_meta.pruned_before_seq`; activity rows are never pruned.

### 6.5 Sync protocol

- **Cursor.** One integer per user: the highest `change_log.seq` whose changes the device has applied.
- **Pull.** `GET /v1/sync?cursor=N&limit=500` returns `{cursor, has_more, changes: [{seq, type, id,
  group_id, op, version, data?}]}`. A row is visible when the caller is an active member of its group at
  query time, plus — for a caller who has left or been removed — the single `group_member` delete row that
  ended their membership (delivered once, even to a cursor that predates the leave); nothing else from that
  group is delivered afterwards. Rows are coalesced per entity (latest `seq` wins); `data` is the current
  entity JSON, or `{deleted: true, version}` for deletes. `cursor` returned is the new highest applied
  sequence; if `cursor < pruned_before_seq` the server answers 410 `cursor_expired` and the client wipes
  and bootstraps.
- **Unknown group.** If a change references a group missing locally (for example a `group_member` upsert
  naming the caller in a new group), the client fetches `GET /v1/groups/{id}/snapshot` and merges it.
- **Bootstrap.** `GET /v1/sync/bootstrap` runs in a read-only REPEATABLE READ transaction and returns
  `{cursor, me, groups (with memberships), profiles (co-members), expenses (+payers+splits), settlements,
  comments, activity (latest 500)}` at one consistent point in time.
- **Snapshot.** `GET /v1/groups/{id}/snapshot` returns the same shape limited to one group, consistent at
  one point in time; applying it is idempotent.
- **Mutations.** REST per resource (§6.3). Create returns version 1. Update is full replacement: body is the
  new state plus `base_version`. Delete is `DELETE …?base_version=`. Mismatch → 409 `conflict_version`
  carrying only generic conflict metadata (`actor_id`, `current_version`, `current_deleted`) — never the
  entity; the client drops its outbox row and pulls sync/snapshot to apply the current server state. All
  mutations require `Idempotency-Key`; only committed 2xx responses are stored
  and replayed (24 h, §6.3) — rejections are never cached, and a rejected edit retries under a fresh key.
  Accepted mutations bump `version`, write the entity, activity, `change_log` and `notification_outbox` in
  one transaction; command endpoints (API table, §6.3) are the non-versioned exceptions validated by live
  rules.
- **Client outbox.** One row per entity being changed: `entity_type`, `entity_id`, `op`, `payload` (latest
  full state), `base_version`, `op_id`, `local_seq`, `attempts`, `next_attempt_at`, `last_error`.
  Local edits update the payload in place (coalescing) and bump `local_seq`; a delete replaces a pending
  upsert. An op in flight keeps its `op_id` so retries are idempotent. On success, if `local_seq` has not
  advanced, the outbox row is removed and the server entity/version stored; if it has advanced, the newer
  payload is kept with `base_version` set to the server version and a fresh `op_id`.
- **Conflict policy [Call; rejected-text handling Owner 2026-12-19: notice only].** The server wins: on
  409, a validation rejection or a membership rejection the outbox row is dropped, the server
  entity/state is applied, and a non-blocking notice names the actor where known ("Expense changed by Bob;
  your edit was not applied"). The rejected payload is discarded, never stored or shown again; no
  automatic field merge. Deleting something already deleted succeeds.
- **Leaving / removed.** When the caller's own `group_member` delete row arrives, the client marks the group
  `left`: it leaves the Groups home, Friends balances and Activity and appears read-only under Account → Left groups.
  No further rows for that group are pulled or pushed; pending outbox rows for it are rejected and surface
  through the conflict notice; local rows stay until sign-out/wipe.
- **Order.** Push drains sequentially in `local_seq` order, then pull runs; triggers that arrive during a
  run coalesce into one follow-up run.
- **Triggers.** After every local mutation; connectivity regained; app resume; FCM data message `sync`; SSE
  cursor event; 30 s foreground fallback only while SSE is disconnected; manual Sync now.
- **Status.** `idle | syncing | offline | retrying(reason)` and pending count, surfaced by the status pill
  and per-row pending markers.

**Realtime walk-through — Alice adds "Dinner €45" split with Bob and David.** Bob has the group open on the
expense list; David's app is closed.

1. Alice's `POST /v1/expenses` commits: expense, payers, splits, activity, `change_log` row (seq N, group
   G) and `notification_outbox` row in one transaction; `pg_notify('teilo_changes', {seq: N, groups: [G]})`
   fires on commit.
2. The worker sends FCM pushes to every registered device of the other active members (Bob, David),
   applying mute + per-type preferences (§6.7).
3. **Bob (app open):** the instance's Postgres listener wakes the SSE hub (on Neon, a suspended compute
   wakes in a few hundred ms on Alice's request and the listener re-arms lazily); the hub writes
   `event: cursor\ndata: {"seq": N}` to Bob's `/v1/sync/watch` stream (cursor only — no expense data).
   His `SyncController` wakes at once, calls `GET /v1/sync?cursor=N-1`, receives the coalesced expense
   row, applies it to Drift in one transaction; Drift's watched query re-emits and Riverpod rebuilds only
   the expense list and balance cards. The new row slides in with the insert motion and the total tweens
   (§7.1). No spinner, no refetch, no manual refresh — normally 50–300 ms after the commit on a normal
   connection. Bob's FCM message also arrives in the foreground: the client suppresses the system
   notification, shows the in-app banner ("Alice added Dinner · €45") and calls sync (idempotent if SSE
   already did; the cursor prevents duplicates).
4. **David (app closed):** the OS shows the FCM notification (if notifications are allowed and the group
   is not muted). Tapping it launches the app, restores the session, syncs (pull → Drift) and deep-links
   to the group/expense; opening the app normally instead triggers the same pull on resume.
5. **Without SSE** (buffering proxy, dropped connection, older server): Bob still gets the FCM message
   (foreground `onMessage` / background `onMessageOpenedApp` triggers sync), the 30 s foreground
   fallback poll (which runs only while SSE is disconnected), app-resume sync and pull-to-refresh, so the
   list still updates — at worst tens of seconds later. With SSE connected no fallback poll runs. Sync is
   always the thing that updates the UI; push and SSE only wake it up.
6. **If Bob is mid-edit** of that expense when the change lands, his open form is not yanked; his save
   later hits 409 and takes the notice-only conflict path above.

### 6.6 Ledger rules

- **Currency.** Each group chooses one active ISO 4217 currency at creation. Expenses and settlements always
  use it. Currency can change only while the group has no expense or settlement rows at all — soft-deleted
  rows included (`group_currency_locked` otherwise); update goes through the normal group version check.
  Currency metadata (exponent, name, symbol source) comes from `api/fixtures/currencies.json` generated from
  Unicode CLDR at a recorded CLDR version; the same fixture is compiled into Dart and Go and is immutable
  per release (never fetched at runtime). If a CLDR update ever changed an active currency's exponent it
  would ship as a data migration with an ADR; the fixture stays pinned until then. Currency change is
  fanned out via `change_log`.
- **Storage type and examples.** Every money column is `bigint` in PostgreSQL holding minor units
  (`int64` in Go, 64-bit `int` in Dart) — never `numeric`, `double precision` or a float in any layer.
  The currency's ISO 4217 exponent (from the pinned fixture) only decides how the integer is shown and
  parsed: USD $12.34 → `1234` · EUR €10.00 → `1000` (exponent 2) · JPY ¥500 → `500` (exponent 0) ·
  KWD 12.345 → `12345` · BHD 5.250 → `5250` (exponent 3) · CLF 0.0001 → `1` (exponent 4). €10.00 split
  equally three ways → `334` + `333` + `333` (tie-break by ascending user id). Parsing reads the decimal
  string into minor units (rejecting more decimals than the currency allows: JPY `500` only, KWD up to 3);
  formatting inserts the decimal separator into the integer's decimal string and applies locale grouping —
  the value never becomes a float. JSON/OpenAPI carry `amount_minor` as `integer` `int64`; columns are
  `amount_minor bigint CHECK (amount_minor > 0)` (payers, settlements), `CHECK (>= 0)` (splits), and
  `input_value bigint NULL` for basis points/shares (never money).
- **Split allocation (largest remainder).** Given total `T` (minor units) and non-negative integer weights
  `w_i` (not all zero), `base_i = floor(T * w_i / W)` with `W = Σ w_i`; let `r = T − Σ base_i`; give `+1`
  to the `r` members with the largest remainders `T * w_i mod W`, ties broken by ascending user id. Equal
  splits use `w_i = 1` with `input_value` null; percentages use basis points (0–10000, sum 10000) stored in
  `input_value`; shares use the share counts (0–1,000,000) stored in `input_value`. Exact splits carry no
  `input_value`: each participant's `amount_minor` is the intent itself (must sum to `T`). Participants are
  identified by user id; amounts are always stored as the canonical `amount_minor` per participant.
- **Validation (server, per transaction).** Every payer and participant is an active member of the group;
  payer amounts positive and summing to the total; split amounts non-negative and summing to the total;
  percentage basis points sum to 10000; share units within 0–1,000,000 with a positive sum; for equal,
  percent and shares the server recomputes the canonical allocation from the inputs and rejects a
  mismatch (`allocation_mismatch`); for exact splits the declared amounts are the intent and are validated
  directly (non-negative, sum to `T`). Settlement: from ≠ to, both active members, positive amount, group
  currency.
- **Balances (client, pure).** Per expense, each split member `s` owes `o_s` and each payer `p` paid `a_p`
  (both sum to `T`). Allocate integer pairwise edges `edge(s → p)` with one fixed nested loop: for each
  split member `s` in ascending user id, for each payer `p` in ascending user id, move
  `min(remaining_o[s], remaining_a[p])` from `s` to `p`. Every edge is an integer, row sums equal `o_s`
  and column sums equal `a_p` exactly (with one payer this is simply `edge(s → p) = o_s`). A settlement
  `from → to` subtracts its amount from `edge(from → to)` (a negative edge means the direction is
  reversed). `net(m) = Σ inflows − Σ outflows`; `Σ net = 0` always. Balances are never stored or sent by
  the server: every device runs this same deterministic pure function over the same server-validated rows,
  and shared fixture vectors (including multi-payer tie cases) plus property tests (conservation,
  determinism, permutation invariance) pin the behaviour.
- **Simplify debts (per group flag, default on).** Greedy matching on net positions: repeatedly match the
  largest debtor with the largest creditor (ties → smallest user id) for `min(debt, credit)`; at most
  `n − 1` transfers; deterministic. With simplification on, the group shows these as "suggested settle-ups";
  with it off, the group shows pairwise edges after netting opposite directions. Either way the underlying
  ledger is the pairwise one: friend balances and history always use pairwise edges. Tapping a suggestion
  opens a prefilled settlement that records the actual payment.
- **Leave / remove rule [Call].** Allowed only when the member's pairwise balance with every other member is
  zero in the group (`balance_not_zero` otherwise; checked with the same pairwise edges, so it agrees with
  what the client shows), and a group cannot be deleted while it has expense or settlement rows at all,
  soft-deleted included (`group_not_empty`). Direct group deletion is owner-only.

### 6.7 Notifications

- Outbox rows are per logical event; the worker resolves recipients at send time: active members of the
  group except the actor, excluding members whose group is muted and members whose preference for that type
  is off. Types: `expense_added`, `expense_updated`, `expense_deleted`, `settlement_recorded`,
  `comment_added`, `member_joined`.
- FCM via `firebase-admin-go` HTTP v1; `PushSender` interface so a different sender can be added later.
  Message: `notification {title, body}` + `data {type, group_id, actor_id, expense_id?, settlement_id?, comment_id?, seq?}`
  (`actor_id` is the acting user, or the joined user for `member_joined`); Android channel `teilo_default`,
  high priority; APNs sound default, `thread-id` = group id. Title and body are built from templates keyed by
  type using the actor's display name, amounts and the recipient's `locale` (English only at launch).
- Delivery: transient failures retry with exponential backoff (max 5 attempts); `UNREGISTERED`/invalid token
  deletes the device row; `processed_at` marks success; `last_error` keeps the reason.
- Client behaviour as in §5.1. If push is disabled on a server (no FCM credentials), the app simply receives
  nothing and stays in sync through the other triggers.

### 6.8 Stack and dependencies (latest versions verified 2026-12-19 [Ext])

**Mobile — Flutter 3.50.3 / Dart 3.14.3**

| Package | Version | Role |
|---|---|---|
| `flutter_riverpod` / `riverpod_annotation` | 3.5.0 / 4.0.8 | State management and codegen annotations |
| `go_router` | 18.2.1 | Navigation, shell routes, deep links |
| `supabase_flutter` / `flutter_secure_storage` | 2.18.5 / 11.2.0 | Supabase Auth client; secure session storage |
| `google_sign_in` / `sign_in_with_apple` | 7.2.0 / 8.2.0 | Native Google and Apple ID-token sign-in |
| `drift` / `drift_flutter` | 2.36.0 / 0.3.1 | Local SQLite database (sqlite3 3.9.3 via native assets) |
| `dio` | 5.11.1 | HTTP client |
| `freezed_annotation` / `json_annotation` | 3.1.0 / 4.12.0 | Immutable models and JSON |
| `firebase_core` / `firebase_messaging` | 5.3.0 / 17.2.0 | FCM push |
| `connectivity_plus` | 7.3.2 | Network reachability |
| `app_links` | 7.2.2 | Invite links and auth deep links |
| `share_plus` | 13.3.1 | Sharing invite links |
| `package_info_plus` / `url_launcher` | 10.2.2 / 6.3.3 | Version in About; external links |
| `intl` / `flutter_localizations` | 0.20.3 / SDK | Formatting and localisation |
| `uuid` | 4.7.0 | UUIDv7 generation |
| `lucide_icons_flutter` | 4.0.5 | Icon set (ISC) |
| `animations` | 3.0.0 | Material motion helpers where tokens align |

Dev: `build_runner` 2.17.2, `drift_dev` 2.36.0, `riverpod_generator` 4.0.10, `riverpod_lint` 3.2.0,
`custom_lint` 0.8.1, `freezed` 4.0.3, `json_serializable` 6.15.2, `very_good_analysis` 11.1.0, `mocktail`
1.0.5, `alchemist` 0.15.0 (golden tests), `patrol` 4.12.0 (integration tests), `flutter_native_splash`
2.4.8, `flutter_launcher_icons` 0.14.4, `test` 1.34.0. Fonts are bundled assets (OFL, chosen in the design
source); no `google_fonts` at runtime.

**Server — Go 1.27.5**

| Module | Version | Role |
|---|---|---|
| `github.com/jackc/pgx/v5` | v5.13.0 | PostgreSQL driver and pool |
| `github.com/pressly/goose/v3` | v3.30.2 | Embedded migrations |
| `github.com/lestrrat-go/jwx/v3` | v3.5.1 | JWKS cache + JWT verification |
| `github.com/oapi-codegen/runtime` + `kin-openapi` | v1.10.0 + v0.154.0 | OpenAPI runtime and request validation |
| `github.com/google/uuid` | v1.6.0 | UUIDv7 |
| `github.com/caarlos0/env/v11` | v11.4.2 | Env configuration |
| `github.com/prometheus/client_golang` | v1.25.0 | Prometheus `/metrics` (in-process admin listener) |
| `firebase.google.com/go/v4` | v4.23.0 | FCM HTTP v1 |
| `golang.org/x/time` | v0.16.0 | Rate limiting |
| `go.opentelemetry.io/otel` + `/sdk` | v1.48.0 | OpenTelemetry API/SDK (no-op unless OTLP endpoint set) |
| `go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracehttp`, `…/otlpmetric/otlpmetrichttp`, `…/otlplog/otlploghttp` | v1.48.0, v1.48.0, v0.24.0 | OTLP/HTTP exporters (traces, metrics, logs) |
| `go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp` | v0.73.0 | HTTP server/client spans |
| `go.opentelemetry.io/contrib/bridges/otelslog` | v0.21.1 | slog → OTel log bridge |
| `github.com/exaring/otelpgx` | v0.14.0 | pgx query spans (sanitised statements) |

Tools and test-only: `sqlc` v1.31.1, `oapi-codegen` v2.9.0, `testify` v1.12.1, `testcontainers-go` v0.45.0
(+ `modules/postgres`), `gosec` v2.30.0, `govulncheck` (`golang.org/x/vuln` v1.11.0), `go-licenses` v2.0.1,
`golangci-lint` v2.16.0, `vacuum` v0.43.2 (OpenAPI lint), `goreleaser` v2.20.6 (server releases), `air`
v1.68.0 (optional dev reload). Standard library `net/http` is the router.

**Infrastructure:** PostgreSQL 19.0 (`postgres:19` image **[Verify tag]**), Docker, GitHub Actions,
`actions/checkout`, `setup-go`, `subosito/flutter-action` (versions pinned in workflows).

## 7. UI architecture and the design source

- The visual identity is defined in a **design source** at `docs/design/` (mirroring koma's Marquee
  approach): `README.md` (what is authoritative), `ui-spec.md` (every screen, sheet, state, behaviour,
  motion; the contract), `theme-tokens.md` (colours, surfaces, type ramp, spacing, radii, motion durations
  and curves), `mockup/index.html` (clickable HTML/CSS/JS mock-up of every screen and transition — the
  visual reference) and `screens/` stills. If spec and mock-up disagree, the spec wins and the mock-up is
  fixed in the same change; a new screen or state is added to both before it is built.
- The design direction itself is the owner's decision. After this design is approved, **at least three
  distinct, complete dark directions** are proposed — each with its own name, palette, typefaces, shape
  language, iconography, layout personality, data-viz style and motion character, and each shown as a
  clickable HTML mock-up of the key screens (Home, group, add expense, expense detail, insights) under
  `docs/design/candidates/<name>/`. The owner finalises one (not a blend). The chosen direction is then
  written up as the full design source (`docs/design/ui-spec.md`, `theme-tokens.md`, `mockup/index.html`
  covering every screen, state and transition) and approved before the implementation plan is executed.
- **Chosen direction (owner, 2026-12-19 review 3): Kern Glass, groups-first.** Kern's Swiss bento ledger
  (Graphite `#0B0C0F`, Panel `#121419`, Paper `#F1EEE6`, Signal `#FF6A2B`, Acid `#D8F558` = owed to you,
  Rose `#FF6B84` = you owe; Archivo / Inter Tight / JetBrains Mono, all OFL) with Liquid Glass only on
  chrome, combined with a Splitser-style flow: Groups home → group (Expenses · Balances · Payments) →
  Settle up, per-group stats, Friends with one balance per currency. The reference mock-up is the claude.ai
  design canvas "Teilo — Kern Glass", page *v2 · Groups-first* (iPhone and Android prototypes); it is
  ported into `docs/design/` as the design source.
- **Platform navigation (owner, 2026-12-19 review 2; tabs revised in review 3).** iPhone uses the **iOS 27 Liquid Glass** floating
  tab capsule — lighter dark glass with a defined darker rim and brighter top specular, the selected tab on
  a *darker* glass capsule (iOS 27 dark-mode behaviour), condensing to icons while content scrolls, and
  states for the system transparency slider and Reduce Transparency / Increase Contrast **[Verify against
  the shipping OS at implementation]**. Android uses a **custom Kern bottom bar** (glass bar, Signal pill
  indicator, hides on scroll down; not a Material default). Both expose four tabs — **Groups · Friends ·
  Activity · Account** — with safe-area and home-indicator/gesture-bar rules. There is no add orb in the
  tab bar: add expense is a floating Signal glass button inside a group (circle on iPhone, rounded square
  on Android), and New group is a button on the Groups header. The tab bar shows only on tab roots. The design
  source specifies both platforms' navigation, condensed state and fallbacks. External facts checked
  2026-12-19: iOS 27 keeps Liquid Glass, makes dark glass lighter, moves the selected tab bar item to a
  darker background, adds more defined borders / darker edges / brighter highlights, adds a transparency
  slider and a *prominent* tab role, and minimizes the tab bar on scroll.
- **Loading, transition and interaction bar (owner, 2026-12-19 review 2).** Candidate mock-ups and the
  final design source must demonstrate motion and states, not only static screens: a branded boot→ready
  loading state per direction; a per-direction screen transition (wipe, spring, scan) plus staggered
  content entrance; skeleton/shimmer + figure count-up on data changes (sync, group balance after a
  payment is recorded); an optimistic save flow (busy → success → new row highlighted on return); and
  meaningful micro-UX such as the **Simplify ↔ Direct** settlement-plan toggle that explains the change
  (“2 payments · saves 1”) and recomputes the payment lanes and "who stands where" cards live, and the
  **Record all** flow (drawn check → back to Payments with the new rows highlighted → group moves to
  Settled when it reaches zero).
- **Tokens only.** Colours, lengths and durations exist once in `lib/design/tokens/` (as a `ThemeExtension`
  plus raw Dart constants) and nowhere else; a test/lint enforces no colour or duration literals outside the
  token files.
- **Motion system.** Named durations and curves (quick, standard, emphasized); animated shared-axis route
  transitions, list entrance stagger (once per visit, never replayed on scroll), number tweening on balance
  changes, amount hero transition from list to detail, settle-up confirmation, subtle press feedback.
  Every animation is interruptible, respects reduced motion (tokens become zero), never gates input, and
  stays within the frame budget.
- **Typography.** Bundled OFL display and UI faces plus tabular numerals for all money; defined in the
  design source with licences shown in About.
- **Components.** Built once in `lib/design/components/` (buttons, fields, amount input/keypad, segmented
  control, sheets, cards, avatars, category glyphs, split bar, charts, banners, skeletons, empty states),
  each golden-tested and specified in the UI spec.
- **State coverage.** Every screen defines loading (only before first bootstrap), empty, offline,
  syncing/pending, error and content states in the UI spec.

### 7.1 Motion engineering in Flutter

What "top-tier animation" means concretely, and how it is built without jank:

- **Engine.** One small motion layer in `lib/design/motion/` using Flutter's own primitives —
  `AnimationController`, `Tween`/`TweenSequence`, `SpringSimulation`/`SpringDescription`, `Hero`
  (`flightShuttleBuilder`), `AnimatedSwitcher`, `AnimatedList`/`SliverAnimatedList`, `CustomPainter`,
  `Flow`, `CustomTransitionPage` for `go_router`. The `animations` package supplies Material shared-axis
  and fade-through patterns where they match the tokens. No third-party animation runtime (no Lottie/Rive,
  no JSON motion files).
- **Tokens → motion.** Every animated value comes from the motion tokens (duration + curve or spring):
  press/micro (~90 ms), quick state change (120–160 ms), standard enter (200–260 ms), emphasized
  shared-axis (280–320 ms), exit (faster than enter). Curves are explicit cubic beziers or spring
  descriptions per token — never ad-hoc `Curves.easeInOut` or literal durations in widgets (lint-enforced,
  same rule as colours).
- **Choreography set (the premium feel).**
  - Shared-axis X/Y page transitions between hierarchy levels (groups → group → expense) and fade-through
    between tabs; each page's content leads the transition by ~20 ms.
  - Amount hero: the expense amount interpolates from list row to detail hero via `Hero` +
    `flightShuttleBuilder`, tabular digits keep their width while the figure morphs.
  - Number tweening: balances and totals animate old → new integer (`IntTween`, 240 ms emphasized curve,
    tabular figures); first paint is static (no count-up from zero).
  - Staggered list entrance: 20–30 ms per row, capped at 8 rows, played once per visit only — never
    replayed on scroll or on Drift updates.
  - Live insert/remove: a synced expense slides into the open list in place (`SliverAnimatedList` /
    `AnimatedList`), the total tweens; rows keep keys so untouched rows never re-animate.
  - Swipe-to-delete / settle and sheet drags use spring physics with rubber-band edges and a haptic tick;
    press feedback scales to 0.98 on a spring.
  - Split bar segments tween width as mode/inputs change; settle-up success draws a check via
    `CustomPainter` + `PathMetrics`; Group stats bars reveal within one emphasized duration; the sync
    pill morphs between `idle / syncing / offline / retrying`.
- **Interruption and input.** Controllers are driven from state, never own business state; a new gesture
  or data change retargets the animation from its current value (`controller.value` handover) instead of
  restarting from zero. Animations never gate hit-testing or navigation; controllers are disposed with the
  route.
- **Reactivity without rebuild storms.** Server/optimistic writes land in Drift in one transaction → the
  Drift query stream emits → Riverpod `select` rebuilds only affected widgets; animated widgets tween from
  their old value in `didUpdateWidget`; rows are `RepaintBoundary`s and list items are `const`-friendly.
  A local save paints the row on the next frame; sync only changes data, not layout.
- **Jank guardrails.** Animate transform/opacity via `FadeTransition`/`SlideTransition` (never the
  `Opacity` widget or `saveLayer` per-frame), no `BackdropFilter` behind scrolling content (static
  sheets/overlays only), no blur-heavy shadows while scrolling, no whole-list layout animations —
  transforms + `SliverAnimatedList` only. Impeller is the renderer on both platforms. Frame budget
  targets: build ≤ 8 ms and raster ≤ 8 ms at 60 Hz (≤ 8 ms total headroom at 120 Hz).
- **Reduced motion.** `MediaQuery.disableAnimationsOf(context)` collapses all durations to zero and turns
  page transitions into instant cuts; state and feedback remain (a static success mark instead of a drawn
  check, instant row insertion). Haptics stay.
- **Motion tests.** Golden frames at t=0/0.5/1 for every component with `alchemist` plus
  reduced-motion variants; Patrol `IntegrationTestWidgetsFlutterBinding.traceAction` around the
  expense-add → row-insert and group-open flows to assert `FrameTiming` `buildDuration` / `rasterDuration`
  inside budget on the reference device; a timeline capture recorded in `docs/testing/performance.md`.
  Motion is part of Done: a new interactive surface ships with its motion spec in `ui-spec.md` and its
  golden + frame test.

## 8. Quality and testing

### 8.1 Testing layers

- **Pure Dart domain (unit):** money formatting/parsing, split allocator, balances, simplifier, sync merge
  rules, conflict handling, validators — exhaustive cases plus shared fixture vectors; property tests for
  ledger invariants (conservation, determinism, ≤ n−1 transfers).
- **Go unit:** `internal/money` against the shared split vectors; validators; auth claim checks; handlers
  via `httptest`; notification template and preference filtering; rate limiter; idempotency.
- **Go integration:** real PostgreSQL 19 via testcontainers (or a CI service container) covering
  migrations, transactions, change-log extraction and coalescing, sync pull/bootstrap/snapshot, 409
  conflicts, invite flows, pruning and `cursor_expired`, outbox worker with a fake `PushSender`, SSE hub.
- **Flutter widget and golden tests:** design components and key screens with bundled fonts (`alchemist`),
  reduced-motion variants, text scale variants.
- **Flutter integration (Patrol):** sign-in with `FakeAuthGateway`, create group, add expense in each split
  mode, offline edit → reconnect → sync against a scripted fake API (a test HTTP server in Dart), conflict
  notice, settle up, comment, invite deep link; real local Drift DB. One Patrol smoke flow (sign in → add
  expense → see balance) is required in CI on an Android emulator (KVM-enabled Ubuntu runner, API 35
  x86_64); if it proves flaky it moves to a nightly job by ADR.
- **Contract:** `api/openapi.yaml` is linted (`vacuum`) and is the source for generated Go server code;
  generated code must be current (`git diff --exit-code`). Server tests exercise request/response examples
  from the spec.

### 8.2 Gates (per pull request, enforced by ruleset)

- **Server:** `gofmt`/`go vet`; `golangci-lint`; `go test -race ./...` with coverage gates (line ≥ 90 % on
  `internal/…`, `internal/money` 100 %); integration tests against PostgreSQL 19; `govulncheck ./...`;
  `gosec ./...`; licence allowlist (`go-licenses`); OpenAPI lint; generated-code drift; `go build`.
- **App:** `dart format --set-exit-if-changed`; `flutter analyze --fatal-infos` (very_good_analysis);
  `flutter test --coverage` with gates (pure domain directories 100 % line; `lib/` overall ≥ 85 %); golden
  tests; Android debug + release (unsigned) build; iOS `--no-codesign` build on macOS; dependency licence
  check script; Patrol smoke flow on an Android emulator.
- **Repo:** commit message check (Conventional Commits, subject ≤ 50 chars, ≤ 5 body bullets — same rules as
  koma AGENTS.md §6); docs updated; no personal data (script scans for home paths/emails in added files).
- **Branching:** PR branches into `main`, squash merge, required checks (`gate/server`, `gate/app`,
  `gate/api`); ruleset JSON committed under `.github/rulesets/`; PR template with gate summary; issue
  templates; Dependabot for gomod, pub, actions, docker.
- **Scheduled:** weekly `govulncheck` and dependency freshness report.

### 8.3 Shared fixtures

`api/fixtures/ledger/split-vectors.json` — cases per split mode with totals and expected allocations
(including rounding-heavy and tie cases) consumed by Go and Dart tests. `api/fixtures/currencies.json` —
currency code, name, symbol hint, exponent, generated by `tools/` from Unicode CLDR (licence noted).

### 8.4 Performance budgets

- **App:** reference devices (named in `docs/testing/performance.md`; proposed: Pixel 7a-class Android
  phone at 60 Hz and iPhone 14 Pro-class at 120 Hz ProMotion; emulators only for functional tests) — cold
  start to interactive ≤ 2.0 s on the reference Android device (warm OS), resume ≤ 400 ms; every core
  screen renders from local data on the first frame after navigation; saving an entity commits to the
  local DB within one frame and syncs asynchronously; < 1 % dropped frames while scrolling a synthetic
  5,000-expense group; transitions 180–320 ms per motion tokens; arm64 release download target ≤ 30 MB
  **[Call — confirm after first build]**.
- **Server:** p95 ≤ 100 ms for mutations and ≤ 150 ms for `GET /v1/sync` with 10,000 change rows in a local
  benchmark; every hot query asserted to use its index (`EXPLAIN` test/benchmark); steady memory under a
  scripted load run.
- Measurement methods, scenarios and commands are written into `docs/testing/performance.md` at
  implementation; budgets are checked in CI where deterministic (integration-test timings, query plans) and
  in a manual profile pass otherwise.

### 8.5 Definition of done for a change

Tests written first for behaviour; all gates green with output reported; docs updated (progress, spec, ADR
when a decision changes, verify register); commit messages follow the repo rules; PR checklist filled.

## 9. Privacy, security and licensing

### 9.1 Privacy
- Data collected: email (from Supabase identity), display name, avatar colour, locale, notification
  preferences, device push tokens, and the financial records users enter. No contacts, location, analytics
  or ads. Logs never contain tokens, emails or request bodies. Telemetry export is off by default
  (OpenTelemetry no-op unless the operator sets `TEILO_OTEL_OTLP_ENDPOINT`); when enabled it carries only
  the PII-free allowlisted signals of §6.3. Account deletion anonymises (§5.1). `docs/privacy.md` written
  at implementation.

### 9.2 Security model (highlights)
- Every group-scoped read/write checks active membership in the same transaction; non-members get 404.
- Invite tokens: 256-bit random, only a SHA-256 hash stored; preview (`GET /v1/invites/{token}`) requires
  authentication; expiry and use limits; revocable. The unauthenticated fallback page `GET /join/{token}`
  is static and generic — no group name, inviter or member data — and only links to the app.
- JWTs verified against JWKS with issuer/audience/expiry checks; anon tokens rejected; Supabase secret key
  only on the server.
- Input validation from OpenAPI + domain validators; parameterised SQL only (sqlc); 1 MiB body limit;
  timeouts on server, DB and HTTP clients; graceful shutdown.
- Rate limiting on all routes and tighter buckets on invite acceptance.
- Telemetry privacy: OpenTelemetry no-op by default; allowlisted attributes only; route templates never raw
  paths; tests scan captured logs/spans for fixture secrets (§6.3).
- Dependency hygiene: committed `pubspec.lock` and `go.sum`; pinned toolchains; Dependabot; `govulncheck`;
  `gosec`; CI tokens least-privilege.
- Transport security: TLS terminated by a reverse proxy in deployment; self-hosting docs require HTTPS.
- Not in scope for v1: end-to-end encryption of group data (server can read records to validate), MFA
  setup UI beyond what Supabase hosts, abuse reporting.

### 9.3 Licensing
- Project licence: MIT.
- Shipped dependency allowlist: MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC (and OFL-1.1 for fonts,
  ISC for Lucide icons). Tools-only copyleft (e.g. MPL-2.0) is acceptable only if never linked into a
  distributed binary and recorded in an ADR.
- In-app About screen lists third-party notices (Flutter licence registry + fonts/icons/packages).
- Branding: Teilo's own name, wordmark and icons; no Splitwise names or assets anywhere in the repo or app.

## 10. Roadmap, risks and open items

### 10.1 Phases (sizes indicative; the detailed plan follows design-source approval)
- **Phase 0 — Repository foundation:** docs skeleton, AGENTS.md / CONTRIBUTING / SECURITY / CoC, ADRs for
  this design's decisions, CI gates, toolchain pins, `api/openapi.yaml` v0, `deploy/docker-compose.yml`.
- **Phase 1 — Design source:** Kern Glass, groups-first (chosen 2026-12-19); port the canvas mock-up into
  `ui-spec.md`, `theme-tokens.md` and an interactive HTML mock-up of every screen/state/transition (iPhone
  iOS 27 Liquid Glass four-tab nav + Android Kern bar, in-group add button, loading and success flows),
  adding the screens the canvas does not yet cover (auth, friend detail, group settings, members & invites,
  notification settings, empty/offline/error states), stills; owner approval.
- **Phase 2 — Server core:** migrations and sqlc; auth/JWKS + profiles/devices; groups/invites/members;
  expenses/settlements/comments/activity; ledger validation; sync pull/bootstrap/snapshot; SSE; notification
  outbox + FCM; rate limits, metrics; tests; container + compose.
- **Phase 3 — App foundation:** design tokens, components and goldens; Drift schema; API client; auth
  gateway; sync engine + outbox + conflict handling; ledger domain; router shell; test harnesses.
- **Phase 4 — App features:** auth and onboarding screens; Groups home + new group; group detail
  (Expenses · Balances · Payments) + group stats; expense add/edit/detail with all split modes; Settle up
  (plan, record one / record all); Friends; Activity; Account; invites and deep links; push handling.
- **Phase 5 — Hardening and release:** offline/conflict UX pass; accessibility; performance against budgets;
  Patrol flows; self-hosting guide; release workflow (server binaries, GHCR image); security review; beta.

### 10.2 Risks
| Risk | Mitigation |
|---|---|
| Sync bugs corrupt or diverge local state | Server-authoritative validation, single conflict policy, shared fixtures, property tests, integration tests over real Postgres, idempotent retries |
| Supabase Free Auth project pauses after a week idle / quotas | Active users keep it awake; self-host GoTrue or Supabase Pro as fallbacks; 50k MAU is ample for early use |
| Neon Free compute budget (100 CU-h/mo; at 0.25 CU ≈ 400 active h ≈ 16.7 days 24/7) exhausted mid-month | Notification-driven worker, lazy LISTEN re-arm, no idle tickers, fallback poll only while SSE disconnected, autoscaling capped at 0.25 CU; Supabase Postgres/Docker/Neon Launch as fallbacks; compute resumes next cycle, data safe |
| Apple cost/accounts needed for push and store | $99/year unavoidable for iOS release; development builds work without push; documented |
| iOS background limits (push wakes, silent push is throttled) | Sync on foreground, push tap, pull-to-refresh, 30 s fallback poll while SSE is disconnected; UX never promises background magic |
| FCM setup friction for self-hosters | Push optional (server runs without credentials); step-by-step docs |
| Telemetry leaks PII or adds cost | OTel no-op unless endpoint set; allowlist helper + scans; Collector redaction; SigNoz only an optional profile |
| Animation jank on low-end devices | Token-only motion, transform-only animations, golden + frame-timing tests on named reference devices, reduced motion |
| Framework churn (Flutter/Go/PG latest) | Pinned versions, lockfiles, Dependabot PRs through the gates |
| Scope creep | Explicit non-goals in §2; anything new goes through a spec change |

### 10.3 Open items (needed before store release, not before design)
- Reverse-DNS app id (placeholder `app.teilo`), hosted API domain and default `API_BASE_URL`, repository URL
  / Go module path, final fonts (chosen in the design source).

## 11. Left to the builder
- Exact SQL DDL, index tuning and query review; OpenAPI schemas, examples and the error-code catalogue.
- Flutter file/folder naming and widget decomposition; token encodings; test dataset details.
- Tool version pins in CI workflows; benchmark scripts; message-template wording.
- All visual details come from the design source, not from this document.

## 12. Verified external facts (all checked 2026-12-19)

| Fact | Source |
|---|---|
| Flutter stable 3.50.3 / Dart 3.14.3 (released 2026-12-10); standalone Dart stable 3.14.4 | Flutter releases JSON; dart archive VERSION |
| Go 1.27.5 is the current stable release | go.dev/dl |
| PostgreSQL 19.0 released 2026-11-19; 18.7 current for v18 | postgresql.org/support/versioning |
| Supabase Auth (`supabase/auth`) is MIT-licensed | GitHub LICENSE |
| Supabase Free: 50,000 MAU, unlimited users, 2 active projects, 500 MB DB/project, 5 GB egress, paused after 1 week inactivity; social OAuth + custom SMTP included; Pro from $25/mo (100k MAU, 8 GB disk, 7-day backups, no pausing); self-host via Docker or CLI | supabase.com/pricing (checked 2026-12-19) |
| Supabase signs JWTs with asymmetric keys published via JWKS (new projects) | supabase.com/docs/guides/auth/signing-keys, …/jwts |
| Logto MPL-2.0; Free 50,000 MAU + 50,000 tokens/month; Pro from $24/mo | logto.io/pricing; GitHub LICENSE |
| Zitadel AGPL-3.0; Cloud Free 100 DAU; Pro $100/mo | zitadel.com/pricing; GitHub LICENSE |
| Firebase Cloud Messaging is no-cost on Spark and Blaze plans (Android + iOS) | firebase.google.com/pricing |
| Apple Developer Program $99/year; paid membership required for remote push and App Store | developer.apple.com/programs (fee), Expo explainer (push requirement) |
| Google Play registration $25 one-time | support.google.com/googleplay |
| Resend Free: 3,000 emails/month, 100/day, custom domains, SMTP relay | resend.com/pricing |
| Neon Free: $0 permanent, 100 projects, 1 GB storage/project + 20 GB/account, 5 GB egress/project, 100 CU-hours/project/month, 10 branches, 6 h restore history; scale to zero after 5 min (cannot be disabled on Free; no inactivity pause); Postgres 14–19; exceeding compute/egress suspends compute until next cycle (data kept) | neon.com/pricing (updated 2026-12-14), neon.com/docs/introduction/scale-to-zero |
| Neon Managed Better Auth: GA, Better Auth 1.7.12, users in `neon_auth` schema, 60k MAU/project Free / 1M paid; EdDSA 15-min JWT via JWKS at `<auth-url>/.well-known/jwks.json`; custom SMTP required for production; JS/TS SDK only (native apps use HTTP endpoints directly); managed cloud only — self-hosting means running Better Auth separately; AWS regions only, unavailable with IP Allow/Private Networking; no MFA yet, no email change | neon.com/docs/auth/about, …/production-checklist, …/guides/plugins/jwt, …/roadmap (checked 2026-12-19) |
| Neon scale-to-zero: compute suspends after 5 min of inactivity; LISTEN sessions are dropped on suspend and NOTIFY cannot wake a suspended compute | neon.com/docs/introduction/scale-to-zero; neon.com/guides/pub-sub-listen-notify (checked 2026-12-19) |
| Supabase cloud new projects currently on Postgres 17; 19 not yet offered **[Verify at implementation]** | Supabase changelog/community reports (secondary sources, 2026-12) |
| SigNoz: OpenTelemetry-native; repository core (everything outside `ee/` and `cmd/enterprise/`) is MIT-Expat; those two directories are under the separate SigNoz Enterprise licence | raw GitHub LICENSE, ee/LICENSE (github.com/SigNoz/signoz) |
| Package and module versions in §6.8 (incl. OpenTelemetry Go v1.48.0 / otelhttp v0.73.0 / otelslog v0.21.1 / otelpgx v0.14.0) | pub.dev API; proxy.golang.org |
| Frankfurter was evaluated and is **not needed** (one currency per group) | frankfurter.dev |

## 13. Resolved owner decisions

1. Product: Splitwise-like expense-splitting app, Android + iOS, Flutter UI, Go backend, open source (MIT),
   app name **Teilo**, dark-only premium design with HTML mock-ups as the visual reference.
2. Scope: core split engine + comments + push notifications + offline support + debt simplification;
   multi-currency across groups only — **one currency per group**, no exchange rates or conversion.
3. Stacks: latest stable Flutter/Dart, Go, PostgreSQL 19.
4. Identity: Supabase Auth (open source, managed or self-hosted).
5. Server database: PostgreSQL 19.
6. Constraints: free services only for now; official free push (FCM); self-hostable by users.
7. Process: design → design source with interactive HTML mock-up → detailed implementation plan → then
   code.
8. Rejected offline edits (2026-12-19): notice only — the server version becomes current, a notice names
   who changed it, and the rejected text is not kept.
9. Observability (2026-12-19 review): vendor-neutral OpenTelemetry, no-op unless an OTLP endpoint is
   configured; SigNoz documented as an optional self-hosted/Cloud backend; PII masked everywhere.
10. UI direction (2026-12-19 review): at least three distinct dark designs with interactive mock-ups to
    choose from; one is finalised into the design source. Round 1 (A–C) was declined by the owner; round 2
    (D–F) is built with iPhone **iOS 27 Liquid Glass** bottom nav, **custom Android** bottom nav, and
    top-tier loading, transition and meaningful-UX motion (2026-12-19).
11. Hosting and identity vendors (2026-12-19 review): split — recommended hosted Postgres is **Neon Free**
    (server stays provider-neutral via `DATABASE_URL`), hosted identity stays **Supabase Auth** (official
    Flutter SDK, open-source self-hostable GoTrue). Neon Managed Better Auth evaluated and not adopted
    (managed-only, JS-first, no Flutter SDK). The worker is notification-driven with lazy LISTEN re-arm and
    no idle DB tickers so Neon compute can scale to zero; the foreground fallback poll runs only while SSE
    is disconnected.
12. Direction and information architecture (2026-12-19 review 3): **Kern Glass** (candidate D, refined)
    with a **groups-first** flow modelled on Splitser. Home is the list of groups, each balance in that
    group's currency, with only currency-free counts — no cross-group money totals and no global Insights
    (a user can be in many groups with many currencies). Add expense, balances, settle up and stats happen
    only inside a group. Tabs: Groups · Friends · Activity · Account. Android gets its own Kern bar.

## 14. Review log
- 2026-12-19: draft written; builder check dispatched to a fresh reviewer.
- 2026-12-19: builder check returned 17 questions; 16 settled by the designer and written into the document
  (split-input validation, deterministic balance fill, version vs command endpoints, activity-history
  endpoint, left-group semantics, idempotency replay rules, SSE wake-up dedupe, currency-fixture pinning,
  reference devices, Patrol in CI, sign-out with pending writes, account-deletion job, currency lock and
  tombstones, generic join page, date handling, single account per device). 1 referred to the owner:
  what happens to the text of a rejected edit.
- Owner answer — rejected-edit handling: **notice only** (the server version becomes current, the notice
  names the actor, and the rejected payload is discarded and not kept anywhere).
- 2026-12-19: owner design-review round 1 (7 questions) answered and folded in: motion engineering (§7.1),
  money storage examples (§6.6), Go framework/ORM stance (§4, §6.3, §6.8), optional OpenTelemetry with
  no-op default + PII rules + SigNoz (§6.3, §9, §10.2), realtime walk-through (§6.5), ≥3 distinct dark
  design directions with mock-ups (§7).
- 2026-12-19: owner review round 2 — Supabase vs Neon pricing compared (neon.com/pricing,
  supabase.com/pricing) and Neon Managed Better Auth evaluated (GA, 60k MAU/project, EdDSA JWKS, JS/TS SDK
  only, managed-only, no MFA/email change). Decision: split providers — recommended Postgres host Neon
  Free, auth stays Supabase Auth. Design updated: §3 hosting split + compute-budget math, §4 hosted-Postgres
  row, §6.2 sync fallback only while SSE disconnected, §6.3 notification-driven/lazy worker + SSE +
  deployment, §6.5 triggers and walk-through, §10.2 Neon compute-budget risk, §12 facts.
- Owner approval: **approved 2026-12-19** as the basis for the design source and implementation plan.
- 2026-12-19: three dark design candidates built in the plan workspace (`design/candidates/`):
  A **Ledger Ink** (editorial statement), B **Aurora Depth** (glassmorphic aurora), C **Ember & Clay**
  (warm tactile) — each a clickable HTML mock-up of Home, group, add expense, expense detail and
  Insights with identical synthetic data (§7). Owner direction pick: _(pending)_.
- 2026-12-19: owner reviewed round 1 (A–C) and asked for new mock-ups rather than tweaks: iPhone to use
  the **iOS 27 Liquid Glass** bottom nav, Android a custom bottom nav, with top-tier animation, loading,
  transitions and meaningful UX. Round-1 mock-ups kept. Round 2 built in `design/candidates/`: D **Kern**
  (kinetic Swiss bento), E **Opal** (liquid iridescent), F **Operator** (dot-matrix hardware) — each with an
  iPhone/Android platform toggle, iOS 27 Liquid Glass tab capsule + separate glass add orb (selected tab
  darker, condenses on scroll) vs custom Android nav, branded boot→ready loading, direction-specific
  screen-transition wipes, sync and insights loading states with figure count-up, save posting flow, and a
  working Simplify ↔ Direct settlement plan (2 transfers vs 3 direct IOUs). Owner direction pick: _(pending)_.
- 2026-12-19: owner review 3 — Kern (D) chosen as the visual language; observed that one user can be in
  many groups in many currencies, so the v1 Kern home (net position with EUR/GBP/JPY tabs, global Insights,
  global add orb) cannot honestly summarise money. Splitser screenshots used as the flow reference. Design
  canvas updated with page *v2 · Groups-first* (12 iPhone + 7 Android interactive boards: Groups home,
  group Expenses/Balances/Payments, Settle up with Simplified ↔ Direct and record one/all, expense
  detail/edit, add expense per group currency, new group, Friends with per-currency chips, Activity,
  Account, group stats); v1 kept on its own page. Design updated: status, §2 goal 6 + non-goals, §5.1
  groups/settle up/friends/Groups home/Account, §5.2, §6.2 navigation and charts, §6.4 dates, §6.5 left
  groups, §7 chosen direction + navigation + interaction bar, §10.1 phases 1 and 4, §13 item 12. Splitser
  features outside scope (bank account, premium, receipts, closing a list) not adopted. Owner direction
  pick: **Kern Glass, groups-first**.
