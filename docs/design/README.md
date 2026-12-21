# Teilo — design source

**Direction:** Kern Glass, groups-first (owner decision, 2026-12-19 review 3).
**Status:** design source v1 written 2026-12-19 — **approved by the owner (2026-12-19)** as the
basis for the detailed implementation plan.
**Design spec:** [`../superpowers/specs/2026-12-19-teilo-design.md`](../superpowers/specs/2026-12-19-teilo-design.md)
**Approved product/architecture plan:** `~/.opencode/plan/2026-12-19-teilo-design.md` (owner
workspace; repo copy lives at the spec path above).

This folder is the visual and interaction contract for the Teilo app (Android + iOS, Flutter,
dark-only, local-first). It was ported from the owner-approved claude.ai design canvas
"Teilo — Kern Glass", page *v2 · Groups-first*, and extended to cover every screen, sheet,
state and transition in the design spec — including the auth flow, friend detail, group
settings, members & invites, notification settings, left groups, sync/sign-out/confirm sheets
and the empty, offline, retrying and conflict states the canvas did not yet show.

## What is authoritative

Read in this order when something is unclear:

1. **[`ui-spec.md`](ui-spec.md) — the contract.** Every screen, sheet, state, behaviour, copy,
   navigation rule and motion requirement. If the spec and the mock-up disagree, the spec wins
   and the mock-up is fixed in the same change.
2. **[`theme-tokens.md`](theme-tokens.md) — the token source.** Palette, semantic money colours,
   glass recipes, type ramp, spacing, radii, platform chrome, motion durations/curves and
   accessibility rules. In the app these values live once in `lib/design/tokens/` (a
   `ThemeExtension` + raw Dart constants); a lint rejects colour/radius/duration literals outside
   those token files.
3. **[`mockup/index.html`](mockup/index.html) — the visual reference.** A clickable
   HTML/CSS/JS prototype of every screen and transition for both platforms. It shows the
   intended look and behaviour; it is **not** production code and its sample data is synthetic.
4. **[`screens/`](screens/) — stills.** 2× PNG captures of the mock-up for quick review and
   changelog/review records.
5. **[`../superpowers/specs/2026-12-19-teilo-design.md`](../superpowers/specs/2026-12-19-teilo-design.md) — the approved design.**
   Product scope, architecture, data model, sync protocol, ledger rules, quality gates.

If a new screen, sheet, state or transition is needed: add it to `ui-spec.md` **and** the
mock-up first, add its still, list it here, then implement. Do not build from the mock-up alone.

## Files

```
docs/design/
├── README.md            this file — authority rules, how to use the mock-up
├── ui-spec.md           the UI/interaction contract (all screens, sheets, states, motion, copy)
├── theme-tokens.md      colours, glass, type, spacing, radii, motion tokens, platform chrome
├── mockup/
│   ├── index.html       page shell + notes + <template id="app-tpl"> app markup
│   ├── styles.css       app styles scoped under .tl + presentation shell under .pg-*
│   └── app.js           small template runtime + prototype logic (data, ledger, screens)
└── screens/
    ├── ios/             45 stills (iPhone · iOS 27 Liquid Glass), 780×1688 @2x
    └── android/         16 stills (Android Kern bar), 780×1688 @2x
```

Mock-up source notes:

- The markup uses a tiny runtime in `app.js` — `{{holes}}`, `<sc-if>`, `<sc-for>` and
  `onClick/onChange/onFocus/onScroll` handlers — so the prototype runs from `file://` with no
  build step. The DOM is patched in place so scroll position and focus survive updates.
- `styles.css` variables under `.tl` mirror `theme-tokens.md`; modify both together (and later
  the Dart token files).
- Fonts load from Google Fonts **in the mock-up only** (Archivo, Inter Tight, JetBrains Mono —
  SIL OFL 1.1). The app bundles the OFL font files as assets and never uses `google_fonts` at
  runtime. Icons in the mock-up are simple inline SVGs mirroring the Lucide set (ISC) used by
  the app (`lucide_icons_flutter` 4.0.5).
- All people, groups, amounts, emails and links are synthetic. No personal data lives here.
  No Splitwise names, logos, icons or assets appear anywhere.

