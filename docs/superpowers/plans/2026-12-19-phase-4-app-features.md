# Phase 4 — App Features Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement every Teilo screen, sheet, flow and integration on the Phase 3 foundation: boot/auth/onboarding, Groups home, group detail (Expenses/Balances/Payments), Settle up, Add/Edit expense, Expense detail, Group stats, Group settings, Members & invites, invites/deep links, Friends/Friend detail, Activity, Account/Profile/Notifications/Left groups/About, sync/sign-out/confirm/banner/notice, and push/connectivity/lifecycle integration.

**Architecture:** Each feature lives in `lib/features/<name>/` with `data/` (repositories + Riverpod providers reading Drift / calling `MutationWriter`), `presentation/` (screens/widgets) and pure `domain/` where rules exist. Screens watch Drift queries through Riverpod `select`, never hold business state in widgets; commands call repositories → one Drift transaction + outbox row → `SyncController.kick()`. All UI uses Phase 3 tokens/components/motion and ARB strings. Routes plug into the Phase 3 `go_router` shell; every state in `docs/design/ui-spec.md` §5 and §8 is implemented.

**Tech Stack:** Flutter 3.50.3 / Dart 3.14.3; Riverpod 3.5.0 + codegen; go_router 18.2.1; Drift 2.36.0; freezed/json_serializable; Dio 5.11.1; `supabase_flutter`; `google_sign_in`; `sign_in_with_apple`; `firebase_core` 5.3.0 + `firebase_messaging` 17.2.0; `connectivity_plus` 7.3.2; `app_links` 7.2.2; `share_plus` 13.3.1; `package_info_plus` 10.2.2; `url_launcher` 6.3.3; `intl`; `uuid`; `lucide_icons_flutter`; `animations`; `alchemist`/`mocktail`/`patrol` test tools.

**Spec:** Design spec [`docs/superpowers/specs/2026-12-19-teilo-design.md`](../specs/2026-12-19-teilo-design.md) §5, §6.2, §6.5–6.7, §7, §9; UI contract [`docs/design/ui-spec.md`](../../design/ui-spec.md) §3–§9 (screen layout/copy/motion/state matrix is authoritative); tokens [`docs/design/theme-tokens.md`](../../design/theme-tokens.md); stills [`docs/design/screens/`](../../design/screens/).
**Peer review:** two independent hardened review passes (2026-12-19) — CHANGES REQUIRED both times; findings resolved in this revision (see [`REVIEW_LOG.md`](REVIEW_LOG.md)).

## Global Constraints

- Implement every screen/sheet/state exactly as `ui-spec.md` §5 + §8 (`loading/empty/offline/syncing-pending/error/content`); copy comes from the §7 catalogue through ARB keys — no hardcoded user-facing strings; no new screens/states without updating `ui-spec.md` + mock-up first.
- One currency per group; no cross-currency totals anywhere; integer minor-unit arithmetic only; balances/stats via `core/ledger`; formatting via `core/money`; money figures tabular numerals.
- Local-first: every write commits to Drift + outbox in one transaction before network; optimistic UI updates immediately; pending markers derive from outbox; saves never wait on network; conflict policy = server wins + notice only (no rejected payload kept, no auto-merge); left group becomes read-only with no further pushes/pulls for it.
- Motion uses tokens via Phase 3 motion components (route transitions, stagger, tween, flash, drawn check, sheets, banner, nav condense/hide); reduced motion collapses durations; no `Opacity`/`saveLayer` per frame; `BackdropFilter` only on static chrome/overlays.
- Accessibility: semantics on every interactive element and money figure; 48 dp hit targets; 200% text scale tested; 4.5:1 contrast; tab bar only on tab roots; back behavior iOS/Android.
- Auth/session: one account per device; sign-out/server change drain or explicit discard sheet; wipe local DB/outbox when signed out; no telemetry/log PII.
- Tests: widget + golden tests per screen/component state, unit tests for repositories/state; Patrol integration + real Drift DB via scripted `ScriptedApiServer`; `flutter analyze --fatal-infos`; `dart format`; coverage gates from Phase 3 remain; conventional commits ≤ 50-char subject.
- Every feature task that adds/changes user-facing text modifies `app/lib/l10n/app_en.arb` and regenerates l10n in the same task (Files lists below omit repeating the ARB path).
- Every feature task replaces its Phase 3 placeholder route in `lib/app/router.dart` + `lib/app/routes.dart` in the same task and keeps `parseAppLink` aligned with `ui-spec.md` §9.1 (including `/join/:token`, `/groups/:groupId/payments`, `?tab=balances|payments`, settings/members/stats/settle). No route may render a placeholder after the task that owns its screen.
- Every task follows: write the listed failing test(s) first → run the listed command and confirm failure → implement → update/add goldens when visuals change → run `cd app && flutter test <paths>` (and `flutter analyze --fatal-infos`) to pass → commit with the listed message.
- If a UX/copy/state needs a change the approved design source does not cover (e.g. expired-invite generic copy, invite-link device scope, profile-prefs version gating), update `docs/design/ui-spec.md` (and mock-up/stills only if visuals change) in the same task before implementing.

## Review Focus

- **Multi-payer expense preview/edit parity** — a 3-payer expense with 2:1:1 shares and rounding must preview the same per-person amounts and persisted `payers/splits` as the server canonical allocation, and editing must keep existing multi-payer assignment; task 5 tests both create/edit against shared ledger rules.
- **Offline mutation durability across app restart and reconnect** — create/edit/delete expense, comment, payment and group setting offline, kill/restart app, reconnect → outbox drains in `local_seq` order exactly once, pending markers clear, pull applies; task 15 tests with real Drift + scripted server + fake restart.
- **Left/removed group enforcement across all surfaces** — incoming own `group_member` delete moves group out of Groups/Friends/Activity, opens read-only detail with no add/edit/settle/comment/settings, rejects pending writes with notice; task 3/6/15 tests.
- **Invite deep link signed-out and error paths** — opening `/invite/:token` signed out forces auth then resumes join preview; expired/revoked/exhausted shows generic error without group data; accept creates membership and opens group; task 13 tests.
- **Settle-up toggle + record-all consistency** — Simplified ↔ Direct toggle persists `group.simplify_debts` in the outbox and updates plan/note; Record all creates one settlement row per plan payment, zeroes balance, moves group to Settled; task 4 tests.

---

### Task 1: Boot, auth, onboarding and session flows

