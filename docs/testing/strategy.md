# Testing strategy

Testing layers and quality gates seeded from the approved
[design spec](../superpowers/specs/2026-12-19-teilo-design.md) §8. Tests are written first for
behaviour; all gates must be green with output reported before a change is done.

## Testing layers

| Layer | Scope | Tooling / fixtures |
|---|---|---|
| **Pure Dart unit** | Money formatting/parsing, split allocator, balances, debt simplifier, sync merge rules, conflict handling, validators; property tests for ledger invariants (conservation, determinism, ≤ n−1 transfers) | `test`, shared split-vector fixture, property generators |
| **Go unit** | `internal/money` against shared split vectors, validators, auth claim checks, handlers via `httptest`, notification templates and preference filtering, rate limiter, idempotency | `testing`, `testify`, `httptest`, shared fixture |
| **Go integration (PostgreSQL)** | Real PostgreSQL 19 via testcontainers (or CI service container): migrations, transactions, change-log extraction/coalescing, sync pull/bootstrap/snapshot, 409 conflicts, invite flows, pruning and `cursor_expired`, outbox worker with fake `PushSender`, SSE hub, no idle SQL | `testcontainers-go/modules/postgres` using `postgres:19` (`TEILO_TEST_POSTGRES_IMAGE` override) |
| **Flutter widget and golden** | Design components and key screens with bundled fonts; reduced-motion and text-scale variants | `alchemist` 0.15.0, `flutter_test` |
| **Flutter integration (Patrol)** | Sign-in with `FakeAuthGateway`, create group, add expense in each split mode (+ multi-payer), offline edit → reconnect → sync against scripted fake API, conflict notice, settle up, comment, invite deep link; real local Drift DB. One CI smoke flow (sign in → add expense → see balance) on an Android emulator (KVM-enabled Ubuntu runner, API 35 x86_64); move to nightly by ADR if flaky | `patrol` 4.12.0, fake API test server in Dart |
| **Contract** | `api/openapi.yaml` linted and used as source for generated Go server code; generated code must be current; server tests exercise request/response examples | `vacuum`, `oapi-codegen`, `git diff --exit-code` |
| **Repo/docs/policy** | Required docs and relative links, ADR index, community files, fixture drift, PII scan, commit message rules, OpenAPI structure | Python `unittest` under `tools/tests/`, `tools/*.py` checks |

## Shared fixtures

- Canonical currency metadata: `api/fixtures/currencies.json` — generated from pinned Unicode
  CLDR 49.0.0 (`tools/generate_currencies.py`), compiled into Dart and Go and never fetched at
  runtime. Synced copies: `server/internal/money/fixtures/currencies.json` and
  `app/assets/fixtures/currencies.json`.
- Canonical ledger split vectors: `api/fixtures/ledger/split-vectors.json` — per split mode,
  including rounding-heavy and tie cases (equal, exact, percent basis points, shares, JPY/KWD
  exponents, multi-payer). Synced copies: `server/internal/money/testdata/split-vectors.json`
  and `app/test/fixtures/ledger/split-vectors.json`.
- `tools/sync_fixtures.py --check` fails CI when any copy drifts from the canonical fixture.

## Gates (per pull request)

- **Server (`gate/server`):** `gofmt`/`go vet`, `golangci-lint` v2.16.0 (with `gofmt`/`goimports`
  formatters and `govet`, `staticcheck`, `errcheck`, `ineffassign`, `unused`, `bodyclose`,
  `rowserrcheck`; `gosec` runs separately), a check forbidding `fmt.Print*`/`log.Print*` under
  `server/internal`, `go test -race ./...` with PostgreSQL 19 integration tests (service container
  or testcontainers via `TEILO_TEST_POSTGRES_IMAGE`, with `POSTGRES_TEST_DSN` pointing CI at the
  service), coverage gates enforced by `tools/check_server_coverage.sh` (`go test -race
  -coverpkg=./internal/...` cross-package profile; `go tool cover -func` line ≥ 90 % on
  non-generated `internal/…` files, `internal/money` 100 %; sources marked
  `Code generated … DO NOT EDIT.` are excluded), `govulncheck` v1.11.0, `gosec` v2.30.0
  (`-exclude-generated`, with justified `#nosec G115` annotations for bounded conversions),
  licence allowlist (`go-licenses` v2.0.1 via `tools/check_server_licences.sh` and
  `tools/licence-allowlist.txt`), OpenAPI lint, generated-code drift (`server-drift` runs `sqlc`
  v1.31.1 + `oapi-codegen` v2.9.0 and fails on `git diff --exit-code`), and `go build`.