## Opening the mock-up

Open `docs/design/mockup/index.html` in a desktop browser (Chrome/Chromium recommended).
No server is needed; `file://` works (internet is needed only for the Google Fonts link).

Page-shell controls (left notes panel on desktop, below the device on narrow screens):

- **Screen / state** picker — jump straight to any screen, sheet or state without clicking
  through the app. Jumping remounts the prototype with clean sample data.
- **iPhone · iOS 27 / Android** — swaps device chrome (Dynamic Island + home indicator vs
  punch-hole + gesture bar), the iOS 27 Liquid Glass tab capsule (condenses on scroll) and the
  custom Android Kern bar (hides on scroll down).
- **Glass style** — Liquid (default), Tinted, Solid, Contrast (mirrors iOS 27 transparency
  slider / Reduce Transparency / Increase Contrast).
- **Reduce motion** — sets all durations to zero (instant cuts, static checks, no stagger).
- **Replay boot** — replays the branded boot → ready loading sequence.

URL parameters for deep-linking a review state (used by the still generator):
`?platform=ios|android`, `?jump=<key>`, `?glass=liquid|tinted|solid|contrast`, `?rm=1`.
`#android` at the end of the URL also opens the Android preview. The jump keys are listed in
`ui-spec.md` §3.9.

### Try these flows

1. Boot → **Groups** home. Watch the bento tiles, wordmark and progress bar; replay with the
   **Replay boot** button.
2. Tap the **Synced** pill (or **Sync status** from Account) → syncing sweep → synced. Use the
   **Offline** state in the picker to see the offline pill, strip and pending row; tap the pill
   while offline to see **Retrying**.