**Files:**
- Create: `app/lib/features/auth/data/auth_repository.dart`, `presentation/welcome_screen.dart`, `sign_in_screen.dart`, `sign_up_screen.dart`, `check_email_screen.dart`, `forgot_password_screen.dart`, `reset_password_screen.dart`, `server_address_screen.dart`, `boot_screen.dart`, `widgets/auth_scaffold.dart`, `app/lib/app/app_links_service.dart` (platform `AppLinks` init + auth callback stream, extended by Task 13), `app/lib/features/common/presentation/confirm_sheet.dart` (full reusable compact ConfirmSheet with all ConfirmKinds/ARB/actions used by Tasks 6/8/11/12 too), `app/lib/l10n/app_en.arb`
- Modify: consumes existing `SignUpResult`/`resendVerificationEmail` on `AuthGateway` from Phase 3 Task 10 (do not redefine them; only extend `FakeAuthGateway`/adapter wiring as needed), `lib/app/router.dart` + `lib/app/routes.dart` (real auth routes `/welcome`, `/sign-in`, `/sign-up`, `/check-email`, `/forgot-password`, `/reset-password`, `/server`, **and signed-in `/account/server`** — both replaced/registered here; `/auth/callback`), `lib/app/app.dart` (boot logic via `BootController`)
- Test: `app/test/features/auth/auth_screens_test.dart`, `auth_deep_links_test.dart`, `boot_flow_test.dart`, goldens under `app/test/features/auth/goldens/`

**Interfaces:**
- Consumes: Phase 3 `BootController`, `AuthGateway`, `ConfigRepository`, `AuthController`, `TeiloApp`, tokens/components/motion, `app_links`.
- Produces: `AuthRepository` wrapping `AuthGateway` + wipe/sign-out (`signInWithPassword`, `signUp` returning `SignUpResult`, `signInWithGoogle`, `signInWithApple`, `sendPasswordReset`, `resendVerificationEmail`, `updatePassword`, `signOut`, `changeServer` — server change is owned here: confirm → sign out → wipe DB/outbox/session → Welcome notice), `authRepositoryProvider`; `AppLinksService` starts `AppLinks().uriLinkStream`/`getInitialAppLink` and routes `/auth/callback` + `/reset-password` (Task 13 adds invite/notification targets); screens per `ui-spec.md` §5.1–5.8:
  - Boot (bento shimmer/progress/wordmark/clip reveal; reduced motion instant; skip network when local DB exists), Welcome (§5.2), Sign in (§5.3: email/password validation, inline errors, busy CTA, Google/Apple), Sign up (§5.4 routes to Check email only when `SignUpResult.requiresEmailConfirmation`), Check email (§5.5 resend calls `resendVerificationEmail` + notice), Forgot (§5.6 neutral sent state), Reset (§5.7 mismatch/expired/success), Server address (§5.8 signed-out and signed-in warning variant + full ConfirmSheet `changeServer` kind).
  - ConfirmSheet provides `ConfirmKind{leaveGroup, deleteGroup, deleteExpense, deleteSettlement, deleteAccount, removeMember, changeServer}` with exact ui-spec §5.33 titles/bodies/CTAs/ARB keys and typed `onConfirm` actions now (including `deleteSettlement`: title `Delete this payment?`, body "The payment disappears from lists and balances for everyone. Its history entry stays as deleted.", CTA `Delete payment`), so later tasks only invoke it.
- Tests: widget tests for each screen state (empty/validation/submitting/error/success) with `FakeAuthGateway`; signUp confirmation required vs immediate sign-in; resend; route redirect signed out/in; server config fetch failure retry + server entry; server-change confirm signs out/wipes; boot order wired; AppLinks auth callback/reset deep links; ConfirmSheet all kinds/copy/actions; golden tests for Welcome/Sign in/Sign up/Check email/Forgot/Reset/Server/Boot/ConfirmSheet both platforms/reduced motion; copy keys exist in ARB.
- [ ] **Step 1:** write the failing widget/route/golden tests → run `cd app && flutter test test/features/auth` → FAIL.
- [ ] **Step 2:** implement AuthRepository/AuthGateway additions/AppLinksService/screens/ConfirmSheet/router roles + ARB; regenerate l10n.
- [ ] **Step 3:** run `flutter test --update-goldens test/features/auth`, then `cd app && flutter test test/features/auth && flutter analyze --fatal-infos` → PASS.
- [ ] **Step 4:** commit `feat(app): add auth onboarding screens`.

---

### Task 2: Groups home, New group sheet and group repositories