- **App (`gate/app`):** `make app-get` then `make app-format app-analyze app-generate
  app-drift-check app-test app-goldens app-licence-check app-build-android`. `app-format` runs
  `dart format --set-exit-if-changed .`, `app-analyze` runs `flutter analyze --fatal-infos`
  (`very_good_analysis` + `riverpod_lint`), and `app-generate` runs `dart run build_runner build
  --delete-conflicting-outputs` + `flutter gen-l10n`; `app-drift-check` regenerates and fails on
  `git diff --exit-code` so Drift/freezed/json_serializable/riverpod and generated localization
  files stay committed. `app-test` runs `tools/run_flutter_tests.sh --coverage` and
  `tools/check_app_coverage.py`. The runner forwards to `flutter test` with
  `--concurrency=2` (parallel test isolates, never serial) and, on Linux with a systemd user
  session, runs inside a transient service capped at `MemoryMax=3G` with swap disabled and a
  600 s `RuntimeMaxSec`, killing the whole cgroup (`KillMode=control-group`) so a timed-out test
  cannot leave detached `flutter_tester` processes consuming memory; before each run it stops
  leaked test scopes from earlier interrupted runs (`make app-test-clean` does this manually).
  Without systemd it falls back to `timeout` with SIGTERM first. `tools/check_app_coverage.py`
  enforces 100 % line coverage for every non-generated file under
  `lib/core/money/` and `lib/core/ledger/` plus `lib/core/sync/sync_policy.dart` (missing target
  paths or LCOV records fail). The overall `lib/` ≥ 85 % denominator is built by walking every
  non-generated `lib/**/*.dart` file on disk and summing its LCOV DA lines: every disk source must
  be represented in `coverage/lcov.info` or fail as missing executable source, except genuinely
  zero-executable barrels, abstract interfaces and constant token tables listed with review
  reasons in `tools/app-coverage-zero-code.json`. Generated/localization files (`*.g.dart`,
  `*.freezed.dart`, `lib/l10n/generated/**`) remain excluded; a new untested file cannot silently
  leave the denominator.
  `make app-goldens` verifies the committed component and motion goldens normally (never
  `--update-goldens`). `make app-licence-check` runs `tools/check_app_licences.py --check`:
  it reads each resolved runtime package's `LICENSE`/`LICENSE.*` from the package graph (dev-only
  packages excluded), reads bundled `assets/fonts/OFL-*.txt` font licences and the Lucide ISC
  licence, enforces the allowlist in `tools/app-licence-allowlist.txt` (MIT, Apache-2.0,
  BSD-2-Clause, BSD-3-Clause, ISC, OFL-1.1), uses `tools/app-licence-spdx.json` for Flutter SDK
  packages without package-local metadata, and verifies the deterministic bundled
  `app/assets/third_party_notices.json` consumed by About. Package pubspec `platforms:` metadata
  is never used to skip a package: the only platform-only exclusions are the explicit reviewed
  Linux-only entries `nm` and `dbus` in `tools/app-licence-exclusions.json` (MPL-2.0, pulled by
  `connectivity_plus` 7.3.2, never linked into Android/iOS binaries). The checker reports every
  exclusion on stdout, leaves excluded packages out of the mobile notices, continues traversing
  and checking their dependencies, and fails on any unlisted non-allowlisted package (including
  MPL-2.0).
  `make app-build-android` builds a debug APK and an unsigned release APK; the separate macOS CI
  job `gate/app-ios` runs `make app-build-ios` (`flutter build ios --no-codesign`). The Patrol
  emulator smoke flow remains a Phase 5 hardening gate; the current `integration_test/` placeholder
  compiles under `flutter analyze`.
