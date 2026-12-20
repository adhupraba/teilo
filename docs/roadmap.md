# Roadmap

Phase plan from the approved [design spec](superpowers/specs/2026-12-19-teilo-design.md) §10.1.
Sizes are indicative; detailed plans live in `docs/superpowers/plans/`.

**Design source status:** Kern Glass, groups-first — written and approved by the owner
(2026-12-19). Phases 0 and 1 are complete, Phase 2 (server core) is complete on
`phase-2-server-core`, and Phase 3 (app foundation) is complete on
`phase-3-app-foundation`; Phase 4 (app features) is next.

| Phase | Goal and scope |
|---|---|
| **Phase 0 — Repository foundation** | Docs skeleton, agent/contributor/security/community docs, ADRs for this design's decisions, CI gates, toolchain pins, shared fixtures, `api/openapi.yaml` v0, `deploy/docker-compose.yml`, policy tooling and Makefile. |
| **Phase 1 — Design source** | Kern Glass, groups-first (chosen 2026-12-19); port the canvas mock-up into `ui-spec.md`, `theme-tokens.md` and an interactive HTML mock-up of every screen/state/transition (iPhone iOS 27 Liquid Glass four-tab nav + Android Kern bar, in-group add button, loading and success flows), adding screens the canvas did not cover (auth, friend detail, group settings, members & invites, notification settings, empty/offline/error states), stills; owner approval. **Approved 2026-12-19.** |
| **Phase 2 — Server core** | Migrations and sqlc; auth/JWKS + profiles/devices; groups/invites/members; expenses/settlements/comments/activity; ledger validation; sync pull/bootstrap/snapshot; SSE; notification outbox + FCM; rate limits, metrics; tests; container + compose. |
| **Phase 3 — App foundation** | Design tokens, components and goldens; Drift schema; API client; auth gateway; sync engine + outbox + conflict handling; ledger domain; router shell; test harnesses. |
| **Phase 4 — App features** | Auth and onboarding screens; Groups home + new group; group detail (Expenses · Balances · Payments) + group stats; expense add/edit/detail with all split modes; Settle up (plan, record one / record all); Friends; Activity; Account; invites and deep links; push handling. |
| **Phase 5 — Hardening and release** | Offline/conflict UX pass; accessibility; performance against budgets; Patrol flows; self-hosting guide; release workflow (server binaries, GHCR image); security review; beta. |

## Release-time decisions (design spec §10.3)

Open items needed before store release, not before design; tracked in the
[verify register](verify-register.md):

- Reverse-DNS app id — placeholder `app.teilo`.
- Hosted API domain and default `API_BASE_URL`.
- Repository URL / Go module path — `github.com/adhupraba/teilo/server`.
- Final fonts — already chosen in the design source: Archivo, Inter Tight and JetBrains Mono
  (bundled OFL files); confirm final binaries and third-party notices in Phase 3.

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §10.1, §10.3.
- [Verify register](verify-register.md), [progress log](progress.md).
