# Phase 0 — Repository Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Establish the Teilo repository baseline: docs knowledge base, ADRs, agent/contributor rules, pinned toolchains, shared fixtures, OpenAPI v0, policy tooling, Makefile/deploy skeleton, CI gates and branch rulesets.

**Architecture:** Monorepo at the repository root with `docs/`, `api/`, `server/`, `app/`, `deploy/`, `tools/`, `.github/`. The design source already exists in `docs/design/` and the design spec in `docs/superpowers/specs/2026-12-19-teilo-design.md`; this phase commits them alongside the repository baseline. Later phases add the Go server (Phase 2), Flutter app (Phase 3), features (Phase 4) and hardening/release (Phase 5).

**Tech Stack:** Git/GitHub Actions, Python 3.12+ standard-library tooling (dev-only, not shipped), Go 1.27.5 (for OpenAPI linting and later server), Flutter 3.50.3 / Dart 3.14.3 (pinned now, used in Phase 3), PostgreSQL 19, OpenAPI 3.1, Docker Compose.

**Spec:** [`docs/superpowers/specs/2026-12-19-teilo-design.md`](../specs/2026-12-19-teilo-design.md) (approved 2026-12-19); design source [`docs/design/README.md`](../../design/README.md), [`ui-spec.md`](../../design/ui-spec.md), [`theme-tokens.md`](../../design/theme-tokens.md).
**Peer review:** two independent hardened review passes (2026-12-19) — CHANGES REQUIRED both times; findings resolved in this revision (see [`REVIEW_LOG.md`](REVIEW_LOG.md)).

## Global Constraints

- Licence: **MIT** for the project. Shipped dependency licences: MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC; OFL-1.1 for fonts; ISC for Lucide icons. Tools-only copyleft allowed only if never linked into a distributed binary and recorded in an ADR.
- Toolchains pinned: **Flutter 3.50.3 / Dart 3.14.3** (`.fvmrc`), **Go 1.27.5** (`.go-version`), **PostgreSQL 19** (`postgres:19` in compose), OpenAPI **3.1**.
- Design source is the visual/interaction contract: `docs/design/ui-spec.md` wins over the mock-up. Never copy Splitwise names/assets into the app, shipping assets or release notes.
- Every string in the app is localised through ARB from day one; only `en` ships. Dark-only; no telemetry; no personal data in the repo (synthetic `@example.com` data only); scripts must not print personal paths/emails.
- Commit messages: Conventional Commits (`feat`, `fix`, `chore`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, `revert`), subject **≤ 50 characters**, no trailing period, **≤ 5 body bullet lines**.
- Tests/verification first for behaviour; all gates green before completion; docs updated; no secrets/personal paths committed.
- The existing untracked `docs/design/**` and `docs/superpowers/specs/2026-12-19-teilo-design.md` are the approved design baseline — commit them in Task 1, do not rewrite them in this phase.

## Review Focus

- **Personal path/email leaks into committed files** — a contributor commits a home-directory path or a personal-domain email in a fixture/doc; `tools/check_pii.py` must reject home paths/personal emails and allow synthetic `example.com` addresses (Task 8; CI `gate/repo`).
- **Toolchain drift between pins and CI** — `.fvmrc` says one Flutter version while CI installs another; `tools/tests/test_repo_baseline.py` and CI read `.fvmrc`/`.go-version` as the single source (Tasks 1 and 10).
- **Fixture drift between `api/fixtures/` and the server/app copies** — currency or split vectors diverge after an edit; `tools/sync_fixtures.py --check` fails CI when copies differ (Tasks 5, 6, 10).
- **Invalid or incomplete OpenAPI v0** — a broken spec blocks generated code in Phase 2; vacuum lint + contract structure test run in `gate/api` (Task 7).
- **Broken docs navigation or missing required docs** — `docs/README.md` links to a missing file or a required doc is absent; `tools/check_docs.py`/`test_docs.py` enforce existence and relative link resolution (Tasks 2, 8).

---

### Task 1: Repository baseline, licence, hygiene and toolchain pins

**Files:**
- Create: `LICENSE`, `.editorconfig`, `.gitattributes`, `.gitignore`, `.fvmrc`, `.go-version`, `VERSION`
- Create: `tools/tests/test_repo_baseline.py`
- Commit existing: `docs/design/**`, `docs/superpowers/specs/2026-12-19-teilo-design.md`

**Interfaces:**
- Consumes: nothing.
- Produces: `.fvmrc` = `{"flutter":"3.50.3"}`; `.go-version` = `1.27.5\n`; `VERSION` = `0.1.0\n`; MIT `LICENSE` text.

- [ ] **Step 1: Write the failing baseline test**

`tools/tests/test_repo_baseline.py`:
```python
import json, pathlib, unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class RepoBaselineTest(unittest.TestCase):
    def test_required_root_files_exist(self):
        for name in ["LICENSE", ".editorconfig", ".gitattributes", ".gitignore",
                     ".fvmrc", ".go-version", "VERSION", "README.md"]:
            self.assertTrue((ROOT / name).is_file(), name)

    def test_toolchain_pins(self):
        self.assertEqual(json.loads((ROOT / ".fvmrc").read_text()), {"flutter": "3.50.3"})
        self.assertEqual((ROOT / ".go-version").read_text().strip(), "1.27.5")
        self.assertEqual((ROOT / "VERSION").read_text().strip(), "0.1.0")

    def test_mit_licence(self):
        text = (ROOT / "LICENSE").read_text()
        self.assertIn("MIT License", text)
        self.assertIn("Permission is hereby granted", text)

    def test_env_example_not_ignored(self):
        import subprocess
        r = subprocess.run(["git", "check-ignore", "-q", "deploy/.env.example"], cwd=ROOT)
        self.assertNotEqual(r.returncode, 0, "deploy/.env.example must not be ignored")
```

