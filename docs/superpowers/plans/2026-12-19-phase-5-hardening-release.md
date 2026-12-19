# Phase 5 — Hardening and Release Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Harden Teilo for beta/release: offline/conflict/error UX audit, accessibility + localisation completion, measured performance against budgets, Patrol integration flows on an Android emulator, security/privacy review, self-hosting docs/compose smoke, release pipelines for server binaries + GHCR image + app builds, and final docs/gate audit.

**Architecture:** No new product features or screens; this phase adds tests, fixes discrepancies against the approved design source, documents measured budgets/verification, completes deploy/release automation, and performs a full gate audit. Reference devices and performance targets come from design spec §8.4; security model from §9.2; release scope from §10.1 Phase 5.

**Tech Stack:** existing server (Go 1.27.5, PostgreSQL 19, docker compose, GoReleaser v2.20.6, GHCR), app (Flutter 3.50.3 / Dart 3.14.3, Patrol 4.12.0, Android emulator API 35 x86_64 with KVM, iOS `--no-codesign`), observability (OpenTelemetry no-op default, optional SigNoz compose profile + collector redaction), GitHub Actions.

**Spec:** [`docs/superpowers/specs/2026-12-19-teilo-design.md`](../specs/2026-12-19-teilo-design.md) §2, §8.1–8.4, §9, §10.1 Phase 5, §11; design source [`docs/design/ui-spec.md`](../../design/ui-spec.md) §3, §8, §11; tokens [`docs/design/theme-tokens.md`](../../design/theme-tokens.md).
**Peer review:** two independent hardened review passes (2026-12-19) — CHANGES REQUIRED both times; findings resolved in this revision (see [`REVIEW_LOG.md`](REVIEW_LOG.md)).

## Global Constraints

- No new screens/states/flows outside the approved design source; any required fix updates `ui-spec.md` + mock-up + stills first.
- Quality gates remain strict: server `go test -race`, coverage ≥ 90% internal / 100% `internal/money`, lint, gosec, govulncheck, go-licenses, OpenAPI vacuum + codegen drift, sqlc drift; app format/analyze/coverage gates/goldens/Android+iOS builds/licence check; repo commit conventions, docs, no PII.
- Privacy/security: no telemetry by default (`TEILO_OTEL_OTLP_ENDPOINT` unset = no outbound observability), PII never in logs/spans/metrics/problem+json, no secrets/personal paths in repo, invite tokens 256-bit hashed, TLS via reverse proxy documented, rate limits active, body limit 1 MiB.
- Performance budgets (measured and recorded in `docs/testing/performance.md`): server p95 ≤ 100 ms mutations, ≤ 150 ms `GET /v1/sync` with 10,000 change rows; app cold start to interactive ≤ 2.0 s (Pixel 7a-class reference Android, warm OS), resume ≤ 400 ms, core screens render local data on first frame after navigation, save commits locally within one frame, < 1 % dropped frames scrolling a synthetic 5,000-expense group, transitions 180–320 ms per tokens, arm64 release download target ≤ 30 MB **[confirm after first build]**.
- Reference devices: Pixel 7a-class Android 60 Hz, iPhone 14 Pro-class 120 Hz ProMotion; emulators only for functional/Patrol flows. Patrol smoke flow runs in CI on Ubuntu KVM Android API 35 x86_64; moves to nightly by ADR only if flaky.
- Push optional at runtime; worker notification-driven/lazy-rearmed with no idle DB tickers; self-host works with FCM unset and OTel unset.
- Conventional commits: subject ≤ 50 chars, ≤ 5 body bullets; update docs (`progress.md`, `verify-register.md`) as tasks complete.

## Review Focus

