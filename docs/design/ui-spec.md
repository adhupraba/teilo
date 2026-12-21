# Teilo — Kern Glass UI specification

Status: design source v1 (2026-12-19) — **approved by the owner (2026-12-19)** · Direction:
**Kern Glass, groups-first** (owner pick, review 3) · Platforms: Android + iOS, phone-first
portrait, dark only
Visual reference: [`mockup/index.html`](mockup/index.html) (open it in a browser; use the
**Screen / state** picker, **iPhone · iOS 27 / Android** toggle, glass style, reduce motion and
**Replay boot**) · Stills: [`screens/`](screens/)
Tokens: [`theme-tokens.md`](theme-tokens.md) · Design spec:
[`../superpowers/specs/2026-12-19-teilo-design.md`](../superpowers/specs/2026-12-19-teilo-design.md)

**Authority.** This file is the UI contract. The mock-up is the visual reference; if this spec
and the mock-up disagree, this spec wins and the mock-up is fixed in the same change. Every new
screen, sheet, state or transition is added to both this file and the mock-up before it is
built. Visual detail (colours, type, spacing, radii, motion curves) comes from
`theme-tokens.md`, never from ad-hoc literals.

Legend: **[Owner]** owner decision · **[Call]** designer's call · **[Verify]** confirm at
implementation.

---

## 1. Principles

1. **Money is always right and never misleading.** One currency per group. Every amount is an
   integer in the currency's minor units; formatting and parsing never use floats. Money is
   never summed, converted or compared across currencies on any screen. Currency-free counts
   (e.g. "2 groups owe you") are allowed; cross-currency money totals are not.
2. **Groups-first flow.** Groups is home. Add expense, Balances, Settle up and Stats live only
   inside a group. Friends shows one balance chip per currency; Activity is the cross-group
   event feed; Account holds settings and auth.
3. **Instant and local-first.** Every screen renders from the local database. Saves commit to
   the local DB within one frame and show a pending marker until the server acknowledges. No
   blocking spinners after first boot; sync runs in the background.
4. **Kern Glass craft.** Swiss bento ledger surfaces (graphite, paper, signal tangerine, acid,
   rose, Archivo/Inter Tight/JetBrains Mono) with Liquid Glass only on chrome (nav, FAB, keypad,
   overlays). Motion is token-driven, interruptible, reduced-motion aware.
5. **Honest state.** Offline, syncing, pending, rejected edits and left groups are visible in
   plain language. Rejected edits are not silently kept: the server version becomes current and
   a non-blocking notice names the actor and says the edit was not applied.
6. **Accessible and open.** Dark-only, WCAG AA contrast, 48 dp targets, 200 % text scale,
   reduced motion, semantics on every interactive element and money figure. No telemetry, no
   analytics, no ads. English only at launch but all strings go through ARB from day one.

---

## 2. Information architecture and navigation

### 2.1 Tab shell (four tabs)

| Tab | Root screen | Primary purpose |
|---|---|---|
| **Groups** | Groups home | List open and settled groups with your balance in each group's currency; create a group; open a group |
| **Friends** | Friends | Everyone you share an active group with; per-currency pairwise balance chips; friend detail |
| **Activity** | Activity | Cross-group feed with a per-group filter; deep links into group/expense |
| **Account** | Account | Profile, notifications, sync status, server, left groups, about, sign out, delete account |

Tab bar is visible **only on tab roots** (`Groups`, `Friends`, `Activity`, `Account`).
Pushed screens hide it. There is **no global add button** and no global Insights tab.

### 2.2 Route map

```
Boot ─┬─ signed out ── Welcome ─┬─ Sign in ──┬─ Check email (if verification required)
      │                         │            ├─ Forgot password ── Check inbox
      │                         │            └─ Reset password (from deep link) ── Password updated
      │                         ├─ Sign up ── Check email
      │                         └─ Server address (quiet entry)
      └─ signed in ── Tab shell (Groups · Friends · Activity · Account)

Groups tab stack
  Groups home ─┬─ New group sheet
               ├─ Group detail ─┬─ (tab) Expenses · Balances · Payments
               │                ├─ Add expense sheet / Edit expense sheet
               │                ├─ Expense detail ─┬─ Edit expense sheet
               │                │                 ├─ Delete confirm sheet
               │                │                 └─ Comment composer
               │                ├─ Settle up ─┬─ Record one payment sheet
               │                │             └─ Record a payment (custom) sheet
               │                ├─ Group stats
               │                └─ Group settings ─┬─ Members & invites ─┬─ Share/invite sheet
               │                                    │                    └─ Add known member sheet
               │                                    └─ Confirm sheet (leave / delete group)
               └─ Left groups (Account → Left groups) ── Left group detail (read-only)
Friends tab stack
  Friends ── Friend detail ── Shared group (opens Groups branch group)
Activity tab stack
  Activity (filter by group) ── Group / Expense detail
Account tab stack
  Account ─┬─ Profile edit
           ├─ Notification settings
           ├─ Sync status sheet
           ├─ Server address (signed-in variant with warning)
           ├─ Left groups ── Left group detail (read-only)
           ├─ About
           ├─ Sign out sheet (only when unsynced changes exist)
           └─ Delete account confirm sheet

Invite deep link (App Link / Universal Link) while signed in:
  Join group preview ─┬─ Join → Group detail
                      └─ Not now → Groups
  Expired / revoked / exhausted → Invite expired error
```

### 2.3 Platform navigation

**iPhone — iOS 27 Liquid Glass [Owner; verify shipping OS]**
- Floating glass tab capsule at `left/right 18`, `bottom 28`, height 66 px, four tabs with icon +
  mono label. Lighter dark glass with a defined dark rim and bright top specular; the selected
  tab rests on a **darker** glass lens (iOS 27 dark-mode behaviour, reversed from iOS 26).
- On scroll down > 34 px, the capsule condenses to 236×54 px and hides labels (icons only).
  Expanding on scroll up restores labels; state is local to the root screen and resets on tab
  change.
- Must be checked at iOS 27's system transparency slider (clear, default, tinted) and with
  Reduce Transparency / Increase Contrast: `liquid` (default), `tinted`, `solid` (Reduce
  Transparency), `contrast` (Increase Contrast) glass recipes. Selected tab remains legible in
  all four; contrast mode uses paper lens + ink active label.
- Dynamic Island and home indicator are system chrome; content starts at 62 px top. Safe-area
  insets respected (notch/landscape).
- On-screen keyboard pushes sheet content, never the device frame.

**Android — custom Kern bar [Owner; not Material default]**
- Glass bar `left/right 12`, `bottom 22`, height 76 px, radius 28 px, four equal tabs, each with
  icon + mono label. Selected tab: signal-tinted capsule behind the icon, signal icon, paper
  label. Unselected: 78 % paper.
- Hides on scroll down (scrollTop > 70 and delta > 3): `translateY(140%)` + fade over 400 ms
  emphasized; shows on scroll up (delta > 3) or near the top (< 40 px). Bar is visible on tab
  roots only.
- Gesture bar/nav insets respected; edge-to-edge dark system bars; no Material splash/ripple.
- Android system back: pops pushed route; on a tab root, follows platform back (exit/home);
  sheets dismiss before navigating.

### 2.4 FAB and modal rules

- **Add expense** is a floating Signal glass button inside a group only, on Expenses and Balances
  tabs: circle 62×62 on iOS; rounded square 64×64 (radius 20) on Android; `right 18`,
  `bottom 32` iOS / `28` Android. Hidden on Payments tab, in group settings/members/stats/settle,
  and in a left (read-only) group. Not present on any tab root.
- Full sheets (add/edit expense, new group, invite/share, add member, custom payment) rise from
  the bottom: iOS top offset 54 px, radius 32 px top; Android full height, radius 0, top padding
  34 px (status bar), grabber hidden. Scrim `rgba(0,0,0,.38)`; stage behind is dimmed (and on iOS
  scaled down to `.915` with radius 32 for modal sheets). Dismiss by scrim tap, Cancel, or drag
  down (spring + rubber-band edges; haptic tick at threshold) **[Call]**.
- Compact sheets (confirm, sync status, sign out, record one payment) are inset 8 px
  left/right/bottom on iOS with radius 38; on Android full-width bottom sheet radius 30 top.
- A sheet opening over the tab shell leaves the tab bar visible but dimmed/disabled behind the
  scrim; modal stack disables back-swipe close behind it.

---

## 3. Global behaviour

### 3.1 Money display

- Each group has exactly one ISO 4217 currency. Every amount on group-scoped screens is in that
  currency. Friends shows one chip/row per currency; if a friend has balances in two currencies,
  both are shown side by side or stacked and never summed. No screen shows a cross-group money
  total or a converted amount.
- Formatting uses the currency's exponent from the pinned fixture (`api/fixtures/currencies.json`):
  USD/EUR/GBP/INR exponent 2, JPY/KRW exponent 0, KWD/BHD exponent 3, CLF exponent 4. Insert the
  decimal separator into the integer's decimal string using locale grouping and the locale's
  symbol placement; never convert to float. Example: `€52.29`, `£30.30`, `¥4,400`,
  `₹1,200.00`, `KWD 12.345`.
- Sign conventions: money in a list/hero carries its meaning with a label (`Owed to you`,
  `You owe`, `Gets back`, `Pays`, `Payment`, `Recorded`). Signed relative amounts use `+`
  for a positive effect on you and `−` (U+2212) for a negative effect: `+€30.00` / `−€15.00`.
  `€0.00` is neutral; never show `−€0.00`.
- Absolute limits: expense amount 1 … 999,999,999,999 minor units; input rejects more decimals
  than the currency exponent allows (`500` only for JPY, up to 3 for KWD).
- Parsing reads the locale decimal separator and strips grouping; keypad input in the app is
  digit-based into minor units (e.g. typing `1 0 0` for EUR shows `€1.00`) with an explicit
  exact-minor-units hint (`EUR · exact cents` / `JPY · whole yen`). No floating point anywhere.
- Dates: expense/payment dates are plain calendar dates (`YYYY-MM-DD`) with no timezone;
  "Today" / "Yesterday" / weekday labels use the device's local calendar. Timestamps (activity,
  last synced) are UTC stored, shown relative or local short date. Dates in list metadata:
  `Today`, `Yesterday`, `14 Dec`.

### 3.2 Sync, offline and pending states

The visible sync contract (design spec §6.5):

| State | Where | Presentation |
|---|---|---|
| **Synced / idle** | Groups header pill; Account Sync row | Pill: acid dot + `Synced`; row `Up to date · last synced just now` |
| **Syncing** | Pill; account row; balance hero; sync sheet | Pill signal border + pulsing signal dot + `Syncing`; hero gets `.sweep` light bar for ~1.1 s; row `Syncing now…`; sheet status `Syncing`, body "Pushing and draining the outbox, then pulling changes…" |
| **Pending (idle with outbox rows)** | Pill; account row; sync sheet; per-row | Pill: signal dot + `N pending`; row `N changes waiting to sync`; pending rows show `Syncing · ` prefix in signal with pulsing dot; expense detail `Saved · syncing` |
| **Offline** | Pill; full-width strip under Groups header; account row; sync sheet | Pill rose border/dot `Offline`; strip `Offline — changes are saved on this device`; row `Offline · saved on this device`; sheet status `Offline` with the same sentence. Writes continue locally; pill does not block |
| **Retrying (error)** | Pill; strip; account row; sync sheet | Pill signal border + pulsing dot `Retrying`; strip `Could not reach the server — retrying in the background.`; row `Retrying · connection issue`; sheet body explains retry. Triggering manual Sync while offline briefly shows `Retrying` then returns to `Offline` |
| **Sync blocked / error notice** | Non-blocking notice toast | e.g. "Couldn't sync. Your changes are safe on this device." with OK/dismiss; never a modal |

- Pending markers clear when the server acknowledges. A manual sync is always safe to retry
  (idempotency keys); no duplicate writes.
- With SSE connected, no polling runs and the open app does not query in a loop; without SSE a
  30 s foreground fallback poll runs only while SSE is disconnected. The UI does not expose
  transport choice; the pill reflects the result.
- Tapping the Groups pill triggers sync (and briefly shows `Syncing`). Account → Sync status
  opens the Sync status sheet (§6.17), whose **Sync now** triggers a manual run. The sheet is
  live: status text updates as sync runs.
- On cold start before the first bootstrap, the Boot screen (§5.1) is the loading state. After
  bootstrap every read is local; there are no skeleton loaders on list/detail screens except
  pull/refresh of an unknown group snapshot or invite preview.

### 3.3 Conflict notice

When a local edit is rejected by the server (409 `conflict_version`, validation rejection, or
membership no longer valid):
- The outbox row is dropped, the server entity/state is applied, and a non-blocking notice
  toast appears at the bottom above the nav/FAB: `role=status`, signal dot, text naming the
  actor where known, `OK` button to dismiss.
- Example: **"Dinner at Time Out Market was changed by Bob; your edit was not applied."**
  Actor names come from local profiles, falling back to `Someone`; when the item cannot be
  resolved locally the copy uses `This item`.
- The rejected payload is discarded; the notice is the only trace. No auto-merge, no dialog, no
  blocking, no "keep mine" action.
- Deleting something already deleted succeeds quietly.
- A membership rejection on a left group drops pending rows for it and uses the same notice.

### 3.4 In-app banner (foreground push)

- Foreground FCM messages show a glass banner at the top of the app (below the status bar; iOS
  top 56, Android 42) with the actor avatar, bold title (`actor · group`), timestamp "now", body
  ("Commented on Dinner at Time Out Market" etc.), and tap target to open the item after sync.
  Normal payloads carry `actor_id`; when it resolves to a cached profile the avatar uses the actor
  and the title is `actor · group`. If `actor_id` is absent or unresolved (legacy/self-hosted
  payloads), the avatar falls back to group initials and the title falls back to the server
  notification title (group name) or app name. Body uses the visible server notification body
  when present; when absent it builds localized ARB fallback copy from the notification type and
  locally cached expense description (`an expense` when unknown; never raw ids). It slides in
  with spring 650 ms, stays ~4 s, slides out 360 ms. No system notification is shown in the
  foreground. Existing banner/notice mock-up surfaces cover these fallback copies (no new visual
  state).
- One banner at a time; a new message replaces the current one. Dismiss by tapping or after
  timeout; the swipe-up gesture dismisses too **[Call]**.
