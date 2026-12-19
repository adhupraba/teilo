# Requirements

Teilo is an open-source (MIT) expense-splitting app for Android and iOS: a Flutter app, a Go
server and PostgreSQL 19, with identity through Supabase Auth. The approved source is the
[design spec](superpowers/specs/2026-12-19-teilo-design.md) (§2, §5).

## Goals

- **Core split engine:** accounts, groups, members, expenses (equal, exact amounts, percentages,
  shares), multiple payers, categories, dates, notes, comments, activity feed, balances, debt
  simplification per group, settlements, and friends derived from shared groups.
- **One ISO 4217 currency per group.** Different groups may use different currencies; totals are
  shown per currency; no conversion or exchange rates anywhere.
- **Offline-first:** full read and write offline, a durable outbox, deterministic sync and an
  explicit conflict policy (server wins; rejected edits are notice-only).
- **Push notifications:** free FCM for Android and iOS, per-type preferences and per-group mute;
  tapping opens the item.
- **Identity:** Supabase Auth (managed or self-hosted) with email + password, Google and Apple.
- **Groups-first home:** the list of your groups, each with your balance in that group's
  currency, plus currency-free counts (owed to you / you owe / all square). No cross-group
  money totals; spending stats live inside each group.
- **Premium dark UI/UX:** Kern Glass design source, token-only visuals, motion system and
  measurable performance budgets.
- **Engineering standards:** docs-first knowledge base, ADRs, design source + mock-up as the
  visual contract, strict gates, conventional commits.
- **Self-hosting:** one Go binary + PostgreSQL, Docker Compose reference and written setup docs.

## Non-goals (first release)

- Multi-currency inside a group, FX rates or conversion.
- Cross-group money totals on Home or a global Insights screen; per-currency cross-group totals.
- Adding an expense or settling up outside a group (no global add button).
- Direct 1:1 ledgers outside groups (use a two-person group).
- Recurring expenses, receipts/photos, CSV export, payment/bank integrations, reminders/nudges,
  itemised receipt splitting, expense search across groups.
- Web or desktop app; admin dashboard.
- Light theme or theme switcher (dark only).
- Uploaded avatars; custom categories.
- Languages other than English at launch (all strings localised through ARB from day one, but
  only `en` ships).
- Telemetry, analytics, crash reporting.
- Encryption at rest for the local database file.

## Anti-goals (failure even if it works)

- A money bug: rounding drift, split not summing to the total, lost or duplicated expense, or two
  devices showing different balances for the same data.
- Silent data loss: an offline edit discarded without telling the user, or sync stuck with no
  visible state.
- Jank, blocking spinners, or any screen waiting on the network.
- A leak: group data visible to a non-member, or tokens/emails in logs.
- Depending on a paid service to run or self-host.
- Copying Splitwise's name, logo, icons or assets anywhere.

## Scope

- **Accounts and identity:** Welcome, sign in/up with email + password, Google, Apple; email
  verification and password reset; profile creation; one account per device; sign-out with
  outbox drain/discard; server address change; in-app account deletion with anonymisation.
- **Groups:** create with name, currency, icon/colour and `simplify debts`; invite links;
  add known people; group detail (Expenses · Balances · Payments); per-group stats; group
  settings with currency lock once history exists; owner/member roles; leaving to a read-only
  "Left groups" list; limits (64 members, names 1–80 chars).
- **Expenses:** description, amount, category, date, notes, multiple payers, split modes
  (equally, exact, percentages in basis points, shares), live integer preview, edit/delete,
  comments, change history, pending-sync indicator, fixed categories.
- **Settle up:** from a group, Simplified ↔ Direct plan, record one or all payments, custom
  partial payments.
- **Friends and Activity:** per-currency pairwise balance chips for shared-group friends;
  cross-group activity feed with per-group filter, per-expense history and paginated older
  history.
- **Notifications:** six push types, per-type toggles and muted groups; foreground banner and
  background tap deep links.
- **Account:** profile, notifications, sync status, server address, left groups, about, sign out,
  delete account.
- **Offline behaviour:** local-first writes with pending markers, offline pill, automatic sync,
  conflict notices, left-group read-only behaviour.

## Screen inventory

The screen, sheet, state and motion contract lives in the design source:
[`design/ui-spec.md`](design/ui-spec.md) (summary in design spec §5.2). It covers boot/splash,
Welcome, Sign in, Sign up, Check email, Forgot password, Reset password, Server address, Groups
tab, New group sheet, Group detail (Expenses · Balances · Payments), Group stats, Add/Edit
expense, Expense detail, Settle up, Record a payment, Friends, Friend detail, Activity tab,
Account tab, Profile edit, Notification settings, Left groups, Group settings, Members &
invites, Join group preview, Share/invite sheet, Sync status sheet, plus loading, empty, offline
and error states for every list/detail screen.

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §2, §5.
- [UI specification](design/ui-spec.md) and [design source README](design/README.md).