**Files:**
- Create: `app/lib/features/groups/data/groups_repository.dart` (watch active groups/open/settled with `GroupLedger`, counts; create/update/delete/leave/removeMember/addMember/setMuted), `presentation/groups_screen.dart`, `new_group_sheet.dart`, `widgets/group_row.dart`, `widgets/currency_picker.dart`, `widgets/icon_colour_picker.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (replace Groups placeholder root with `GroupsScreen`; expose `goGroup(groupId)`)
- Test: `app/test/features/groups/groups_home_test.dart`, `new_group_test.dart`, goldens under `app/test/features/groups/goldens/`

**Interfaces:**
- Consumes: Drift watchers, `MutationWriter`, `GroupLedger`, `MoneyFormatter`, `TeiloGroupTile`, `TeiloSheet`, `SyncController` status/pending, UI spec §5.9–5.10.
- Produces: `groupsListProvider` (AsyncValue of open/settled groups + counts + latest activity line + per-group balance formatted), `groupsRepositoryProvider` mutation methods calling `MutationWriter` + `kick()`; `GroupsScreen` with date/`Groups` title, sync pill tap = sync, offline/retrying strip, three currency-free counts, hint, Open/Settled sections, rows/pending flash/empty state/New group key/FAB none; `NewGroupSheet` name (1–80), searchable currency grid from bundled `CurrencyCatalog` (default precedence: `local_meta.last_group_currency` → latest group's currency → `USD`; write on create), curated icon/monogram + 5 colours, Simplify toggle default on, create → local pending group + push group detail. Note: mockup currency default EUR because sample groups exist; production default rule per UI spec §5.10.
- Tests: provider sorting open/settled counts; row balance/currency formatting and no cross-currency totals; empty home CTA; offline strip/retrying; create group writes group+owner membership+outbox and navigates; currency search filter/no-match; validation name/button disabled; delete/leave hidden not here; widget goldens for home (content/empty/offline/pending) both platforms.
- Steps failing → implement → `flutter test test/features/groups/groups_home_test.dart test/features/groups/new_group_test.dart` PASS → commit `feat(app): add groups home`.

---

### Task 3: Group detail shell and Expenses tab

**Files:**
- Create: `app/lib/features/groups/data/group_detail_repository.dart` (watch group, members, `PublicProfile`s, expenses+payers+splits, settlements, comments, activities; `groupDetailProvider(groupId)`, `groupExpensesProvider(groupId)`, `pendingOutboxProvider`; group ledger streams; filters), `app/lib/features/expenses/data/expenses_repository.dart` (read providers only in this task; Task 5 adds mutations to the same file), `app/lib/features/groups/data/invites_repository.dart` (create/list/revoke + Drift `local_invites` cache; no preview/accept — Task 13 owns those), `presentation/group_detail_screen.dart`, `expenses_tab.dart`, `share_invite_sheet.dart`, `widgets/expense_row.dart`, `group_header.dart`, `balance_hero.dart`, `empty_group_state.dart`
- Modify: `app/lib/core/database/app_database.dart` (schema v2 migration adding `local_invites` table; dump schema snapshot v2), `app/lib/app/router.dart`, `app/lib/app/routes.dart` (replace Group detail placeholder; add route `/groups/:groupId` with query `?tab=balances|payments` and read initial tab; `/groups/:groupId/payments` alias; export `goGroup`; Task 8 registers settings/members routes), `docs/design/ui-spec.md` §5.26–§5.27 + mock-up note (server active list is authoritative; local `local_invites` only holds URLs for links created on this device; links created elsewhere show metadata/revoke without copyable URL; share sheet creates a new link when no active link exists)
- Test: `app/test/features/groups/group_detail_test.dart`, `expenses_tab_test.dart`, `share_invite_test.dart`, `app/test/core/database/migration_v2_test.dart`, goldens under `app/test/features/groups/goldens/`

**Interfaces:**
- Consumes: UI spec §5.11, §5.27; Phase 3 components (`TeiloSegmented`, `TeiloSearch`, `TeiloSyncPill`, `FlashOnChange`, `TweenedNumber`, `TeiloEmptyCard`, `TeiloSheet`), `groupsRepositoryProvider`, `MutationWriter`/`InvitesRepository` (create/list/revoke cached active links).
- Produces: `groupDetailProvider(groupId)` read model (group, members, profiles, left flag, membership role, snapshot loading/error state); `groupExpensesProvider(groupId)` read watcher; `GroupDetailScreen` pushed route `/groups/:groupId`: top bar back/stats/settings/lock read-only, header tile+name+avatar stack+member count, balance hero (simplify label, amount tween, subline, sync sweep), segmented Expenses/Balances/Payments (tab state in `tab` query param/local provider; Balances/Payments bodies are explicit placeholder widgets `const SizedBox.shrink()` until Task 4 replaces them, no unresolved interfaces), FAB visible only on Expenses/Balances active group; `ExpensesTab`: search filter, local-calendar day grouping, rows with category tile/title/payer names/pending `Syncing ·`/your effect signed colour/source, row tap expense detail, search no-hits, invite empty state + Share invite link opening `ShareInviteSheet`, left read-only bar globally, unknown snapshot loading/error retry card; **Drift schema v2 migration** adds `local_invites` (id PK, groupId, url text?, expiresAt, maxUses, uses, createdAt, revoked bool) with schema snapshot; `InvitesRepository` persists created link metadata/URL; **server active list (`GET /v1/groups/{id}/invites`) is authoritative** on refresh: retain a cached URL only while its id is present and active (not expired/revoked), prune/cache-mark all others so a revoked/expired-elsewhere link is never copyable; ShareInviteSheet creates a new link only when no active link exists and shows copy/share for local URLs; tests cover revocation/expiry elsewhere pruning and restart persistence.
- Tests: day grouping/Today/Yesterday/local date; your effect calculations for payer/non-payer/multi-payer; pending marker from outbox; search filtering/no-hits; empty invite state; left flags hide FAB/settings/actions; tab segment switching + `?tab=payments` initial; hero balance tween/format; unknown group snapshot loading/error; share sheet create/copy label/offline error; goldens for Expenses tab content/empty/search/read-only + share sheet.
- [ ] **Step 1:** write failing tests → `cd app && flutter test test/features/groups/group_detail_test.dart` fails.
- [ ] **Step 2:** implement repository/providers/screens/share sheet + routes.
- [ ] **Step 3:** update goldens then `cd app && flutter test test/features/groups` PASS.
- [ ] **Step 4:** commit `feat(app): add group detail expenses`.

---

### Task 4: Balances tab, Settle up, payment sheets and plan toggle

**Files:**
- Create: `app/lib/features/settle/data/settle_repository.dart`, `presentation/balances_tab.dart`, `payments_tab.dart`, `settle_up_screen.dart`, `record_payment_sheet.dart`, `custom_payment_sheet.dart`, `settlement_edit_sheet.dart`, `widgets/payment_lane.dart`, `stand_where_card.dart`, `settlement_row.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (route `/groups/:groupId/settle`; wire `/groups/:groupId` tab query/`/groups/:groupId/payments` to `PaymentsTab` and `/groups/:groupId` `?tab=balances` to `BalancesTab`); `docs/design/ui-spec.md` §5.11/§5.14/§5.33 + mock-up + stills to specify settlement detail/edit sheet (same fields as custom payment: from, to, amount, date, note; Save changes version-gated; pending marker) and `Delete payment?` confirm before implementation
- Test: `app/test/features/settle/balances_tab_test.dart`, `settle_up_test.dart`, `payments_tab_test.dart`, `record_payment_test.dart`, goldens under `app/test/features/settle/goldens/`

**Interfaces:**
- Consumes: `GroupLedger`, `DebtSimplifier`, `MutationWriter.createSettlement/updateGroup/createSettlements/updateSettlement/deleteSettlement`, `groupsRepository`, UI spec §5.11 Payments tab, §5.15–5.17, `MoneyParser`.
- Produces: `balancesProvider(groupId)` net rows/paid/total/plan; `simplifyProvider`; `paymentsProvider(groupId)` settlements newest first with pending markers; `settleRepositoryProvider`: `setSimplify(groupId,bool)`, `recordAll(plan)` using **`MutationWriter.createSettlements(List<CreateSettlementRequest>)` in one Drift transaction** (one settlement per payment, today local date, all-or-nothing), `recordOne`, `recordCustom`, `updateSettlement`, `deleteSettlement`; `BalancesTab` CTA `Settle up · N payments`/`All square`/`Read-only`, `Record a payment` link, net rows, bento spent/total, note; `PaymentsTab` (also route `/groups/:groupId/payments`): tile list rows `ST`/from→to/meta/pending/amount+Payment, tap settlement opens `SettlementEditSheet` (prefilled fields, Save changes version-gated, Delete confirm), empty payments empty state, pending markers/flash, FAB hidden on Payments; `SettleUpScreen`: plan card + Simple/Direct segmented, note copy, lanes with dot (reduced motion static), lane tap → `RecordOnePaymentSheet`, custom sheet, who-stands cards, dock CTA `Record all N payments`, record-all overlay check + auto return to Payments tab with rows flashed; custom sheet validation/parse; left/missing group redirects/read-only.
- Tests: toggle persists flag/outbox and updates plan note (`saves 1`/`already minimal`/`direct IOUs`); record all creates N rows in one transaction, ledger balance zero, group settles, transaction rollback test; record one; custom parse JPY/2-dec/from=to/zero; payments tab sorting/empty/edit/delete/conflict-notice flow/pending; all-square disabled; goldens Balances/Settle (Simplified/Direct/all-square/overlay) + Payments (content/empty/pending) + sheets + settlement edit/delete confirm.
- [ ] **Step 1:** write failing tests → `cd app && flutter test test/features/settle` fails.
- [ ] **Step 2:** implement repo/providers/tabs/screens/sheets/routes.
- [ ] **Step 3:** update goldens then `cd app && flutter test test/features/settle` PASS.
- [ ] **Step 4:** commit `feat(app): add settle up flows`.

