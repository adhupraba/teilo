# Teilo

Teilo is an open-source (MIT) expense-splitting app for Android and iOS, with a Flutter app and a
Go/PostgreSQL server. It is local-first and offline-capable: every screen renders from the local
database, saves commit locally immediately, and syncs in the background when a connection is
available.

## Status

**Phase 3 — app foundation complete.** Phases 0 and 1 are complete; the Go/PostgreSQL server core
is implemented on `phase-2-server-core`, and the Flutter app foundation is implemented on
`phase-3-app-foundation` (Kern Glass design tokens, components and goldens, Drift database and
migrations, money/ledger domain, API client, auth/boot, sync/outbox engine, router shell, test
harnesses, and app CI gates). Phase 4 builds the app feature screens; see
[`docs/roadmap.md`](docs/roadmap.md) and [`docs/progress.md`](docs/progress.md).

## Features

- Groups-first expense splitting with one currency per group and exact integer minor-unit money.
- Local-first, offline-capable Flutter app for Android and iOS with background sync.
- Settle-up suggestions, group balances, activity feed, comments and notifications.
- Self-hostable Go server with PostgreSQL, Supabase Auth compatibility and Docker Compose.
- No telemetry, no analytics and no ads.
- Accessible dark-only Kern Glass UI: WCAG AA contrast, 48 dp targets, 200% text scale and reduced
  motion support. English at launch, strings prepared for localisation via ARB from day one.

## Stack

- **App:** Flutter 3.50.3 / Dart 3.14.3 (Android and iOS, phone-first).
- **Server:** Go 1.27.5, PostgreSQL 19, contract-first REST (OpenAPI) with `sqlc`.
- **Auth / hosting:** Supabase Auth and PostgreSQL (Neon or self-hosted).
- **Repository tooling:** Python 3 standard-library tools and `unittest`.
- **CI gates:** `gate/server`, `gate/app`, `gate/api`, `gate/repo`.

Pinned versions live in `.fvmrc` and `.go-version`; the project version is in `VERSION`.

## Quick start

- Start with the documentation index: [`docs/README.md`](docs/README.md).
- Design source: [`docs/design/README.md`](docs/design/README.md) and the UI contract
  [`docs/design/ui-spec.md`](docs/design/ui-spec.md) (mock-up in
  [`docs/design/mockup/index.html`](docs/design/mockup/index.html)).
- Product and architecture design spec:
  [`docs/superpowers/specs/2026-12-19-teilo-design.md`](docs/superpowers/specs/2026-12-19-teilo-design.md).
- Architecture overview: [`docs/architecture.md`](docs/architecture.md).
- Self-hosting: [`docs/self-hosting.md`](docs/self-hosting.md).
- Contributing: [`CONTRIBUTING.md`](CONTRIBUTING.md) and [`AGENTS.md`](AGENTS.md).
- Security: [`SECURITY.md`](SECURITY.md).

## Privacy

Teilo includes no telemetry or third-party analytics. Self-hosting keeps all group and expense data
on infrastructure you control. See [`docs/privacy.md`](docs/privacy.md).

## Licence

[MIT](LICENSE)
