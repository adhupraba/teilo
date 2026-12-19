# Teilo documentation

Start here. This knowledge base is the entry point for the Teilo project: what we are building,
how it is designed, how it is tested and how to self-host it.

## Orientation

- [Project README](../README.md) — repository overview and licence (MIT).
- [Requirements](requirements.md) — goals, non-goals, anti-goals and scope.
- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) — approved product, architecture,
  data model, sync protocol, ledger rules and quality gates (2026-12-19).
- [ADR index](adr/README.md) — architecture decision records.

## Design source (visual and interaction contract)

- [Design source README](design/README.md) — authority rules and how to use the mock-up.
- [UI specification](design/ui-spec.md) — every screen, sheet, state, transition, copy and motion rule.
- [Theme tokens](design/theme-tokens.md) — palette, glass, type ramp, spacing, radii and motion tokens.

## Architecture and engineering

- [Architecture overview](architecture.md) — repository layout, Flutter layers, Go packages,
  data model, sync protocol and API surface.
- [API contract and fixtures](../api/README.md) — API contract overview, canonical fixture schemas,
  CLDR source/licence note and fixture sync workflow.
- [OpenAPI contract](../api/openapi.yaml) — machine-readable `/v1` API contract (OpenAPI 3.1.0),
  generated strict Go server, and served contract/docs endpoints.
- [Testing strategy](testing/strategy.md) — testing layers, CI gates and shared fixtures.
- [Performance testing](testing/performance.md) — reference devices, budgets and measurement plan.
- [Observability](observability.md) — logs, metrics, optional OpenTelemetry/SigNoz and PII rules.
- [Privacy](privacy.md) — collected data, deletion, retention and no-telemetry stance.
- [Accessibility](accessibility.md) — contrast, text scale, targets and reduced motion.
- [Internationalisation](i18n.md) — ARB localisation, ICU plurals and push templates.
- [Self-hosting](self-hosting.md) — one Go binary + PostgreSQL, Supabase Auth and Docker Compose.

## Process and planning

- [Verify register](verify-register.md) — `[Verify]` assumptions and release-time open items.
- [Progress log](progress.md) — dated record of milestones and decisions.
- [Roadmap](roadmap.md) — Phase 0–5 plan and release-time decisions.
- [Glossary](glossary.md) — shared domain and engineering terms.
