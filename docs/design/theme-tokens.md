# Teilo — Kern Glass theme tokens

Status: design source v1 (2026-12-19) — **approved by the owner (2026-12-19)** · Direction:
**Kern Glass, groups-first** (owner pick, review 3)
Visual reference: [`mockup/index.html`](mockup/index.html) and [`mockup/styles.css`](mockup/styles.css)
Contract: [`ui-spec.md`](ui-spec.md) · Design spec: [`../superpowers/specs/2026-12-19-teilo-design.md`](../superpowers/specs/2026-12-19-teilo-design.md)

This file is the single written source for colours, surfaces, type, spacing, radii, elevation,
motion and platform chrome. In the app these values exist **once** in `lib/design/tokens/`
(as a `ThemeExtension` plus raw Dart constants) and nowhere else; a test/lint rejects colour,
radius and duration literals outside the token files. The CSS variables at the top of
`mockup/styles.css` are the reference encoding — when a value here changes, update the token
files, the mock-up and the golden stubs in the same change.

Legend: **[Owner]** decided by the owner · **[Call]** designer's call, revisable · **[Verify]**
confirm at implementation (e.g. against the shipping OS).

---

## 1. Palette

Dark only. No light theme, no theme switch.

### 1.1 Core

| Token | Hex / value | Role |
|---|---|---|
| `bg.graphite` | `#0B0C0F` | App canvas, stage background, dark wells |
| `bg.panel` | `#121419` | Cards, tiles, list containers, keys, nav surface base |
| `bg.panel2` | `#191C23` | Nested wells, code chips, pressed keys, disabled CTA |
| `bg.sheet` | `#101217` | Modal sheet surface (add expense, new group, invite) |
| `bg.hsheet` | `#121419` | Compact bottom sheet surface (confirm, sync, sign out, record payment) |
| `fg.paper` | `#F1EEE6` | Primary text and Paper surfaces |
| `fg.ink` | `#0B0C0F` | Text and iconography on paper / signal / acid / rose |
| `fg.muted` | `#AEAB9E` | Secondary text, supporting copy, muted labels |
| `fg.faint` | `#8F8D82` | Tertiary metadata, hints, placeholders, footers |
| `line.hairline` | `rgba(241,238,230,.12)` | Card borders, row dividers, field borders |
| `line.strong` | `rgba(241,238,230,.24)` | Dashed tracks, grabber, strong borders |
| `signal` | `#FF6A2B` | Primary action, selected mode, FAB, brand accent, sync/pending |
| `acid` | `#D8F558` | Positive money (**owed to you**), success check, "settle up" confirmations |
| `rose` | `#FF6B84` | Negative money (**you owe**), destructive actions, offline, danger |
| `paper` | `#F1EEE6` | Paper hero tiles, amount tiles, white keys, hero surfaces |
| `graphite.dim` | `#3A3E48` | Dim group tile / avatar tone |
| `rose.dark` | `#C2324C` | Delta/down badge in chart edge cases (legacy token, kept) |

### 1.2 Semantic money colours

Money colour is never the only signal — every figure also has a label (`Owed to you`,
`You owe`, `Gets back`, `Pays`, `Settled`).

| Meaning | Colour | Example usage |
|---|---|---|
| You are owed / positive | `acid` `#D8F558` on panel; `fg.ink` on acid fills | Home balance `+€52.29`, `Owed to you`, `Gets back`, friend chip `+€32.00` |
| You owe / negative | `rose` `#FF6B84` | `−€4,400`, `You owe`, `Pays`, friend chip `−¥3,050` |
| Square / neutral | `fg.faint` / `fg.muted` | `Settled`, `All square`, `€0.00` |
| Pending sync | `signal` `#FF6A2B` with pulsing dot | `Syncing · …`, `3 pending`, offline strip |
| Success | `acid` `#D8F558` + ink check | `Recorded`, `Saved`, `Password updated`, positive flash `rgba(216,245,88,.28)` |

### 1.3 Translucent tints and overlays

