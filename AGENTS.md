# Teilo — repository rules for agents and contributors

These rules apply to every automated agent and human working in this repository. `CLAUDE.md` and
`GEMINI.md` point here; follow this file.

## Sources of truth

- The **design source** for all UI, copy, motion and states is
  [`docs/design/ui-spec.md`](docs/design/ui-spec.md). Visual tokens come from
  [`docs/design/theme-tokens.md`](docs/design/theme-tokens.md), never ad-hoc literals. If the
  mock-up and the UI specification disagree, the specification wins and the mock-up is fixed in
  the same change. New screens, sheets, states or transitions are added to both before they are
  built.
- Product and architecture decisions live in
  [`docs/superpowers/specs/2026-12-19-teilo-design.md`](docs/superpowers/specs/2026-12-19-teilo-design.md)
  and the ADRs under [`docs/adr/`](docs/adr/README.md).
- Executable plans live under [`docs/superpowers/plans/`](docs/superpowers/plans/). Follow the
  current plan and its Global Constraints; do not silently deviate from it.
- The docs index is [`docs/README.md`](docs/README.md).

## Ways of working

- Work test-first (TDD) for behaviour changes: write the failing test, confirm it fails, implement,
  confirm it passes.
- Update docs in the same change whenever behaviour, APIs, design, operations or process change.
- Keep changes small and focused; do not modify unrelated files, generated assets or spec/plan
  files without instruction.
- Run the repository checks before claiming completion. The canonical entry point is
  `make check`; it covers repository checks only: tool tests, API contract lint, fixture sync,
  docs checks and PII checks. When available, run server and app lint/tests separately with
  `make server-lint server-test` and `make app-analyze app-test`. Run Flutter tests through
  `make app-test` or `tools/run_flutter_tests.sh` so they stay inside the 3 GiB memory cap with
  `--concurrency=2` and leaked test processes are cleaned up.
- Use the pinned toolchains: Go **1.27.5** (`.go-version`), Flutter **3.50.3** (`.fvmrc`), and the
  Python 3 standard library for repository tools. Do not float or upgrade pins as a side effect of
  unrelated work.
- Do not commit secrets, tokens, credentials, `.env` files or private keys. Only `.env.example`
  style placeholders may be committed.

## Commit rules

- Use **Conventional Commits**: subjects match
  `^(feat|fix|chore|docs|test|refactor|perf|build|ci|revert)(\([a-z0-9-]+\))?: .+$`.
- Keep the subject to **50** characters or fewer and do not end it with a trailing `.`.
- In the commit body, at most 5 bullet lines starting with `- `, each one line long.
- Keep commits scoped and reviewable; explain the why in the body rather than restating the diff.

## Required gates

Every pull request must pass all four required status checks (see `.github/rulesets/main.json`):

- `gate/server` — Go formatting, lint, tests (`make server-lint server-test`).
- `gate/app` — Flutter analysis and tests (`make app-analyze app-test`).
- `gate/api` — OpenAPI contract lint, fixture drift check, repository tool tests.
- `gate/repo` — docs check, PII scan and Conventional Commits check.

Run `make check` locally before opening a PR and fill in the gate summary in the PR template.

## Privacy, data and assets

- **No personal data** in the repository: no real names of private individuals, home directory
  paths, real email addresses, phone numbers, addresses or secrets. Use synthetic demo data and
  `example.com` addresses for fixtures and docs.
- Do not commit local absolute paths (for example a user home directory).
- Use synthetic demo data in tests, fixtures, screenshots and seed data.
- Do not use or copy Splitwise names, logos, icons, screenshots or other assets anywhere in the
  repository, app, issues, commits or release notes; all branding and assets must be Teilo's own.
- Never paste secrets, tokens, credentials or personal data into issues, pull requests, logs or
  test output. Report security issues privately as described in [`SECURITY.md`](SECURITY.md).

## Community

- Contributions follow [`CONTRIBUTING.md`](CONTRIBUTING.md) and the
  [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md). No CLA is required.
- Report vulnerabilities privately via GitHub private security advisories as described in
  [`SECURITY.md`](SECURITY.md), not in public issues.