---

### Task 5: Add/Edit expense sheet (keypad, split modes, multi-payer)

**Files:**
- Create: `app/lib/features/expenses/domain/expense_draft.dart` (draft state, validation, split/multi-payer calc using `SplitAllocator`/`GroupLedger`), `presentation/add_expense_sheet.dart`, `widgets/split_list.dart`, `payer_list.dart`, `meta_tiles.dart`, `split_preview_bar.dart`
- Modify: `app/lib/features/expenses/data/expenses_repository.dart` (extend Task 3 read repository with `create(ExpenseDraft)`, `update(id, ExpenseDraft, baseVersion)`, `delete(id, baseVersion)` mapping draft → API `CreateExpenseRequest`/`UpdateExpenseRequest` DTOs for `MutationWriter`), `app/lib/app/router.dart`, `app/lib/app/routes.dart` (add/edit expense sheet route/modal)
- Test: `app/test/features/expenses/add_edit_expense_test.dart`, `expense_draft_test.dart`, goldens under `app/test/features/expenses/goldens/`

**Interfaces:**
- Consumes: `core/ledger`, `core/money`, `MoneyParser/Formatter`, `TeiloAmountKeypad`, `TeiloSegmented`, `TeiloToggle`, `TeiloStepper`, `TeiloCheckbox`, `TeiloSheet`, UI spec §5.13; `expensesRepositoryProvider`.
- Produces: `ExpenseDraft` immutable state (id UUIDv7, groupId, title 1–200, amountMinor 1..999999999999, category key from server enum `general, food_drink, groceries, transport, lodging, entertainment, shopping, utilities, health, travel, fees, other`, date plain local string `YYYY-MM-DD`, notes ≤2000, payers Map<userId,int>, splitMode equal/percent/shares/exact, participants Map<userId, selected/weight/exact amount>, multi flag, editId/baseVersion) with `validate()` returning per-field/split/payer errors and canonical allocations using `SplitAllocator`; mapping to API request DTOs for `MutationWriter`; `AddExpenseSheet`: Cancel/`New expense`/`Edit expense` + group meta; amount paper tile + keypad (digits append minor units, cap 10, strip zero, caret; whole-yen for JPY), title field, Paid by/Category/Date meta tiles (cycle payer/category; date picker), Multiple payers toggle + payer list validation, Split segmented + participant rows (checkbox/stepper/value per mode), split preview bar, validation note (acid/rose), CTA idle/busy/saved check, save → local pending + close/return + flash; edit prefilled including multi-payer; left group not reachable.
- Tests: draft validation per mode/percent sum/shares sum/exact sum/payer sum/no participant/amount/title limits; canonical allocation preview matches shared split vectors; **multi-payer create/edit parity test** (3 payers + 2:1:1 shares) and edit retains payer rows/weights; widget tests keypad editing, each mode preview, saving busy→saved→dispatched, edit prefill, disabled states, routes; goldens sheet modes/multi-payer/validation error; route edit from detail.
- [ ] **Step 1:** write failing draft/repository/widget tests.
- [ ] **Step 2:** implement draft/repo/sheet/routes.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/expenses` PASS.
- [ ] **Step 4:** commit `feat(app): add expense editor`.

---

### Task 6: Expense detail (comments, history, delete, read-only)

**Files:**
- Create: `app/lib/features/expenses/presentation/expense_detail_screen.dart`, `widgets/split_breakdown.dart`, `comments_section.dart`, `history_section.dart`, `app/lib/features/expenses/data/expense_history_repository.dart`, `app/lib/features/common/presentation/activity_pager.dart` (shared pagination/loading/error footer + cache contract, owned here and reused by Task 10)
- Modify: `app/lib/features/expenses/data/expenses_repository.dart` comments methods + read providers; `app/lib/app/router.dart`, `app/lib/app/routes.dart` (route `/groups/:groupId/expenses/:expenseId`; add/edit sheet modal routes)
- Test: `app/test/features/expenses/expense_detail_test.dart`, `expense_history_test.dart`, goldens under `app/test/features/expenses/goldens/`

**Interfaces:**
- Consumes: UI spec §5.14; `comments` Drift watchers; `MutationWriter.createComment/updateComment/deleteComment`; Task 5 repository; `Hero` amount transition; `TeiloSplitBar`, `TeiloNoticeToast`.
- Produces: route `/groups/:groupId/expenses/:expenseId` `ExpenseDetailScreen`: top bar back/mono `Expense · group`/Edit key (hidden left: lock), signal hero with category/date/amount/title/payer names (multi-payer `Paid by A & B`)/sync label; split breakdown card; note card; comments card add composer + posting local pending + author-only edit/delete (own comments) with versions/conflict; **history card** created line/creator + pending edit syncing + activity-derived timeline, including **older per-expense activity fetched on demand** via `GET /v1/activity?expense_id=&before=` through `expense_history_repository.dart` (caches returned `Activity` rows in Drift, loading/inline retry footer at list end; component shares rendering with Task 10 Activity); Delete expense text button → ConfirmSheet (Task 1) → soft delete repo + pop to Expenses + notice; missing/deep-link not found fallback; Hero amount shared with row (flightShuttleBuilder tabular).
- Tests: rendering modes/extra labels; comment add/edit/delete own, non-author edit hidden, pending; local + older history pagination/loading/error retry/cache, pending edit syncing; delete soft-deletes local + outbox and returns; left hides edit/delete/comments input and shows note; missing expense fallback; Hero transition widget test; goldens content/left/pending/note/history-loading/error.
- [ ] **Step 1:** write failing tests → `cd app && flutter test test/features/expenses/expense_detail_test.dart` fails.
- [ ] **Step 2:** implement screen/repos/history/routes.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/expenses` PASS.
- [ ] **Step 4:** commit `feat(app): add expense detail`.