| Token | Value | Use |
|---|---|---|
| `signal.tint12` | `rgba(255,106,43,.12)` | Selected icon tile, soft highlight |
| `signal.tint26` | `rgba(255,106,43,.26)` | Android selected pill fill |
| `signal.border42` | `rgba(255,106,43,.42)` | Selected icon border, pending border |
| `acid.tint07` | `rgba(216,245,88,.07)` | Positive balance chip fill |
| `acid.border30` | `rgba(216,245,88,.3)` | Positive chip border |
| `acid.flash28` | `rgba(216,245,88,.28)` | New/updated row flash |
| `rose.tint08` | `rgba(255,107,132,.08)` | Negative chip fill, offline strip fill |
| `rose.border35` | `rgba(255,107,132,.35)` | Negative chip border, danger card |
| `ink.border` | `rgba(11,12,15,.25)` | Inverted category code border on the signal expense hero |
| `hero.ring` | `rgba(11,12,15,.22)` | Decorative ring on the signal expense hero |
| `hero.divider` | `rgba(11,12,15,.20)` | Divider on the signal expense hero |
| `scrim` | `rgba(0,0,0,.38)` | Sheet scrim |
| `stage.behind.shade` | `brightness(.6)` iOS; `brightness(.62)` Android | Stage behind a modal sheet |
| `grid.line` | `rgba(241,238,230,.035)` | 28 px blueprint grid |
| `glow.signal` | `#FF6A2B` at 16% opacity, 420 px, blur 70 px | Top-left ambient glow |
| `glow.acid` | `#D8F558` at 7% opacity, 420 px, blur 70 px | Bottom-right ambient glow |

### 1.4 Category & avatar tones

Fixed category set (icon code + tone; icons and labels in the design source):

| Category | Code | Tone class | Icon / glyph note |
|---|---|---|---|
| General | `GN` | `code` (neutral panel2) | neutral |
| Food & drink | `FD` | `sig` (signal tint) | cutlery icon |
| Groceries | `GR` | `paper` (paper tint) | basket |
| Transport | `TR` | `acid` (acid tint) | train/ticket |
| Lodging | `LD` | `code` neutral | bed |
| Entertainment | `EN` | `rose` (rose tint) | ticket |
| Shopping | `SH` | `paper` | bag |
| Utilities | `UT` | `acid` | bolt |
| Health | `HE` | `rose` | heart/cross |
| Travel | `TV` | `sig` | plane |
| Fees | `FE` | `rose` | receipt |
| Other | `OT` | `code` neutral | ellipsis |

Avatar tones: `sig`, `paper`, `acid`, `rose`, `dim` (five deterministic initial colours; see
§ui-spec Profile). Avatars are initials on a 38 px/13 px-radius tile (26 px/small, 62 px/large),
`Archivo` 800, uppercase, ink text on light tones and `fg.paper` on `dim`.

### 1.5 Glass recipes

Glass is **chrome only** (nav bars, FAB, keypad, in-app banner) — never behind scrolling
content; list/card surfaces are opaque `bg.panel`.

| Style | Recipe | Notes |
|---|---|---|
| **Liquid** (default) | `linear-gradient(180deg, rgba(255,255,255,.25) 0%, rgba(255,255,255,.12) 46%, rgba(255,255,255,.08) 100%)` + `backdrop-filter: blur(24px) saturate(190%) brightness(1.06)` + inset top highlight `rgba(255,255,255,.58)` + dark rim `0 0 0 1px rgba(0,0,0,.52)` and `0 0 0 1.6px rgba(255,255,255,.15)` + soft drop `0 24px 46px -18px rgba(0,0,0,.8)`; radial specular top-left 30% white | iOS 27 Liquid Glass look |
| **Tinted** | `rgba(30,32,38,.9)`; tinted action uses solid `signal` | System transparency-slider tinted position |
| **Solid** | `#1E2128`, no backdrop filter, no specular pseudo-element | Reduce Transparency / fallback |
| **Contrast** | `#16181D`, no blur, `box-shadow: 0 0 0 1.5px tx` outward; active lens = `fg.paper`, active tab text = ink | Increase Contrast setting |
| **Signal tint** | `linear-gradient(180deg, rgba(255,150,96,.96) 0%, rgba(255,106,43,.86) 50%, rgba(236,84,22,.9) 100%)`, ink icon | FAB and primary glass keys |