- [ ] **Step 2: Run it to see it fail**

Run: `python3 -m unittest tools/tests/test_repo_baseline.py -v`
Expected: FAIL with file-not-found / missing files.

- [ ] **Step 3: Create the files**

- `LICENSE`: standard MIT text, copyright `2026 Teilo contributors`.
- `.fvmrc`: `{"flutter":"3.50.3"}`
- `.go-version`: `1.27.5`
- `VERSION`: `0.1.0`
- `.editorconfig`: UTF-8, LF, final newline, 2-space for `*.{dart,yml,yaml,json,md}`, tabs for `Makefile`/`*.go` (gofmt), max line length off.
- `.gitattributes`: `* text=auto eol=lf`, `*.png binary`, `*.ttf binary`, `*.otf binary`.
- `.gitignore`: `.env`, `.env.*`, `!.env.example`, `!deploy/.env.example` (negations must follow `.env.*`), `server/bin/`, `server/teilo`, `app/build/`, `app/.dart_tool/`, `app/.flutter-plugins*`, `app/android/.gradle/`, `app/ios/Pods/`, `app/ios/.symlinks/`, `.idea/`, `.DS_Store`, `*.log`, `coverage/`.
- `README.md`: project summary, MIT, quick links to docs (will be expanded in Task 4).

- [ ] **Step 4: Re-run baseline test**

Run: `python3 -m unittest tools/tests/test_repo_baseline.py -v`
Expected: PASS.

- [ ] **Step 5: Commit baseline including design source**

```bash
git branch -M main
git add LICENSE .editorconfig .gitattributes .gitignore .fvmrc .go-version VERSION README.md docs/design docs/superpowers/specs tools/tests/test_repo_baseline.py
git commit -m "chore: establish repo baseline"
```

---

### Task 2: Docs knowledge base skeleton and verify register

**Files:**
- Create: `docs/README.md`, `docs/requirements.md`, `docs/architecture.md`, `docs/testing/strategy.md`, `docs/testing/performance.md`, `docs/observability.md`, `docs/privacy.md`, `docs/accessibility.md`, `docs/i18n.md`, `docs/self-hosting.md`, `docs/progress.md`, `docs/roadmap.md`, `docs/glossary.md`, `docs/verify-register.md`, `docs/adr/README.md` (placeholder index populated in Task 3)
- Create: `tools/tests/test_docs.py`

**Interfaces:**
- Consumes: `docs/superpowers/specs/2026-12-19-teilo-design.md`, `docs/design/`.
- Produces: every required doc has a top-level `#` title and a `## Sources` or content body; `docs/README.md` is the start-here index with relative links to every doc/spec/design source.

- [ ] **Step 1: Write the failing docs test**

`tools/tests/test_docs.py`:
```python
import pathlib, re, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
REQUIRED = [
    "docs/README.md", "docs/requirements.md", "docs/architecture.md",
    "docs/testing/strategy.md", "docs/testing/performance.md", "docs/observability.md",
    "docs/privacy.md", "docs/accessibility.md", "docs/i18n.md", "docs/self-hosting.md",
    "docs/progress.md", "docs/roadmap.md", "docs/glossary.md", "docs/verify-register.md",
]
class DocsTest(unittest.TestCase):
    def test_required_docs_exist(self):
        for p in REQUIRED:
            self.assertTrue((ROOT / p).is_file(), p)
            self.assertTrue((ROOT / p).read_text().lstrip().startswith("# "), p)
    def test_index_links_resolve(self):
        text = (ROOT / "docs/README.md").read_text()
        for link in re.findall(r"\]\(([^)#]+)", text):
            if link.startswith("http") or link.startswith("mailto:"):
                continue
            self.assertTrue((ROOT / "docs" / link).exists(), link)
```

- [ ] **Step 2: Run to fail**

Run: `python3 -m unittest tools/tests/test_docs.py -v`
Expected: FAIL (missing docs).

- [ ] **Step 3: Create the docs skeleton**

`docs/README.md` links (relative to `docs/`): `../README.md`, `requirements.md`, `../superpowers/specs/2026-12-19-teilo-design.md`, `../design/README.md`, `../design/ui-spec.md`, `../design/theme-tokens.md`, `adr/README.md`, `architecture.md`, `testing/strategy.md`, `testing/performance.md`, `observability.md`, `privacy.md`, `accessibility.md`, `i18n.md`, `self-hosting.md`, `verify-register.md`, `progress.md`, `roadmap.md`, `glossary.md`. Task 5 adds `../api/README.md`; Task 7 adds the `../api/openapi.yaml` link once it exists.