---

### Task 7: Group stats

**Files:**
- Create: `app/lib/features/groups/presentation/group_stats_screen.dart`, `data/stats_provider.dart`, `widgets/stat_bars.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (route `/groups/:groupId/stats`)
- Test: `app/test/features/groups/stats_test.dart`, goldens under `app/test/features/groups/goldens/`

**Interfaces:**
- Consumes: UI spec §5.12; expenses/settlements Drift watchers; `TeiloStatBar`/`CustomPainter`; `MoneyFormatter`; `GroupLedger`.
- Produces: route `/groups/:groupId/stats`: total spent hero, your share badge/amount, By category (only categories with spending > 0, sorted desc, top acid), Paid by (out-of-pocket per member including multi-payer sums, percent/amount/bar), note `Every figure is in {currency}…`; computed locally; empty state when no expenses (`No spending yet — add the first expense to see stats.`); tween 640ms on data changes, bar reveal 850ms; no currency switch/global insights.
- Tests: totals/shares/categories/paid-by math incl multi-payer; zero data empty; currency formatting JPY/INR; bar widths/proportions; goldens content/empty + 200% text.
- [ ] **Step 1:** write failing tests.
- [ ] **Step 2:** implement + route.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/groups/stats_test.dart` PASS.
- [ ] **Step 4:** commit `feat(app): add group stats`.

---

### Task 8: Group settings, Members & invites, Add member, Share/invite sheet

**Files:**
- Create: `app/lib/features/groups/presentation/group_settings_screen.dart`, `members_screen.dart`, `add_member_sheet.dart`, `widgets/owner_rules.dart`
- Modify: `app/lib/features/groups/data/invites_repository.dart` (extend from Task 3 with server list metadata merge; **no previewInvite/acceptInvite** — those stay in Task 13 `InviteFlowRepository`), `app/lib/features/groups/data/groups_repository.dart` (settings/member mutations), `app/lib/app/router.dart`, `app/lib/app/routes.dart` (routes `/groups/:groupId/settings`, `/groups/:groupId/members`), `docs/design/ui-spec.md` notes where behaviour is clarified
- Test: `app/test/features/groups/group_settings_test.dart`, `members_test.dart`, `invite_links_test.dart`, goldens under `app/test/features/groups/goldens/`

**Interfaces:**
- Consumes: UI spec §5.25–§5.27, §5.34; `MutationWriter.updateGroup/deleteGroup/leaveGroup/removeMember/addMember/setMuted`; API `InvitesRepository` (`createInvite`, `listInvites`, `revokeInvite`) with `Share/Clipboard` (`share_plus`), invite token never logged; ConfirmSheet from Task 1; `TeiloGroupTile`, pickers from Task 2.
- Produces:
  - `InvitesRepository`: creates links online (idempotency key), stores link id/URL/expiry/max uses locally in Drift `local_invites` on the creating device; `listActive(groupId)` treats `GET /v1/groups/{id}/invites` metadata as authoritative and **prunes/marks cached URLs for any id absent/expired/revoked**; links created on another device show metadata + Revoke but no copyable URL (`Created on another device`); persisted across app restart; `revoke` removes/marks local + calls API; offline create/revoke shows error notice. UI spec §5.26–§5.27 update is done in Task 3 before implementation (server stores only token hashes; no list returns tokens).
  - `GroupSettingsScreen`: live preview tile, name field, icon monogram+8 glyphs, 5 colours, Currency row locked when any expense/settlement rows incl soft-deleted (`Locked · expenses exist`; editable only empty), Simplify/Mute toggles, Members & invites row, owner tag, Danger zone Leave/Delete per rules with disabled hints; actions repo + confirm sheets; left inaccessible.
  - `MembersScreen`: top Add, members list avatar/name/YOU/paid/role/Remove when allowed, invites list from local+server metadata with URL/meta/Revoke (or `Created on another device`), active count, empty state/Create invite link/Create another; note copy; add known person candidates (shared active groups only) → add → notice; uses `ShareInviteSheet` created in Task 3 (creates a new link when no local active URL, copy/share/copied label); handles error codes `member_limit_reached`, `balance_not_zero`, `group_not_empty`, `group_currency_locked` via notices; tests that invite token/URL/push-like secrets never appear in logs/notifications.
- Tests: settings locked/editable currency/activity; owner/member/leave/delete eligibility incl soft-deleted rows/zero balance + error-code notices; name/icon/colour outbox; mute; invite create/list/revoke metadata+token hidden, restart persistence, cross-device link metadata no URL, active count/share sheet behavior, offline invite error; add member candidate filtering/notice; left/non-owner rules; log token checks; migration v2 snapshot/upgrade; goldens settings (locked/editable/disabled), members, add member, confirm.
- [ ] **Step 1:** write failing tests + update ui-spec §5.26.
- [ ] **Step 2:** implement migration/repo/screens/routes.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/groups` PASS.
- [ ] **Step 4:** commit `feat(app): add settings and invites`.

---

### Task 9: Friends and Friend detail

**Files:**
- Create: `app/lib/features/friends/data/friends_repository.dart`, `presentation/friends_screen.dart`, `friend_detail_screen.dart`, `widgets/friend_row.dart`, `balance_rows.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (Friends root + `/friends/:userId`)
- Test: `app/test/features/friends/friends_test.dart`, goldens under `app/test/features/friends/goldens/`

**Interfaces:**
- Consumes: UI spec §5.18–5.19; Drift active groups/members/profiles/expenses/settlements; `BalanceCalculator` pairwise net; `MoneyFormatter`; search/filter; `TeiloBalanceChip`.
- Produces: `friendsProvider`, `friendDetailProvider(userId)`, `FriendsScreen`, `FriendDetailScreen` route `/friends/:userId`; left groups excluded; no add/settle.
- Tests: aggregation across shared groups/currencies no cross-currency sum; zero balances `Settled`; left groups excluded; search/no match/blank; friend detail navigation to group; goldens friends/friend detail/empty/no-match.
- [ ] **Step 1:** write failing tests; **Step 2:** implement + routes; **Step 3:** goldens + `cd app && flutter test test/features/friends` PASS; **Step 4:** commit `feat(app): add friends screens`.

---

### Task 10: Activity feed with filter and history pagination