All four styles must be previewed; `ui-spec.md` §3.6 defines the iOS transparency slider and
Reduce Transparency / Increase Contrast requirements **[Verify against shipping iOS 27]**.

---

## 2. Typography

Three bundled OFL families (never fetched at runtime, no `google_fonts`):

| Role | Family | Licence | Weights / axes |
|---|---|---|---|
| Display | **Archivo** | SIL OFL 1.1 | variable `wdth 62..125`, `wght 100..900`; use `font-stretch` 84–125% |
| UI | **Inter Tight** | SIL OFL 1.1 | variable `wght 400..700` |
| Mono / figures labels | **JetBrains Mono** | SIL OFL 1.1 | variable `wght 400..800` |

Money figures always use tabular numerals (`font-variant-numeric: tabular-nums`; in Flutter
`FontFeature.tabularFigures()`), never a proportional face. No floating point in the money path
(see design spec §6.6).

### 2.1 Type ramp (app, 390 px logical width)

| Token | Family / axes | Size / line-height | Letter-spacing | Colour | Where |
|---|---|---|---|---|---|
| `display.authLogo` | Archivo 110% / 900 | 66 px / 0.90 | −0.055 em | paper (`em` signal) | Welcome wordmark |
| `display.heroAmount` | Archivo 108–112% / 800 | 62–66 px / 0.90–0.95 | −0.04 to −0.05 em | ink on paper/signal hero; colour by direction | Balance hero, auth/insights hero |
| `display.amountBig` | Archivo 106% / 800 | 58 px / 1.05 | −0.05 em | ink | Add expense amount |
| `display.expenseDetailAmount` | Archivo 106% / 800 | 62 px / 0.90 | −0.05 em | ink | Expense detail hero amount |
| `display.amount` | Archivo 108% / 800 | 48 px / 0.95 | −0.04 em | colour | Group "Your balance" |
| `display.statsAmount` | Archivo 110% / 800 | 56 px / 0.95 | −0.045 em | ink on paper | Group stats total |
| `display.title` | Archivo 86% / 800 | 42 px / 0.92–0.95 | −0.035 em | paper | Tab/greeting? (see next), pushed screen titles |
| `display.groupTitle` | Archivo 84% / 800 | 34 px / 0.95 | −0.03 em | paper | Group name header |
| `display.greet` | Archivo 86% / 800 | 31 px / 1.0 | −0.03 em | paper | Tab root title (`Groups`, `Friends`, `Activity`, `Account`) |
| `display.sectionHero` | Archivo 90% / 800 | 28 px / 0.98 | −0.03 em | ink/paper | Welcome bento card, "Nothing converted…" |
| `display.bigNumber` | Archivo 96–108% / 800 | 24–26 px / 1.0–1.05 | −0.03 em | paper/acid/rose | Stat tiles (`02`, counts), card amount |
| `display.rowAmount` | Archivo 96% / 800 | 15–16 px / 1.0 | −0.02 em | direction | List amounts, lane amounts |
| `display.rowTitle` | Archivo 96% / 800 | 15.5 px / 1.0 | −0.02 em | paper | Group list names (`.lt.gl` 15 px / 700 Inter Tight) |
| `title.sheet` | Archivo 90% / 800 | 19 px / 1.0 | −0.02 em | paper | Sheet titles; confirm 24 px |
| `title.expense` | Inter Tight 700 | 22 px / 1.12 | −0.03 em | ink | Expense detail title |
| `body` | Inter Tight 400–600 | 13–14.5 px / 1.4–1.5 | −0.01 em | paper or muted | Rows, descriptions, notes, body copy |
| `body.lede` | Inter Tight 400 | 13.5–14.5 px / 1.45–1.5 | 0 | muted | Screen intros |
| `body.tileTitle` | Inter Tight 600 | 13–13.5 px / 1.2 | −0.01 em | paper | List row primary text, people names |
| `body.groupName` | Inter Tight 700 | 15 px / 1.2 | −0.02 em | paper | Group list name |
| `expense.commentName` | Inter Tight 700 | 12 px / 1.2 | −0.01 em | paper | Expense detail comment author |
| `expense.commentBody` | Inter Tight 400 | 13 px / 1.45 | −0.01 em | paper | Expense detail comment body |
| `expense.note` | Inter Tight 400 | 14 px / 1.5 | −0.01 em | paper | Expense detail note card body |
| `label.mono` | JetBrains Mono 500–700 | 9–10 px / 1.3 | 0.04–0.10 em, uppercase | muted/faint | Kickers, metadata, field labels, section headers, keys |
| `label.monoSmall` | JetBrains Mono 600–700 | 8–8.5 px / 1.2 | 0.04–0.08 em, uppercase | faint/muted | Sub-row metadata, tags (`YOU`), small chips |
| `label.inviteUrl` | JetBrains Mono 500 | 10.5 px / 1.35 | 0.02 em | paper | Wrapping invite URL row in Members & invites |
| `label.shareBadge` | JetBrains Mono 800 | 9 px / 1.0 | 0.06 em, uppercase | paper on ink | Group stats your-share badge |
| `label.cta` | JetBrains Mono 800 | 11–11.5 px / 1.0 | 0.10 em, uppercase | ink on signal; paper on key | Primary CTA, tall keys (buttons are 10 px) |
| `label.amountChip` | Archivo 96% / 800 | 13 px | −0.01 em | acid/rose/muted | Friend balance chips (24 px height) |
| `ink.onPaper` | mono `rgba(11,12,15,.72)` | 9–10 px | 0.06–0.08 em | ink 72% | Labels on paper tiles |