- **Pruned cursor recovery (`cursor_expired`)** — a device offline longer than `CHANGE_LOG_RETENTION_DAYS` (default 90) pulls an old cursor; server answers 410 `cursor_expired`, client wipes local synced tables/outbox and bootstraps to a consistent state without showing stale data or crashing. Task 1 tests app/server integration.
- **Accessibility text scaling & semantics under 200%** — lists, money heroes, entrenched sheets and CTAs must not clip, hide amounts, or lose semantics at 200% text scale, 48 dp targets, reduced motion; Task 2 tests every core screen + token contrast.
- **Performance budget regressions** — a new query or animation quietly misses p95/query-plan/frame budgets; Task 3 adds deterministic EXPLAIN/index tests, sync 10k-row benchmark, Patrol frame-timing traceAction and records measured numbers/commands in `docs/testing/performance.md`.
- **Push-disabled self-host correctness** — with no FCM credentials the server must still run, drain/mark notification outbox rows (no growth), and still process account deletion jobs; Task 6 compose smoke verifies this and cites the Phase 2 fake-clock no-idle-query test; no idle DB queries.
- **Release artefacts and secrets hygiene** — release workflow must build server binaries + GHCR image and app builds using pinned toolchains without committing signing keys/Firebase secrets; Task 7 verifies workflow config, goreleaser config, licence notices and no-secret scan.

---

### Task 1: Offline, conflict and error UX hardening pass

**Files:**
- Create/modify: app tests `app/test/features/hardening/offline_conflict_audit_test.dart`, `cursor_expired_test.dart`, `error_states_test.dart`; server tests `server/internal/httpapi/sync_handlers_test.go` additions; production fixes where audit finds gaps; update `docs/progress.md`.

**Interfaces:**
- Consumes: Phase 3 sync engine (`BootstrapEngine`/`PullEngine`/`PushEngine`/`SyncController`), Phase 4 screens, Phase 2 sync/maintenance endpoints.
- Produces: audited behaviour against `ui-spec.md` §3.2–3.5, §5, §8 state matrix:
  - **Cursor expired:** server prunes change log + advances `pruned_before_seq`; client pulls stale cursor → 410 `cursor_expired` → fetches bootstrap, then atomically wipes synced tables + outbox (preserving `server_url`, `installation_id`, `user_id`, `cached_config`) and applies bootstrap; remains **signed in** with ready app state and no stale rows (only 401 signs out); pending changes discarded with the typed refresh notice (format via ARB; copy added to `ui-spec.md` §3.2/§3.3 and mock-up notice state if new — do this **before** implementing); test with scripted server + real Drift + fake clock.
  - **Offline/retrying/error states on every screen:** each list/detail screen renders offline/retrying/pending markers as specified; notice toast on sync failure; retry affordances for unknown snapshot/invite/activity footer; no blocking spinners; no lost edits offline; delete/conflict idempotency.
  - **Conflict notice copy/actor:** 409/validation/membership paths verified across expense/settlement/comment/group settings; actor resolves from local profile; unknown actor "Someone"; rejected payload never retained; server state restored via snapshot/pull; delete-already-deleted succeeds; left membership moves read-only.
  - **State matrix tests:** widget tests assert loading/empty/offline/pending/error/content for each screen where reachable; add missing golden states.
- Tests/steps:
  - [ ] **Step 1:** update `docs/design/ui-spec.md` (+ mock-up/stills) for any new notice/state copy found in the audit.
  - [ ] **Step 2:** write failing tests (`cd app && flutter test test/features/hardening` initially fails/red for identified gaps).
  - [ ] **Step 3:** fix production code/spec gaps; run `cd app && flutter test test/features/hardening` and `cd server && go test ./internal/httpapi ./internal/sync ./internal/maintenance` → PASS.
  - [ ] **Step 4:** commit `test(app): harden offline and error states`.

---

### Task 2: Accessibility and localisation completion

**Files:**
- Create: `app/test/accessibility/semantics_test.dart`, `text_scale_goldens_test.dart`, `hit_targets_focus_test.dart`, `glass_accessibility_test.dart`, `chart_semantics_test.dart`, `contrast_test.dart`, `reduced_motion_test.dart`; modify existing `app/test/l10n/arb_completeness_test.dart` from Phase 4 Task 16; modify screens/components for findings; docs `docs/accessibility.md`, `docs/i18n.md`.