Create each doc with a `#` title and concise seeded content from the spec (not empty):
- `requirements.md`: goals/non-goals/anti-goals, scope, screen inventory pointer to design source.
- `architecture.md`: repository layout, Flutter layers, Go modular monolith packages, data model table list, sync protocol summary, API surface table.
- `testing/strategy.md`: testing layers (Dart unit, Go unit, Postgres integration, widget/golden, Patrol, contract), fixture paths.
- `testing/performance.md`: reference devices (Pixel 7a-class 60 Hz, iPhone 14 Pro-class 120 Hz), budgets from spec §8.4, measurement commands placeholders to fill in Phase 5.
- `observability.md`: slog + Prometheus always on; OTel no-op unless `TEILO_OTEL_OTLP_ENDPOINT`; SigNoz optional profile; PII allowlist rules.
- `privacy.md`: collected data, deletion/anonymisation, no telemetry, retention (change log 90 days, activity never pruned).
- `accessibility.md`, `i18n.md`: AA contrast, 200 % text scale, 48 dp targets, reduced motion; ARB en first, ICU plurals, push keyed templates.
- `self-hosting.md`: one Go binary + PostgreSQL, Supabase Auth external, Docker Compose, required env names (fill commands in Phase 5).
- `glossary.md`: terms (group, member, expense, settlement, share, basis point, cursor, change_log, outbox).
- `progress.md`: initial log `2026-12-19 — design approved; Phase 0 in progress`.
- `roadmap.md`: Phase 0–5 table from spec §10.1 with design source approved, plus the §10.3 open items recorded as release-time decisions.
- `verify-register.md`: table of `[Verify]` items from spec/design source (iOS 27 glass slider/accessibility, FCM foreground/APNs options, Flutter default min platform versions, sqlc/oapi-codegen versions, postgres:19 tag, Supabase claims) and §10.3 open items (reverse-DNS app id `app.teilo`, hosted API domain/`API_BASE_URL`, repository URL/Go module path, final fonts already chosen in design source): each with owner, when to verify, status Planned.

- [ ] **Step 4: Run test**

Run: `python3 -m unittest tools/tests/test_docs.py -v`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add docs tools/tests/test_docs.py
git commit -m "docs: add knowledge base skeleton"
```

---

### Task 3: ADR index and initial architecture decision records

**Files:**
- Create: `docs/adr/README.md`, `docs/adr/template.md`
- Create: `docs/adr/0001-local-first-offline-sync.md`, `0002-modular-monolith-postgres.md`, `0003-supabase-auth-neon-host.md`, `0004-one-currency-per-group-int64.md`, `0005-contract-first-rest-openapi-sqlc.md`, `0006-otel-noop-default-pii-masking.md`, `0007-kern-glass-groups-first-design.md`, `0008-notification-driven-worker-sse.md`
- Create: `tools/tests/test_adrs.py`

**Interfaces:**
- Consumes: spec decisions §4, §6, §7, §13.
- Produces: ADR statuses `Accepted`; index links; each ADR sections `Status`, `Context`, `Decision`, `Consequences`.

- [ ] **Step 1: Write failing ADR test**

`tools/tests/test_adrs.py`:
```python
import pathlib, re, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
ADRS = ["0001-local-first-offline-sync.md", "0002-modular-monolith-postgres.md",
        "0003-supabase-auth-neon-host.md", "0004-one-currency-per-group-int64.md",
        "0005-contract-first-rest-openapi-sqlc.md", "0006-otel-noop-default-pii-masking.md",
        "0007-kern-glass-groups-first-design.md", "0008-notification-driven-worker-sse.md"]
class AdrTest(unittest.TestCase):
    def test_adrs_and_sections(self):
        for name in ADRS:
            p = ROOT / "docs/adr" / name
            self.assertTrue(p.is_file(), name)
            text = p.read_text()
            for h in ["## Status", "## Context", "## Decision", "## Consequences"]:
                self.assertIn(h, text, f"{name}: {h}")
            self.assertIn("Accepted", text)
    def test_index_links(self):
        text = (ROOT / "docs/adr/README.md").read_text()
        for name in ADRS:
            self.assertIn(name, text)
```

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_adrs.py -v` → FAIL.

- [ ] **Step 3: Write ADRs**

- `template.md`: status/context/decision/consequences/alternatives/follow-ups.
- `0001`: Drift/SQLite local source of truth, outbox, cursor sync, deterministic conflict policy; rejects network-first/CRDT.
- `0002`: one Go binary (HTTP + in-process worker) + PostgreSQL 19 modular monolith; rejects microservices/BaaS.
- `0003`: Supabase Auth (auth only) + Neon Free PostgreSQL recommended hosted split; server stays provider-neutral (`DATABASE_URL`, JWKS).
- `0004`: int64 minor units, one currency per group, no FX, largest-remainder splits, pinned currency fixture.
- `0005`: OpenAPI 3.1 contract-first REST, `net/http` + oapi-codegen strict server, pgx/v5 + sqlc, no ORM/framework, idempotency keys.
- `0006`: OpenTelemetry no-op unless `TEILO_OTEL_OTLP_ENDPOINT`; PII allowlist; SigNoz optional; no vendor lock-in.
- `0007`: Kern Glass groups-first design direction + design source authority; no cross-currency money totals; no global add/insights.
- `0008`: notification-driven worker with `LISTEN/NOTIFY`, lazy re-arm, no idle DB tickers; SSE cursor wake-ups with 30 s fallback only while disconnected.
- Replace the Task 2 `docs/adr/README.md` placeholder with the full ADR index table linking all eight records.

- [ ] **Step 4: Run test** — `python3 -m unittest tools/tests/test_adrs.py -v` → PASS.

- [ ] **Step 5: Commit**

```bash
git add docs/adr tools/tests/test_adrs.py
git commit -m "docs: add initial ADRs"
```

---

### Task 4: Agent, contributor, security and GitHub community docs

**Files:**
- Create: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `.github/CODEOWNERS`, `.github/PULL_REQUEST_TEMPLATE.md`, `.github/ISSUE_TEMPLATE/bug.yml`, `.github/ISSUE_TEMPLATE/feature.yml`
- Modify: `README.md` (full project overview)
- Create: `tools/tests/test_community_docs.py`