Notes:
- **No weights below 400**, no italic body, no all-caps running prose. Uppercase is only for
  mono labels/CTAs.
- Text scaling: layouts are tested at **200 %** text scale (`ui-spec.md` §3.8); amounts remain
  tabular and wrap with ellipsis in list rows, never truncate a money value's currency.
- Disabled action rows (blocked Leave group / Delete group) render at **42 %** opacity
  (`TeiloAlphas.disabledRow`) while keeping their hint copy readable.
- Primary text starts at `paper`; secondary `muted`; metadata `faint`. The minimum contrast pair
  is `muted` on `panel` (WCAG AA normal text) — verify in golden/token test; never use `faint`
  for running text below 12 px.

---

## 3. Spacing, layout and geometry

### 3.1 Spacing scale

Base unit 2 px. Allowed steps (Dart constants `space.x1…`):

`2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28, 32, 40, 46, 54, 62`

Common usage:
- Screen horizontal padding: **18 px** (auth 22 px; sheet body 18 px; compact sheet 20 px).
- Vertical rhythm: tile gap `10 px`; section header padding `26 px 2px 10px` (or `18px 2px 8px`
  inside sheets); list row padding `13px 14px`; card padding `14–18 px`.
- Grid: 28 px blueprint grid behind content; radial glows top-left/bottom-right.
- Touch targets: **48 dp minimum** (visual keys are 44 px/34 px compact; hit area expands with
  `MaterialTapTargetSize.padded` / transparent padding). Focus ring `2 px solid signal`,
  offset `2 px`.
- Screen reader order follows visual order.

### 3.2 Radii

| Token | Value | Applied to |
|---|---|---|
| `radius.xs` | 6 px | Tiny tags (`YOU`) |
| `radius.commentBubble` | 5 px | Top-left corner of comment bubbles (other corners `radius.lg` 16 px) |
| `radius.sm` | 8–9 px | Small icon tiles, chips, `.delta`, selected tab inner |
| `radius.md` | 11–12 px | Small keys, category code, segmented inner active, switch knob |
| `radius.key` | 14 px | Keys, text fields, search, toggle row |
| `radius.lg` | 15–17 px | Group tiles, segmented controls, tall keys |
| `radius.xl` | 20–22 px | Avatars large, cards/tiles, FAB android, list containers |
| `radius.2xl` | 24–26 px | Sheet inner cards, expense hero, welcome bento |
| `radius.sheet` | 32 px top (compact 38 px) | Full sheet / compact bottom sheet; Android sheet 0 top |
| `radius.pill` | 999 px | Pills, chips, iOS capsule, switches, progress tracks, FAB iOS |
| `radius.nav` | 999 px iOS / 28 px Android | Primary navigation chrome |