- Deep links from notification/background taps open the group/expense after sync.

### 3.5 Empty, loading and error states

- Empty states use the `.emptyc` card: mono kicker, 13.5 px muted body explaining the next
  action, and one Signal key button where an action exists. They are specified per screen in §5
  and summarised in §8.
- Network-dependent errors (auth/config fetch, invite preview, snapshot fetch, sync) show
  inline retry cards or the notice toast; never blank screens.
- Invite errors have a dedicated full screen (§5.29). Server errors during boot show a retryable
  "Can't reach the server" variant of the Welcome/Boot error with Server address access
  **[Call]**; once the local DB exists the app opens offline to local data.

### 3.6 Reduced motion

`MediaQuery.disableAnimationsOf(context)` (or the mock-up's Reduce motion toggle / OS
`prefers-reduced-motion`) sets all motion durations to zero: boot skips straight to its end
state, route transitions become instant cuts, content rises are skipped, sheets appear without
translation, checks render complete, lists insert instantly, number tweening renders the final
value. State feedback and haptics remain. No animation gates input or navigation. Controllers
are disposed with the route; animations retarget from their current value on interruption.

### 3.7 Accessibility

- Every interactive element is a button/keyboard-focusable control with a visible 2 px signal
  focus ring (offset 2 px). Minimum hit target 48×48 dp even when the visual key is 44 or 34 px.
- Money figures include currency code/name and signed meaning in semantics, e.g.
  "Bob owes you 32 euros and 30 cents in Lisbon Weekend" — the visible label plus the amount.
- Lists read in visual order; section headers are headings; tab bar exposes selected state
  (`aria-current="page"` in the mock-up; `Semantics(selected: true)` in Flutter).
- Text contrast: paper/muted on panel/graphite meets WCAG AA; faint is limited to metadata and
  never used for body copy. Colour is never the only signal for owed/owe/success/danger.
- Text scale to 200 % tested on every screen/sheet; no clipping of amounts or primary actions;
  long names truncate with ellipsis (`.lt`, `.ll`, `.lm`) while amounts stay visible.
- Charts and split bars expose a text alternative; icons are `aria-hidden` with adjacent text or
  an accessible label; destructive actions are labelled ("Delete group", not "OK").
- RTL-safe layout (no left-only padding assumptions); dates/numbers via locale formatters.

### 3.8 Localisation

- Every user-facing string is an ARB key from day one; only `en` ships. ICU plurals for
  "1 group owes you / 2 groups owe you", "1 payment / 2 payments", "1 change / 2 changes".
- Push notification title/body templates are keyed by type (`expense_added`, …) and built per
  recipient `locale` from the server; English text is the launch catalogue.
- Currency symbols/hints follow the pinned currency fixture, not translated names where CLDR
  provides them.

### 3.9 Screen inventory traceability

| Design spec §5.2 screen | Mock-up jump key / path | Spec section |
|---|---|---|
| Boot/splash | default load / Replay boot | §5.1 |
| Welcome | `welcome` | §5.2 |
| Sign in | `signin` | §5.3 |
| Sign up | `signup` | §5.4 |
| Check email | `checkemail` | §5.5 |
| Forgot password | `forgot` | §5.6 |
| Reset password | `reset` | §5.7 |
| Server address | `server` | §5.8 |
| Groups tab (home) | `groups` | §5.9 |
| New group sheet | `new-group` | §5.10 |
| Group detail (Expenses · Balances · Payments) | `group-expenses`, `group-balances`, `group-payments` | §5.11 |
| Group stats | `stats` | §5.12 |
| Add expense / Edit expense | `add-expense`, `edit-expense` | §5.13 |
| Expense detail | `expense` | §5.14 |
| Settle up | `settle` | §5.15 |
| Record a payment (one) | lane tap on `settle` | §5.16 |
| Record a payment (custom) | `custom-pay` | §5.17 |
| Friends tab | `friends` | §5.18 |
| Friend detail | tap a friend row in `friends` | §5.19 |
| Activity tab | `activity` | §5.20 |
| Account tab | `account` | §5.21 |
| Profile edit | `profile` | §5.22 |
| Notification settings | `notifications` | §5.23 |
| Left groups | `left-groups`, `left-group` | §5.24 |
| Group settings | `group-settings` | §5.25 |
| Members & invites | `members`, `add-member` | §5.26 |
| Share/invite sheet | `share-invite` | §5.27 |
| Join group preview | `join` | §5.28 |
| Invite expired / error | `join-expired` | §5.29 |
| About | `about` | §5.30 |
| Sync status sheet | `sync-sheet` | §5.31 |
| Sign out sheet | `signout-sheet` | §5.32 |
| Confirm sheet | `confirm-leave` and destructive actions | §5.33 |
| In-app banner | boot demo / foreground push | §3.4 |
| Notice toast | `conflict` | §3.3 |
| Offline / retrying / empty states | `offline`, `retrying`, `empty-account`, `empty-group` | §3.2, §3.5, §8 |

Every list/detail screen also defines loading (first bootstrap only), empty, offline,
syncing/pending, error and content states in §8.

---

## 4. Shared components (built once in `lib/design/components/`)

| Component | Spec |
|---|---|
| **Tile / card** | `bg.panel`, 1 px hairline, radius 22, optional paper variant (`fg.paper` + ink), pressed scale `.985`/background tint. Used for list containers, hero balance, stats cards, settings groups. |
| **Key** | 44 px height, radius 14, 1 px hairline, mono 700 uppercase 10 px, 14 px horizontal padding; `.icon` 44×44; `.sig` Signal fill ink text; `.tall` 54 px radius 17 11 px; `.full` full width; `.sm` 34 px. Press scale .96 (140 ms). Disabled/off uses panel2 + faint, `cursor not-allowed`, no press. |
| **CTA** | Full-width 58 px radius 19 signal fill ink mono 800 11.5 px uppercase with signal glow shadow; press .985; disabled `.off` panel2/faint; success `.done` acid with drawn check; danger `.danger` rose fill. |
| **Text button** | 44 px high; signal 14 px 600; `.quiet` mono muted; `.linkrow` centered full-width secondary action; `.inline` inside copy; `.danger` rose. |
| **Field** | Tile padding `11px 15px 12px`, mono label above, 15 px 600 value; 14–15 px radius; placeholder faint; focus ring signal 2 px offset 2; read-only at 72 % opacity with lock/read-only note. |
| **Search** | 46 px bar radius 15, panel, hairline, 17 px search icon, 14 px input; placeholder faint; live filtering; clear button appears when non-empty **[Call]**; empty search result uses `.empty` line. |
| **Segmented control** | 4 px padding, bg, hairline, radius 17; thumb signal with spring 500 ms; active label ink, inactive muted mono 9.5 px uppercase; disabled states not applicable. Two-option variant (Simplified ↔ Direct) and 3-option group tabs; 4-option split modes. |
| **Toggle / switch** | 50×30 pill track (panel2/default, signal/on), 22 px knob translates 20 px spring 400 ms; accessible `role=switch`/pressed; whole row tappable; no labels on knob. |
| **Checkbox** | 22 px rounded 7 px square; unchecked transparent 1.5 px line2; checked signal fill + ink check with 300 ms spring scale. Used in split participant rows. |
| **Stepper** | Inline −/value/+ pill group (bg, hairline, radius 13); 34 px buttons, mono value min-width 58 px; used for percent/shares/exact split and multi-payer amounts. Press background panel2. |
| **Amount keypad** | Glass panel above sheet bottom: 3-column grid, 3 rows + `00 / 0 / ⌫`; 52 px buttons radius 15; display shows currency symbol + tabular digits with blinking signal caret when active. Header: hint `Typed in cents · always exact` / `Typed in yen · no decimals` + Done signal key. Typing caps 10 digits, strips leading zero. |
| **Avatar** | Initials, deterministic tone (`sig`/`paper`/`acid`/`rose`/`dim`), 38 px/13 radius default, 26/9 sm, 62/20 lg, Archivo 800. Stack overlap −7 px with 2 px panel ring. |
| **Group tile** | 48/15 (lg 64/20, xl 84/26, sm 34/11), tone fill, monogram or curated glyph (plane, home, food, gift, mountain, briefcase, heart, sparkles). |
| **Category code tile** | 38/12 (sm 24/8) rounded tile, 2-letter code, tinted background/border per category tone; `code.inv` on paper/signal. |
| **Balance chips** | Friend list: vertical column of 24 px chips, radius 8, Archivo 96% 800 13 px, acid/rose/muted tints. Friend detail: rows with currency code tile + label + amount. |
| **Split bar** | 10 px pill track, 3 px gaps, participant tone segments, tween width 550 ms spring; optional in add sheet above validation note. |
| **Stat bar** | 8 px track + fill scaleX reveal; leading fill acid, others signal; label + amount + percentage above. |
| **Sync pill** | 38 px pill radius 999, panel/hairline, mono 700 9.5 px uppercase, 7 px dot; variants idle (acid), syncing/pending (signal), offline (rose), retrying (signal pulsing). |
| **Offline / retry strip** | Full-width rounded 14 px card under header, signal-tinted border for offline/retrying, dot + sentence. |
| **Notice toast** | Bottom floating card above nav/FAB, radius 18, `#1B1E25`, signal border, dot + text + OK. `role=status`. |
| **Sheet** | Full sheet / compact sheet / grabber / header (Cancel · title · meta) / scrollable body with bottom padding for keypad + safe area. Focus trap and scrim dismiss. |
| **Empty state card** | Tinted panel tile radius 22 padding 18; mono kicker, 13.5 px muted copy, key CTA. Used across lists/details. |
| **Skeleton** | Only pre-bootstrap/boot bento tiles with shimmer; not used inside list screens after local DB initialises. |
| **Entrance animation** | `.st` wrapper on header/sections with rise 18 px + fade; delay steps `.03–.40s` (d1–d9), once per visit; reduced motion instant. |
| **Banner** | Glass in-app foreground notification banner: avatar 38, title/body, time; spring in/out. |

---

## 5. Screen and sheet specification

Each entry lists purpose, layout (top to bottom), states, interactions and motion. Token names
are from `theme-tokens.md`.

### 5.1 Boot / splash

- **Purpose:** branded boot → ready before the first frame of data; reads saved server URL,
  fetches/caches `/v1/config` and restores auth session.
- **Layout:** Graphite stage with blueprint grid. Bento tile skeleton: large paper tile spanning
  two columns, signal tile and panel tile below, each shimmering a light bar. Bottom wordmark
  `Teilo` (Archivo 125 % 900, 94 px; final `o` signal) with letters rising one by one (stagger
  60 ms). Progress: mono row `Opening ledger` + `NN%`, 4 px track with signal bar scaleX 0→100
  over 1.45 s.
- **States:** normal 2.26 s (1.5 s fill + 750 ms upward clip-path reveal to the next screen);
  reduced motion skips straight to the destination; returning from background does not replay
  boot (only cold start/Replay demo). Offline with existing local DB skips network wait and
  enters the app; no spinner.
- **Motion:** tiles rise 600 ms ease; shimmer 1.1 s linear; wordmark letters spring 800 ms;
  bar 1.45 s ease; exit clip-path `inset(0 0 100% 0)` 750 ms ease.

### 5.2 Welcome

- **Entry:** cold start when signed out; after sign out / server change / account deletion.
- **Layout:** Soft brand row `T` signal square + mono `Teilo · expense splitting`; wordmark
  `Teilo.` (66 px Archivo 110 % 900, dot signal); lede "Split expenses with friends, offline-first,
  in each group’s own currency. Money that is always right."; bento: paper full-width card
  (`One currency per group` / **"Nothing converted, nothing guessed."**) + two mini tiles
  (`Offline first` / **0 ms** / `waits on the network`; signal tile `Exact` / `€` /
  `integer minor units`); primary CTA **Sign in**; tall key **Create an account**; quiet mono
  entry **Server · api.teilo.app**; footer `Open source · MIT` · `No telemetry`.
- **States:** no loading; if config fetch fails offline show inline error strip above CTA with
  Retry + Server address **[Call]**; reduced motion no entrance stagger.
- **Actions:** Sign in → Sign in; Create an account → Sign up; Server → Server address.
- **Motion:** header/content staggered rise; nav-less screen (no tab bar).
- **Deep link:** `/` when signed out.

### 5.3 Sign in

- **Layout:** top bar (back → Welcome, mono `Welcome back`); heading `Sign in` (Archivo 42 px);
  email field (prefilled placeholder, type email, autocomplete); password field (secure entry,
  autocomplete current-password); text link **Forgot password?**; CTA **Sign in**; divider
  `or continue with`; tall keys **Continue with Google**, **Continue with Apple**; swap line
  "New to Teilo? **Create an account**"; note "By continuing you agree to the MIT-licensed
  app’s terms. Teilo has no analytics or tracking."