**Interfaces:**
- Consumes: docs skeleton, ADRs, design source.
- Produces: `CLAUDE.md` and `GEMINI.md` are short pointers to `AGENTS.md` (same rules); `AGENTS.md` contains commit rules, gates, docs-first rules, no-PII/no-Splitwise-assets rules; PR template has gate summary section.

- [ ] **Step 1: Write failing test**

`tools/tests/test_community_docs.py`:
```python
import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
FILES = ["AGENTS.md", "CLAUDE.md", "GEMINI.md", "CONTRIBUTING.md", "SECURITY.md",
         "CODE_OF_CONDUCT.md", ".github/CODEOWNERS", ".github/PULL_REQUEST_TEMPLATE.md",
         ".github/ISSUE_TEMPLATE/bug.yml", ".github/ISSUE_TEMPLATE/feature.yml"]
class CommunityDocsTest(unittest.TestCase):
    def test_files_exist(self):
        for f in FILES:
            self.assertTrue((ROOT / f).is_file(), f)
    def test_agent_rules_cover_required_topics(self):
        text = (ROOT / "AGENTS.md").read_text().lower()
        for phrase in ["conventional commits", "50", "gate", "design source", "no personal data"]:
            self.assertIn(phrase, text)
```

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_community_docs.py -v` → FAIL.

- [ ] **Step 3: Write docs**

- `AGENTS.md`: repo rules for agents (design source authority `docs/design/ui-spec.md`; executable plans; TDD; commit rules; required gates; docs updated per change; no personal data/home paths/real emails; synthetic demo data; no Splitwise assets; pinned toolchains; run `make check`; do not commit secrets). Keep wording accurate (use "Splitwise" only in the prohibition line, not as brand usage).
- `CLAUDE.md` / `GEMINI.md`: `# Teilo` + "Read and follow AGENTS.md and the design source..." pointer.
- `README.md`: Teilo pitch, MIT, features, stack, quick start pointers (`docs/README.md`, design source), status (Phase 0), no telemetry, self-hostable.
- `CONTRIBUTING.md`: setup for Go/Flutter/Python tools, conventional commits rules exact values, PR process/gates, code style, DCO? no CLA, issue/security pointers.
- `SECURITY.md`: supported versions, reporting via GitHub private security advisory (no email), scope, no secrets in issues.
- `CODE_OF_CONDUCT.md`: Contributor Covenant v2.1 reference/text with contact via repository maintainers (no personal email).
- `.github/CODEOWNERS`: `* @OWNER/teilo-maintainers` placeholder noted as owner to replace when GitHub org exists.
- PR template: summary, change type, spec/design update checkbox, gate summary table (`gate/server`, `gate/app`, `gate/api`, `gate/repo`), screenshots/stills for UI changes, data/privacy checklist.
- Issue templates: bug/feature with description/repro/expected/scope/design references; no secrets.

- [ ] **Step 4: Run test** — `python3 -m unittest tools/tests/test_community_docs.py -v` → PASS.

- [ ] **Step 5: Commit**

```bash
git add AGENTS.md CLAUDE.md GEMINI.md README.md CONTRIBUTING.md SECURITY.md CODE_OF_CONDUCT.md .github tools/tests/test_community_docs.py
git commit -m "docs: add contributor and agent rules"
```

---

### Task 5: Currency fixture generator, canonical fixture and sync tool

**Files:**
- Create: `tools/generate_currencies.py`, `api/fixtures/currencies.json`, `api/README.md`
- Create: `server/internal/money/fixtures/currencies.json`, `app/assets/fixtures/currencies.json`
- Create: `tools/sync_fixtures.py`, `tools/tests/test_currency_fixture.py`, `tools/tests/test_sync_fixtures.py`, `tools/tests/fixtures/cldr/`
- Modify: `docs/README.md` (add `../api/README.md` link)

**Interfaces:**
- Consumes: CLDR JSON files from pinned **Unicode CLDR 49.0.0** (fixed; no auto-upgrade in this phase).
- Produces: fixture JSON schema:
```json
{"cldr_version":"49.0.0","currencies":[{"code":"EUR","name":"Euro","symbol":"€","exponent":2}]}
```
sorted by `code`; `symbol` is a short display hint (CLDR symbol or code fallback); `tools/sync_fixtures.py [--root DIR] [--check] [--only NAME]` resolves sources/destinations under `DIR` (default repo root), copies canonical fixtures into configured destinations and exits 1 on any drift in `--check`.

- [ ] **Step 1: Write the failing fixture test**

`tools/tests/test_currency_fixture.py`:
```python
import json, pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
class CurrencyFixtureTest(unittest.TestCase):
    def test_schema_and_values(self):
        doc = json.loads((ROOT / "api/fixtures/currencies.json").read_text())
        self.assertEqual(doc["cldr_version"], "49.0.0")
        rows = doc["currencies"]
        self.assertGreaterEqual(len(rows), 150)
        by = {r["code"]: r for r in rows}
        self.assertEqual(len(by), len(rows))
        for code, row in by.items():
            self.assertRegex(code, r"^[A-Z]{3}$")
            self.assertIsInstance(row["name"], str)
            self.assertTrue(row["symbol"])
            self.assertIn(row["exponent"], (0, 2, 3, 4))
        for code, exp in {"EUR": 2, "USD": 2, "GBP": 2, "INR": 2, "JPY": 0,
                          "KWD": 3, "BHD": 3, "CLF": 4}.items():
            self.assertEqual(by[code]["exponent"], exp, code)
        self.assertEqual([r["code"] for r in rows], sorted(by))
```
`tools/tests/test_sync_fixtures.py` creates a temp workspace with both canonical fixtures under `--root <tmp>`, runs `--only currencies`, asserts copies match, modifies a copy and asserts `--check --root <tmp>` exits 1.