### 3.3 Layout & device chrome

Reference frame: **390 × 844 logical px** (phone-first portrait). Larger screens and landscape
reflow content; grids expand, sheets cap at 640 px width and centre **[Call]**.

| Element | iOS 27 | Android |
|---|---|---|
| Top safe content start | 62 px (`authv` same; status bar/system chrome above) | 46 px |
| Bottom nav | Floating Liquid Glass capsule, `left/right 18`, `bottom 28`, height 66, full-width 4-tab capsule; condensed on scroll to 236×54 with icon-only tabs, labels fade | Custom Kern bar (not Material default): `left/right 12`, `bottom 22`, height 76, radius 28, glass; hides on scroll down (`translateY(140%)` + fade), shows on scroll up; 4 equal tabs, selected signal pill with icon |
| Tab count / labels | 4 tabs: Groups · Friends · Activity · Account | same |
| Selected tab | Darker glass lens `rgba(3,4,7,.55)` inside lighter capsule (iOS 27 dark behaviour), inset top highlight | Signal-tinted rounded pill `rgba(255,106,43,.26)` + 1 px signal border; icon signal, label paper |
| Hardware cutouts | Dynamic Island 122×35 at top 11, radius 20; home indicator 136×5 at bottom 8, `rgba(241,238,230,.85)` | Punch-hole 12 px circle top 14 (ring `#1C1F26`); gesture bar 108×4 bottom 8 at 50% opacity |
| Bottom nav only on tab roots | yes | yes |
| FAB (add expense) | Only inside a group; 62×62 circle (`signal` glass tint), `right/bottom 18/32` | 64×64 rounded square (radius 20), `right/bottom 18/28` |
| Full modal sheet | top at 54 px, radius 32 top, `bg.sheet`, grabber 40×5 | full height (top 0), radius 0, padding-top 34, no grabber |
| Compact bottom sheet | `left/right/bottom 8`, radius 38, `bg.hsheet`, grabber | full-width bottom, radius 30 top, padding-bottom 34, no grabber |
| System back | leading key 44×44 with chevron (`ois`) | leading key 44×44 with arrow (`oas`) |
| Status-bar contrast | dark UI; content behind is blurred/shaded by stage dim when modal | same |

Condensed iOS nav: `.cnd .icap` width 236, height 54; labels hidden (`max-height:0`, opacity 0),
lens width quarters. Android bar hide triggers: scroll down > 70 px and delta > 3; shows on
scroll up > 3 or top < 40.

Expense detail hero chrome: signal card radius 26 px with a 170 px decorative ring offset
`right -50 px`, `top -60 px`, 1 px `hero.ring` border; the category/date tag leads with a 6 px
ink dot and the inverted code tile uses `radius.md` 12 px with 12% ink fill (`ink.tint12`) and
`ink.border` border. Comment composer and inline edit fields are 48 px minimum touch height
(`commentInputHeight`) with `radius.key` 14 px and graphite fill; comment bubbles use
`radius.commentBubble` 5 px top-left with `radius.lg` 16 px remaining corners and `line.hairline`
border. Comment insert/remove uses token motion: insert `standard` (240 ms) rise/fade, delete
`exit` (220 ms) slide/fade/height collapse plus `flash` (1.7 s) acid highlight; reduced motion
collapses both instantly.

### 3.4 Navigation and deep-link model

- Four bottom tabs are shell roots with independent stacks (`StatefulShellRoute.indexedStack`):
  **Groups**, **Friends**, **Activity**, **Account**. Tab bar is visible only on tab roots.
- Pushed hierarchy lives in the Groups branch: group → expense / settle up / group stats /
  group settings / members & invites; Friends → friend detail; Account → profile / notifications /
  left groups / about / server address. Sheets are modal routes (add/edit expense, new group,
  record one/custom payment, invite share, sync status, sign out, confirm, add member).
- Canonical deep links (details in `ui-spec.md` §9): `/invite/{token}`, `/auth/callback`,
  `/reset-password`, and notification/activity targets `/groups/{groupId}`,
  `/groups/{groupId}/expenses/{expenseId}`.