**Files:**
- Create: `app/lib/features/activity/data/activity_repository.dart`, `presentation/activity_screen.dart`, `widgets/activity_row.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (Activity root swapped to `ActivityScreen`; deep links from rows); consumes Task 6 `activity_pager.dart` (do not modify Task 6's `expense_history_repository.dart` retroactively)
- Test: `app/test/features/activity/activity_test.dart`, `pagination_test.dart`, goldens under `app/test/features/activity/goldens/`

**Interfaces:**
- Consumes: UI spec §5.20; Drift `activities` seeded latest 500 + change_log updates; API `GET /v1/activity` read-through via `ApiClient.activity`; `FakeClock`; deep links into group/expense; shared `ActivityPager` (Task 6).
- Produces: `activityFeedProvider` (`all` or `groupId`; day grouping local calendar; actor `PublicProfile` lookup fallback "Someone"; event copy per type/amount signed effect for expenses/payments, comments quoted; pending settlement label `Syncing`); filter chips (All + active groups); scrolling to oldest triggers older-page load (`before` = oldest activity id, via shared pager/cache; no duplicates); empty/no-events-in-filter; row tap router push expense/group/payments; left groups excluded.
- Tests: filtering, day grouping, event copy/effect all types, actor fallback, pagination loads older once/no duplicates/has_more, error retry, empty states, tap navigation; goldens content/filter/empty/loading/error.
- [ ] **Step 1:** write failing tests.
- [ ] **Step 2:** implement repo/screen/pager/routes.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/activity` PASS.
- [ ] **Step 4:** commit `feat(app): add activity feed`.

---

### Task 11: Account, Profile, Notifications, Left groups and About

**Files:**
- Create: `app/lib/features/account/data/account_repository.dart` (profile/notification prefs via full `UpdateMeRequest` incl `base_version` + outbox, delete account, local meta, left group queries, About info), `presentation/account_screen.dart`, `profile_edit_screen.dart`, `notification_settings_screen.dart`, `left_groups_screen.dart`, `about_screen.dart`, `widgets/settings_row.dart`
- Modify: `app/lib/app/router.dart`, `app/lib/app/routes.dart` (Account root + `/account/profile`, `/account/notifications`, `/account/left-groups`, `/account/left-groups/:groupId` reusing `GroupDetailScreen` with left flag, `/account/about`; Server row navigates to Task 1 `/account/server`), `docs/design/ui-spec.md` §5.23 (record that profile/preferences updates are version-gated full `PATCH /v1/me` with `base_version`, aligning design spec §6.3; ARB copy unchanged), `docs/design/mockup/index.html` only if any copy changes
- Test: `app/test/features/account/account_test.dart`, `notifications_test.dart`, `left_groups_test.dart`, goldens under `app/test/features/account/goldens/`

