# ADR-0007 — Kern Glass and groups-first design direction

## Status

Accepted — 2026-12-19

## Context

Teilo is a dark-only premium mobile app. Its visual direction and information architecture affect
every screen, token, component, chart and motion decision, so they need a single authoritative
record. The owner reviewed candidate directions across rounds and selected **Kern Glass** (candidate
D, refined) with a **groups-first** flow modelled on Splitser on 2026-12-19 (review 3). The
product spans many groups that may each use a different currency, which makes cross-group money
sums meaningless. Design spec §4, §5.1, §7 and §13 record the owner decisions and the design-source
rules.

## Decision

- **Visual direction: Kern Glass.** Adopt Kern's Swiss bento ledger visual language — Graphite
  `#0B0C0F`, Panel `#121419`, Paper `#F1EEE6`, Signal `#FF6A2B`, Acid `#D8F558` for owed to you
  and Rose `#FF6B84` for you owe, with Archivo / Inter Tight / JetBrains Mono (all OFL) and
  tabular numerals for money — with Liquid Glass only on chrome. The reference mock-up is ported
  into `docs/design/` as the design source.
- **Platform navigation.** iPhone uses the iOS 27 Liquid Glass floating tab capsule (darker
  selected-tab glass, condensing on scroll, transparency/reduce-transparency/increase-contrast
  states); Android uses a custom Kern glass bottom bar with a Signal pill indicator that hides on
  scroll down. Both show four tabs — **Groups · Friends · Activity · Account** — only on tab roots.
  There is no add orb in the tab bar: add expense is a floating Signal glass button inside a
  group and New group is a button on the Groups header.
- **Information architecture: groups-first.** Home is the list of groups (Open and Settled) with
  each balance in that group's currency and only currency-free counts (groups that owe you, groups
  you owe, groups all square). Add expense, balances, settle up and stats happen only inside a
  group. Friends shows one balance chip per currency, never combined. There is no global add and
  no global Insights; Group stats replaces Insights. A group flow is Groups home → group
  (Expenses · Balances · Payments) → Settle up with a Simplify ↔ Direct toggle and Record all.
- **Design source authority.** `docs/design/` holds the authoritative design source:
  `README.md`, `ui-spec.md` (every screen, sheet, state, behaviour and motion; the contract),
  `theme-tokens.md`, `mockup/index.html` and `screens/`. If spec and mock-up disagree, `ui-spec.md`
  wins and the mock-up is fixed in the same change; a new screen or state is added to both before
  it is built. Design direction changes are owner decisions, not blended.
- **Tokens only and motion system.** Colours, lengths and durations exist once in
  `lib/design/tokens/` and nowhere else, enforced by lint/test; components live once in
  `lib/design/components/` and are golden-tested. Motion uses Flutter primitives in
  `lib/design/motion/` with named tokens, explicit curves/springs, interruptible animations,
  reduced-motion collapsing durations to zero, and frame-budget tests; no third-party animation
  runtime (no Lottie/Rive or JSON motion files). Charts use `CustomPainter` from design tokens.

## Consequences

- The app has one coherent premium dark identity and a flow aligned with how groups and
  currencies actually work; cross-group currency confusion is designed out.
- Cross-currency money totals, a global add button, a global Insights tab and generic Material
  navigation defaults are intentionally absent and should not be reintroduced.
- Every screen/state change requires updating the design source and mock-up together, and every
  new interactive surface ships with motion specs, golden tests and frame tests.
- Platform-specific navigation (iOS 27 Liquid Glass and custom Android bar) requires verified OS
  behaviour, fallbacks and accessibility coverage (contrast, 48 dp targets, text scaling,
  semantics, reduced motion).
- Bundled OFL fonts require licence reporting in About and asset packaging discipline.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Earlier candidate directions (rounds 1 and 2) | Declined by the owner; round 3 selected Kern Glass refined with groups-first. |
| Blending elements from multiple candidates | The owner required one direction to be finalised, not a blend, so tokens and identity stay coherent. |
| Cross-group money totals and global Insights | Groups may use different currencies; adding or converting across groups is misleading and was explicitly rejected by the owner. |

## Follow-ups

- Verify iOS 27 Liquid Glass transparency states, condensing behaviour and Android custom bar
  behaviour against shipping platforms at implementation.
- Port the reference mock-up into `docs/design/` and keep `ui-spec.md`, `theme-tokens.md` and
  `mockup/index.html` in sync before UI implementation proceeds.
