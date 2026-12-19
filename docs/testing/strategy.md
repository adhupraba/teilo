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

- **Server (`gate/server`):** `gofmt`/`go vet`, `golangci-lint`, `go test -race ./...` with
  coverage gates (line ≥ 90 % on `internal/…`, `internal/money` 100 %), PostgreSQL 19 integration
  tests, `govulncheck`, `gosec`, licence allowlist (`go-licenses`), OpenAPI lint, generated-code
  drift, `go build`.
- **App (`gate/app`):** `dart format --set-exit-if-changed`, `flutter analyze --fatal-infos`
  (`very_good_analysis`), `flutter test --coverage` with gates (pure domain directories 100 %
  line; `lib/` overall ≥ 85 %), golden tests, Android debug + unsigned release build, iOS
  `--no-codesign` build on macOS, dependency licence check, Patrol smoke flow on an Android
  emulator.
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
  ranges, with a skip path for an initial commit. `gate/server` and `gate/app` run
  `make server-lint server-test` and `make app-analyze app-test` once `server/go.mod` and
  `app/pubspec.yaml` exist and skip cleanly before then.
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