**Interfaces:**
- Consumes: UI spec §5.21–§5.24, §5.30; `MutationWriter.upsertProfile(UpdateMeRequest)`; API `getMe/updateMe/deleteMe`; left query own `group_members.leftAt != null`; `GroupDetailScreen` read-only mode; `package_info_plus`, `url_launcher`, `app/assets/third_party_notices.json`; ConfirmSheet Task 1.
- Produces: `AccountScreen` rows; `ProfileEditScreen` live avatar/name/colour/read-only email/save via full `UpdateMeRequest` outbox + typed notice; `NotificationSettingsScreen`: 6 push toggles + muted groups (left excluded, empty line `No groups to mute yet`), each toggle writes full profile update (prefs) or group-member mute command through outbox; 409 conflict refresh via `getMe` + typed notice; OS permission denied hint + open-settings link; `LeftGroupsScreen`; left-group detail route reuses `GroupDetailScreen` with `left=true` (no separate screen file; actions hidden); `AboutScreen` version/`dev build · host`/licences from `third_party_notices.json`/fonts/privacy/source links; **delete account owned here**: confirm → `DELETE /v1/me` must return 2xx before local wipe; offline/network error shows typed notice and **keeps session/data**; success wipes DB/outbox/session → Welcome.
- Tests: profile save/validation/prefs toggle full DTO `base_version` + offline/409 conflict restore via `getMe`; notification summary counts; permission denied hint; left groups list only left; read-only hides actions; about notices/version override; delete account requires 2xx then wipe, offline error keeps session; goldens account/profile/notifications/left groups/left detail/about.
- [ ] **Step 1:** write failing tests + ui-spec §5.23 clarification.
- [ ] **Step 2:** implement repo/screens/routes.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/account` PASS.
- [ ] **Step 4:** commit `feat(app): add account screens`.

---

### Task 12: Sync status, sign-out, server change, delete account, confirm, notices and banner

**Files:**
- Create: `app/lib/features/sync_status/presentation/sync_status_sheet.dart`, `app/lib/features/account/presentation/signout_sheet.dart`, `app/lib/features/common/presentation/notice_toast_overlay.dart`, `inapp_banner.dart`, `app/lib/features/common/presentation/overlays.dart`, `app/lib/core/push/foreground_push.dart` (`ForegroundPushEvent` + `foregroundPushStreamProvider` interface used by Task 14)
- Modify: `app/lib/app/app.dart` (host `NoticeToastOverlay` at app root via `MaterialApp.builder` above the navigator so notices render on Welcome/Sign-in/Server screens too), `app/lib/app/shell.dart` (offset notice/banner above nav/FAB, overlay layer below sheets/boot), `app/lib/features/account/presentation/account_screen.dart` (wire signout/server/delete actions to sheets/Task 1/11 owners); ConfirmSheet from Task 1 already complete; tests `app/test/features/common/overlays_test.dart`, `sync_sheets_test.dart`, `app/test/features/auth/auth_notice_test.dart`, goldens under `app/test/features/common/goldens/`

**Interfaces:**
- Consumes: UI spec §3.2–3.4, §5.31–5.33; Phase 3 `SyncController` state/pending/outbox, typed `NoticeController` events, `AuthController`, ARB formatting; `ForegroundPushEvent{type, groupId, actorId?, title, body, expenseId?, settlementId?, receivedAt}` + `foregroundPushStreamProvider` (Task 14 implements/feeds).
- Produces:
  - `SyncStatusSheet`: compact sheet with Done button, status pill/sentence, last synced, pending count + list from outbox (`UP` code tile, item label, meta group · Edit/Payment), Sync now live.
  - `SignoutSheet`: pending (`Sync now` / `Sign out and discard N` / Cancel) and clean (`Sign out` / Cancel); Sync now drains to clean state **without auto sign-out**; discard/clean wipe user data DB + outbox (preserve server URL/installation id per Phase 3 Task 10), clear session, unregister device best effort, Welcome + notice; server change owned Task 1, delete account Task 11.
  - `NoticeToastOverlay` hosted at app root (`MaterialApp.builder`, above navigator) so auth/signed-out notices render; shell passes bottom offset; formats typed `NoticeEvent` via ARB (actor name from local profiles, fallback `Someone`), auto/OK dismiss, role=status, reduced motion; `InAppBanner` consumes `foregroundPushStreamProvider`, tap → deep link after sync, auto dismiss ~4s, swipe up; overlays non-blocking above stage below sheets/boot.
- Tests: sync sheet live updates/Done/pending rows/meta; signout sync-now → clean state without auto sign-out; discard/clean wipe + unregister; notice typed events rendered on auth screens (Welcome/Sign-in/Server) and in tab shell with offset/queue/dismiss; banner show/tap/auto-dismiss; overlay non-blocking; goldens sheets/notice/banner.
- [ ] **Step 1:** write failing tests; **Step 2:** implement; **Step 3:** goldens + `cd app && flutter test test/features/common test/features/sync_status test/features/auth/auth_notice_test.dart` PASS; **Step 4:** commit `feat(app): add sync and account sheets`.

---

### Task 13: Join preview, invite error and deep links

**Files:**
- Create: `app/lib/features/invites/data/invite_flow_repository.dart` (preview + accept live here only), `presentation/join_preview_screen.dart`, `invite_expired_screen.dart`
- Modify: `app/lib/app/app_links_service.dart` (extend Task 1 auth callbacks with invite/join routing; task 14 `NotificationRouter` handles FCM data taps), `app/lib/app/router.dart`, `app/lib/app/routes.dart` (`/invite/:token`, signed-in `/join/:token`, invite error route), `docs/design/ui-spec.md` §5.29 + mock-up + stills for expired screen generic copy (`Ask a group member for a new link.` — inviter name cannot be shown without leaking after 410)
- Test: `app/test/features/invites/invite_flow_test.dart`, `invite_expired_test.dart`, `invite_deeplink_test.dart`, goldens under `app/test/features/invites/goldens/`

**Interfaces:**
- Consumes: UI spec §5.28–5.29, §9.1; `ApiClient.previewInvite/acceptInvite` (only here); `AuthController` redirect preserving invite; `parseAppLink`/`deepLinkForNotification`; Task 1 `AppLinksService`; `FakeAuthGateway`.
- Produces: `InviteFlowRepository` preview/accept with error mapping (`invite_expired`/`invite_exhausted` → generic expired screen, no group/inviter; `not_found` -> generic invalid screen; network error inline retry; `member_limit_reached` notice on join); `JoinPreviewScreen` route `/invite/:token` (signed-out redirect preserves target and resumes after sign-in; uses `InvitePreview.inviter` + capped `members` PublicProfiles for avatar stack, member count, currency, signed-in email, Join CTA, Not now); join calls accept (busy/error), fetches snapshot if unknown, opens group Expenses + invite empty state (joining does not persist an invite row; only locally created links are cached in Task 3/8 `local_invites`); `/join/:token` signed-in route opens same preview; `InviteExpiredScreen` generic copy/no group data + Back to Groups; `AppLinksService` handles `/invite`/`/join`/auth links (FCM notification taps are routed by Task 14 `NotificationRouter`); tests that invite token never appears in logs/deep-link debug output.
- Tests: signed-out invite → auth redirect → join preview after sign-in; `/join/:token` signed-in; accepted join opens group + snapshot; expired/revoked/exhausted generic error no group/inviter leak; invalid/network retry; Not now → Groups; deep-link parser routes invite/reset/expense/group/payments/settings/friends; AppLinks token not logged; widget goldens join/expired/invalid.
- [ ] **Step 1:** write failing tests + update ui-spec/mockup/stills for expired copy (record reason).
- [ ] **Step 2:** implement repos/screens/AppLinks/router.
- [ ] **Step 3:** update goldens → `cd app && flutter test test/features/invites` PASS.
- [ ] **Step 4:** commit `feat(app): add invite deep links`.

---

### Task 14: Push notifications, connectivity, lifecycle and sync triggers

**Files:**
- Create: `app/lib/core/push/push_service.dart`, `device_registration.dart`, `notification_router.dart`, `push_permission_gate.dart`, `lib/app/app.dart`/`main.dart` wiring (connectivity/lifecycle hooks already in Phase 3; this task wires production triggers); modify `app/lib/features/groups/data/groups_repository.dart` (create group calls `PushPermissionGate.maybeRequestAfterFirstGroup`), `app/lib/features/invites/data/invite_flow_repository.dart` (accept/join calls gate), `app/lib/features/account/presentation/notification_settings_screen.dart` (permission denied hint/settings link); tests `app/test/core/push/*_test.dart`, `app/test/features/integration/push_delivery_test.dart`.

**Interfaces:**
- Consumes: `firebase_core`, `firebase_messaging`, `connectivity_plus`, `app_links`, `local_meta` installation id (UUIDv7 once), `ApiClient.putDevice/deleteDevice`, `AuthGateway`, `SyncController`, `AppLifecycleListener`, fakes.
- Produces:
  - `PushService` interface with FCM implementation guarded: `Future<bool> initialize()` tries `Firebase.initializeApp()`; unavailable config in self-host build initializes disabled (safe log, no PII) and app continues; `requestPermission()` at deliberate moment after the user creates **or joins** their first group, once (persist `push_prompt_requested`), never at cold start; streams `foregroundMessages()`/`tappedMessages()` (`getInitialMessage`/`onMessageOpenedApp`), `getToken`/`onTokenRefresh`; iOS foreground presentation options none **[Verify]**; Android channel `teilo_default`.
  - `PushPermissionGate.maybeRequestAfterFirstGroup(groupsRepo/inviteRepo callback)` invoked from Task 2 create group and Task 13 join; `DeviceRegistration`: after sign-in + token refresh `PUT /v1/devices/{installationId}`; sign-out best-effort `DELETE`; stable installation id; retry on next sync/foreground; no idle loop.
  - `NotificationRouter` implements `PushService`/`foregroundPushStreamProvider` (Task 12 contract): foreground message → `ForegroundPushEvent` banner + `SyncController.kick()`; background/terminated tap → after boot/session/sync route via `deepLinkForNotification`: group/expense/payments(settlement); **left group target** → `/account/left-groups/:groupId` read-only detail + notice if no longer accessible; unknown/expired target → Groups fallback notice; PII/log checks assert push token/email/description never logged. Task 13 `AppLinksService` handles URI links; this router handles FCM data taps only.
  - Production connectivity/lifecycle hookup: `ConnectivityGateway` from `connectivity_plus`, `AppLifecycleListener` resumed triggers sync + SSE reconnect, background disposes SSE/fallback; FCM data `sync` triggers kick; `SyncController.handleSseConnectionChanged`; unit tests for these live in Phase 3 (`SyncController` tests); this task verifies wiring with fakes via a small widget/integration test, not duplicating Phase 3 timer tests.
- Tests: PushService fake platform: init failure graceful; permission once after first group create and after first join, not cold start; token refresh re-registers; sign-out unregisters; foreground banner + sync kick; tap deep links including settlement→payments and **left-group target**; connectivity regained/resume wiring; background stops SSE/fallback; Android/iOS mapping; log redaction.
- [ ] **Step 1:** write failing tests.
- [ ] **Step 2:** implement services/router/hooks/wiring.
- [ ] **Step 3:** `cd app && flutter test test/core/push test/features/integration/push_delivery_test.dart` PASS.
- [ ] **Step 4:** commit `feat(app): add push and sync triggers`.

---

### Task 15: Feature integration pass: offline, restart, conflict, left group, invite, settle-up

**Files:**
- Create: `app/test/features/integration/*_test.dart` (real Drift in-memory/temp file + `ScriptedApiServer` + `FakeAuthGateway` + fake timers): `offline_restart_sync_test.dart`, `conflict_notice_test.dart`, `left_group_readonly_test.dart`, `invite_flow_test.dart`, `settle_all_test.dart`; modify production code for any gaps found; update `docs/progress.md`.

**Interfaces:**
- Consumes: full app features + `ScriptedApiServer`, `FakeClockTimers`, `FakeAuthGateway`, `FakeConnectivity`, `FakeSseConnection`; deterministic fixture builders in `app/test/support/seed.dart` (e.g. `seedGroupWithPlan()` creates a 3-member group with simplified/direct parity; no dependence on mockup's Lisbon sample).
- Produces: end-to-end feature tests (no emulator; Patrol emulator flows in Phase 5):
  1. **Offline restart:** sign in, bootstrap; seed existing entities E-update, E-delete; offline → **create new E1**, **update E2**, **delete E3**, add comment, record payment, change group setting → close/reopen DB/provider container (same temp SQLite file) → pending markers remain in sync status → reconnect → outbox drains localSeq order exactly once (scripted server request log/Idempotency-Key stable), pull applies, pending zero; no conflicting coalescing of same entity.
  2. **Conflict notice:** two-client simulation; local edit then server change; sync 409 Problem has actor_id/version only → outbox dropped, snapshot/refresh applies server state, typed notice names actor, rejected payload gone; 422 validation rejection restores snapshot and notice without actor; membership rejection marks left.
  3. **Left group:** own `group_member` delete pulled **while viewing group detail** → UI switches live to read-only, group vanishes from Groups/Friends/Activity, appears in Left groups; actions hidden; pending outbox rows rejected with notice; no further pulls.
  4. **Invite flow:** signed-out `/invite/<token>` → sign in → preview → join → snapshot/merge → group opens; signed-in `/join/<token>`; Not now → Groups; expired/revoked generic error; no group data leak; invite links persisted across app restart (`local_invites` + server metadata list).
  5. **Settle all:** seeded group with simplified plan → record all (one transaction) → N settlement rows pending → balance zero → group moves to Settled; toggle Simplified/Direct persists flag/outbox; direct/simplified notes.
- Tests pass via `cd app && flutter test test/features/integration`; fix gaps inline; commit `test(app): add feature integration flows`.

---

### Task 16: Feature goldens, ARB completeness and router/deep-link sweep

**Files:**
- Modify: feature screens for visual fidelity against `docs/design/screens/`; create `app/test/design/screen_goldens_test.dart`, `app/test/l10n/arb_completeness_test.dart`, `app/test/app/route_sweep_test.dart`; update `docs/progress.md`.

**Interfaces:**
- Consumes: all screens; UI spec §3.9 traceability list + §8 state matrix; ARB catalogue.
- Produces:
  - Screen golden tests (iOS + Android where nav/chrome differs; 200% text scale for key list/detail screens; reduced-motion variants for animated screens) covering: Welcome, Sign in, Sign up, Check email, Forgot, Reset, Server, Boot, Groups (content/empty/offline/retrying/pending), New group, Group each tab (content/empty/search), Expense detail (content/pending/left), Add/Edit expense (modes/multi-payer/invalid), Settle up (Simplified/Direct/all-square/recorded overlay), Record one/custom, Stats, Group settings (locked/editable/danger disabled), Members & invites, Add member, Share sheet, Confirm sheet, Join preview, Invite expired, Friends, Friend detail, Activity (filter/empty), Account, Profile, Notifications, Sync status, Sign out, Left groups/left read-only, About, Notice toast, In-app banner. Goldens committed under feature test folders.
  - ARB completeness test: uses Dart analyzer package (`analyzer` as dev dependency) over `lib/features/**` and `lib/core/**` to find string literals in user-facing calls/builders (`Text`, `TextSpan`, `label`, `semanticLabel`, `tooltip`, SnackBar/banner/notice constructors) and fails hardcoded copy; allowlist only debug/test/technical constants; verifies every ARB key used exists, **unused keys fail**, ICU plurals exist; core typed notice events map through ARB; **copy-vs-spec check**: each screen's expected ARB keys/copy are asserted against a fixture table derived from `ui-spec.md` §7 (`app/test/l10n/copy_fixture.dart`) — mismatch fails.
  - Route sweep test: for every route/deep link in `ui-spec.md` §9.1 (including `/account/server`, `/groups/:groupId/payments`, `?tab=`, `/join/:token`, `/invite/:token`, `/account/left-groups/:groupId`, `/reset-password`) verifies router resolves to expected screen or redirect and renders without exceptions with fakes.
- [ ] **Step 1:** write failing golden/ARB/route-sweep tests.
- [ ] **Step 2:** fix visual gaps against `docs/design/screens/`, ARB strings, route wiring; update goldens.
- [ ] **Step 3:** `cd app && flutter test test/design/screen_goldens_test.dart test/l10n test/app/route_sweep_test.dart` PASS.
- [ ] **Step 4:** commit `test(app): add screen goldens and route sweep`.

---

## Phase 4 exit checklist

- [ ] Every screen/sheet/state in `ui-spec.md` §3.9 and §8 implemented with copy from ARB; navigation and deep links match §9.1.
- [ ] Multi-payer create/edit parity, offline restart/reconnect, conflict notice, left group read-only, invite flow and settle-all integration tests pass.
- [ ] Push permission timing, token registration/unregistration, foreground banner, background/terminated deep link, connectivity/lifecycle triggers verified with fakes; no Firebase secrets/crash when unconfigured.
- [ ] Screen goldens (iOS/Android, reduced motion, 200% text) and ARB completeness/route sweep pass; `flutter analyze --fatal-infos` and coverage gates remain green.
- [ ] `docs/progress.md` updated; no new screens introduced outside the approved design source.