- [ ] **Step 2: Run tests to fail** — `python3 -m unittest tools/tests/test_currency_fixture.py tools/tests/test_sync_fixtures.py -v` → FAIL.

- [ ] **Step 3: Implement generator and sync tool**

- `tools/generate_currencies.py` (stdlib only):
  - CLI: `python3 tools/generate_currencies.py --version 49.0.0 [--cldr-json-dir <dir>] --out api/fixtures/currencies.json`.
  - If `--cldr-json-dir` omitted, download CLDR JSON with `urllib.request` from `https://raw.githubusercontent.com/unicode-org/cldr-json/49.0.0/cldr-json/...` (files: `cldr-core/supplemental/currencyData.json` and `cldr-numbers-full/main/en/currencies.json`).
  - Select every code present in `supplemental.currencyData.region[*][*]` entries with no `_to` (current currency entries, **including non-tender funds such as CLF**; do not filter `_tender`, which is a string `"false"` in CLDR JSON); dedupe and sort; exponent from `currencyData.fractions[code]["_digits"]` (string) else `currencyData.fractions["DEFAULT"]["_digits"]`, converted with `int()`; name/symbol from `main.en.currencies[code]` (`displayName`, `symbol`), fallback displayName/code; require 3-letter uppercase ISO codes.
  - Add a tiny local CLDR fixture under `tools/tests/fixtures/cldr/` with 3 currencies (`EUR`,`JPY`,`KWD`) and a test running the generator against it offline (include string `_digits` values and a `DEFAULT` fallback).
  - Run generator against CLDR 49.0.0 and commit `api/fixtures/currencies.json` (record the release string in `api/README.md`).
- `tools/sync_fixtures.py`: destination map:
  - `api/fixtures/currencies.json` → `server/internal/money/fixtures/currencies.json`, `app/assets/fixtures/currencies.json`
  - `api/fixtures/ledger/split-vectors.json` → `server/internal/money/testdata/split-vectors.json`, `app/test/fixtures/ledger/split-vectors.json` (run full sync at the end of Task 6; in Task 5 run with `--only currencies`).
  - Implementation: `--root DIR` defaults to repo root; resolve all sources/destinations under it; copy canonical bytes creating parent dirs; `--check` compares all destinations (missing or different → exit 1); `--only <name>` selects fixture.
- `api/README.md`: contract overview, fixture schemas, CLDR 49.0.0 source/licence note, sync command.

- [ ] **Step 4: Run tests and sync copies**

Run: `python3 tools/generate_currencies.py --version 49.0.0 --out api/fixtures/currencies.json` (or run against a local CLDR 49.0.0 dir), then `python3 tools/sync_fixtures.py --only currencies`, then `python3 -m unittest tools/tests/test_currency_fixture.py tools/tests/test_sync_fixtures.py -v` → PASS.

- [ ] **Step 5: Commit**

```bash
git add tools/generate_currencies.py tools/sync_fixtures.py tools/tests api/fixtures/currencies.json api/README.md docs/README.md server/internal/money/fixtures app/assets/fixtures
git commit -m "feat(tools): add currency fixture generator"
```

---

### Task 6: Shared ledger split-vectors fixture

**Files:**
- Create: `api/fixtures/ledger/split-vectors.json`, `tools/tests/test_ledger_vectors.py`
- Create: `server/internal/money/testdata/split-vectors.json`, `app/test/fixtures/ledger/split-vectors.json` (via sync tool)

**Interfaces:**
- Consumes: `tools/sync_fixtures.py` destination map.
- Produces: fixture schema used by Go (`internal/money`) and Dart (`lib/core/ledger`):
```json
{"version":1,"members":["<uuid1>","<uuid2>","<uuid3>"],
 "cases":[{"name":"equal-three-way-1000","mode":"equal","total":1000,
           "inputs":[{"user_id":"<uuid1>","weight":1}],
           "expected":{"<uuid1>":334}}]}
```
Members are fixed deterministic UUIDv7-shaped ids sorted ascending:
`00000000-0000-7000-8000-000000000001` (A), `...0002` (B), `...0003` (C), `...0004` (D).
`weight` = participants' weights for equal (1), percent (basis points), shares (units); for `exact`, `inputs` carry `amount_minor` instead and `expected` equals those amounts.

- [ ] **Step 1: Write failing vector fixture test**

`tools/tests/test_ledger_vectors.py` asserts schema, unique case names, members sorted, every `expected` has same keys as `inputs`, equal/percent/shares expected sums to total, exact sums to total, and contains cases `equal-three-way-1000` (A=334,B=333,C=333), `equal-one-way-1000`, `smallest-unit-tie` (equal total 1 on A,B → A=1,B=0), `percent-3333-3333-3334`, `shares-2-1-1-1000` (500/250/250), `shares-rounding-100` (34/33/33), `shares-zero-weight`, `jpy-equal-500` (167/167/166), `kwd-equal-12345` (4115 each), `exact-400-600`.

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_ledger_vectors.py -v` → FAIL.

- [ ] **Step 3: Write the JSON fixture**

Fill exact cases above with deterministic ids; all arithmetic in integers. Run `python3 tools/sync_fixtures.py` to create server and app copies.

- [ ] **Step 4: Run tests** — `python3 -m unittest tools/tests/test_ledger_vectors.py -v` → PASS; `python3 tools/sync_fixtures.py --check` → PASS.

- [ ] **Step 5: Commit**

```bash
git add api/fixtures/ledger tools/tests/test_ledger_vectors.py server/internal/money/testdata app/test/fixtures/ledger
git commit -m "test: add shared split vectors fixture"
```

---

### Task 7: OpenAPI v0 contract

**Files:**
- Create: `api/openapi.yaml`, `tools/tests/test_openapi_v0.py`
- Modify: `api/README.md`, `docs/README.md` (link to `../api/openapi.yaml`)

**Interfaces:**
- Consumes: design spec §6.3 API surface, `/v1/config` shape.
- Produces: valid OpenAPI 3.1.0 document; `openapi`, `info.title = "Teilo API"`, `info.version = "1.0.0"`, `paths` with `/healthz`, `/readyz`, `/v1/config`; components `Problem`, `Config`, `AuthConfig`, `Limits`, `securitySchemes.bearerAuth`; server URL `http://localhost:8080`; JSON fields snake_case.