**Interfaces:**
- Consumes: `docs/design/ui-spec.md` §3.6–3.9, §8; `theme-tokens.md` §1.5, §2, §8; all screens/components/ARB.
- Produces:
  - Traceability tests over **every screen/sheet in `ui-spec.md` §3.9** (no "core screens" subset): each appears in semantics, 200% text-scale and reduced-motion test tables.
  - Semantics tests using `SemanticsTester`: every interactive control has label/button/toggled/selected state; money figures include currency + signed meaning + accessible names; headings; tab selected state; icon-only buttons have labels; destructive actions labelled; dialog/sheet focus trap & dismissal; chart/split/stat bars expose text alternatives and non-colour cues (label + amount + percent/name, not colour alone); **lists read in visual order** (semantics traversal order matches visual order for Groups list, group rows, Friends, Activity, Members, filter chips).
  - Text scale 200% tests/goldens for every screen/sheet: no overflow (`tester.takeException()` null), no clipped primary CTA or money values, long names ellipsis; catch and fix layout issues.
  - Hit targets & focus: every visual key/control has ≥48 dp hit area; keyboard focus shows 2 px signal ring offset 2; tests cover compact keys/icon buttons/sheet rows.
  - Glass accessibility: verify `solid` (Reduce Transparency) and `contrast` (Increase Contrast) recipes render legibly on nav/FAB/sheets (goldens + contrast checks against underlying backgrounds/dim overlays), and selected tab remains legible in all four styles; `docs/accessibility.md` records results and iOS 27 OS-level verification remains in verify-register.
  - Contrast test: compute WCAG contrast from `TeiloColors` for all token text/surface pairs used (paper/muted/faint on panel/graphite; ink on signal/acid/rose/paper; acid/rose/signal on panel; disabled states documented) ≥ AA (4.5:1 normal, 3:1 large) — document exact ratios in `docs/accessibility.md`; fix token usage misuses.
  - Reduced motion test: with `disableAnimations` true, route cuts, sheet visibility instant, checks static, stagger/count-up/bar/split transitions zero; no timers left firing; boot skips; glass/nav condense instant.
  - Localisation: extend/keep ARB completeness test (no hardcoded user-facing strings, all strings via `AppLocalizations`, ICU plurals, no unused keys, English only shipped); verify server push templates are keyed by type and built from recipient locale (catalogue ready for translation; English launch) via contract test; RTL-safe smoke (`Directionality.rtl`) for every screen/sheet.
  - Fill `docs/accessibility.md` and `docs/i18n.md` with implemented rules, test commands, manual device/text-scale results.
- Steps:
  - [ ] **Step 1:** write failing tests for the traceability tables/checks.
  - [ ] **Step 2:** fix UI/ARB/glass findings; update goldens.
  - [ ] **Step 3:** run `cd app && flutter test test/accessibility test/l10n` → PASS.
  - [ ] **Step 4:** commit `test(app): complete accessibility checks`.

---

### Task 3: Performance measurement and optimisation

**Files:**
- Create: server benchmarks `server/internal/httpapi/benchmarks_test.go`, `server/internal/sync/bench_test.go`, `server/internal/store/query_plans_test.go`; app `app/test/performance/`, `app/integration_test/performance_test.dart` (Patrol traceAction using `runTeilo` entrypoint), `app/lib/app/test_entrypoint.dart` + shared `app/lib/testing/` fakes (created in Task 3 Step 1, consumed by Task 4), debug Android manifest network config; scripts in `tools/bench/`; docs `docs/testing/performance.md`.
- Modify: `docs/verify-register.md` (physical iOS profile pass requires Apple signing; owner action item).