- Back: pops to previous route; if the stack root is a tab, returns there; Android system back
  follows the same order. Changing server or signing out pops to Welcome and wipes the local DB.

---

## 4. Elevation, borders and effects

- Default tile: `bg.panel`, 1 px `line.hairline`, no drop shadow.
- Paper tile: `fg.paper`, no border, ink content.
- Active/pressed: scale 0.96–0.99 on keys/tiles/FAB (140–160 ms ease); list row pressed background
  `rgba(241,238,230,.05)`; no ripple.
- Primary CTA `cta`: signal fill, ink label, 58 px height, radius 19, shadow
  `0 16px 30px -16px rgba(255,106,43,.9)` + inset top highlight; disabled `bg.panel2`/faint;
  success `acid` fill with check draw.
- Sheet elevation: `0 -24px 60px rgba(0,0,0,.55)` for full sheet; `0 -20px 60px rgba(0,0,0,.5)`
  for compact sheet; scrim `rgba(0,0,0,.38)`.
- Glass elevation as §1.5. **No `BackdropFilter` behind scrolling list content; no blur during
  scroll.** Blur only on static nav/sheets/overlays/FAB. RepaintBoundary around rows.
- Grid mask: blueprint grid fades from 100% at top to 30% at 50% to transparent at 85%.
- Flash: new/updated row `rgba(216,245,88,.28)` + inset 3 px acid bar fading over 1.7 s.

---

## 5. Motion tokens

All animated values come from these tokens; widgets never use literal durations/curves.
Reduced motion (`MediaQuery.disableAnimationsOf(context)` or OS setting) collapses every
duration to **0**, page transitions become instant cuts, checks render static, list rows appear
without stagger; state feedback and haptics remain. Every animation is interruptible and never
gates input or navigation.

### 5.1 Durations & curves

| Token | Value | Use |
|---|---|---|
| `motion.press` | 90–160 ms ease | Press scale feedback (keys 140 ms, FAB 160 ms, tiles 150 ms) |
| `motion.quick` | 120–160 ms | Hover/border/colour changes, switch background |
| `motion.standard` | 180–260 ms | Panel transitions, content fade, tab label/icon transitions |
| `motion.enter` | 200–260 ms | Standard enter/exit (spec); mock-up content rise `.6s` iOS / `.42s` Android (see below) |
| `motion.emphasized` | 280–320 ms | Shared-axis page transitions; mock-up route animation `.5s` iOS / `.34s` Android |
| `motion.exit` | faster than enter | Sheet close `.34s` iOS (`.26s` Android sheet-down; `.32s` hsheet) |
| `motion.stagger` | 30 ms per child, capped at 8 | List entrance; mock-up content delays `.03 → .40 s`; max 8 rows; once per visit only |
| `motion.lane` | 70 ms stagger | Settlement lane rows enter (`laneIn .55s` + `.07s` per lane) |
| `motion.count` | 640 ms | Balance count-up tween on data change (integer `IntTween`, tabular) |
| `motion.boot` | 1.5 s progress + `.75 s` clip wipe; total 2.26 s | Brand boot → ready (skipped if reduced motion; first launch only / replay demo) |
| `motion.flash` | 1.7 s | New/updated row highlight |
| `motion.pulse` | 700–800 ms loop | Pending/syncing dot, retrying dot |
| `motion.sweep` | 1–1.1 s linear loop | Shimmer over hero/skeleton while syncing |
| `motion.check` | 500 ms + 80 ms delay | Drawn success check (`stroke-dashoffset`) |
| `motion.bar` | 750–850 ms | Chart/stat bar reveal (scaleX/scaleY); split bar width 550 ms |
| `motion.laneDot` | 1.9 s loop | Travelling dot on payment lanes (suggested plan) |
| `motion.sheet` | 600 ms spring / close 340 ms echo eased in | Full sheet up/down; Android 380 ms / 260 ms |
| `motion.hsheet` | 600 ms spring; close 320 ms | Compact sheet; Android 400 ms |
| `motion.banner` | 650 ms spring in; 360 ms out | In-app banner / notice toast |
| `motion.pop` | 550 ms spring | Success check pop, FAB entrance |

Curves:

| Token | Cubic bezier / spring | Character |
|---|---|---|
| `ease.standard` `--ease` | `cubic-bezier(.22,.9,.24,1)` | Decelerating confident ease (default) |
| `ease.spring` `--spring` | `cubic-bezier(.34,1.42,.5,1)` | Slight overshoot for toggles, lenses, sheets |
| `ease.emphasized` `--emph` | `cubic-bezier(.2,0,0,1)` | Emphasized route/sheet on Android, bars |
| `ease.enter` | `cubic-bezier(.2,0,0,1)` (Flutter `Curves.easeOutCubic` for count-up) | Entry/emphasized; count-up uses cubic ease-out |

Spring descriptions in Flutter map `spring` to `SpringDescription.withDampingRatio(mass: 1,
stiffness: 420, ratio: 1.05)` (tune in motion tests). These are the only permitted durations and
curves; a lint rejects `Curves.easeInOut`/literal `Duration(...)` in widgets.

### 5.2 Choreography per platform

| Interaction | iOS 27 | Android |
|---|---|---|
| Push (deeper screen) | 500 ms ease, from `translateX(72px)` + fade; content children rise 18 px with delays | 340 ms emphasized, from `translateX(30px)` + fade |
| Pop | 500 ms ease, from `translateX(-56px)` + fade | 340 ms emphasized, from `translateX(-30px)` + fade |
| Tab switch | 500 ms ease, from `scale(.985)` + `blur(8px)` + fade; Android scale(.94) | 340 ms emphasized, scale(.94) |
| Content entrance | `.st` rise 18 px, `.6s` ease, per-element delays `.03–.40s` | `.st` rise 18 px, `.42s` emphasized, same delays |
| Sheet up / down | Up `.6s` ease (translateY 105%→0); scrim fade `.45s`; down `.34s` fast-in | Up `.38s` emphasized (translateY 48px + fade, full height); down `.26s` |
| Compact sheet | Up `.6s` spring, down `.32s` | Up `.4s` emphasized, down `.32s` |
| Bottom nav | Condense capsule on scroll down > 34 px (width 100%→236, height 66→54, labels to icons) `.6s` spring; expand on scroll up | Hide on scroll down (`.4s` emphasized `translateY(140%)` + fade); show on scroll up/at top |
| Save expense | Button `.cta` busy → acid `Saved` with drawn check (`.5s`); sheet slides down `.34s` after 620 ms; new row flashes acid `.1.7s`; optional sync sweep | same, sheet exit `.26s` |
| Settle all | Full-screen overlay `bg/bg .9` fade, acid check pop `.55s` + draw; auto-return to Payments with rows highlighted | same |
| Sync | Pill dot pulse; hero `.sweep` light bar 1 s; count-up 640 ms; offline pill rose, retrying pulse | same |
| Split / plan toggle | Thumb slides `.5s` spring; lanes re-enter staggered `.55s`; note flips `.45s` | same |
| Number changes | Balance/total tween old→new integer 640 ms ease-out (first paint static) | same |
| Navigation reduced motion | Capsule/labels switch instantly; route/tab/rise instant; check static | same |

### 5.3 Motion acceptance

Every component with motion has golden frames at `t = 0 / .5 / 1` and a reduced-motion variant;
Patrol `IntegrationTestWidgetsFlutterBinding.traceAction` measures `buildDuration` and
`rasterDuration` for the expense-add → row-insert and group-open flows against the budgets in
`docs/testing/performance.md` (build ≤ 8 ms, raster ≤ 8 ms at 60 Hz). No `Opacity` widget or
`saveLayer` per frame; animate transforms/opacity via `FadeTransition`/`SlideTransition`;
transforms + `SliverAnimatedList` only; keys keep untouched rows from re-animating.

---

## 6. Iconography & illustrations

- Icon set: **Lucide** (`lucide_icons_flutter` 4.0.5, ISC) — outline, `stroke-width` 1.6–2.2,
  round caps/joins, currentColor. Sizes: 17–18 px in keys, 20–21 px in tabs/rows, 24–25 px in
  FAB/keypad delete. Never copy Splitwise or system-brand icons.