- [ ] **Step 1: Write failing structure test**

`tools/tests/test_openapi_v0.py`:
```python
import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
class OpenApiV0Test(unittest.TestCase):
    def test_spec_v0_paths(self):
        text = (ROOT / "api/openapi.yaml").read_text()
        self.assertIn("openapi: 3.1.0", text)
        for p in ["/healthz:", "/readyz:", "/v1/config:"]:
            self.assertIn(p, text)
        for name in ["Problem:", "Config:", "AuthConfig:", "Limits:", "bearerAuth:"]:
            self.assertIn(name, text)
        self.assertIn("Idempotency-Key", (ROOT / "api/README.md").read_text())
```

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_openapi_v0.py -v` → FAIL.

- [ ] **Step 3: Write `api/openapi.yaml` v0**

Define:
- `GET /healthz` → 200 `{status:"ok"}`; `GET /readyz` → 200 `{status:"ready"}` or 503 Problem; `GET /v1/config` → 200 `Config`, where `Config` references separate `AuthConfig` and `Limits` components:
```yaml
Config:
  type: object
  required: [api_version, auth, limits]
  properties:
    api_version: {type: string, const: v1}
    auth: {$ref: '#/components/schemas/AuthConfig'}
    limits: {$ref: '#/components/schemas/Limits'}
AuthConfig:
  type: object
  required: [provider, url, publishable_key]
  properties: {provider: {type: string, const: supabase}, url: {type: string, format: uri}, publishable_key: {type: string}}
Limits:
  type: object
  properties:
    max_group_members: {type: integer, const: 64}
    max_name_length: {type: integer, const: 80}
    max_description_length: {type: integer, const: 200}
    max_notes_length: {type: integer, const: 2000}
    max_comment_length: {type: integer, const: 2000}
    max_settlement_note_length: {type: integer, const: 200}
    max_expense_amount_minor: {type: integer, format: int64, const: 999999999999}
    invite_default_expiry_days: {type: integer, const: 7}
    invite_max_uses: {type: integer, const: 10}
```
- `Problem` schema: required `type,title,status,code`; optional `detail`, `errors` (array of `{field,message}`), `actor_id` (string uuid), `current_version` (integer), `current_deleted` (boolean); **no `current` entity/resource fields**; media type `application/problem+json`.
- `securitySchemes.bearerAuth` HTTP bearer JWT; document `Idempotency-Key` header requirement in `api/README.md` (required on every mutation, UUIDv7, 24 h replay, only committed 2xx stored; state-replacement mutations carry `base_version`; errors RFC 9457).
- `api/README.md`: add OpenAPI v0 note (full endpoint expansion happens in Phase 2) and that section.

- [ ] **Step 4: Validate**

Run: `python3 -m unittest tools/tests/test_openapi_v0.py -v` → PASS.
Run: `go run github.com/daveshanley/vacuum@v0.43.2 lint api/openapi.yaml` → PASS (zero errors; warnings only if documented in `api/README.md`).

- [ ] **Step 5: Commit**

```bash
git add api/openapi.yaml api/README.md docs/README.md tools/tests/test_openapi_v0.py
git commit -m "docs(api): add OpenAPI v0 contract"
```

---

### Task 8: Policy tooling scripts and tests

**Files:**
- Create: `tools/check_pii.py`, `tools/check_commits.py`, `tools/check_docs.py`, `tools/tests/test_policy_tools.py`

**Interfaces:**
- Consumes: docs/RFC paths; git history range optional.
- Produces:
  - `tools/check_pii.py [--files ...] [--git-diff <base-rev>]`: scans UTF-8 text files (silently skips deleted/nonexistent paths), rejects home paths (`/(home|Users)/<name>/`), real-looking emails outside allowlist domains `example.com`, `example.org`, `example.net`, and `.github/` bot emails; prints `path:line: issue`; exit 1 on findings. `--git-diff <base-rev>` internally runs `git diff --name-only --diff-filter=ACMR <base-rev>...HEAD` (or reads the working tree diff when `--worktree` passed) and scans those files; tests cover a temp git repo.
  - `tools/check_commits.py --range <rev-range> [--no-merges]`: validates each commit subject matches `^(feat|fix|chore|docs|test|refactor|perf|build|ci|revert)(\([a-z0-9-]+\))?: .+$`, subject ≤ 50 chars, no trailing `.`, body bullet lines (`^- `) ≤ 5; `--no-merges` skips merge commits.
  - `tools/check_docs.py [--root DIR] [--links-only]`: checks required docs exist and start with `# `, and relative markdown links resolve from each file's location (ignoring external URLs and code fences); `--root` resolves paths under DIR; `--links-only` skips the required-doc existence set (used by temp fixture tests).

- [ ] **Step 1: Write failing policy tests**