**Interfaces:**
- Consumes: server endpoints/sync with synthetic 10,000 change rows dataset; app screens with synthetic 5,000-expense group and local Drift; Task 2 `runTeilo`/fakes; named reference devices (Pixel 7a-class 60 Hz, iPhone 14 Pro-class 120 Hz ProMotion).
- Produces:
  - **Deterministic CI gates:** `EXPLAIN (FORMAT JSON)` tests for hot queries (`expenses by group/date`, `change_log pull`, `active members`, `devices`, `outbox claim`, `activity`) assert index usage/no Seq Scan on large fixtures; `tools/bench/server.sh` seeds 10k change rows and measures p95 over ≥1000 requests (mutation ≤100 ms, `GET /v1/sync` ≤150 ms) in the CI `gate/server-bench` Ubuntu job and **fails** on budget (if runner variance blocks, ADR must move the budget to a named fixed reference host; no silent fallback); memory bounded metric defined as RSS/alloc delta threshold over the scripted load run recorded in docs; fix query/index issues with migration/ADR if needed.
  - **Manual reference-device pass (emulators only functional):** documented procedure and captured evidence on named Pixel 7a-class Android 60 Hz and iPhone 14 Pro-class 120 Hz for cold start → interactive ≤2.0 s, resume ≤400 ms, first frame after navigation, save commits local in one frame, <1 % dropped frames scrolling synthetic 5,000-expense group, transitions measured against **theme-tokens values** (iOS route 500 ms, Android route 340 ms, sheets 600/380 ms, hsheet 600/400 ms, standard 180–320 ms; if product wants a narrower 180–320 ms route budget update `theme-tokens.md`/mock-up/ADR first), commands `flutter run --profile`, DevTools/timeline, `IntegrationTestWidgetsFlutterBinding.traceAction`/Patrol frame timing; physical iOS profile pass needs Apple signing — tracked owner action in verify-register (use signed dev build on reference iPhone; emulator/simulator not accepted for final iOS numbers); record device/OS/build/measured numbers in docs; arm64 release APK (`flutter build apk --release --target-platform android-arm64`) size target ≤30 MB, record actual + ADR if exceeded; autosize/RepaintBoundary/const/list-key checks; fix jank/missed budgets.
  - Golden/Patrol trace tests remain deterministic CI aids; reference-device numbers are a recorded manual pass per spec §8.4. Task 3 creates `test_entrypoint.dart`/shared fakes/debug manifest in Step 1 so Task 4 Patrol tests consume them unchanged.
- Steps:
  - [ ] **Step 1:** create `runTeilo`/shared support/debug manifest; write EXPLAIN/benchmark/trace tests (red first) and record baseline numbers.
  - [ ] **Step 2:** run manual reference-device/emulator profile pass where signing allows; record exact commands/timelines/numbers and iOS signing dependency.
  - [ ] **Step 3:** optimise/fix regressions (migration/ADR if needed); re-run and record final results in `docs/testing/performance.md`.
  - [ ] **Step 4:** commit `perf: meet measured budgets`.

---

### Task 4: Patrol integration suite and emulator CI smoke

**Files:**
- Create: `app/integration_test/patrol_smoke_test.dart` (sign in with FakeAuthGateway → create group → add expense → see balance), `auth_flows_test.dart`, `expense_split_modes_test.dart`, `offline_reconnect_test.dart`, `conflict_notice_test.dart`, `settle_up_test.dart`, `comment_test.dart`, `invite_deeplink_test.dart`; `.github/workflows/ci.yml` `gate/app-e2e` job; `.github/rulesets/main.json` + `tools/tests/test_github_config.py` updated to require `gate/app-e2e`; `.github/workflows/patrol-nightly.yml`; docs `docs/testing/strategy.md`, ADR.
- Modify: `app/lib/app/test_entrypoint.dart`, debug manifest, shared fakes (created in Task 3 Step 1; this task only extends Patrol fixtures if needed).