- **Validation/submit:** inline field validation; button is never a blocking spinner — show
  CTA busy state (label `Signing in…` / dimmed) and inline error card on failure ("Email or
  password is incorrect", "Couldn't reach the server. Check your connection and try again.")
  **[Call]**; on success replace stack with Groups (no boot replay).
- **States:** empty fields (shows helper/validation on blur), invalid credentials error, network
  error, submitting.
- **Actions:** email/password sign-in via `SupabaseAuthGateway`; Google (`google_sign_in` 7.2.0
  → ID token → `signInWithIdToken`); Apple (`sign_in_with_apple` 8.2.0 → identity token + nonce
  → `signInWithIdToken`) **[Verify]**; back to Welcome; links as above.
- **Motion:** push transition; content stagger.

### 5.4 Sign up

- **Layout:** top bar back → Sign in, mono `Join Teilo`; heading `Create account`; fields
  Display name (text, autocomplete name), Email, Password (helper "At least 8 characters");
  hint "We’ll send a confirmation link to your email if the server requires verification.";
  CTA **Create account**; divider; Google/Apple keys; swap line "Already have an account?
  **Sign in**".
- **Behaviour:** creates the Supabase account; if email confirmation is required go to Check
  email, otherwise sign in and enter Groups. Display name is sent as user metadata/first profile
  display name (fallback email local part), avatar colour deterministic. Inline validation for
  email format and password length; duplicate-email error is shown inline ("An account with
  this email already exists — sign in instead.") **[Call]**.
- **States:** empty, invalid, submitting, server/network error.
- **Motion:** push; CTA busy → success transitions to Check email or Groups.

### 5.5 Check email

- **Entry:** after Sign up when the Supabase project requires verification (or resend flow).
- **Layout:** top bar back → Sign in, mono `Step 2 of 2`; centered paper icon tile (92×92,
  envelope icon ink); heading `Check your email`; copy "We sent a confirmation link to
  **alice@example.com**. Open it on this device to finish signing in."; tall key **Resend email**
  (dismissible notice "Confirmation email sent again to …." after tap); text link **Use a
  different email** → Sign in; note "The link opens Teilo through a deep link and returns you to
  your groups. Links expire after 24 hours."
- **States:** sent (default), resend throttled (inline note / disabled 30 s **[Call]**), deep
  link opened while app backgrounded (returns to Groups on auth callback), expired link error
  (inline error + resend).
- **Deep link:** `/auth/callback`.

### 5.6 Forgot password

- **Layout:** top bar back → Sign in, mono `Sign in`; heading `Forgot password`; lede "Enter the
  email you use for Teilo. We’ll send a link to choose a new password."; email field; CTA
  **Send reset link**; text link **Back to sign in**.
- **Sent state:** replaces the form with centered envelope tile, heading **Check your inbox**,
  copy "If an account exists for alice@example.com, a reset link is on its way. Open it on this
  device to choose a new password.", CTA **Back to sign in**. Always show this neutral copy even
  if the email is unknown (no account enumeration).
- **States:** empty/invalid email, submitting, sent, network error inline.
- **Deep link:** `/auth/reset-request` (optional) **[Call]**.

### 5.7 Reset password

- **Entry:** email deep link `/reset-password` (or jump for preview).
- **Layout:** top bar back → Sign in, mono `Reset link`; heading `Reset password`; fields New
  password (at least 8 characters), Confirm password; CTA **Update password**; note "This screen
  opens from the email deep link. If the link has expired, request a new one from Forgot
  password."
- **Success state:** centered paper icon tile with check circle; heading **Password updated**;
  copy "Your password has been changed. Sign in with your new password on this device."; CTA
  **Sign in**.
- **Validation:** passwords must match and meet policy; mismatch notice "Passwords do not
  match."; invalid/expired token error card with **Request a new link** → Forgot password.
- **States:** form, validation error, expired link error, success.

### 5.8 Server address

- **Entry:** quiet Server entry on Welcome/Sign in; Account → Server (signed-in variant).
- **Layout:** top bar back, mono `Connection`; heading `Server address`; lede "Point Teilo at any
  Teilo server. The app reads its public auth config from /v1/config before signing in.";
  Server URL field (type url, autocomplete url, default `https://api.teilo.app`); signed-in
  variant shows a rose-tinted warning card: mono `Before you change the server` / "Changing the
  server signs you out and wipes this device’s local data, including unsynced changes.";
  hint "The hosted instance uses Supabase Auth for identity. To self-host, run one Go binary
  plus PostgreSQL and point this at it."; CTA `Use this server` (signed out) / `Change server`
  (signed in); note "The server address is saved on this device only. Nothing is sent until you
  continue."
- **Behaviour:** validates URL (https required except localhost for dev **[Call]**); fetches
  `/v1/config` and caches `auth.url` + `auth.publishable_key` + limits; failure shows inline
  "Can't reach that server at /v1/config" with retry. Signed-in CTA opens the confirm sheet
  (kind `changeServer`); confirming signs out, wipes local DB/outbox, clears saved auth session
  and lands on Welcome with notice "Server changed. Sign in again." Signed-out flow saves and
  returns to previous auth screen with notice "Server saved. Sign in with an account on this
  server."
- **States:** default, edited, validating, unreachable error, confirm sheet (signed in).

### 5.9 Groups home (tab)

- **Purpose:** the list of groups, latest activity first; the only entry point to a group and New
  group.
- **Header:** left date kicker (`Sat · 19 Dec`, local date) + greeting `Groups`; right sync pill
  (tap syncs) + 44 px icon key `+` (New group). Below header: offline/retrying strip when
  applicable.
- **Currency-free counts:** three mini tiles: **Owed to you** `02 groups` (mv acid), **You owe**
  `01 group` (mv rose), **All square** `01 group` (neutral). These are counts of groups, never
  money totals. Counts are zero-padded 2 digits; labels pluralise (`group`/`groups`).
  Hint below: "Each balance stays in its group’s own currency. Nothing is added up across
  currencies or converted."
- **Open list:** section header `Open · 03` / `Latest first`; tile list rows:
  - 48 px group tile (tone + monogram/glyph)
  - primary name (15 px 700); line 2 last-activity text: e.g. "Bob paid €18.90 for Tram 28
    tickets", "Alice paid €45.00 for Dinner at Time Out Market", "Meera paid you ₹1,200.00"
  - line 3 mono meta: `EUR · 3 members · Today` (currency · member count · short date or `new`)
  - right amount in group currency: `€52.29` with small label `Owed to you` (acid) / `You owe`
    (rose); zero-balance groups show `Settled` / `All square`; a group with no rows shows `—` /
    `Empty`. Row aria-label: "Lisbon Weekend, you are owed €52.29".
  - Row tap opens Group detail (Expenses tab); pressed background tint; new/updated group flash
    1.7 s.
- **Open vs settled:** a group is **open** while your balance is non-zero or it has no rows yet.
  **Settled** groups (net zero with rows) are listed below under `Settled · 01` / `History kept`,
  with dimmed group tiles and `Settled` / `All square`; tapping still opens the full group.
  Left groups never appear here.
- **Empty state:** if there are no active groups (fresh account or none): `.emptyc` card
  **No groups yet** — "Create a group for a trip, a flat or a dinner. Every group keeps its own
  currency and its own ledger — nothing is added up across currencies." + key **New group**.
  Counts section is hidden.
- **Footer:** `Every cent accounted for` · `Local-first`.
- **States:** content, fresh empty, offline strip, syncing sweep on hero? (counts have no hero;
  pill/pending only), pending count in pill, retrying error strip, boot only before first load.
- **Motion:** staggered entrance (header d1, counts d2, hint d2, section d3, list d4, settled
  d5–d6, footer d7); pill dot pulse while syncing/pending; strip fade; tab transition from
  other tabs is iOS scale/blur or Android scale; count numbers static first paint.

### 5.10 New group sheet

- **Entry:** `+` header key on Groups home; empty-state New group; Friends empty CTA.
- **Layout:** full sheet. Header Cancel · **New group** · blank. Body:
  - centered xl preview tile (84/26, live colour + icon/monogram from name)
  - Name field (placeholder `Porto Spring, Flat 12B…`, 1–80 chars, required)
  - Currency header (`Currency` + currency name); search field "Search ISO 4217 currencies";
    3-column grid of currency keys (symbol 17 px + code mono 700 9 px). First run shows six
    common currencies (EUR, GBP, USD, INR, JPY, CHF); typing filters the ISO 4217 fixture by
    code or name (the mock-up ships a sample of 12 currencies; production reads the full pinned
    `api/fixtures/currencies.json`) and shows the fixture list with scroll; no-match line
    `No currency matches “…”`. Tapping selects (signal fill, ink).
  - Hint "One currency per group. Every expense and payment in it uses this currency, and it
    locks once the first expense or payment is added."
  - Icon & colour: 5-column icon grid: Auto (monogram preview) + eight curated glyphs
    (plane, home, food, gift, mountain, briefcase, heart, sparkles); selected tile has signal
    border/tint. Colour swatches: 5 tones (sig, acid, paper, rose, dim), selected ring 2 px
    paper + scale 1.07.
  - Simplify debts toggle row (default on; "Fewest payments when settling up").
  - CTA **Create group** (disabled until name non-empty; `.off`).
- **Defaults:** currency defaults to the last currency used on the device; first run USD
  **[Call]** (the seeded mock-up shows EUR because existing sample groups exist). Colour
  defaults to acid; icon Auto; simplify on.
- **Behaviour:** creates the group locally with creator `owner`, active member, version 1,
  enqueues outbox create, kicks sync; closes sheet (340 ms down) and pushes the new group's
  Group detail (Expenses) where the invite empty state is shown. Android full-height sheet.
- **States:** empty name (CTA off), currency search no-match, icon/colour selected,
  reduced motion (no sheet slide).
- **Motion:** sheet up 600 ms ease/380 ms emphasized; preview tile colour transition 300 ms.

### 5.11 Group detail

- **Entry:** tapping any group row (open, settled, settled-list, friend detail shared group,
  activity row, invite accept, new group creation).
- **Purpose:** the single place for a group's Expenses, Balances, Payments, Stats, settings and
  adding expenses/settlements/comments.
- **Top bar:** back key; centered mono label `Group · EUR` (when left: `Left · read-only`);
  right keys: Stats (pie icon), Settings (ellipsis). For left groups the settings key is
  replaced by a dashed lock key; no Add FAB; read-only bar under top bar:
  `Read-only` / "You left this group. Its history stays on this device."
- **Header:** 64 px group tile (tone + icon/monogram) beside group name (Archivo 84 % 800 34 px)
  and a member avatar stack + mono `3 members` (or `1 member · just you` / `2 members`).
- **Your balance hero (paper? no, panel tile `.bal`):** mono `Your balance` left, right
  `Simplify on` or `Direct IOUs`; huge balance in group currency (48 px Archivo 108 % 800)
  coloured acid if owed / rose if owing / paper if square; subline `Owed to you · 2 people owe
  you` / `You owe · settle from Balances` / `All square in EUR` / `Nothing to split yet`; left
  read-only shows `You left this group · history kept` and amount `€0.00` if square.
  While sync is `syncing` the hero gets the `.sweep` shimmer bar. Balance number tweens old→new
  integer 640 ms ease-out (first paint static).
- **Tabs segmented control (3):** `Expenses` · `Balances` · `Payments`; thumb slides 500 ms
  spring; content rises 420 ms.
- **Expenses tab:**
  - Search bar `Search in {group}` (live filter by description; case-insensitive).
  - When rows exist: day sections (`Today · 19 Dec`, `Yesterday · 18 Dec`, weekday + date);
    each tile list has rows: category code tile, title, meta line `Paid by you · Food & drink`
    (multi-payer: `Paid by you & Bob · …`), pending prefix `Syncing · ` with pulse, right total
    in group currency with your effect subline (`+€30.00` acid / `−€15.00` rose / `Square` /
    `Not involved` / `Just you`). Rows tap → Expense detail. New/updated row flashes acid 1.7 s.
  - Search no-hits: line `No expenses match “…”`.
  - Empty expenses state: `.emptyc` **No expenses yet** — "Share an invite link so people can
    join, then add the first expense with the orange button." + signal key **Share invite link**
    (opens Share/invite sheet). In a left group empty state cannot happen unless history; no CTA.
  - FAB visible on this tab (unless left).
- **Balances tab:**
  - CTA **Settle up · N payments** (or **All square** disabled `.done`; left: **Read-only**).
    If plan empty, disabled. `Record a payment` text link below CTA opens custom payment sheet
    (active groups only).
  - Net list sorted by net descending: member avatar, name (+ `YOU` tag if self), meta `Paid
    {amount}` (total paid out of pocket in group currency); right signed net amount + label
    `Gets back` (acid) / `Pays` (rose) / `Square` (muted). Net row amount `€52.29` / `+€52.29`.
  - Bento two mini tiles: **Spent by you** amount / `Paid out of pocket`; **Total spent**
    amount / `N expenses`.
  - Note "Net per person in EUR. Positive gets money back, negative pays. Each group settles on
    its own."
  - FAB visible on this tab (unless left).
- **Payments tab:**
  - Tile list of recorded settlements newest first: acid `ST` code tile, title `Alice paid Bob`
    (from paid to), meta `{short date} · recorded` (`Today · recorded`, `Yesterday · recorded`,
    `14 Dec · recorded`; with `Syncing · ` prefix and pulsing signal dot if pending), right amount
    with `Payment` label (acid). New and updated rows flash acid 1.7 s. In active groups rows are
    tappable to open the **Edit payment** sheet below; in left groups rows are read-only and not
    tappable.
  - **Edit payment sheet (settlement detail/edit) [Call]:** tapping a payment row opens a full
    sheet with header Cancel · `Edit payment` · mono group currency; lede "Edit or delete this
    payment for {group}. Tap either person to change who paid whom."; a mono signal pending marker
    `Syncing · saved on this device` when the row still has an outbox entry; the same fields as
    the custom payment sheet: tappable flow row with from/to member avatars + mono labels (tap
    cycles active members; distinct required), Amount field label `Amount · {currency}` (decimal
    input, placeholder `0.00`, live preview `{amount} · exact minor units`), Date row (prefilled
    with the payment's date shown as Today / Yesterday / `d MMM`; tap cycles Today/Yesterday),
    optional Note field (placeholder `Cash, bank transfer…`, ≤ 200 chars), and inline rose errors
    ("Enter an amount greater than zero" / "Pick two different people"). Primary CTA **Save
    changes** (disabled until valid) writes a version-gated update locally
    (`base_version` = current row version, pending marker); on success the sheet closes and the
    updated row flashes in Payments. A rose **Delete payment** text action opens the compact
    Confirm sheet kind `deleteSettlement` (§5.33); confirming soft-deletes locally and returns to
    Payments with the row removed. Conflict rejection uses the global server-wins notice flow
    (§3.3). States: prefilled, invalid amount/from=to, pending, saving, delete confirm, reduced
    motion instant sheet. Motion: full sheet up/down; inline error appears; compact confirm sheet.
  - Empty payments state: `.emptyc` **No payments yet** — "When someone pays back, record it
    from Balances → Settle up. Teilo records payments; it never moves money."
  - FAB hidden on this tab.
- **States:** content; empty expenses/payments; search no-hits; pending markers; syncing sweep;
  offline/retrying only shown via global status (Groups pill/Account) and pending markers —
  group header does not duplicate the strip **[Call]**; left read-only; error snapshot fetch
  only when opening an unknown group: inline loading card `Loading group…` while the snapshot
  refreshes, then an inline retry card replacing body with kicker `Group unavailable`, body
  "Couldn't load this group yet. Check your connection and retry." and Retry key.
- **Motion:** push from Groups (iOS 72 px / Android 30 px); header sections stagger d1–d4;
  tab body rise; balance tween; row insert/remove in place with `SliverAnimatedList` and flash;
  search filtering instant; FAB pops in 550 ms spring.
- **Deep links:** `/groups/{groupId}` (Expenses), query/route for `?tab=balances|payments`;
  callers from activity/notification open the relevant tab or expense.

### 5.12 Group stats

- **Entry:** pie/stats key in Group detail top bar; pushed screen inside Groups branch.
- **Layout:** top bar back, mono group name; header row: mono `Group spending`, `Stats` title
  (42 px), right mono `EUR only`; paper hero tile: mono ink `Total spent`, huge amount (56 px
  Archivo 110 %), share badge `33%` + mono ink `your share · €62.61`; card **By category**
  (`N categories`): each row category code tile + label + percentage em, right amount, stat bar
  fill (top item acid, others signal); card **Paid by** (`Out of pocket`): avatar + name +
  percentage, right amount, stat bar; note "Every figure is in EUR, this group’s only currency.
  Teilo never converts between currencies."
- **Behaviour:** computed locally from expenses (no network); excludes deleted expenses;
  category totals in group currency; paid-by uses total paid per member (multi-payer sums each
  payer's amount); your share = sum of your split amounts. Zero expenses: show empty state
  "No spending yet — add the first expense to see stats." **[Call]**.
- **States:** content, empty group, all bars zero (avoid division by zero, show 0 % and flat
  track), currency-only; no global insights or currency switch.
- **Motion:** bars reveal `growX` 850 ms ease on enter; values static/tween 640 ms when updated;
  push/pop transitions.

### 5.13 Add expense / Edit expense sheet

- **Entry:** FAB on Group detail Expenses/Balances (Add); Edit key on Expense detail (Edit,
  prefilled with current state; title `Edit expense`, CTA `Save changes`, date kept). Not
  available in left groups. Add opens as a full-screen modal from the FAB; the Edit sheet is
  hosted by the modal route `/groups/{groupId}/expenses/{expenseId}/edit` so a detail Edit key
  pushes the prefilled sheet and Cancel/Save pops back to the owning screen.
- **Layout (full sheet):**
  - Header Cancel · title `New expense` / `Edit expense` · mono group name + currency
    (ellipsised).
  - Amount paper tile: mono `Amount` left, chip `EUR · exact cents` / `JPY · whole yen`; big
    amount display with signal currency symbol + tabular digits, blinking signal caret when
    keypad active; tapping opens the amount keypad (glass panel from bottom; body gets bottom
    padding 330 px).
  - For field: label `For`, 15 px text input, placeholder "What was it for?" (1–200 chars),
    focus hides keypad. Inline validation if empty on save (or disable CTA) — mock-up uses
    title fallback `Untitled expense` but production validates required **[Call: disable CTA
    until title and amount non-zero]**; ui-spec prefers inline validation not silent default.
    Inline field copy: `Enter what this was for.` when touched/empty and
    `Use 200 characters or fewer.` when over 200 characters. No notes field is shown in this
    sheet; existing expense notes are preserved round-trip on edit (notes are read on Expense
    detail).
  - Meta row 3 tiles: **Paid by** (avatar + name; tap cycles single payer when not multi),
    **Category** (code + label; tap cycles fixed category order), **Date** (Today; tap opens
    date picker; edit shows the kept date as Today / Yesterday / `d MMM`).
  - **Multiple payers** toggle row (`Paid by more than one person`); turning on reveals a payer
    list: each active member row with avatar + name + stepper (− amount +, step 100 minor units)
    where amount is in group currency; validation note ensures payer amounts sum to the total
    (positive payers only; a member with 0 is not a payer): `{amount} left to assign to payers` /
    `{amount} over the total in payers`. Default when enabled: the current single payer has the
    whole total. When on, the Paid by tile shows `Multiple payers` and cycling is disabled.
  - Split header `Split` + count `3 people`.
  - Split mode segmented 4: **Equally · Percent · Shares · Exact** (thumb slides).
  - Participant list tile: rows with checkbox (checked signal), avatar, name, optional
    stepper/value for non-equal modes, right allocated amount (`€15.00` or `—` when excluded).
    - Equally: no steppers; allocator weights 1 for selected active members.
    - Percent: stepper ±5.00 % in basis points (0–10000), value `33.33%`, must sum 10000; note
      `{value} left to assign` / `{value} over 100%` where `{value}` is a percentage such as
      `66.67%`.
    - Shares: stepper ±1 share (0–99 in mock-up; production 0–1,000,000), value `1×`, positive
      sum required; native representation for 2:1:1; zero-sum note `Give someone at least one
      share`.
    - Exact: stepper ±100 minor units (1.00 in 2-decimal currencies, 100 yen in JPY), value
      formatted amount, must sum to total; note `{amount} left to assign` /
      `{amount} over the total`.
    - All modes: at least one participant; amount > 0. Live allocation computed with largest
      remainder in integer minor units; validation note is acid when ok ("Adds up to €45.00 ·
      exact to the cent" / "Adds up to €45.00 · 3 payers" / "Adds up to ¥500 · exact to the
      yen") and rose when invalid. Rose copy precedence: `Enter an amount`, then
      `Pick at least one person`, split-mode error, then payer-sum error.
  - Split bar preview (participant segments by tone, widths tween 550 ms spring).
  - CTA **Save expense** / **Save changes**; disabled `.off` when invalid; busy label `Saving…`;
    saved state turns acid with drawn check and label `Saved`, sheet slides down after ~620 ms,
    returns to Expenses (or stays on Expense detail for edit) with new/edited row flashed;
    pending marker appears; sync kicks in (~2.6 s demo / immediately in app, background).
  - Footer mono faint: "Saved on this device instantly · syncs in the background".
  - Keypad (Add only until Done): glass panel with header hint and Done signal key; 3×4 keys
    (1–9, 00, 0, ⌫); digits append to minor-unit string (cap 10 digits, strip leading zeros);
    exact minor units means no float ever.
- **Edit delete:** Edit sheet has same fields; delete action lives on Expense detail with
  confirm; saving sends full new state + base_version; conflict handled by global notice.
- **States:** empty/invalid amount, invalid title, split validation errors (percent over/under,
  shares zero, exact mismatch, no participants), multi-payer validation errors, saving /
  saved, offline pending, conflict rejection -> server state + notice; reduced motion instant;
  left not reachable.
- **Motion:** sheet up/down; keypad padUp 450 ms; amount digits update immediately; split bar
  tween; segmented thumb spring; validation note color/text instant (no spinner); save check
  draw + sheet exit + row flash + optional hero sweep on sync.
- **Multi-payer ledger:** server validates each payer active, positive amounts sum to total;
  balances allocate pairwise edges with fixed nested loop over ascending user ids; canonical
  allocation recomputed for equal/percent/shares; exact intent validated. See design spec §6.6.

### 5.14 Expense detail

- **Entry:** tapping expense row in Group Expenses, Activity row, or notification/banner deep
  link (after sync).
- **Layout:** top bar back; center mono `Expense · {group}`; right key **Edit** (hidden/replaced
  with lock key in left group). Paper? no — signal hero card (`.dhero`, radius 26): category +
  date tag with ink dot (mono ink) and inverted category code; title (22 px Inter Tight 700);
  huge amount (62 px Archivo 106 % 800 ink); divider; mono ink `Paid by Alice` / `Paid by Alice
  & Bob`, right sync label `Synced` / `Saved · syncing` / `Read-only`.
- **Split block:** card with header `Split equally` (or Split by percent/shares/Exact amounts) +
  `3 participants`; split bar; participant rows: avatar, name + small extra (`paid €45.00`,
  `· 33.33%`, `· 1×`, `· 2×`), right amount; total row dashed border: mono `Total` + amount in
  signal. Participants who paid show `paid {amount}`; percent rows show their basis-point share
  as `· 33.33%`, shares and equal rows show `· {n}×` (`1×` equal), and exact rows show only the
  paid extra when present. Multi-payer participants show their own `paid` amount; the split
  header and payer tag reflect all payers. Participant order follows the group member list, then
  any legacy split ids sorted.
- **Note block:** card mono `Note` + 14 px note text (if present).
- **Comments block:** card header `Comments` + count `01` (zero-padded two digits); comment rows:
  avatar + bubble (bg radius 5/16/16/16; name 12 px bold + mono when; body 13 px). Own comments
  show inline `Edit` and `Delete` text actions; other authors' comments never show edit/delete.
  **Edit** swaps the bubble body for a prefilled inline field with `Save` and `Cancel`,
  version-gated by the comment's `server_version`; **Delete** soft-deletes the own comment
  immediately (version-gated, no confirm) and removes it from the list. Pending comments show a
  signal dot + `Syncing` marker in the bubble header until the outbox drains; conflict rejection
  follows the global server-wins notice flow (§3.3). Composer input `Add a comment…` + signal key
  **Post** (active groups only; disabled/no-op when trimmed input is empty, limit 2000 code
  points; hidden for left with note "Comments are read-only after leaving the group."). Posting
  appends locally immediately and is recorded in activity once synced.
- **History block:** card mono `History`; created line: mono local timestamp (activity
  `expense_added` time when cached, otherwise the local expense timestamp) + `You added this
  expense` / `{name} added this expense` + ` · edit syncing` while the expense has a pending
  outbox entry. Activity-derived timeline rows below show mono timestamp + event sentence:
  `{name} edited this expense`, `{name} deleted this expense`, `{name} commented: “{body}”`
  (newest first; `expense_added` is represented by the created line, and unknown activity types
  fall back to `{name} changed this expense`). Older per-expense activity is fetched on demand
  from `GET /v1/activity?expense_id={id}&before={cursor}` and cached in Drift only when the
  list-end footer becomes visible in the viewport (scrolling to the end of history triggers the
  page request; left groups render cached local history only and never request older pages); at
  the list end an inline loading footer shows `Loading older activity…`, and a failed page shows
  `Couldn't load older activity.` + **Retry** (no auto-retry loop; hidden in left groups). Delete
  expense text button (rose) below the timeline opens confirm sheet (kind deleteExpense);
  confirm soft-deletes locally, returns to group Expenses with notice "Expense deleted."; left
  groups hide edit/delete.
- **States:** content, pending sync (`Saved · syncing`), left read-only (lock key instead of
  Edit, hidden Delete, comments input replaced with read-only note, hero sync label
  `Read-only`, local cached history only with no older-page request or retry footer), comment
  empty (Post disabled/no-op), edit/delete own comments and pending markers, older history
  visibility-triggered loading/error/retry and cached rows, error if deep-linked expense
  missing locally (fallback: fetch group snapshot via the group detail provider, then show
  "Expense not found in this group" with Back), edit/comment conflict handled by notice.
- **Shared edit/delete pattern:** the Payments tab's **Edit payment** sheet (§5.11) mirrors this
  detail/edit/delete flow for settlements: prefilled from/to/amount/date/note fields, a
  version-gated **Save changes** action and a **Delete payment** action that opens the same compact
  Confirm sheet (kind `deleteSettlement`, §5.33).
- **Motion:** push; sections stagger d1–d6; amount hero shared transition from list row (Hero
  with `flightShuttleBuilder`, tabular digits keep width); comment insert rises/fades in; delete
  row remove slides/fades out with height collapse and acid flash (token durations; reduced
  motion collapses instantly); back pop.
- **Deep link:** `/groups/{groupId}/expenses/{expenseId}`.

### 5.15 Settle up

- **Entry:** Balances tab → **Settle up · N payments** (disabled if all square); inside Groups
  branch. Not reachable in left groups.
- **Layout:** top bar back, mono `{group} · {currency}`; title `Settle up` (42 px); lede "Record
  payments people made outside Teilo. Tap one payment to record it alone, or record them all at
  once."; balance/plan card:
  - header `Payment plan` + two-option segmented **Simplified ↔ Direct** (thumb signal, spring
    500 ms). Changing toggle also updates the group's `simplify debts` flag (and syncs).
  - plan note (acid mono): Simplified: `2 payments · saves 1` (or `1 payment` / `already
    minimal`); Direct: `3 direct IOUs · paid as they stand`.
  - payment lanes: each row button: from avatar + name, dashed track with travelling signal dot
    1.9 s loop, to avatar + name, amount right; rows enter staggered 70 ms (`laneIn`). Tapping a
    lane opens Record one payment sheet prefilled.
  - all-square state: mono acid `All square · nothing left to settle` (no lanes; CTA disabled).
    If plan empty, Dock shows `Nothing to record` disabled.
  - `Record a payment…` text link below plan card opens custom payment sheet always.
  - section `Who stands where` + mono group currency; member cards sorted net desc: avatar,
    mono head `You get back` / `You pay` / `Bob gets back` / `Bob pays`; big signed amount
    (colour acid/rose); lines per lane (`from bob` / `to you` + amount) with dot marker.
  - fixed bottom dock gradient + CTA `Record all N payments` (or `Record 1 payment` /
    `Nothing to record` disabled).
- **Record all:** on tap overlay fills screen with graphite `.9`, acid check pops 550 ms and
  draws 500 ms, title `Recorded`, mono `N payments · {group}`; after 1.35 s creates one
  settlement row per payment (today's date, pending), pops back to Payments tab with new rows
  flashed; sync kicks. If the plan empties the group balance to zero, home later classifies it
  as Settled; a toast/notice is not needed — Payments highlights rows and balance tweens to 0.
- **Toggle semantics:** Simplified uses greedy largest-debtor/largest-creditor matching ≤ n−1
  transfers; Direct shows pairwise edges after netting opposite directions. Underlying ledger
  is always pairwise; friend balances and leave rules use pairwise. Changing the flag updates
  `group.simplify_debts` (server settings change event only if it changed; plan says settings
  change activity only for simplify/currency; confirm with design spec §5.1).
- **States:** Simplified, Direct, all square, pending sync on recorded rows, offline (writes
  saved locally, pending), left not reachable.
- **Motion:** push; lanes re-enter on toggle changes; note flips; record all overlay + check
  pop/draw; return pop with row flash; balance tween; reduce motion removes lane/dot animation
  and check draw becomes static success mark.

### 5.16 Record one payment sheet

- **Entry:** tap a payment lane on Settle up.
- **Layout (compact sheet):** grabber; header title `Record a payment` + mono group currency;
  flow row: from avatar + mono `Bob pays`, dashed track with travelling dot, to avatar + mono
  `You`; huge amount 56 px Archivo 110 %; hint mono acid `Suggested by Simplify debts` (or
  `Clears this direct IOU` in Direct); CTA `Record €25.70` (signal); footer note "Records the
  payment · Teilo never moves money".
- **Success state:** acid check circle pop + draw, title `Recorded`, mono `Bob → you · €25.70`;
  auto-closes after ~1.25 s and returns to the group's Payments tab with the settlement row
  flashed/pending; sync kicks.
- **States:** ask, done, exit; offline saves pending; reduced motion instant.
- **Motion:** hsheet up spring 600 ms / out 320 ms; check pop/draw; scrim fade.

### 5.17 Record a payment (custom) sheet

- **Entry:** `Record a payment…` on Settle up; `Record a payment` on Balances tab.
- **Layout (full sheet):** header Cancel · `Record a payment` · mono currency; lede "Record a
  partial or custom payment for {group}. Tap either person to change who paid whom."; flow row
  with tappable from/to member avatars + mono labels (tap cycles members; distinct required);
  Amount field label `Amount · EUR`, text input inputmode decimal placeholder `0.00`, live
  preview `€0.00 · exact minor units`; Date row (Today default; cycles/today/yesterday or opens
  picker); Note optional field (placeholder `Cash, bank transfer…`, ≤200 chars); inline error
  note (rose) if invalid ("Enter an amount greater than zero" / "Pick two different people");
  CTA **Record payment** (disabled until valid); note "Records a settlement in {group} using
  {currency}. Teilo records payments; it never moves money."
- **Behaviour:** parses decimal input to integer minor units using currency exponent (rejects
  more decimals than allowed, never float); creates settlement row with from/to distinct active
  members, positive amount, date; closes sheet, returns to Payments tab with row flashed and
  pending; sync kicks. Partial payments allowed (amount independent of plan).
- **States:** empty/invalid amount, same from/to, valid, saving/pending, offline, reduced
  motion.
- **Motion:** sheet up/down; error note appears inline; success row flash in Payments.

### 5.18 Friends tab

- **Purpose:** everyone you share at least one active group with, with **one balance chip per
  currency** (pairwise edges across all shared groups; never combined).
- **Layout:** header mono `People you share groups with` + greeting `Friends`; search bar
  `Search friends` (live filter by name); section `Your friends · 07` / `Per currency`; tile
  list rows: avatar, name, meta shared group names joined by ` · ` (ellipsised); right `.chips`
  vertical column: `.bchip` per non-zero currency formatted signed (`+€32.00` acid, `−¥3,050`
  rose) or a single muted chip `Settled`; tap row → Friend detail.
- **Empty states:** fresh/no friends: `.emptyc` **No friends yet** — "Friends are everyone you
  share an active group with. Create a group and invite someone to get started." + key **New
  group**; search no-match: line `Nobody matches “…”`.
- **Note:** "One chip per currency: positive means they owe you. Tap a person for their shared
  groups. To settle up, open the group the balance belongs to."
- **States:** content, search results/no-match, blank, offline (local data still shows; sync pill
  only on Groups/Account), pending not shown here; loading only boot.
- **Motion:** tab transition; content stagger (header d1, search d2, section d3, list d4).

### 5.19 Friend detail

- **Entry:** tap a friend row in Friends.
- **Layout:** top bar back, mono `Friend`; profile tile (avatar lg, name, mono `N shared
  groups`); section `Pairwise balances` / `Per currency`: tile list one row per currency with
  currency code tile (`EUR` acid code), currency name, sub `Owes you` / `You owe` / `Settled`,
  right signed formatted amount colour-coded. If no nonzero balances: `.emptyc` **No open
  balance** — "You are all square with Bob across every shared currency."; note "One row per
  currency. Nothing is combined across currencies. To add an expense or settle up, open one of
  the shared groups."; section `Shared groups` + count; tile list of group rows (same row
  anatomy as Groups home: tile/name/last/meta/your balance in that group's currency) tapping
  opens Group detail.
- **Behaviour:** pairwise balance aggregates `direct` pairwise edges for friend↔you across each
  currency; shared groups are active groups only (left excluded); no add/settle action here
  (must open a shared group).
- **States:** balances, all-square empty, shared groups non-empty (always ≥1 because friend
  came from a shared group), offline local.
- **Motion:** push/pop; content stagger.

### 5.20 Activity tab

- **Purpose:** global event feed with per-group filter; every event deep-links to its group or
  expense.
- **Layout:** header mono scope (`All groups` or selected group name) + greeting `Activity`;
  horizontal filter chips row (`.fchips` scrollable): `All` + one per active group name;
  selected chip signal fill/ink; day sections (Today/Yesterday/weekday) with tile list rows:
  actor avatar sm, primary text event sentence, mono meta group name (+ quoted comment text for
  comments; `· payment` for settlements), right amount + signed subline for your effect
  (`+€30.00` acid / `−€18.00` rose / `Square` / `Not involved`) or blank for comments/member
  events; pending settlement sub `Syncing` signal. Settlement rows show `{from} paid {to}` as the
  sentence with the amount on the right; the effect subline is `+amount` when you paid,
  `−amount` when you received and `Not involved` otherwise, replaced by `Syncing` while a local
  settlement is still pending in the outbox. Pending local settlements are shown optimistically
  until the server activity row arrives and replaces them (no duplicate row).
- **Event types & row copy:** actor names resolve from cached `PublicProfile`s (`You` for the
  viewer; fallback `Someone` when the profile is missing); viewer initials still come from the
  cached profile name so the avatar shows e.g. `AL` beside `You`. Row avatar identity is the
  named person for the event: the actor for expenses/comments/settings, the payer
  (`from_user_id`) for settlement rows, and the payload `user_id` for member joined/left (so an
  owner removing David shows David's avatar, not the owner's). Expense added ("Alice added
  Dinner at Time Out Market"), expense updated ("Bob updated …"), expense deleted ("Bob deleted
  …"), settlement recorded ("Alice paid Bob" + amount / meta `· payment`), comment added ("Bob
  commented on …" / meta includes `· “Same table on Sunday? I can book it.”`; the local expense
  description is used, falling back to `an expense`), member joined ("Bob joined Lisbon
  Weekend"), member left ("David left Lisbon Weekend", named from the payload `user_id` even
  when an owner removed them), group settings changed only for simplify/currency ("Alice turned
  on/off Simplify debts" / "Alice changed the currency to EUR"; if both change in one event the
  currency sentence is shown); group created, name/icon/colour edits and unknown activity types
  do not render a feed row **[Call]**. Locally soft-deleted settlements and their cached
  `settlement_recorded` rows are omitted from the feed immediately and after sync; deleting a
  settlement writes no settlement-delete activity.
- **Empty states:** with `All` selected, a fresh feed with no events across every active group
  shows the `.emptyc` blank card **No activity yet** — "Expenses, payments, comments and group
  changes appear here as they happen, across all your groups." When a group filter is selected
  and no local rows exist for that group, the feed requests that group's latest page
  (`before` empty, `group_id` selected) and shows the loading/error footer until it resolves;
  only an empty resolved page shows the filter no-events line `Nothing in this group yet`.
  Left groups are excluded from rows, chips and read-through.
- **Feed retention:** bootstrap seeds latest 500 globally; `change_log` appends later events;
  older history fetched on demand `GET /v1/activity` and cached locally; scrolling paginates
  older events using the shared `ActivityPager` contract owned by Expense detail (§5.14), with
  the same inline list-end footer copy (`Loading older activity…` / `Couldn't load older
  activity.` + **Retry**). The feed renders lazily as slivers so large local histories only
  mount visible rows and stagger only the first visible batch. Left groups are excluded, as are
  locally deleted settlements.
- **States:** content, filter applied, blank, no events in filter, syncing pending label on
  payments, offline local; pull-to-refresh/sync doesn't block; older-page loading/error retry
  footer.
- **Motion:** tab transition; chips slide; rows enter stagger; tap deep-link push (Groups
  branch).
- **Deep links:** row → `/groups/{groupId}/expenses/{expenseId}` or group/payments.

### 5.21 Account tab

- **Layout:** header mono `Settings` + greeting `Account`; profile tile (avatar lg dynamic tone +
  initials, display name bold, mono email); settings list tile:
  - **Profile** — `Name, avatar colour` → Profile edit
  - **Notifications** — `{n} of 6 types on · {m} muted groups` → Notification settings
  - **Sync status** — live status row (`Up to date · last synced just now` / `Syncing now…` /
    `N changes waiting to sync` / `Offline · saved on this device` / `Retrying · connection
    issue`) → Sync status sheet
  - **Server** — `{host} · change to self-host` (neutral `Checking server…` until the host
    resolves) → Server address (signed-in variant)
  - **Left groups** — `Read-only history` → Left groups
  - **About** — `Version, licences, source` → About
  - account actions tile: **Sign out** — `Unsynced changes are checked first` (opens Sign out
    sheet only if pending > 0; otherwise signs out after draining with a disabled row and
    `Signing out…` while in flight, see §5.32); **Delete account** (rose) — `Anonymises you ·
    group history stays correct` → confirm sheet.
  - footer `Teilo 0.1 · MIT` · `No telemetry`.
- **States:** idle, syncing, pending, offline, retrying, signing out; all local content.
- **Motion:** tab transition; content stagger, sync status text/dot transition 300 ms.

### 5.22 Profile edit

- **Entry:** Account → Profile.
- **Layout:** top bar back, mono Account; heading `Profile`; profile preview tile (avatar lg
  live tone + initials from name, name bold, mono email); Display name field; `Avatar colour` /
  `Deterministic if untouched` + 5 swatches (44 px visual inside a 48 dp hit target; selected
  ring/scale); Email read-only field at 72 % opacity with lock note "Email is managed by your
  sign-in provider. Changing it happens in Supabase Auth, not in Teilo."; note; CTA **Save
  profile**.
- **Behaviour:** display name 1–80 chars; live preview initials/tone (neutral `?` while the
  profile is unavailable); save updates profile locally + outbox (version-gated PATCH /v1/me),
  returns to Account with notice "Profile saved."; a save failure keeps the form open with inline
  "Something went wrong. Try again."; email cannot be edited in Teilo. Avatar colour deterministic
  from user id until changed.
- **States:** form, validation (empty name), saving/pending, save error, offline (saves locally
  pending), reduced motion swatch scale instant.
- **Motion:** push; swatch scale 300 ms spring; save return pop.

### 5.23 Notification settings

- **Entry:** Account → Notifications.
- **Layout:** top bar back, mono Account; heading `Notifications`; section `Push types` / `All
  on by default`: 6 toggle rows: Expenses added ("Someone adds an expense"), Expenses updated
  ("Someone edits an expense"), Expenses deleted ("Someone deletes an expense"), Payments
  recorded ("Someone records a settlement"), Comments ("Someone comments on an expense"),
  Members joining ("Someone joins a group"). Each row button with label + sub + switch; all on
  by default. Note "Push is optional. If this server has no push configured, Teilo still syncs
  when you open it."; section `Muted groups` / `N muted`: one row per active group with group
  tile/name + mute switch (`0 muted` count live); note "Muting a group silences push for it
  without changing your per-type preferences. Activity is still recorded."
- **Behaviour:** toggles update `profile.notification_prefs` / `group_members.muted` immediately;
  per-type push preferences save a full `PATCH /v1/me` with `base_version` through the outbox
  (version-gated per design spec §6.3; a 409 refreshes the profile via `GET /v1/me` with a typed
  notice and restores server state), while group mute writes the non-version-gated group-member
  mute command; server applies preferences at push send time; account summary row reflects count.
  Push permission is requested at a deliberate onboarding moment after the user creates or joins
  their first group, at most once per installation (persisted in `local_meta` even when denied),
  never at cold start (design source §5.1; mock-up assumes granted). If OS notifications are
  denied show an inline hint to open system settings **[Call]**.
- **States:** toggles on/off, muted groups list vs no groups empty line "No groups to mute yet",
  offline local pending, left groups excluded.
- **Motion:** switches spring 400 ms; tab/row press feedback; push/pop transitions.

### 5.24 Left groups

- **Entry:** Account → Left groups; also the destination name displayed in Group settings leave
  confirm copy.
- **Layout:** top bar back, mono Account; heading `Left groups`; lede "You left these groups.
  They no longer appear on Groups, Friends or Activity; the history already on this device stays
  readable."; if none: `.emptyc` **No left groups** — "When you leave a group it appears here,
  read-only."; else tile list rows (group tile, name, last-activity line, meta) with right
  `Read-only` / `Left` muted; note "A left group is read-only: no new expenses, payments,
  comments or invites. The server sends no further changes for it."
- **Read-only group detail (`left-group`):** same Group detail layout with top bar mono
  `Left · read-only`, dashed lock key replacing Settings, read-only bar, no FAB, Settle up CTA
  `Read-only` disabled, balances readable, expense detail hides Edit/Delete and comment
  composer (note "Comments are read-only after leaving the group."), no settings/members.
- **Behaviour:** leaving marks local group `left`; local rows stay until sign-out/wipe; server
  sends no further changes; pending outbox rows for it are rejected and surface as conflict
  notice. Left groups are excluded from home counts/lists, friends, activity and notification
  muted list.
- **States:** list vs empty; read-only detail.
- **Motion:** push/pop; content stagger; lock key static.

### 5.25 Group settings

- **Entry:** Group detail top bar settings key (ellipsis); not available in left groups.
- **Layout:** top bar back, mono `{group} · {currency}`; header mono owner line (`You are the
  owner` / `Bob is the owner`) + title `Group settings`; centered xl preview tile (live name
  code/icon + tone); Name field (live updates tile code/name); `Icon` / `Curated set or
  monogram` 5-column grid: Monogram (shows current code) + 8 glyphs; selected signal border;
  `Colour` 5 swatches; list tile:
  - **Currency · EUR** with code tile `$€¥`; if group has any expense or settlement rows
    (soft-deleted included): sub `Locked · expenses exist` + dashed lock key on right; if empty:
    sub `Change` + small key **Change** that opens a full sheet titled `Change currency` with
    Cancel and the searchable ISO 4217 currency grid; picking a currency closes the sheet and
    immediately queues the update.
  - **Simplify debts** toggle; **Mute notifications** toggle.
  - **Members & invites** row: icon, sub `N members · M active links`, chevron → Members &
    invites.
  - Note "Currency can only change while the group has no expenses or payments at all,
    soft-deleted ones included."
  - section `Danger zone` / `Careful`; tile list:
    - **Leave group** — enabled only when the member's pairwise balance with every other member
      is zero and group has >1 member; disabled otherwise at 42 % opacity with hint `Settle your
      balance in this group first.` / `Delete the group instead — you are the only member.`;
      when enabled hint "History stays readable under Left groups." Tap opens confirm sheet
      (kind leave).
    - **Delete group** (rose) — enabled only for owner and only when no expense/settlement rows
      exist (soft-deleted included); disabled hint `{owner} is the owner.` / `Only available
      before the first expense or payment.` / enabled "Permanently deletes the group." Opens
      confirm (kind deleteGroup).
- **Behaviour:** any active member may edit name/icon/colour/simplify/mute/currency(empty);
  owner-only delete; leave zero-balance rule; leaving moves group to Left groups; deleting
  removes it entirely locally pending outbox delete; changes sync via PATCH /v1/groups/{id} with
  base_version; version conflict notice rule; mutations pending indicator via sync pill/pending
  count. Settings changes for simplify/currency write activity; name/icon/colour sync without
  event [Call].
- **States:** locked vs editable currency, leave enabled/disabled, delete enabled/disabled,
  owner vs member, pending sync, conflict notice, empty group.
- **Motion:** push; live tile colour transition 300 ms; swatch/tile press; confirm sheet slide.

### 5.26 Members & invites

- **Entry:** Group settings → Members & invites; or invite empty-state CTA flows through Share
  sheet.
- **Layout:** top bar back (to Group settings), mono group name, right key **Add** → Add known
  member sheet; header mono owner line + title `Members & invites`; section `Members` + mono
  `N members · roles`; tile list one row per active member: avatar, name + `YOU` tag where self,
  sub `Paid {amount}` (out-of-pocket total), right role badge `OWNER` (acid mono) / `MEMBER`
  (faint); if current user is owner and member is not self, has zero pairwise balance with
  everyone and no expense/settlement history, show small key **Remove** → confirm sheet (kind
  removeMember); note "Any active member can edit any expense. Only the owner can remove a
  zero-balance member; a member may leave only when their pairwise balance with everyone is
  zero."; section `Invite links` / `Revocable`; if no active links: `.emptyc` **No active
  invite links** — "Create a link and share it. Anyone signed in who opens it can join this
  group until it expires or is revoked." + signal key **Create invite link**; else tile list
  one row per active link: acid code tile `LINK`, URL in mono 10.5 px wrapping (`https://teilo.
  app/join/…`) when the link was created on this device, otherwise `Created on another device`
  (no copyable URL), meta `Expires in 7 days · 0 of 10 uses`, key **Revoke**; if active links
  exist, tall key **Create another invite link**; note "Invite links are multi-use (up to 10)
  and expire after 7 days by default. Tokens are stored only as a hash on the server."
- **Behaviour:** create/revoke invites call server endpoints (not synced); revoking shows notice
  "Invite link revoked." and removes row; creating opens Share/invite sheet with new link;
  removing zero-balance member allowed when no history, confirm then removes, notice "Bob
  removed from the group."; Add opens known-person sheet (no directory search/email lookup).
  The server's active invite list (`GET /v1/groups/{id}/invites`) is authoritative on refresh:
  the device-local `local_invites` cache stores URLs only for links created on this device, a
  cached URL is retained only while its id is present and active (not expired or revoked), and
  every other cached row is pruned/marked revoked so a link revoked or expired elsewhere is
  never copyable. Links created on another device show metadata and **Revoke** without a
  copyable URL. **Create another invite link** opens the share sheet in create-new mode, which
  always mints a fresh link (even while a local or cross-device active link exists) so this
  device can hold its own copyable URL; the empty-state **Create invite link** reuses an active
  link only if one appeared meanwhile, otherwise creates one. Opening Group settings also
  refreshes the authoritative active list metadata so its active-link count includes links
  created on another device (offline/failed refresh silently keeps the local cache).
- **States:** owner vs member; invites empty vs list; invite revoked; link created on another
  device; removal eligibility; pending? commands not version-gated; offline mutations queued
  where available (invite create needs server; show offline error notice if offline; revoke
  failure notice `Couldn't revoke the invite link. Check your connection and try again.`); left
  groups inaccessible. Opening Members & invites refreshes the active invite list metadata from
  the server; if that refresh fails it silently keeps the locally cached active links (only
  explicit create/revoke failures show notices). Adding a known member writes the local
  membership + outbox command immediately, closes the sheet, updates the list and shows
  `{name} added to the group.`; it queues offline and is never blocked on the network.
- **Motion:** push; row removal; share sheet slide; notice toast.

### 5.27 Share / invite sheet

- **Entry:** empty group **Share invite link**; Members & invites **Create invite link** /
  **Create another invite link**.
- **Layout (full sheet):** header Cancel · `Invite to group`; centered xl group tile; group
  name (Archivo 90 % 800 26 px); mono row `Invite link` + `Expires in 7 days · 0 of 10 uses`;
  dashed link box with full `https://teilo.app/join/<token>` mono for a local URL, or
  `Created on another device` with its explanatory note when the active link was created
  elsewhere; CTA with copy icon **Copy link** → after copy label **Link copied** (and group
  empty-state button label updates to `Link copied · valid 7 days` while sheet state active);
  tall key **Share link** (system share sheet via `share_plus` 13.3.1); note "Anyone signed in
  who opens this link can join as a member. Links are multi-use (up to 10) and expire after 7
  days by default; revoke any time from Members & invites. The empty-state button reads
  `Link copied · valid 7 days` only while the sheet is open."
- **Behaviour:** refreshes the authoritative server active list and creates a link (default
  7-day expiry, multi-use max 10) only when the group has no active link in default mode;
  create-new mode (from **Create another invite link**) always creates a fresh link; returns
  token; a cached URL is shown only while its id is present and active, so a link revoked or
  expired elsewhere is never copyable; active-link expiry meta rounds positive remaining time
  up to whole days (never `0 days` while active, including under one hour left); links created
  on this device retain their URL across restarts in `local_invites`; links created elsewhere
  show metadata without copyable URL (copy/share keys hidden); copy puts URL on clipboard;
  share opens OS share sheet; link opens app via App Link/Universal Link or fallback page
  `/join/{token}` (static generic page); preview `GET /v1/invites/{token}` requires auth and
  shows Join group preview. Token is 256-bit random, only SHA-256 hash stored server-side.
- **States:** loading `Creating invite link…`; created/copying/copied; created on another
  device (no URL); offline creation error notice "Couldn't create an invite link. Check your
  connection and try again."; copy failure notice "Couldn't copy the link. Try again."; share
  failure notice "Couldn't open sharing. Try again."; revoked/expired elsewhere pruned on
  refresh; reduced motion no slide.
- **Motion:** full sheet slide; copy label swap; notice.

### 5.28 Join group preview

- **Entry:** authenticated deep link `/invite/{token}` (App Link/Universal Link) or signed-in
  `/join/{token}`; not-now returns Groups. If signed out, auth flow runs first then returns here.
- **Layout:** auth-style centered screen: brand row `T` + mono `You're invited`; xl group tile;
  group name 42 px; lede "Bob invited you to join this group."; info tile: row `Members` with
  capped avatar stack (inviter + preview members) + `3 members after you join`; row `Currency`
  `EUR · one currency for this group`; row `Signed in as` email (fallback "your account" when no
  email is available); CTA `Join <group name>`; tall key **Not now**; note "Joining makes you an
  active member. You’ll see expenses, balances and payments in EUR only."
- **Behaviour:** preview fetched via authenticated GET /v1/invites/{token}; join POST
  /v1/invites/{token}/accept adds membership (respects member limit 64, expiry, max uses,
  revocation); on join app fetches group snapshot if unknown, caches, opens Group detail
  Expenses with invite empty state; joining never persists a `local_invites` row (only links
  created on this device are cached there); not now returns Groups; expired/revoked/exhausted
  goes to Invite expired (§5.29) with generic copy and no group/inviter data; unknown token
  (`not_found`) opens the invalid-link variant with Retry; `member_limit_reached` keeps the
  preview open and shows the typed notice; preview fetch/offline failures show the inline error
  card "Couldn't load this invite. Check your connection and try again." with Retry; join
  failures keep the preview and show the inline error card "Couldn't join the group. Check your
  connection and try again." while the Join CTA can be retried.
- **States:** loading preview (`Loading invite…` with a small skeleton/inline spinner allowed
  while network fetch; no blocking if cached?), content, joining (CTA busy label `Joining…`,
  double-tap guarded), error/invite expired, offline error card with retry; reduced motion
  instant.
- **Deep link:** `/invite/{token}`; signed-in `/join/{token}`.

### 5.29 Invite expired / error

- **Layout:** auth-style centered screen: paper icon tile with warning circle; heading "This
  invite has expired"; copy "The link is expired, revoked or has reached its maximum number of
  uses. Ask a group member for a new link."; CTA **Back to Groups**; note "Invite links expire
  after 7 days by default and can be revoked at any time by any member of the group."
- **Generic expired copy:** expired, revoked and exhausted responses (410 and 404 variants)
  return no group, inviter or member data, so the screen never shows an inviter or group name;
  copy always says "Ask a group member for a new link." (`/join-error` renders this variant).
- **Variants:** invalid link (`not_found`) uses the same layout with heading "This invite link
  doesn't work", copy "The link is invalid or no longer available. Ask a group member for a new
  link." and Retry **[Call]** plus Back to Groups; preview network errors keep the inline error
  card with Retry on §5.28. Fallback page `/join/{token}` unauthenticated is static and generic
  (no group name/inviter/member data), only links to the app.
- **States:** error; no group data leaked; token never shown or logged.

### 5.30 About

- **Entry:** Account → About.
- **Layout:** top bar back, mono Account; heading `About Teilo`; paper hero card (`Teilo`,
  `0.1.0`, mono ink `dev build · api.teilo.app`); tile list: Licence (`MIT · source and issue
  tracker in the repository`), Third-party notices (`Flutter · Archivo · Inter Tight · JetBrains
  Mono · Lucide icons · packages` — full licence registry in-app via Flutter licence page and
  bundled font/icon notices), Fonts (OFL 1.1), Privacy (`No telemetry, no analytics, no ads`);
  note about open-source local-first data.
- **Behaviour:** version from `package_info_plus` 10.2.2; third-party notices open in-app
  licence page; source/issue links via `url_launcher` 6.3.3; no network required; About lists
  Teilo's own branding only (no Splitwise names/assets).
- **States:** static content; reduced motion no entrance animations needed.

### 5.31 Sync status sheet

- **Entry:** Account → Sync status row.
- **Layout (compact sheet):** grabber; header `Sync status` + **Done** text button; status tile:
  mono `Status` + pill (same variants as home: Synced / Syncing / Offline / Retrying / N
  pending) and sentence (`Everything is up to date.` / `Pushing and draining the outbox, then
  pulling changes…` / `Offline — changes are saved on this device` / `Could not reach the
  server. Retrying automatically.`); info list tile: **Last synced** `Sat 19 Dec · just now`
  (unset shows `Not synced yet`; older values use `N min ago` / `N hours ago`), **Pending**
  `N changes waiting` with right count; when pending > 0 section `Waiting to sync` /
  `Outbox` list rows: code tile `UP`, item label (expense title / "Alice → Bob"), meta group
  name + `· Edit` (non-settlement mutations) / `· Payment` (settlements); CTA **Sync now**;
  note "Sync runs in the background when connected; with SSE connected no polling runs. Manual
  sync is always safe to retry — every mutation carries an idempotency key."
- **Behaviour:** live updates while sync runs; Done closes; Sync now triggers manual sync (while
  offline shows retrying then returns); pending list reflects outbox coalescing; no cancel sync.
- **States:** idle, syncing, pending (rows), offline, retrying, error notice toast on failure
  ("Couldn't sync. Your changes are safe on this device.").
- **Motion:** hsheet up/down; pill dot pulse; rows update.

### 5.32 Sign out sheet

- **Entry:** Account → Sign out when there are unsynced changes; when none pending, sign out
  drains/starts directly without this sheet (if drain finds nothing). Also used on server change
  confirm words separately.
- **Layout (compact sheet):** grabber; mono kicker `Unsynced changes`; title `1 unsynced change`
  (N changes); body "These changes have not reached the server yet. Sync now, or sign out and
  discard them from this device."; CTA `N change(s) · Sync now`; rose-outlined tall key `Sign
  out and discard N changes`; tall key **Cancel**. When pending drops to 0 after Sync now (or
  if opened with none): kicker `Account`, title `Sign out?`, body "Your changes are synced.
  Signing out clears this device’s local database.", CTA **Sign out**, Cancel.
- **Behaviour:** **Sync now** runs a manual sync; if it completes pending becomes 0 and the
  sheet switches to the clean state (user must still confirm Sign out; no auto sign-out). **Sign
  out and discard** drops pending outbox rows/local pending changes, unregisters device push
  token (best effort), wipes local DB including outbox, clears auth session, lands on Welcome
  with notice "Signed out. Unsynced changes were discarded." **Sign out** clean wipes local DB
  and lands Welcome. Cancel closes.
- **States:** pending, clean, syncing, offline retry (stays pending; discard remains available),
  error notice. A failed sign-out/wipe keeps the session and data, shows inline
  `Couldn't sign out. Your session and data are still on this device.` in the sheet, and
  enqueues the same typed notice for after the sheet closes; a failed manual Sync now shows
  `Couldn't sync. Your changes are safe on this device.` and keeps discard available.
- **Motion:** hsheet; label updates; notice toast.

### 5.33 Confirm sheet

Generic compact sheet reused for destructive/irreversible actions: mono kicker `Please
confirm`; 24 px title; lede body; primary danger CTA (rose fill ink); tall key Cancel; scrim
dismiss.
- **Leave group:** title `Leave {group}?`; body "The group will move to Left groups and become
  read-only on this device. Your history stays."; CTA `Leave group`; on confirm group moves to
  Left groups, lands Groups home with notice `You left {group}.`
- **Delete group:** title `Delete {group}?`; body "This permanently deletes the group. It is
  only allowed while the group has no expenses or payments."; CTA `Delete group`; deletes
  locally (pending outbox delete), lands Groups home with notice `Deleted {group}.`
- **Delete expense:** title `Delete this expense?`; body "The expense disappears from lists and
  balances for everyone. Its history entry stays as deleted."; CTA `Delete expense`; soft
  deletes, returns to group Expenses with notice `Expense deleted.`
- **Delete payment:** title `Delete this payment?`; body "The payment disappears from lists and
  balances for everyone. Its history entry stays as deleted."; CTA `Delete payment`; opened from
  **Delete payment** in the Edit payment sheet (§5.11), soft deletes the settlement locally, closes
  the edit sheet and returns to Payments with the row removed. Balances update immediately from the
  local rows; the payment is omitted from Payments, balances and Activity immediately and after
  sync. No settlement-delete activity is written; the soft-deleted tombstone stays only for sync
  and balances correctness (the confirm copy's "stays as deleted" means that tombstone, not a
  visible Activity row).
- **Delete account:** title `Delete your account?`; body "This is permanent. Your profile is
  anonymised to “Deleted user”, your email and devices are removed, and historical expenses stay
  correct for other members."; CTA `Delete account`; calls DELETE /v1/me, wipes local DB,
  signs out to Welcome with notice "Your account was deleted. Group history stays correct for
  others." Failures keep the session and data; offline/timeout failures show "Couldn't delete
  your account. Check your connection and try again." and server failures show "Couldn't delete
  your account. Try again in a moment."; a successful retry clears the failure notice first.
  Server transaction anonymises profile, clears email, removes devices/preferences, keeps
  historical expenses/memberships, writes account_deletion_jobs row for worker admin deletion
  with retries (design spec §5.1, §6.3).
- **Remove member:** title `Remove {name}?`; body "{name} will be removed from this group. Only
  zero-balance members can be removed."; CTA `Remove member`; removes, notice.
- **Change server:** title `Change server?`; body "Changing the server signs you out and wipes
  this device’s local data, including unsynced changes."; CTA `Change server`; signs out,
  wipes, lands Welcome notice "Server changed. Sign in again."
- **States:** confirm/dismiss; destructive button press scale; reduced motion no slide.
- **Motion:** hsheet up spring/out; confirm action then route transition/notice.

### 5.34 Add known member sheet

- **Entry:** Members & invites top-right **Add**.
- **Layout (full sheet):** header Cancel · `Add to {group}`; lede "Pick someone you already
  share a group with. No directory search, no email lookup."; if none: `.emptyc` **Nobody new
  to add** — "Everyone you share a group with is already in {group}. Invite someone with a link
  instead."; else tile list rows: avatar, name, meta shared group names or `Shares a group with
  you`, right key **Add**; note "Adding a known person makes them an active member immediately.
  They can see the group and its history."
- **Behaviour:** candidates are the union of members of your other active groups who are not
  already in this group and not you; tapping adds membership locally (pending/command), closes
  sheet, members list updates, notice `{name} added to the group.`; server enforces member limit
  64 / membership; offline shows error notice if command cannot queue? Commands queue via outbox
  as mutations with idempotency key **[Call]**.
- **States:** candidates, none, adding, error/notice; left not reachable.

### 5.35 Additional states & flows

- **Notification deep links:** background/terminated FCM notification tap launches app,
  restores session, syncs (pull → Drift), then routes to `/groups/{groupId}`, expense detail,
  or `/groups/{groupId}/payments` for settlements. Left-group or removed-membership targets open
  the read-only Left groups detail (`/account/left-groups/{groupId}`) and enqueue the notice
  "You left this group.". Unknown, malformed, expired or missing targets fall back to Groups and
  enqueue the notice "This item is no longer available." without leaking group data. Signed-out
  taps never route before a session is active.
- **Device notification permission:** requested at a deliberate onboarding moment after first
  group/expense context, never at cold start; denial leaves in-app banner/sync unaffected.
  System notification permission state shown in Notification settings if denied.
- **Sign out/server change:** always tries to drain outbox first; unsynced count sheet as
  §5.32; changing server always signs out and wipes first; signed-out state unregisters device
  (best effort) and wipes local DB including outbox (design spec §5.1/§6.5).
- **Left/removed membership while open:** when the caller's own `group_member` delete row
  arrives, the group becomes read-only/left and leaves home/friends/activity; if currently
  viewing it, show the read-only bar in place; pending rows for it are rejected and surface via
  notice.
- **Version/currency/data errors:** currency locked problem surfaces inline on Currency row /
  notice; `group_not_empty` on delete shows notice; `allocation_mismatch` maps to validation
  note; `not_member` treats resource as gone (left). Action notices use exact copy:
  `member_limit_reached` → "This group has reached its member limit."; `balance_not_zero` →
  "Settle this balance in this group first."; `group_not_empty` → "This group still has
  expenses or payments. It can't be deleted."; `group_currency_locked` → "Currency can't change
  because expenses or payments exist."; unknown failures → "Something went wrong. Try again."
  Server rejections preserve the stable `problemCode` on typed `ValidationRejectedNotice` /
  `ConflictNotice` events so the shared ARB notice formatter can select this copy; local Leave
  group / Delete group confirmations enqueue typed `GroupLeftNotice` / `GroupDeletedNotice`
  events (`You left {group}.` / `Deleted {group}.`). Membership rejections render either
  `You left this group.` (no rejected edit) or `You left this group; your edit was not applied.`
  (a pending edit was dropped); cursor-reset refresh renders `This device was refreshed from the
  server to stay in sync.`; other typed events use the existing §5.2–§5.34 copy, and a manual
  sync failure renders `Couldn't sync. Your changes are safe on this device.`; a failed
  sign-out/wipe renders `Couldn't sign out. Your session and data are still on this device.`.
  Notices are hosted once at the app root so auth/signed-out routes render them too; while a
  compact sheet or dialog is open the root toast is suppressed and its auto-dismiss hold pauses,
  resuming after the modal route closes so notices surface on the underlying screen (failure
  feedback inside a sheet is shown inline).
- **Unknown group snapshot:** if a sync/change row references a group missing locally, client
  fetches `GET /v1/groups/{id}/snapshot` and merges; while fetching show an inline loading card
  in that group screen only (not a global spinner), error with Retry. Direct Group settings and
  Members & invites routes follow the same loading → `Group unavailable` retry card flow when
  their group is unknown or disappears/soft-deletes while open.
- **Account deletion worker:** UI optimistically completes sign-out; backend retries Supabase
  identity delete; user sees no pending state.

---

## 6. Components and patterns — implementation notes

- **Sheet focus and scroll:** when a full sheet is open, background content is inert and
  non-interactive; the sheet body scrolls independently with hidden scrollbars; keypad pads the
  body bottom by 330 px so Save/validation remains reachable; keyboard/accessibility focus
  trapped in dialog, Escape/back dismisses.
- **Input and keyboard:** fields use platform keyboard types (email, url, number/decimal, text);
  focus ring 2 px signal offset 2; labels are real `<label>`/semantic labels; number inputs are
  locale-aware decimal; money display never uses input type number rounding.
- **Lists and keys:** every list row has a stable entity id key; only changed rows rebuild; row
  animations use keyed `SliverAnimatedList` and never replay scroll.
- **Toasts/notices:** one notice at a time, `role=status`, dismiss button; notices never block
  interaction and animate in/out; offline strip is persistent not a toast.
- **Dialogs vs sheets:** no Material alert dialogs; destructive confirmations use the compact
  Confirm sheet; no full-screen blocking progress except boot.
- **Empty/error illustrations:** use the shared icon tile patterns (paper/envelope/warning/check)
  and tokens only.
- **Icons:** Lucide outline; tab icons: groups grid, friends two-people, activity pulse/line,
  account person; category glyphs fixed; no custom raster icons.
- **Navigation chrome:** on pushed routes with a top bar, back key is 44×44 with iOS chevron or
  Android arrow automatically chosen by platform; title centered mono; right action keys match
  height 44.
- **Platform widgets:** no Material default bottom bar; custom iOS capsule and Android Kern bar
  built in `lib/design/components/`; page transitions via `CustomTransitionPage` with tokens;
  use `animations` package only where shared-axis matches tokens.

---

## 7. Copy catalogue (English launch, ARB keys)

Mono/labels and buttons use uppercase styling in the UI; the ARB string is sentence case. Key
strings used in the mock-up and spec (non-exhaustive; add keys for every string during
implementation):

| Context | Copy |
|---|---|
| Sync pill | `Synced`, `Syncing`, `Offline`, `Retrying`, `{n} pending` |
| Offline strip | `Offline — changes are saved on this device` |
| Retry strip | `Could not reach the server — retrying in the background.` |
| Conflict notice | `{item} was changed by {actor}; your edit was not applied.` |
| Groups hint | `Each balance stays in its group’s own currency. Nothing is added up across currencies or converted.` |
| Groups counts | `Owed to you`, `You owe`, `All square`, `group`/`groups` |
| Groups list | `Open · {n}`, `Latest first`, `Settled · {n}`, `History kept`, `Owed to you`, `You owe`, `All square`, `Settled`, `Empty` |
| Empty groups | `No groups yet` / `Create a group for a trip, a flat or a dinner. Every group keeps its own currency and its own ledger — nothing is added up across currencies.` / `New group` |
| Group balance | `Your balance`, `Simplify on`, `Direct IOUs`, `Owed to you · {n} people owe you`, `You owe · settle from Balances`, `All square in {currency}`, `Nothing to split yet` |
| Group tabs | `Expenses`, `Balances`, `Payments` |
| Empty expenses | `No expenses yet` / `Share an invite link so people can join, then add the first expense with the orange button.` / `Share invite link` |
| Empty payments | `No payments yet` / `When someone pays back, record it from Balances → Settle up. Teilo records payments; it never moves money.` |
| Settle | `Payment plan`, `Simplified`, `Direct`, `{n} payments · saves {n}`, `{n} payment · already minimal`, `{n} direct IOUs · paid as they stand`, `Who stands where`, `Record all {n} payments`, `Nothing to record`, `All square · nothing left to settle`, `Record a payment`, `Edit payment`, `Save changes`, `Delete payment`, `Recorded` |
| Add expense | `New expense`, `Edit expense`, `Edit`, `Amount`, `{currency} · exact cents`, `{currency} · whole yen`, `For`, `What was it for?`, `Enter what this was for.`, `Use 200 characters or fewer.`, `Paid by`, `Multiple payers`, `Paid by more than one person`, `Category`, `Date`, `Split`, `{count} people`, `Equally`, `Percent`, `Shares`, `Exact`, `Adds up to {amount} · exact to the cent`, `Adds up to {amount} · exact to the yen`, `Adds up to {amount} · {count} payers`, `{value} left to assign`, `{value} over 100%`, `{amount} left to assign`, `{amount} over the total`, `{amount} left to assign to payers`, `{amount} over the total in payers`, `Give someone at least one share`, `Pick at least one person`, `Enter an amount`, `Amount is too large`, `Check the split values`, `Save expense`, `Save changes`, `Saving…`, `Saved`, `Saved on this device instantly · syncs in the background`, `Less from {name}`, `More from {name}`, `Less for {name}`, `More for {name}` |
| Expense detail | `Expense · {group}`, `Edit`, `Paid by {names}`, `Synced`, `Saved · syncing`, `Read-only`, `Split equally`, `Split by percent`, `Split by shares`, `Exact amounts`, `{n} participants`, `paid {amount}`, `· {value}%`, `· {count}×`, `· 1×`, `Total`, `Note`, `Comments`, `Add a comment…`, `Add a comment`, `Post`, `Edit`, `Delete`, `Save`, `Cancel`, `Comments are read-only after leaving the group.`, `History`, `{name} added this expense`, `{name} added this expense · edit syncing`, `{name} edited this expense`, `{name} deleted this expense`, `{name} commented: “{body}”`, `{name} changed this expense`, `Expense deleted.`, `Expense not found in this group`, `Delete expense` |
| Activity pagination (shared with Task 10) | `Loading older activity…`, `Couldn't load older activity.`, `Retry` |
| Friends | `People you share groups with`, `Search friends`, `Your friends · {n}`, `Per currency`, `Settled`, `Nobody matches “{query}”`, `No friends yet` / `Friends are everyone you share an active group with. Create a group and invite someone to get started.` |
| Friend detail | `Pairwise balances`, `Owes you`, `You owe`, `No open balance` / `You are all square with {name} across every shared currency.`, `Shared groups` |
| Activity | `All groups`, `All`, `No activity yet` / `Expenses, payments, comments and group changes appear here as they happen, across all your groups.`, `Nothing in this group yet`, `{name} added/updated/deleted {description}`, `{from} paid {to}`, `{name} commented on {description}`, `{name} joined/left {group}`, `{name} turned on/off Simplify debts`, `{name} changed the currency to {currency}`, `{group} · payment`, `{group} · “{body}”`, `an expense` |
| Account | `Settings`, `Profile`, `Name, avatar colour`, `Notifications`, `{n} of 6 types on · {m} muted groups`, `Sync status`, `Up to date · last synced just now`, `Syncing now…`, `{n} changes waiting to sync`, `Offline · saved on this device`, `Retrying · connection issue`, `Server`, `{host} · change to self-host`, `Left groups`, `Read-only history`, `About`, `Version, licences, source`, `Sign out`, `Unsynced changes are checked first`, `Delete account`, `Anonymises you · group history stays correct` |
| Group settings | `Group settings`, `You are the owner` / `{name} is the owner`, `Icon`, `Curated set or monogram`, `Colour`, `Currency · {code}`, `Locked · expenses exist`, `Change`, `Simplify debts`, `Fewest payments when settling up`, `Mute notifications`, `Silence push for this group only`, `Members & invites`, `{n} members · {m} active links`, `Danger zone`, `Leave group`, `Delete group`, hints as §5.25 |
| Members | `Members & invites`, `Add`, `Members`, `{n} members · roles`, `Paid {amount}`, `Owner`, `Member`, `Remove`, `Invite links`, `Revocable`, `No active invite links` / `Create a link and share it. Anyone signed in who opens it can join this group until it expires or is revoked.`, `Create invite link`, `Create another invite link`, `Expires in 7 days · 0 of 10 uses`, `Revoke` |
| Share sheet | `Invite to group`, `Invite link`, `Copy link`, `Link copied`, `Share link`, `Expires in 7 days · 0 of 10 uses` |
| Join | `You're invited`, `Loading invite…`, `{name} invited you to join this group.`, `Members`, `{n} members after you join`, `Currency`, `{code} · one currency for this group`, `Signed in as`, `your account`, `Join {group}`, `Joining…`, `Not now`, `Joining makes you an active member. You’ll see expenses, balances and payments in {currency} only.`, `Couldn't load this invite. Check your connection and try again.`, `Couldn't join the group. Check your connection and try again.`, `This invite has expired` / `The link is expired, revoked or has reached its maximum number of uses. Ask a group member for a new link.`, `This invite link doesn't work` / `The link is invalid or no longer available. Ask a group member for a new link.`, `Back to Groups`, `Retry` |
| Notifications | `Push types`, `All on by default`, 6 labels + descriptions, `Push is optional. If this server has no push configured, Teilo still syncs when you open it.`, `Muted groups`, `{n} muted`, `Mute this group’s notifications`, `Notifications are turned off in system settings. Open settings to allow push alerts.`, `Open settings` |
| Banner (foreground push) | Server visible `notification.title`/`notification.body`; fallback title actor · group / group; ARB fallback bodies: `Added {description}`, `Updated {description}`, `Deleted {description}`, `Recorded a payment`, `Commented on {description}`, `Joined the group`, `an expense`; time `now` |
| Profile | `How you appear to groups`, `Display name`, `Avatar colour`, `Deterministic if untouched`, `Email · read-only`, `Email is managed by your sign-in provider. Changing it happens in Supabase Auth, not in Teilo.`, `Save profile` |
| Left groups | `Read-only history`, `Left groups`, lede, `No left groups` / `When you leave a group it appears here, read-only.`, `Read-only`, `Left`, read-only notes |
| Auth | `Teilo · expense splitting`, `Split expenses with friends, offline-first, in each group’s own currency. Money that is always right.`, `Sign in`, `Create an account`, `Welcome back`, `Your groups are on this device`, `Email`, `Password`, `Forgot password?`, `or continue with`, `Continue with Google`, `Continue with Apple`, `New to Teilo?`, `Already have an account?`, `Check your email`, `Check your inbox`, `Send reset link`, `Reset password`, `Password updated`, `Server address`, `Before you change the server`, `Use this server`, `Change server`, `Open source · MIT`, `No telemetry` |
| Confirm/sheets | `Please confirm`, `Please confirm` variants §5.33, `Sync status`, `Done`, `Status`, `Everything is up to date.`, `Pushing and draining the outbox, then pulling changes…`, `Could not reach the server. Retrying automatically.`, `Last synced`, `Not synced yet`, `just now`, `{n} min ago`, `{n} hours ago`, `Pending`, `{n} change(s) waiting`, `Waiting to sync`, `Outbox`, `{from} → {to}`, `Sync now`, `Couldn't sync. Your changes are safe on this device.`, `Signing out…`, `Sign out`, `Sign out?`, `Unsynced changes`, `Account`, `{n} unsynced change(s)`, `{n} change(s) · Sync now`, `Sign out and discard {n} changes`, `Cancel`, `Add to {group}`, `Nobody new to add`, `Shares a group with you`, `Add` |
| Notices | `{item} was changed by {actor}; your edit was not applied.`, `This item`, `You left this group.`, `You left this group; your edit was not applied.`, `This device was refreshed from the server to stay in sync.`, `Signed out. Unsynced changes were discarded.`, `Couldn't sign out. Your session and data are still on this device.`, `This item is no longer available.`, `now` |
| Empty/error | `No expenses yet`, `No payments yet`, `No friends yet`, `No groups yet`, `No activity yet`, `No left groups`, `No active invite links`, `No open balance`, `Nobody matches “…”`, `No currency matches “…”`, `Expense not found in this group`, `Can’t reach the server` |

---

## 8. State coverage matrix

Columns: **Loading** (only before first bootstrap / network-dependent snapshots), **Empty**,
**Offline**, **Syncing / pending**, **Error**, **Content**.

| Screen / sheet | Loading | Empty | Offline | Syncing/pending | Error | Content |
|---|---|---|---|---|---|---|
| Boot | branded boot only | n/a | offline with local DB skips network | n/a | can’t reach server + Server address | n/a |
| Welcome/Sign in/Sign up | submit busy on CTA | fields empty | network error inline card | submitting label | invalid/network/duplicate inline | content |
| Check email | resend busy | n/a | resend error notice | resend pending | expired link via Reset | sent state |
| Forgot/Reset | submit busy | n/a | inline network error | submitting | expired token card | form/sent/updated |
| Server address | config fetch validating | n/a | unreachable error + Retry | validating | invalid URL/unreachable/confirm | form |
| Groups home | boot only (no skeleton after) | No groups yet + CTA | pill Offline + strip (local data still shown) | pill Syncing/N pending; rows pending where relevant | retrying strip; notice on sync failure | counts + open/settled lists |
| New group sheet | CTA disabled on empty | search no-match line | creation queued/pending notice if needed | pending row on return | validation inline | form |
| Group detail | boot only; unknown snapshot inline loading card (not blocking) | empty expenses (invite CTA) / empty payments / search no-hits | local data; pending markers; no blocking | pill/pending markers + hero sweep on sync; rows Syncing | snapshot error retry card; conflict notice on rejected edit | tabs content |
| Group stats | local instant | no spending yet empty | local | balance tween/bar update | n/a | charts |
| Add/Edit expense | no loading | validation/disabled CTA | saves locally pending; sync later | saved check → pending row; edit sync label | inline validation; conflict notice after save | form + keypad |
| Expense detail | local instant; missing deep-link fallback; older-history loading footer | missing fallback | local; pending marker | `Saved · syncing`; pending comments | not found / conflict notice / older-history retry footer | detail + comments/history |
| Settle up | local instant | all-square state | local writes pending | lane/CTA updates; row pending after record | conflict notice if group changed | plan/who stands |
| Record one/custom payment | local instant | n/a | saves pending | sheet busy → row pending | invalid amount/from=to inline | form/success |
| Friends | boot only | No friends yet / no-match | local | n/a | n/a | list / friend detail |
| Friend detail | local instant | No open balance | local | n/a | n/a | balances + groups |
| Activity | boot seeds 500; older history inline loading at list end | No activity yet / filter empty | local cached; pending labels | payment Syncing sub | activity fetch error retry footer | feed |
| Account | boot only | n/a | Offline row; server error notice | Syncing/N pending row | retrying row; conflict notice | rows |
| Profile edit | local instant | validation empty name | saves pending | sync pending via pill/notice | inline validation | form |
| Notification settings | local instant | no groups to mute line | local mutation pending | toggle pending if sync needed | permission denied hint | toggles |
| Left groups / left detail | local instant | No left groups | local | n/a | n/a | read-only list/detail |
| Group settings | local instant | n/a | local pending | pending via sync | locked currency/leave/delete disabled; conflict notice | settings |
| Members & invites | invite list local; invite create network | No active invite links | invite create offline error notice | invite create busy | revoke/create errors notice | members + links |
| Share sheet | create if none | n/a | offline notice | created/copied | expired/revoked elsewhere | link sheet |
| Join preview | preview fetch inline loading | n/a | offline error card + Retry | joining CTA busy | expired/revoked/exhausted → §5.29; invalid link Retry; member limit notice | preview |
| Invite expired | n/a | n/a | n/a | n/a | expired/revoked/exhausted generic copy (no group data); invalid link Retry + Back to Groups | n/a |
| About | static | n/a | n/a | n/a | n/a | static |
| Sync status sheet | live | n/a | Offline sentence | Syncing/pending rows | Retrying sentence | status + pending |
| Sign out sheet | live | clean state | remains pending, discard enabled | syncing state | sync failure returns pending | pending/clean |
| Confirm / Add member | local | Nobody new to add | command error notice | pending via sync | error notice | form/list |
| Banner/notice | n/a | n/a | n/a | pending/sync notice variants | retry/conflict/unavailable-target notice | content + fallback copy |

---

## 9. Deep links, notifications and platform integration

### 9.1 Link/deep-link map

| Link / target | Screen | Auth required | Notes |
|---|---|---|---|
| `teilo://` / app scheme `/` | Boot → Welcome or Groups | no | Universal/App Link for `api.teilo.app` / join domain |
| `/invite/{token}` | Join group preview | yes (sign in first if signed out, then resume) | token never logged |
| `/join/{token}` (in-app route) | Join group preview | yes (sign in first if signed out, then resume) | same preview as `/invite/{token}`; token never logged |
| `/join/{token}` (server fallback web page) | Static generic page | no | unauthenticated server page; no group/inviter data; links to app |
| `/auth/callback` | Supabase email confirm | no | returns to app/Groups or Check email flow |
| `/reset-password` | Reset password | no | from Supabase recovery link |
| `/groups/{groupId}` | Group detail (Expenses) | yes | from activity/notification |
| `/groups/{groupId}/expenses/{expenseId}` | Expense detail | yes | from notifications/banner; sync first |
| `/groups/{groupId}/payments` | Group detail Payments tab | yes | from settlement notification |
| `/groups/{groupId}/stats` | Group stats | yes | from group detail stats key |
| `/groups/{groupId}/settings` | Group settings | yes (active member) | from group menu |
| `/friends/{userId}` | Friend detail | yes | from Friends list; left/deleted groups excluded |
| `/join/{token}` while signed in | Join group preview | yes | opens the same preview as `/invite/{token}`; expired/invalid use §5.29; token never logged |

### 9.2 Push notification presentation

- Foreground: in-app banner (§3.4) + trigger sync; **no system notification** (iOS foreground
  presentation options set to none; Android FCM foreground callback suppresses system display).
- Background/terminated: OS displays notification from FCM `notification {title, body}` payload
  (Android channel `teilo_default`, high priority; APNs default sound, `thread-id` = group id);
  data payload `{type, group_id, actor_id, expense_id?, settlement_id?, comment_id?, seq?}`
  where `actor_id` is the acting user (for `member_joined`, the joined user from the payload).
  Tap launches app, restores session, syncs, deep-links after sync; missing/deleted expense or
  unknown/expired targets fall back to Groups with the unavailable notice.
- Notification text is keyed by type and built per recipient locale from templates using actor
  display name, amount and group/expense title (no PII in payload beyond the visible text;
  never log descriptions/tokens/amounts). Foreground fallback templates (type + local cached
  names) live in ARB and are used only when the visible server notification text is absent.
- Platform FCM configuration (Phase 5 build follow-up): release Android/iOS builds must supply
  Firebase project config (`google-services.json` / `GoogleService-Info.plist` or Dart
  `FirebaseOptions`) and the Google Services Gradle plugin when using config files, plus the iOS
  Push Notifications capability/APNs key and `aps-environment` entitlement. Config files are
  gitignored and never committed; builds without them initialize push disabled and continue
  syncing through other triggers. The Android `teilo_default` channel label uses a string
  resource (`notification_channel_default`).
- Types: `expense_added`, `expense_updated`, `expense_deleted`, `settlement_recorded`,
  `comment_added`, `member_joined`; no push for settings changes. Recipients: active members
  except actor, respecting per-type pref + group mute. Push is optional on self-hosted servers
  without FCM credentials; app stays in sync via other triggers.

### 9.3 Permissions

- Push permission requested at a deliberate onboarding moment after first-group create or join
  context, once per installation (not cold start). If denied, in-app banner and sync still work;
  Notification settings offers a hint/link to OS settings. Camera/contacts/location are never
  requested (no features use them).

---

## 10. Motion & interaction test plan

- Golden frames per component at `t=0 / .5 / 1` plus reduced-motion variant (`alchemist`),
  bundled fonts; text-scale 200 % variants for key screens.
- Patrol integration flows: sign-in with `FakeAuthGateway`, create group, add expense in each
  split mode (+ multi-payer), offline edit → reconnect → sync against scripted fake API,
  conflict notice, settle up toggle + record one/all, comment, invite deep link, auth screens;
  real local Drift DB.
- Frame-timing assertions around expense-add → row-insert and group-open (`traceAction`),
  budgets build ≤ 8 ms / raster ≤ 8 ms at 60 Hz on reference devices (Pixel 7a-class 60 Hz,
  iPhone 14 Pro-class 120 Hz ProMotion; emulators only functional).
- Motion is part of Done: a new interactive surface ships with its motion spec here and its
  golden + frame test.
- Reduce motion: all animated durations zero; verify boot, route, sheets, checks, list
  stagger, count-up and split/stat bars. No animation blocks input.
- Interaction tests in the mock-up cover every jump key in §3.9 plus the demo flows in the
  mock-up notes (sync, simplified/direct, record all, add expense with multi-payer, create
  group, settings, invite copy/revoke, add member, custom payment, profile, notifications, sign
  out, server change, auth, conflict dismiss, offline retry, empty account/group, left group).

---

## 11. Open items and verification (design source gate)

- Owner approval of this design source (mock-up + `ui-spec.md` + `theme-tokens.md` + stills) is
  **recorded (approved 2026-12-19)**; the design source is the basis for the detailed
  implementation plan (design spec §7, Phase 1). The verification items below remain to be
  confirmed at implementation time.
- **[Verify] iOS 27** Liquid Glass nav behaviour at shipping OS: transparency slider positions
  (clear/default/tinted) mapped to liquid/tinted/solid/contrast, Reduce Transparency and
  Increase Contrast overrides, selected-tab darker lens, condensing on scroll, safe areas in
  landscape. Fallback recipe is already in `theme-tokens.md` §1.5.
- **[Verify]** exact FCM/APNs foreground presentation options and deep-link behaviour on
  Android/iOS at implementation; no `flutter_local_notifications` needed.
- **[Verify]** Android API 35 emulator Patrol smoke flow in CI (KVM runner); nightly by ADR if
  flaky.
- Curated group icon glyph set and category glyph mapping are finalized in the design source;
  ensure Lucide names match `lucide_icons_flutter` 4.0.5 at implementation.
- Fonts are bundled OFL files (Archivo, Inter Tight, JetBrains Mono); licence text in About
  third-party notices and `docs/design/README.md`; confirm final font binaries in Phase 3.
- Text/copy final pass for ICU plurals and ARB keys happens when ARB files are created in Phase
  3; this spec is the English source of truth.
- Stills under `screens/` are generated from the mock-up with headless Chrome at 2× device
  scale; regenerate them whenever the mock-up changes.

---

*End of UI specification. See [`README.md`](README.md) for authority rules and how to update
the design source, and [`theme-tokens.md`](theme-tokens.md) for all token values.*