3. Open **Lisbon Weekend** → **Balances** → **Settle up** → toggle **Simplified ↔ Direct**
   (watch the note flip between "2 payments · saves 1" and "3 direct IOUs · paid as they
   stand", and lanes re-enter) → **Record all 2 payments** → the plan clears, rows flash and the
   group moves toward Settled. Also try **Record a payment…** for a custom/partial payment, or
   tap a lane for the one-payment sheet.
4. Add an expense: **+** FAB in a group → amount keypad → title → **Multiple payers** (payer
   steppers) → **Equally / Percent / Shares / Exact** (live preview, validation note, split
   bar) → **Save expense** → busy → acid check → row inserted and flashed. In **Tokyo 2027**
   the amount is whole yen (no decimals).
5. Create a group: **+** on Groups header (or **New group** in an empty state) → name, searchable
   currency grid, icon + colour, Simplify debts → **Create group** → new group's invite empty
   state → **Share invite link** → **Copy link** / **Share link**.
6. Group settings: open **Group settings** from a group → edit name/icon/colour → locked
   currency on a group with history, editable on a new empty group → toggle Simplify/Mute →
   **Members & invites** → create/revoke links, add a known person → **Leave group** (enabled
   only when the group is settled) → **Delete group** (owner + empty group only).
7. Account → **Profile** (live name/colour), **Notifications** (six push types + muted groups),
   **Sync status**, **Server** (signed-in warning → Change server confirm → Welcome), **Left
   groups** (Barcelona 2025 read-only; open for read-only detail), **About**, **Sign out**
   (clean flow; with pending changes the sheet offers Sync now / discard / Cancel), **Delete
   account** confirm.
8. Auth: open **Welcome** from the picker → Sign in / Create account → Check email / Forgot /
   Reset / Server address. Sign in or continue with Google/Apple lands in Groups.
9. States: **Conflict notice** (dismissible bottom toast), **Empty account** (Groups/Friends/
   Activity empty), **Empty group** (invite empty state), **Invite expired** error, **Offline**,
   **Retrying**.
10. Friends: tap any friend for **Friend detail** with per-currency pairwise balances and
    shared groups. Activity: tap filter chips to scope the feed, then any row to deep-link into
    the group/expense.

## Stills (`screens/`)

Generated from the mock-up with headless Chrome at 2× (`780×1688` PNG per device). Regenerate
them whenever the mock-up changes; keep the filenames stable. No still-generator script is
checked in: capture `#device` at 390×844 CSS px with `deviceScaleFactor` 2 from
`mockup/index.html?platform=ios|android&jump=<key>&rm=1` (hide `.pg-notes`, `.pg-switch` and
`.pg-hint` and remove page padding around `#device` before capturing).

**iPhone (`screens/ios/`, 45):**
`boot`, `welcome`, `signin`, `signup`, `checkemail`, `forgot`, `reset`, `server`, `groups`,
`groups-empty`, `groups-offline`, `groups-retrying`, `new-group`, `group-expenses`,
`group-balances`, `group-payments`, `group-empty`, `group-conflict`, `expense-detail`,
`add-expense`, `edit-expense`, `settle-up`, `record-payment`, `record-one-payment`, `edit-payment`, `confirm-delete-payment`,
`group-stats`, `group-settings`, `members-invites`, `add-member`, `share-invite`,
`confirm-leave`, `join-preview`, `invite-expired`, `friends`, `friend-detail`, `activity`,
`account`, `profile`, `notifications`, `sync-sheet`, `signout-sheet`, `left-groups`,
`left-group-readonly`, `about`.

**Android (`screens/android/`, 16):**
`welcome`, `signin`, `groups`, `group-expenses`, `group-balances`, `add-expense`, `settle-up`, `edit-payment`, `confirm-delete-payment`,
`group-settings`, `members-invites`, `share-invite`, `invite-expired`, `activity`, `account`, `notifications`.

Notable state stills: `boot` (branded loading), `groups-empty` (`empty-account` jump),
`group-empty` (invite empty state), `groups-offline`, `groups-retrying`, `group-conflict`
(notice toast), `left-group-readonly` (read-only detail), `confirm-leave` (compact confirm
sheet), `record-payment` (custom payment sheet), `record-one-payment` (lane sheet), `edit-payment` (settlement edit sheet), `confirm-delete-payment` (`Delete payment?` confirm),
`signout-sheet` (pending changes), `invite-expired` (error screen).

## Screens the canvas did not cover (added here)

The approved canvas covered Groups home, group Expenses/Balances/Payments, Settle up, expense
detail/edit, add expense, new group, Friends, Activity, Account, group stats, the boot
sequence, foreground banner and Simplified ↔ Direct plan. This design source adds:

- Auth and onboarding: Welcome, Sign in, Sign up, Check email, Forgot password, Reset password,
  Server address (including the signed-in change-server warning + confirm).
- Friends: Friend detail with per-currency pairwise balances and shared groups.
- Groups: Group settings (name, curated icon + monogram, colour, locked/editable currency,
  Simplify/Mute toggles, owner/member rules, leave/delete eligibility), Members & invites,
  Share/invite sheet, Add known member sheet, Join group preview, Invite expired error, Left
  groups + read-only group detail, About.
- Account: Profile edit, Notification settings (6 push types + muted groups), Sync status
  sheet, Sign out with unsynced changes, generic Confirm sheet.
- States: offline pill/strip, retrying/error strip, conflict notice toast, empty account,
  empty group, all-square settle state, empty payments, search no-hits, read-only state,
  loading/skeleton boot, pending markers.
- Add expense: multiple payers toggle with payer amounts and payer validation, plus exact
  minor-unit / multi-payer ledger enforcement in the mock-up.
- Activity: per-group filter chips and member-joined event rows.

## Maintenance rules

- **Spec wins over mock-up.** Fix both in the same change; never leave a divergence.
- **Tokens only.** A colour, radius or duration literal outside the token files is a lint
  failure in the app. In the mock-up, add/change it in `styles.css` variables and
  `theme-tokens.md` together.
- **Every interactive surface ships with motion.** New motion is added to `ui-spec.md` and
  `theme-tokens.md` with a reduced-motion fallback and golden/frame tests.
- **No new PII or real data.** Use synthetic names/amounts/links; no Splitwise assets.
- **Version the change.** Keep the design spec, `ui-spec.md`, `theme-tokens.md`, mock-up and
  stills consistent; note the change in the relevant `docs/` progress/ADR record when the
  repo docs skeleton exists.
- **Approval gate.** Owner approval of this design source is required before the detailed
  implementation plan is executed (design spec §7, Phase 1). **Approved 2026-12-19.** Later UI
  changes still update spec + mock-up + stills first.