**Interfaces:**
- Consumes: Phase 4 `ScriptedApiServer` (real HTTP in Dart, bound `127.0.0.1:0`; Patrol entrypoint passes its URL via `baseUrl` and FakeAuthGateway override), Task 3 `runTeilo`/shared support/debug manifest, real local Drift DB, `patrol` 4.12.0, Android emulator API 35 `google_apis;x86_64` on KVM-enabled Ubuntu runner.
- Produces: Patrol test suite on Android emulator executing:
  - Smoke: sign in (FakeAuthGateway) → create group → add expense → balance visible (required gate `gate/app-e2e`).
  - Auth/onboarding flows, all split modes (equal/percent/shares/exact + multi-payer), offline edit → reconnect → sync against scripted fake API, conflict notice, settle up toggle + record one/all, comment, invite deep link.
  - **Explicit CI provisioning:** Ubuntu runner `ubuntu-latest` (KVM), steps: `ls /dev/kvm` check, setup Java 17, setup Android SDK (pinned `android-actions/setup-android` action by SHA or sdkmanager), install `platforms;android-35`, `system-images;android-35;google_apis;x86_64`, `emulator`, create AVD `teilo-api35` with `avdmanager`, start with pinned `ReactiveCircus/android-emulator-runner` (action pinned by SHA, `api-level: 35`, `target: google_apis`, `arch: x86_64`, `avd-name: teilo-api35`, `emulator-options: -no-snapshot -no-window -no-audio -gpu swiftshader_indirect`, `disable-animations: true`), wait `adb wait-for-device` + `sys.boot_completed=1`; exact command **`patrol test --target integration_test/patrol_smoke_test.dart -d emulator-5554`** (verified with Patrol 4.12.0 at implementation; no alternative command in the plan). Timeouts/artifacts logs+screenshots on failure. Required in ruleset and `test_github_config.py`. Flake policy: if smoke fails twice in a rolling 20-run window (owner: release engineer), ADR moves it to `patrol-nightly.yml` and removes required gate.
  - `Makefile e2e` target runs the same command from repo root; `runTeilo` entrypoint testable in plain widget tests.
- Steps:
  - [ ] **Step 1:** add Patrol tests and CI provisioning using Task 3 entrypoint/shared support.
  - [ ] **Step 2:** verify on a local emulator (`SI` mirrors CI image) and run `python3 -m unittest tools/tests/test_github_config.py`.
  - [ ] **Step 3:** commit `test(app): add Patrol integration flows`.
- Steps:
  - [ ] **Step 1:** add testable entrypoint/overrides, shared support import, debug manifest network config, and failing Patrol smoke test.
  - [ ] **Step 2:** implement/verify Patrol tests on local emulator; update CI workflow/ruleset/tests.
  - [ ] **Step 3:** run `python3 -m unittest tools/tests/test_github_config.py` and smoke locally → PASS.
  - [ ] **Step 4:** commit `test(app): add Patrol integration flows`.

---

### Task 5: Security review, dependency and licence audit

**Files:**
- Create: `docs/security-review.md`; modify `docs/privacy.md`, `SECURITY.md`; add tests `server/internal/httpapi/security_test.go` additions, `tools/tests/test_security_config.py`; `.github/workflows/security-weekly.yml`; fix findings across server/app; `tools/licence-allowlist.txt` updates/ADR if tools-only copyleft.

**Interfaces:**
- Consumes: design spec §9.2 security model, all endpoints/app flows, PII rules.
- Produces:
  - Review checklist exercised with tests: every group-scoped read/write active-membership check in same tx (non-members 404 not_member; no cross-group leaks); invite access controls (preview requires auth; unauthenticated `/join/{token}` fallback is static/generic with no group/inviter/member data; expired/revoked/unknown errors do not leak group data; token entropy/hash-only/expiry/uses/revocation/rate limit); JWT JWKS checks (signature/iss/aud/exp/anon reject/refresh); idempotency concurrency/no rejection caching; body limit/timeouts/graceful shutdown; parameterised SQL only (sqlc/no string concat); rate limits all routes/tighter invite accept; secrets only env, no secret logs; PII scans for logs/spans/metrics/problem+json fixture secrets (extend test to HTTP error paths + metrics labels); CORS not needed (mobile API) documented; TLS terminated by proxy; no E2EE in v1 documented.
  - Push notification localisation readiness check: server templates keyed by type, built per recipient `locale`, English catalogue compiled/tested; translation strings ready in ARB/template catalogue (only `en` shipped) — contract test in server/app.
  - Dependency/licence audit: `govulncheck ./...`, `gosec ./...`, `go-licenses` allowlist, app licence script, Dependabot PR policy; scheduled weekly `.github/workflows/security-weekly.yml` runs govulncheck + dependency freshness report artifact (no paid service); record allowlist and tools in `docs/security-review.md`/ADR if changes.
  - Privacy review: data inventory, account deletion/anonymisation test (profile "Deleted user", email cleared, devices removed, history preserved, Supabase Admin retry worker), no telemetry default, retention; update `docs/privacy.md`.