`tools/tests/test_policy_tools.py` uses `tempfile` + `subprocess`:
- PII: file with a fabricated home-directory path (built in the test by string concatenation) → exit 1; file with `alice@example.com` → exit 0; file with a fabricated personal-domain email (built by concatenation) → exit 1; a deleted path in `--files` is skipped without error; temp git repo with `--git-diff <base>` detects a violating file added in a commit and ignores deleted files (`--diff-filter=ACMR`).
- Commits: temp git repo commits `"feat: add thing"` → pass; `"feat: this subject is intentionally far too long for the rule"` → fail; body with 6 bullets → fail; `--no-merges` ignores a `Merge branch ...` commit.
- Docs: run `check_docs.py --root <tmp> --links-only` on a temp `docs/README.md` linking an existing file → exit 0 and linking a missing file → exit 1.

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_policy_tools.py -v` → FAIL (scripts missing).

- [ ] **Step 3: Implement the three scripts (stdlib only)**

Support `--root` where useful; keep output machine-readable one line per issue; exit codes 0/1. Ensure scripts skip binary files and `.git`, `build`, `.dart_tool`, `node_modules`.

- [ ] **Step 4: Run tests and repo checks**

Run: `python3 -m unittest tools/tests/test_policy_tools.py -v` → PASS.
Run: `python3 tools/check_pii.py --files $(git ls-files)` (after staging) → PASS with synthetic `@example.com` allowed.
Run: `python3 tools/check_docs.py` → PASS.

- [ ] **Step 5: Commit**

```bash
git add tools/check_pii.py tools/check_commits.py tools/check_docs.py tools/tests/test_policy_tools.py
git commit -m "chore(tools): add repo policy scripts"
```

---

### Task 9: Makefile and deploy skeleton

**Files:**
- Create: `Makefile`, `deploy/docker-compose.yml`, `deploy/.env.example`, `tools/tests/test_deploy.py`

**Interfaces:**
- Consumes: `.go-version`, `.fvmrc`, env names from design spec §6.3.
- Produces Make targets: `help`, `check`, `api-lint`, `tool-test`, `docs-check`, `pii-check`, `sync-fixtures`, `sync-fixtures-check`, `server-dev`, `server-test`, `server-lint`, `app-run`, `app-test`, `app-analyze`, `e2e`. Targets for not-yet-present `server/`/`app/`/`e2e` fail with a clear message and exit 1 until Phase 2 Task 1 / Phase 3 Task 1 (and Phase 5 Task 4 for `e2e`) replace them in the same commit that adds their real implementation. `tool-test` runs `python3 -m unittest discover -s tools/tests` directly (never calls `make tool-test`). `deploy/.env.example` lists every `TEILO_*` env var from spec §6.3 using the exact names: `TEILO_ADDR`, `TEILO_DATABASE_URL`, `TEILO_PUBLIC_URL`, `TEILO_AUTH_ISSUER`, `TEILO_AUTH_JWKS_URL`, `TEILO_AUTH_AUDIENCE`, `TEILO_SUPABASE_URL`, `TEILO_SUPABASE_PUBLISHABLE_KEY`, `TEILO_SUPABASE_SECRET_KEY`, `TEILO_FCM_CREDENTIALS_FILE`, `TEILO_WORKER_ENABLED`, `TEILO_LOG_LEVEL`, `TEILO_LOG_FORMAT`, `TEILO_ADMIN_ADDR`, `TEILO_RATE_LIMIT_DEFAULT`, `TEILO_RATE_LIMIT_MUTATIONS`, `TEILO_RATE_LIMIT_INVITE_ACCEPT`, `TEILO_RATE_LIMIT_CONFIG`, `TEILO_CHANGE_LOG_RETENTION_DAYS`, `TEILO_TRUSTED_PROXY_HEADERS`, `TEILO_OTEL_OTLP_ENDPOINT`, `TEILO_ANDROID_PACKAGE_NAME`, `TEILO_ANDROID_SHA256_CERT_FINGERPRINT`, `TEILO_IOS_BUNDLE_ID`, `TEILO_IOS_TEAM_ID`. Compose services: `postgres` (`postgres:19`, healthcheck `pg_isready`), `migrate` (one-shot `teilo migrate up`, depends on healthy postgres, build context `../server`), `api` (depends on migrate completed + postgres healthy, build context `../server`, port `8080:8080`), named volume; no SIGNOZ in default profile.

- [ ] **Step 1: Write failing deploy/Makefile test**

`tools/tests/test_deploy.py` asserts env example contains every exact `TEILO_*` name listed above; compose contains `postgres:19`, services `postgres`, `migrate`, `api`, healthcheck, named volume; Makefile defines target names above and the `tool-test:` recipe contains `python3 -m unittest discover -s tools/tests` and not a recursive `make tool-test`; asserts `git check-ignore -q deploy/.env.example` returns non-zero.

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_deploy.py -v` → FAIL.

- [ ] **Step 3: Write Makefile, compose and env example**

Makefile uses `PYTHON ?= python3`, `GO ?= go`, `FLUTTER ?= flutter`; `.PHONY` all targets; `tool-test` runs `python3 -m unittest discover -s tools/tests`; `sync-fixtures-check` runs `python3 tools/sync_fixtures.py --check`; `api-lint` runs `go run github.com/daveshanley/vacuum@v0.43.2 lint api/openapi.yaml`; `check` runs tool tests, api lint, sync check, docs check, pii check (git-tracked files). Compose config valid with defaults (env `TEILO_DATABASE_URL` etc; `.env.example` safe placeholders). Include `TEILO_WORKER_ENABLED=true`, optional push disabled by empty FCM path.

- [ ] **Step 4: Run checks**

