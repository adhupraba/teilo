# Accessibility

Accessibility contract seeded from the approved
[design spec](superpowers/specs/2026-12-19-teilo-design.md) §6.2 and §7, the
[UI specification](design/ui-spec.md) and [theme tokens](design/theme-tokens.md). Teilo is
dark-only with a fixed Kern palette that must pass WCAG AA.

## Requirements

- **Contrast:** WCAG AA contrast on the dark palette (tested for the theme token colour pairs).
- **Text scaling:** layouts must work at **200 % text scale**; key screens have 200 % golden or
  widget variants.
- **Touch targets:** minimum **48 dp** targets for interactive elements.
- **Reduced motion:** platform `disableAnimations` / `MediaQuery.disableAnimationsOf(context)`
  zeroes motion tokens — durations become instant cuts, state and feedback remain (static
  success mark, instant row insertion). Haptics stay.
- **Semantics:** every interactive element and every money figure carries a semantics label;
  charts expose label + formatted values + relative bars; colour is never the only encoding
  (name + amount + percentage text alongside tints).
- **Focus and input:** keyboard/focus order is sensible on supported devices; animations never
  block input or gate navigation; forms provide inline validation and plain-language errors.
- **Honest state:** offline, syncing, pending, conflict notices and read-only left groups are
  exposed as visible text, not colour alone.
- **Platform accessibility settings:** iOS 27 Increase Contrast / Reduce Transparency map to the
  `contrast` / `solid` glass recipes; Android dynamic colour is not used. Verify shipping-OS
  behaviour via the [verify register](verify-register.md).
- **No inaccessible motion:** every new interactive surface ships with its motion spec in the
  UI spec and a golden + frame test, including reduced-motion variants.

## Related docs

- [UI specification](design/ui-spec.md)
- [Theme tokens](design/theme-tokens.md)
- [Internationalisation](i18n.md)
- [Testing strategy](testing/strategy.md)

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §6.2, §7, §7.1.
- [UI specification](design/ui-spec.md) §1, §10, §11; [theme tokens](design/theme-tokens.md) §8–§9.