- Steps:
  - [ ] **Step 1:** write failing/security tests and add checklist cases for any gap.
  - [ ] **Step 2:** run audits (govulncheck, gosec, licence checks, PII scans); fix all medium+/high findings or document accepted risk in `docs/security-review.md`.
  - [ ] **Step 3:** run `cd app && flutter test test/security`/server suites + audits → PASS.
  - [ ] **Step 4:** commit `docs: complete security review`.

---

### Task 6: Self-hosting and deployment hardening

**Files:**
- Modify: `deploy/docker-compose.yml`, `deploy/.env.example`, `server/Dockerfile`, `docs/self-hosting.md`; create `deploy/compose.observability.yml`, `deploy/otel-collector-config.yaml`, `tools/tests/test_selfhost.py`; add `.github/workflows/compose-smoke.yml` (separate scheduled/PR workflow, pinned actions, Docker service); modify `.github/workflows/ci.yml` if adding a job ref; docs `docs/observability.md`, `docs/testing/strategy.md`; `tools/tests/test_github_config.py` updated.

**Interfaces:**
- Consumes: server binary/migrations/worker; env config; Phase 2 fake-clock no-idle-query test (`TestNoIdleDBQueries`); OTel no-op default; optional SigNoz profile; design spec §3 hosting split, §6.3 deployment/observability.
- Produces:
  - Compose smoke workflow `.github/workflows/compose-smoke.yml` with explicit cases:
    1. **Worker disabled:** `postgres:19` + `migrate` + `api` with `TEILO_WORKER_ENABLED=false`, no FCM creds → `/healthz`, `/readyz` 200, `/v1/config` shape, `/metrics`, `migrate status`; clean stop.
    2. **Worker enabled + push disabled (no FCM credentials):** set worker enabled and no FCM credentials, OTLP endpoint unset; insert a notification_outbox row via `docker compose exec -T postgres psql -c "INSERT ...; SELECT pg_notify('teilo_jobs','compose-smoke');"` in the same command (the worker is notification-driven; psql insert alone wakes nothing); poll until `processed_at IS NOT NULL` and `last_error='push_disabled'`, assert no null-processed rows accumulate; assert default compose has no collector service and `api` opens no outbound OTLP connection (OTLP endpoint unset); deletion-job and no-idle-DB invariants are covered by deterministic Phase 2 integration `TestNoIdleDBQueries` and worker tests run in CI.
  - `deploy/compose.observability.yml`: profile `observability` with the complete SigNoz Docker Compose service set copied from the pinned upstream SigNoz release (verify upstream compose at implementation; services: `signoz`/query+frontend image, `signoz-otel-collector`, `clickhouse`, `zookeeper`/`keeper` as required by that release, `schema-migrator`; all images pinned by digest recorded in `docs/observability.md`), API wired with `TEILO_OTEL_OTLP_ENDPOINT=http://signoz-otel-collector:4318`; `deploy/otel-collector-config.yaml` with `transform`/`redaction` processors deleting/hashing disallowed attributes before export; tests run `docker compose --profile observability config` + collector YAML parse/redaction check; a `compose-observability-smoke` CI step (or documented local smoke if runner resources prohibit) starts the profile, waits for SigNoz/collector health, sends a test trace with fixture secrets, and asserts the exported attributes exclude them; docs explain enabling the endpoint, PII guard tests, Collector filters, dashboards (RED, sync latency/batch, change-log lag, outbox age/failures, pool, rate limits, SSE connections).
  - `docs/self-hosting.md` complete: prerequisites, one Go binary + PostgreSQL, Docker Compose quick start, hosted free topology (Neon Free + Supabase Auth, 0.25 CU cap, scale-to-zero notes), self-hosted Supabase auth setup, custom domain/reverse proxy HTTPS, env reference table for every `TEILO_*`, FCM setup + push-disabled behaviour, migrations/backups/upgrades, Neon compute budget/no idle tickers, troubleshooting; verify every command on a clean checkout (record output in docs/progress).
  - `tools/tests/test_selfhost.py` validates compose/env/docs headings/commands, observability profile config and Collector redaction config, no secrets; update `.env.example` descriptions.
