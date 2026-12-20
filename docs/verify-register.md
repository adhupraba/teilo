# Verify register

Assumptions and open items to confirm during implementation and before store release, seeded
from the approved [design spec](superpowers/specs/2026-12-19-teilo-design.md) and the
[design source](design/README.md) (`ui-spec.md` §11, `theme-tokens.md` §9). Each item has an
owner, a verification window and a status; update the status in the same change that resolves it.

| Item | Source | Owner | When to verify | Status |
|---|---|---|---|---|
| iOS 27 Liquid Glass tab capsule at shipping OS: transparency slider positions (clear/default/tinted) mapped to liquid/tinted/solid/contrast, Reduce Transparency and Increase Contrast overrides, darker selected lens, condense on scroll, safe areas in landscape; fallback recipe in `theme-tokens.md` §1.5 | Spec §7; UI spec §2.3, §11; theme tokens §1.5, §9 | App (design) | Phase 3 UI/device checks and before release on shipping iOS 27 | Planned |
| Exact FCM/APNs foreground presentation options and deep-link behaviour on Android/iOS; iOS foreground options set to none so no system banner appears over the app; no `flutter_local_notifications` needed | Spec §6.2; UI spec §11 | App (push) | Phase 4 push handling | Planned |
| Flutter 3.50.3 default minimum platform versions for Android and iOS | Spec §3 | App | Phase 3 project creation | Planned |
| `sqlc` v1.31.1 and `oapi-codegen` v2.9.0 versions (pinned tool pins; generated code drift-checked) | Spec §6.8 | Server (tooling) | Phase 2 tool pin and CI | Verified 2026-12-20 — pinned in `Makefile` (`sqlc` v1.31.1, `oapi-codegen` v2.9.0), generated code committed and `make server-drift` clean. |
| `postgres:19` Docker image tag availability (PostgreSQL 19.0 released 2026-11-19) | Spec §6.8, §12 | Server / CI | Phase 2 compose and CI service container | Verified 2026-12-20 — `postgres:19` pinned in `deploy/docker-compose.yml` and CI; integration tests passed against local PostgreSQL 19 via `POSTGRES_TEST_DSN` (Docker daemon unavailable locally, so image pull was not exercised; `docker compose config` passed). |
| Supabase JWT claims: verify signature, `iss`, `aud`, `exp`, reject `role=anon`; JWKS refresh on unknown `kid` | Spec §6.3, §12 | Server (auth) | Phase 2 auth implementation | Verified 2026-12-20 — `internal/auth` tests cover signature, issuer, audience, expiry, `role=anon` rejection and unknown-`kid` JWKS refresh; `make server-test` passed. |
| Supabase Auth pricing/quotas and free-project behaviour (50,000 MAU, pause after a week idle, custom SMTP); Supabase cloud new projects may still be on Postgres 17 | Spec §3, §10.2, §12 | Ops / release | Phase 5 hosted setup and beta | Planned |
| Drift 2.36 background isolate behaviour by default and `drift_flutter` 0.3.1 native-asset bundling | Spec §6.2 | App | Phase 3 database setup | Planned |
| `flutter_secure_storage` 11.2 adapter for persisted Supabase sessions | Spec §6.2 | App | Phase 3 auth gateway | Planned |
| Google (`google_sign_in` 7.2.0) and Apple (`sign_in_with_apple` 8.2.0) native ID-token sign-in flow | Spec §6.2 | App | Phase 4 auth screens | Planned |
| OpenAPI served at `/api/openapi.yaml` with a static docs page at `/docs` | Spec §6.3 | Server | Phase 2 HTTP API | Verified 2026-12-20 — embedded OpenAPI contract and static `/docs` covered by `internal/httpapi` tests; `make server-drift` and vacuum lint pass with 0 errors. |
| Android API 35 emulator Patrol smoke flow in CI (KVM-enabled Ubuntu runner); move to nightly by ADR if flaky | Spec §8.1; UI spec §11 | CI / App | Phase 3 CI setup and Phase 5 | Planned |
| Lucide icon names match `lucide_icons_flutter` 4.0.5 for curated group glyphs and category mappings | UI spec §11 | App (design tokens) | Phase 3 design tokens | Planned |
| Final font binaries, sizes and third-party licence notices for Archivo, Inter Tight and JetBrains Mono (OFL 1.1) in About | UI spec §11; theme tokens §9; spec §10.3 | App / Owner | Phase 3 assets and About screen | Verified 2026-12-20 (assets) — bundled OFL fonts and deterministic `app/assets/third_party_notices.json` checked by `make app-licence-check`; the About screen itself consumes the notices in Phase 4. |
| Reverse-DNS app id — placeholder `app.teilo` (release-time decision) | Spec §10.3 | Owner / Release | Before store release (Phase 5) | Planned |
| Hosted API domain and default `API_BASE_URL` (release-time decision) | Spec §10.3 | Owner / Ops | Before store release (Phase 5) | Planned |
| Repository URL / Go module path — module path `github.com/adhupraba/teilo/server` (remote URL at release) | Spec §6.1, §10.3 | Owner / Repo | When the remote exists / before release | Decided |
| Final fonts — chosen in the design source (Archivo, Inter Tight, JetBrains Mono); confirm final binaries/notices and keep About third-party notices in sync | Spec §10.3; UI spec §11 | Owner / App | Phase 3 | Verified 2026-12-20 — Archivo, Inter Tight and JetBrains Mono bundled with OFL 1.1 texts; `tools/check_app_licences.py` keeps `app/assets/third_party_notices.json` in sync. |

## Related docs

- [Requirements](requirements.md)
- [Roadmap](roadmap.md)
- [Observability](observability.md)
- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §10.3, §12

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) (all `[Verify]` markers, §10.3, §12).
- [UI specification](design/ui-spec.md) §11; [theme tokens](design/theme-tokens.md) §9.