- **API (`gate/api`):** OpenAPI lint and structure checks.
- **Repo (`gate/repo`):** Conventional Commits check, docs updated/links, no personal data,
  PII scan.
- **Scheduled:** weekly `govulncheck` and dependency freshness report.

## CI enforcement

- [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) defines the four required jobs
  `gate/api`, `gate/repo`, `gate/server` and `gate/app`. Toolchains are read from `.go-version`
  and `.fvmrc`; every action is pinned to a full commit SHA with a release tag comment, and
  Dependabot updates them weekly along with `gomod` (`/server`), `pub` (`/app`) and `docker`
  (`/deploy`).
- `gate/api` installs Vacuum v0.43.2, lints the OpenAPI contract, checks fixture sync drift and
  runs the repository tool tests. `gate/repo` runs the docs check, PII scan and Conventional
  Commits check on pull-request base/head ranges (never the synthetic merge commit) and on push
  ranges, with a skip path for an initial commit.
- `gate/server` has no skip path: it starts a PostgreSQL 19 service container (`postgres:19`,
  healthy before tests), sets `TEILO_TEST_POSTGRES_IMAGE=postgres:19` and `POSTGRES_TEST_DSN`
  for the service, reads Go from `.go-version` with module caching, installs the pinned tools
  (`golangci-lint` v2.16.0, `govulncheck` v1.11.0, `gosec` v2.30.0, `go-licenses` v2.0.1,
  `sqlc` v1.31.1, `oapi-codegen` v2.9.0, `vacuum` v0.43.2) and runs
  `make server-drift server-lint server-test server-cover server-security server-licences server-build`.
  Local equivalents use the installed pinned tool when present and otherwise fall back to the
  same pinned version through `go run`; `tools/check_server_coverage.sh`,
  `tools/check_server_licences.sh`, `tools/check_go_prints.py` and `tools/licence-allowlist.txt`
  are covered by Python `unittest` tests (`make tool-test`).
- `gate/app` has no skip path: it reads Flutter from `.fvmrc` with pinned actions and runs the real
  app gate chain above on Ubuntu. The macOS job `gate/app-ios` reads the same `.fvmrc` pin and
  runs `make app-build-ios`; it is a distinct status context and does not replace the
  ruleset-required `gate/app` context. `tools/check_app_coverage.py`,
  `tools/check_app_licences.py`, their fixtures under `tools/tests/`, and the committed
  `app/assets/third_party_notices.json` are checked by `make tool-test` and `gate/app`.
- **Platform-only licence exclusion decision (2026-12-20):** the plan-pinned
  `connectivity_plus` 7.3.2 dependency resolves Linux-only `nm` and `dbus` (MPL-2.0), which are
  not linked into Android/iOS binaries. They are excluded from mobile third-party notices only
  through the explicit reviewed entries in `tools/app-licence-exclusions.json` (licence plus
  Linux-only origin/reason), reported on every checker run, and their dependencies are still
  checked. The checker does not skip packages from pubspec `platforms:` metadata; unlisted
  non-allowlisted packages, including MPL-2.0, fail. Zero-executable coverage exceptions are
  similarly explicit and reviewed in `tools/app-coverage-zero-code.json`.
- Server secrets and personal data stay out of logs/spans by construction (`obs.Attr` allowlist)
  and the `gate/server` tests cover fixtures, PII redaction and no-op telemetry defaults.
- `.github/rulesets/main.json` requires `gate/server`, `gate/app`, `gate/api` and `gate/repo` on
  `main` and blocks force pushes and branch deletion. Repository-level settings that ruleset JSON
  cannot express — squash merge only, linear history, and deleting the head branch on merge — are
  applied in GitHub repository settings at creation; see [CONTRIBUTING](../../CONTRIBUTING.md).

## Related docs

- [Performance testing](performance.md)
- [Architecture overview](../architecture.md)
- [Observability](../observability.md)

## Sources

- [Design spec](../superpowers/specs/2026-12-19-teilo-design.md) §8.1–§8.5, §7.1.
- [UI specification](../design/ui-spec.md) §10 (motion and interaction test plan).