- Custom code tiles (`.code`): 38×38 (small 24×24) rounded 12 (8) px, 2-letter category/payment
  code (`FD`, `TR`, `ST`, `LINK`), JetBrains Mono 700, 10 px (8), tinted background + border.
- Group tiles (`.gtile`): 48×48 radius 15 (large 64/20, xl 84/26, sm 34/11); either a curated
  **glyph** from the set `{plane, home, food, gift, mountain, briefcase, heart, sparkles}`
  stroked 1.8 px, or the **monogram** (1–2 initials from the group name, Archivo 800) on a
  tone fill `{sig, paper, acid, rose, dim}`. Default is monogram (Auto); users can pick any
  curated glyph in New group / Group settings.
- Avatars: initials only, no photos, deterministic colour; stack overlaps by `-7 px` with a 2 px
  panel ring; sizes 26/38/62.
- Empty/error illustrations are drawn with tokens (icon tile, check circle, envelope, warning
  circle) — no raster assets.
- App icon/splash assets generated by `flutter_launcher_icons` / `flutter_native_splash` from
  the `T` brandmark on graphite with signal accent (final source assets in Phase 3).

---

## 7. Data visualisation & charts

- Drawn with `CustomPainter` from tokens (no chart package **[Call]**).
- **Split bar** (expense detail, add expense): 10 px height, 3 px gaps, pill ends, segments
  coloured by participant tone (`sig`, `paper`, `acid`, `rose`, `dim`), width transition 550 ms
  spring. One participant = full signal bar. Segments with 0 % are omitted.
- **Category / paid-by bars** (Group stats): 8 px track `rgba(241,238,230,.07)`, radius pill;
  fill `signal`, leading item `acid`; reveal `growX` 850 ms ease (scaleX 0→value); percentage
  and amount always visible; values in group currency only; total in paper hero.
- **Payment lanes** (Settle up): 2 px dashed track (`line.strong` dashes 4/4), 6 px signal dot
  travelling 1.9 s loop (9 px on compact sheet flow); avatars/names/amounts in a single row;
  no arrowheads beyond dot travel; direct vs simplified re-enter left→right 14 px + fade
  (`laneIn .55s` + 70 ms stagger).
- **Progress / loading**: boot bento tiles (paper/signal/panel) with 1.1 s shimmer sweep,
  signal progress bar scaleX 0→1 in 1.45 s; sync sweep across balance hero; skeletons only
  before first bootstrap. No spinners on local-data screens.
- All charts expose semantics: label + formatted values + relative bars; colour never the only
  encoding (name + amount + percentage text).

---

## 8. Token implementation map (Flutter)

- `lib/design/tokens/colors.dart` → `TeiloColors` (`ThemeExtension<TeiloColors>` + static raw
  constants for non-widget use); mirrors §1.
- `lib/design/tokens/typography.dart` → `TeiloTypography` text theme with bundled fonts and
  tabular-figure helper; mirrors §2.
- `lib/design/tokens/spacing.dart`, `radii.dart`, `sizes.dart` → §3.
- `lib/design/tokens/motion.dart` → `TeiloMotion` named durations, `Curve`s, springs and the
  reduced-motion resolver (`motion.resolve(context)` returns zero durations + linear cuts).
- `lib/design/tokens/glass.dart` → `GlassStyle` enum (`liquid`, `tinted`, `solid`, `contrast`)
  and decoration builders; §1.5.
- `lib/design/tokens/icons.dart` → curated group glyph set + category glyph/tone mapping.
- Tests: token drift test (Dart constants vs reference table), no-literal lint for colours,
  radii and durations outside `lib/design/tokens/`, contrast test for §2 pairs, golden tests per
  component at normal + 200 % text scale + reduced motion.

## 9. Open verification items

- iOS 27 system transparency slider positions (ultraclear → fully tinted) and Reduce
  Transparency / Increase Contrast overrides mapped to `liquid / tinted / solid / contrast`;
  verify against the shipping OS at implementation **[Verify]**.
- Android dynamic colour is **not** used; the Kern palette is fixed.
- Final font files and licence text included in About → third-party notices; exact file sizes
  confirmed in Phase 3.
- Motion spring constants tuned against frame-timing tests on the named reference devices.