- Steps:
  - [ ] **Step 1:** write failing tests for compose files/env/doc headings/config validation.
  - [ ] **Step 2:** implement deploy/obs config + self-hosting docs.
  - [ ] **Step 3:** run `python3 -m unittest tools/tests/test_selfhost.py` + compose smoke workflow locally → PASS.
  - [ ] **Step 4:** commit `docs: finish self-hosting guide`.

---

### Task 7: Release workflows, artefacts and versioning

**Files:**
- Create: `.goreleaser.yaml`, `.github/workflows/release.yml`, `docs/release.md`, `tools/tests/test_release_config.py`, `app/tool/build_notices.dart` (generates `app/assets/third_party_notices.json` consumed by About), `CHANGELOG.md` (Keep a Changelog, Unreleased); modify `VERSION`/app version `0.1.0`, `pubspec.yaml` version, `app/lib/features/account/presentation/about_screen.dart` (read generated notices), `docs/progress.md`.

**Interfaces:**
- Consumes: server build, Dockerfile, Flutter Android/iOS builds, licences allowlist/notices, pinned toolchains, Conventional Commits.
- Produces:
  - GoReleaser config building Linux/macOS/Windows amd64/arm64 `teilo` binaries with archive names, checksums, version ldflags from `VERSION`, release notes template; `goreleaser check` v2.20.6 + `goreleaser build --snapshot --clean` local dry run.
  - `release.yml` on `v*` tag: explicit GitHub Actions `permissions` `contents: write`, `packages: write`, `id-token: write` (for provenance/attestation); all actions pinned by SHA. Workflow has **guard job** asserting tag `vX.Y.Z` equals `v` + `VERSION` and `pubspec.yaml` version name (ignoring `+build`), then build jobs (server binaries/GHCR image, Android artifacts, iOS artifact) upload artifacts; **one final `publish` job** after all builds creates/uploads a draft GitHub Release, and only after every artifact upload succeeds un-drafts/publishes it (draft-release ordering asserted by `test_release_config.py`). Images: `GHCR_IMAGE` = `vars.GHCR_IMAGE` or `ghcr.io/$(echo '${{ github.repository_owner }}' | tr '[:upper:]' '[:lower:]')/teilo` (resolved once, not `OWNER` placeholder), multi-arch amd64/arm64 via buildx, login with `GITHUB_TOKEN`, tags `vX.Y.Z` + `latest`; `provenance: mode=max` and `sbom: true`. Version rules: tag `vX.Y.Z` = `v`+`VERSION` = pubspec version name; Flutter `--build-name "$(cat VERSION)"` and `--build-number "${{ github.run_number }}"`; tests enforce tag/VERSION/pubspec/build-name alignment. Exact app commands: `flutter build apk --release --split-per-abi` (unsigned/debug-signed Flutter default in CI; store-signed AAB built outside with owner keystore documented), `flutter build ios --release --no-codesign` on macOS; upload artifacts to draft release. No signing keys/Firebase secrets in repo.
  - [ ] **Step 1:** write config tests (workflow permissions/permissions ordering/draft guard/tag version rules/no secrets) that fail before files exist.
  - [ ] **Step 2:** implement goreleaser config, release workflow, docs, notices wiring.
  - [ ] **Step 3:** run `goreleaser check`, `goreleaser build --snapshot --clean`, `python3 -m unittest tools/tests/test_release_config.py` → PASS.
  - [ ] **Step 4:** commit `ci: add release workflows`.
  - `docs/release.md`: versioning, tag procedure, server binaries/image verification (checksums/provenance/SBOM), app store steps (Apple $99/year, Google Play $25, signing keys outside repo, remote push APNs key requirement), rollback, beta checklist; About third-party notices generated from `app/assets/third_party_notices.json` (Flutter registry + fonts/icons/packages) and licence check; test script checks workflow/goreleaser no `@latest`/`@main`, no secrets, required permissions/provenance/SBOM, draft-release ordering, tag/version equality, licence generation completeness.
  - `tools/tests/test_release_config.py` validates; run `goreleaser check`, `goreleaser build --snapshot --clean`, Flutter release builds where available; commit `ci: add release workflows`.