Run: `python3 -m unittest tools/tests/test_deploy.py -v` → PASS.
Run: `make tool-test` → PASS.
Run (if Docker available): `docker compose -f deploy/docker-compose.yml config` → exit 0.

- [ ] **Step 5: Commit**

```bash
git add Makefile deploy tools/tests/test_deploy.py
git commit -m "build: add Makefile and compose skeleton"
```

---

### Task 10: CI workflows, rulesets, Dependabot and repo checks

**Files:**
- Create: `.github/workflows/ci.yml`, `.github/dependabot.yml`, `.github/rulesets/main.json`
- Create: `tools/tests/test_github_config.py`
- Modify: `docs/README.md` / `docs/testing/strategy.md` (gate references)

**Interfaces:**
- Consumes: Make targets from Task 9, scripts from Task 8, tools from Tasks 5–7.
- Produces:
  - Jobs in `ci.yml`: `gate/api` (name `gate/api`), `gate/repo`, `gate/server` (name `gate/server`), `gate/app` (name `gate/app`).
  - `gate/api`: checkout, setup-go using `go-version-file: .go-version`, setup-python pinned, install exact `vacuum@v0.43.2`, `make api-lint`, `python3 tools/sync_fixtures.py --check`, `python3 -m unittest discover -s tools/tests`.
  - `gate/repo`: checkout with `fetch-depth: 0`, setup-python pinned, `python3 tools/check_docs.py`; on `pull_request`: PII `python3 tools/check_pii.py --git-diff "${{ github.event.pull_request.base.sha }}"` (head in GitHub PR checkout is the PR head via `refs/pull/.../head`; check out head SHA explicitly) and commit check `python3 tools/check_commits.py --no-merges --range "${{ github.event.pull_request.base.sha }}..${{ github.event.pull_request.head.sha }}"`; on push: `check_pii.py --files $(git ls-files)` and `check_commits.py --no-merges --range "${{ github.event.before }}..${{ github.sha }}"` (initial push uses `--range "${{ github.sha }}~1..${{ github.sha }}"` if parent exists, else skip). Never validates the synthetic merge commit.
  - `gate/server`: setup-go from `.go-version`; if `server/go.mod` exists run `make server-lint server-test`, else `echo "server not yet added"`; Phase 2 Task 1 replaces Makefile targets in the same commit as `go.mod`, so CI cannot run placeholder targets.
  - `gate/app`: read `.fvmrc` version (`jq -r .flutter .fvmrc`), `subosito/flutter-action` pinned with that version, if `app/pubspec.yaml` exists run `make app-analyze app-test`, else `echo "app not yet added"`; Phase 3 Task 1 replaces Makefile targets in the same commit as `pubspec.yaml`.
  - All actions pinned to full commit SHAs (with a comment naming the release tag); the test rejects `@latest`, `@main`, and bare major tags like `@v4`. Dependabot updates pinned actions.
  - `.github/dependabot.yml`: weekly `gomod` `/server`, `pub` `/app`, `github-actions` `/`, `docker` `/deploy`.
  - `.github/rulesets/main.json`: required status checks `gate/server`, `gate/app`, `gate/api`, `gate/repo`; blocks force pushes and branch deletion. Repo-level settings that rulesets JSON cannot express (squash merge only, linear history, auto-merge/delete-head policy) are documented in `docs/testing/strategy.md` + `CONTRIBUTING.md` and applied in GitHub repo settings at repo creation (recorded in `docs/progress.md`).
  - Tests assert workflow job names, toolchain file usage, commit/PII ranges, absence of `@latest`/`@main`/bare-major tags, ruleset check names, dependabot ecosystems.

- [ ] **Step 1: Write failing config test**

`tools/tests/test_github_config.py` parses JSON ruleset/dependabot and reads `ci.yml` text asserting `name: gate/` jobs, `.go-version`, `.fvmrc`, `setup-python` in `gate/api`/`gate/repo`, `sync_fixtures.py --check`, and no `@latest`/`@main` or bare-major action tags; asserts `check_pii.py --git-diff` and `--no-merges` commit ranges are used.

- [ ] **Step 2: Run to fail** — `python3 -m unittest tools/tests/test_github_config.py -v` → FAIL.

- [ ] **Step 3: Write workflows/config**

Pin every action by **full commit SHA** (comment with release tag), verified at implementation from the action's release page: `actions/checkout`, `actions/setup-go`, `actions/setup-python`, `subosito/flutter-action` (e.g. current release SHAs, never `@v4`/`@main`/`@latest`); Dependabot updates them. `gate/server` and `gate/app` must succeed on the Phase 0 tree (echo skip path) and run real commands once the files exist.

- [ ] **Step 4: Run tests and local checks**

Run: `python3 -m unittest tools/tests/test_github_config.py -v` → PASS.
Run: `python3 -m unittest discover -s tools/tests` → all PASS.
Run: `make sync-fixtures-check docs-check` (and `pii-check` on tracked files) → PASS.

- [ ] **Step 5: Commit**

```bash
git add .github tools/tests/test_github_config.py docs
git commit -m "ci: add baseline gates"
```

---

## Phase 0 exit checklist

- [ ] `python3 -m unittest discover -s tools/tests` passes.
- [ ] `make sync-fixtures-check`, `make docs-check`, PII check pass.
- [ ] Vacuum lint on `api/openapi.yaml` passes.
- [ ] All required docs/ADRs/community files exist and links resolve.
- [ ] `docs/design/` and the design spec are committed with approval recorded.
- [ ] CI job names and ruleset checks match `gate/server`, `gate/app`, `gate/api`, `gate/repo`.
