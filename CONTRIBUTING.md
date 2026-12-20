# Contributing to Teilo

Thanks for helping build Teilo. This guide covers local setup, commit rules, the pull request
process and gates. Automated agents should also read [`AGENTS.md`](AGENTS.md); all contributors must
follow the [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).

No Contributor License Agreement (CLA) is required. By contributing you agree that your
contributions are licensed under the repository's [MIT licence](LICENSE).

## Setup

Use the pinned toolchains from `.go-version` (Go 1.27.5), `.fvmrc` (Flutter 3.50.3) and the
Python 3 standard library for repository tools.

- **Python tools:** run repository tests and checks with `python3 -m unittest discover -s tools/tests`
  and the scripts under `tools/`. No third-party Python packages are required.
- **Go server:** install Go 1.27.5 from `.go-version`, then run
  `make server-drift server-lint server-test server-cover server-security server-licences server-build`
  (individual targets are available from `make help`).
- **Flutter app (added in Phase 3):** install FVM and Flutter 3.50.3 from `.fvmrc`, then run
  `make app-analyze` and `make app-test` once `app/` exists.
- **All checks:** `make check` is the canonical local entry point for repository checks; run the
  `make server-*` targets above for the Go server gate. Placeholder `make app-*` and `make e2e`
  targets fail with a clear message until the Flutter app and e2e suites have been added.

Do not commit secrets, `.env` files, credentials or personal data. Only placeholder `.env.example`
files may be committed.

## Commit rules (Conventional Commits)

Commit subjects must match:

```text
^(feat|fix|chore|docs|test|refactor|perf|build|ci|revert)(\([a-z0-9-]+\))?: .+$
```

- Subject length: **50 characters or fewer**.
- No trailing `.` at the end of the subject.
- Body bullet lines must start with `- ` and there may be at most **5** of them.
- Use the imperative mood and explain the why.

Examples: `feat(server): add group endpoints`, `docs: update self-hosting guide`.

## Pull request process

1. Branch from the current default branch and keep changes focused.
2. Write or update tests first for behaviour changes (TDD), then implement.
3. Update relevant docs in the same change, including the design source and mock-up if UI, copy,
   states or motion change.
4. Run `make check` and ensure every available gate passes locally.
5. Open a pull request using the repository template. Fill in the summary, change type,
   spec/design update checkbox, gate summary, screenshots or stills for UI changes, and the
   data/privacy checklist.
6. Address review feedback; pull requests are squash-merged with a linear history.

The four required status checks are:

| Gate | Scope |
|---|---|
| `gate/server` | Server drift (sqlc/oapi-codegen/OpenAPI lint), Go format/vet/lint, race tests, coverage, security/licences and build (see [testing strategy](docs/testing/strategy.md)) |
| `gate/app` | Flutter analyze and tests |
| `gate/api` | OpenAPI contract lint, fixture drift and tool tests |
| `gate/repo` | Docs check, PII scan and commit message check |

`.github/rulesets/main.json` enforces these required checks and blocks force pushes and branch
deletion. Repository-level settings (squash merge only, linear history, delete branch on merge) are
applied by maintainers when the repository is created.

## Code style

- Follow the existing structure, naming and patterns in the touched area.
- Go code uses standard `gofmt`/`go vet` conventions and the repository's lint configuration.
- Dart/Flutter code follows `flutter analyze` and `dart format`; UI detail comes from
  `docs/design/theme-tokens.md`, never ad-hoc literals.
- Keep functions small and focused; prefer clear names over comments that restate code.
- Add tests for new behaviour and regressions; keep fixtures synthetic and free of personal data.
- Python tools use only the standard library and are covered by `unittest` tests under
  `tools/tests/`.
- Do not add telemetry, analytics or ads, and do not use third-party branded assets.

## Design and docs changes

- The UI contract is [`docs/design/ui-spec.md`](docs/design/ui-spec.md) and the design source rules
  are in [`docs/design/README.md`](docs/design/README.md). Update the specification and mock-up
  together when a screen, sheet, state or transition changes.
- Significant architecture decisions are recorded as ADRs under [`docs/adr/`](docs/adr/README.md).
- Keep relative documentation links valid; `gate/repo` checks the docs.

## Issues and security

- Use the GitHub bug and feature issue templates; include scope, expected behaviour and design
  references where relevant. Never include secrets, tokens or personal data in issues or logs.
- Do not report vulnerabilities in public issues. Follow [`SECURITY.md`](SECURITY.md) and use
  GitHub private security advisories.