---

### Task 8: Final docs, verification register and beta readiness audit

**Files:**
- Modify: `docs/README.md`, `requirements.md`, `architecture.md`, `testing/strategy.md`, `testing/performance.md`, `observability.md`, `privacy.md`, `accessibility.md`, `i18n.md`, `self-hosting.md`, `release.md`, `progress.md`, `roadmap.md`, `glossary.md`, `verify-register.md`, `docs/adr/*` (new ADRs if decisions changed e.g. Patrol nightly, arm64 size, release details), `docs/security-review.md`; `README.md`; root `AGENTS.md` if needed.
- Create: `tools/check_final_audit.sh` / `tools/tests/test_docs_final.py`; `.github/workflows/ci.yml` scheduled checks verified.

**Interfaces:**
- Consumes: every implementation phase; design spec §8.2 gates, §8.5 DoD, §10.3 open items, design source.
- Produces:
  - All docs current with final commands, architecture matches code, diagrams/tables updated, no stale placeholders/TODO/TBD except documented open items; `verify-register.md` each `[Verify]` item marked Verified with date/evidence or Open with owner (iOS 27 glass, FCM/APNs options, Postgres tag, Flutter default min platforms, version pins, reference-device results); open items in §10.3 (reverse-DNS app id `app.teilo`, hosted API domain/`API_BASE_URL`, repository URL/Go module path, signing accounts) tracked in `docs/verify-register.md`/release docs.
  - Final gate audit: run and record output for `make check` (tools/api), server gates (`gofmt/vet/lint/test -race/coverage/security/licences/drift/build`), app gates (`format/analyze/test --coverage/goldens/drift/licence/Android debug+release/iOS no-codesign`), Patrol smoke, compose smoke, PII/commit checks; ensure all required ruleset checks pass; no personal data paths/emails in repo (allow synthetic) and no secrets; update `docs/progress.md` with beta-ready status and known limitations (no E2EE, English only, store accounts/signing external).
  - `tools/tests/test_docs_final.py`: asserts no unresolved placeholder markers in core docs (excluding explicit placeholders/verify table), required sections/links, glossary terms, release checklist; run all.
- Steps:
  - [ ] **Step 1:** write final audit tests (`tools/tests/test_docs_final.py`) and fix any doc/link/placeholder gaps.
  - [ ] **Step 2:** run full audit commands from **repo root**: `make check`, server gates (`make server-drift server-lint server-test server-cover server-security server-licences server-build`), app gates (`make app-format app-analyze app-generate app-drift-check app-test app-goldens app-licence-check app-build-android`; macOS `make app-build-ios`), Patrol/emulator smoke, compose smoke, PII/commit checks, and brand audit scan (no Splitwise names/assets in `app/lib`, `app/assets`, `server`, `deploy`, release notes/README; design/plan discussion allowlisted) in `tools/check_final_audit.sh`; record output in `docs/progress.md`.
  - [ ] **Step 3:** update `docs/verify-register.md` every `[Verify]` item Verified with date/evidence or Open; `docs/progress.md` beta-ready + known limitations.
  - [ ] **Step 4:** commit `docs: finalize beta release audit`.

---

## Phase 5 exit checklist

- [ ] Offline/conflict/error audit and cursor_expired recovery tests pass; docs updated.
- [ ] Accessibility (semantics, 200% text, contrast, reduced motion) and ARB completeness/RTL checks pass; documentation complete.
- [ ] Performance budgets measured and documented: server p95/index plans, app cold start/resume/frames/size on reference devices; regressions fixed or ADR'd.
- [ ] Patrol integration flows + CI Android emulator smoke pass; iOS no-codesign build configured.
- [ ] Security/privacy review complete; scheduled security workflow; no high findings open; licence audits pass.
- [ ] Self-hosting guide + compose smoke test pass (push-disabled, OTel no-op, Neon scale-to-zero notes, optional SigNoz profile + redaction).
- [ ] Release workflow builds server binaries + GHCR image + Android/iOS artefacts from a tag with goreleaser checks; no secrets committed.
- [ ] Final docs/verify-register/progress updated; all required gates green; beta readiness recorded.
