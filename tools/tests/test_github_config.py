import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CI = ROOT / ".github" / "workflows" / "ci.yml"
DEPENDABOT = ROOT / ".github" / "dependabot.yml"
RULESET = ROOT / ".github" / "rulesets" / "main.json"
STRATEGY = ROOT / "docs" / "testing" / "strategy.md"

EXPECTED_GATES = {"gate/api", "gate/repo", "gate/server", "gate/app"}


def parse_jobs(text):
    """Return {job_name: block_text} for jobs in a GitHub Actions workflow."""
    lines = text.splitlines()
    in_jobs = False
    raw_jobs = []
    current = None
    for line in lines:
        if not in_jobs:
            if re.match(r"^jobs:\s*(?:#.*)?$", line):
                in_jobs = True
            continue
        if line and not line[0].isspace() and not line.lstrip().startswith("#"):
            break
        match = re.match(r"^  ([A-Za-z0-9_-]+):\s*(?:#.*)?$", line)
        if match:
            if current is not None:
                raw_jobs.append(current)
            current = [line]
        elif current is not None:
            current.append(line)
    if current is not None:
        raw_jobs.append(current)

    jobs = {}
    for block in raw_jobs:
        block_text = "\n".join(block)
        name_match = re.search(
            r"(?m)^\s{4}name:\s*([^\s#]+)\s*(?:#.*)?$", block_text
        )
        if not name_match:
            continue
        job_name = name_match.group(1)
        assert job_name not in jobs, f"duplicate job name {job_name}"
        jobs[job_name] = block_text
    return jobs


def parse_dependabot_updates(text):
    """Return {(ecosystem, directory): interval} for top-level update entries."""
    self_check = re.search(r"(?m)^version:\s*2\s*$", text)
    assert self_check, "dependabot config must declare version: 2"
    updates_match = re.search(r"(?m)^updates:\s*$", text)
    if not updates_match:
        return {}
    updates_text = text[updates_match.end():]
    chunks = re.split(r"(?m)^[ \t]*-\s+(?=package-ecosystem:)", updates_text)
    entries = {}
    for chunk in chunks:
        if "package-ecosystem:" not in chunk:
            continue
        ecosystem_match = re.search(
            r'package-ecosystem:\s*["\']?([A-Za-z0-9_-]+)["\']?', chunk
        )
        directory_match = re.search(
            r'directory:\s*["\']?([^"\'\s#]+)["\']?', chunk
        )
        interval_match = re.search(
            r'interval:\s*["\']?([A-Za-z0-9_-]+)["\']?', chunk
        )
        assert ecosystem_match, chunk
        assert directory_match, chunk
        assert interval_match, chunk
        key = (ecosystem_match.group(1), directory_match.group(1))
        assert key not in entries, f"duplicate dependabot entry {key}"
        entries[key] = interval_match.group(1)
    return entries


class GithubConfigTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        missing = [
            str(path.relative_to(ROOT))
            for path in (CI, DEPENDABOT, RULESET)
            if not path.is_file()
        ]
        if missing:
            raise AssertionError(
                "missing CI configuration files: " + ", ".join(missing)
            )
        cls.ci_text = CI.read_text(encoding="utf-8")
        cls.jobs = parse_jobs(cls.ci_text)

    def test_workflow_defines_required_job_names(self):
        self.assertEqual(set(self.jobs), EXPECTED_GATES)
        for gate, block in self.jobs.items():
            self.assertIn("runs-on:", block, gate)
            self.assertRegex(
                block,
                r"uses:\s*actions/checkout@[0-9a-f]{40}",
                f"{gate} must check out the repository",
            )

    def test_all_actions_pinned_to_full_commit_sha_with_tag_comment(self):
        action_re = re.compile(
            r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}$"
        )
        seen = set()
        uses_count = 0
        for line in self.ci_text.splitlines():
            match = re.match(
                r"^\s*(?:-\s*)?uses:\s*([^\s#]+)(?:\s*#\s*(.*))?$", line
            )
            if not match:
                continue
            uses_count += 1
            action, comment = match.group(1), match.group(2)
            self.assertRegex(
                action,
                action_re,
                f"action must be pinned to a 40-char commit SHA: {line}",
            )
            self.assertNotIn("@latest", action)
            self.assertNotIn("@main", action)
            self.assertNotRegex(
                action, r"@v\d+(?:\.\d+)*$", f"tag not a full SHA: {line}"
            )
            self.assertRegex(
                comment or "",
                r"^v\d+\.\d+\.\d+$",
                f"pinned action needs a release tag comment: {line}",
            )
            seen.add(action.split("@", 1)[0])
        self.assertGreaterEqual(uses_count, 5)
        self.assertTrue(
            {
                "actions/checkout",
                "actions/setup-go",
                "actions/setup-python",
                "subosito/flutter-action",
            }.issubset(seen),
            sorted(seen),
        )

    def test_gate_api_job(self):
        block = self.jobs["gate/api"]
        self.assertIn("go-version-file: .go-version", block)
        self.assertRegex(
            block, r"uses:\s*actions/setup-python@[0-9a-f]{40}"
        )
        self.assertRegex(block, r"python-version:")
        self.assertIn("vacuum@v0.43.2", block)
        self.assertIn("make api-lint", block)
        self.assertIn("python3 tools/sync_fixtures.py --check", block)
        self.assertIn(
            "python3 -m unittest discover -s tools/tests", block
        )

    def test_gate_repo_job_uses_docs_pii_and_commit_checks(self):
        block = self.jobs["gate/repo"]
        self.assertIn("fetch-depth: 0", block)
        self.assertRegex(
            block, r"uses:\s*actions/setup-python@[0-9a-f]{40}"
        )
        self.assertIn("python3 tools/check_docs.py", block)
        self.assertIn(
            "github.event.pull_request.head.sha", block,
            "pull_request checkout must explicitly check out the PR head SHA",
        )
        self.assertRegex(block, r"(?m)^\s+ref:\s*\$\{\{\s*github\.event\.pull_request\.head\.sha")
        self.assertIn(
            'python3 tools/check_pii.py --git-diff "${{ github.event.pull_request.base.sha }}"',
            block,
        )
        self.assertIn(
            'python3 tools/check_commits.py --no-merges --range '
            '"${{ github.event.pull_request.base.sha }}..${{ github.event.pull_request.head.sha }}"',
            block,
        )
        self.assertIn(
            'python3 tools/check_commits.py --no-merges --range '
            '"${{ github.event.before }}..${{ github.sha }}"',
            block,
        )
        self.assertIn(
            'python3 tools/check_commits.py --no-merges --range '
            '"${{ github.sha }}~1..${{ github.sha }}"',
            block,
        )
        self.assertIn(
            'python3 tools/check_pii.py --files $(git ls-files)',
            block,
        )
        self.assertIn("~1..", block)

    def test_gate_server_job_runs_real_gates_with_postgres_service(self):
        block = self.jobs["gate/server"]
        self.assertIn("go-version-file: .go-version", block)
        self.assertRegex(block, r"uses:\s*actions/setup-go@[0-9a-f]{40}")
        self.assertRegex(block, r"(?m)^\s+cache:\s*true\s*$")
        self.assertRegex(
            block, r"(?m)^\s+cache-dependency-path:\s*server/go\.sum\s*$"
        )
        self.assertRegex(block, r"(?m)^\s+services:\s*$")
        self.assertRegex(block, r"(?m)^\s+image:\s*postgres:19\s*$")
        self.assertIn("pg_isready", block)
        self.assertRegex(
            block,
            r"(?m)^\s+TEILO_TEST_POSTGRES_IMAGE:\s*postgres:19\s*$",
        )
        self.assertIn(
            "POSTGRES_TEST_DSN: postgres://postgres:postgres@127.0.0.1:5432/teilo_test?sslmode=disable",
            block,
        )
        installs = [
            line.strip()
            for line in block.splitlines()
            if "go install " in line
        ]
        self.assertGreaterEqual(len(installs), 7)
        expected_tools = [
            "github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.16.0",
            "golang.org/x/vuln/cmd/govulncheck@v1.11.0",
            "github.com/securego/gosec/v2/cmd/gosec@v2.30.0",
            "github.com/google/go-licenses/v2@v2.0.1",
            "github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1",
            "github.com/oapi-codegen/oapi-codegen/v2/cmd/oapi-codegen@v2.9.0",
            "github.com/daveshanley/vacuum@v0.43.2",
        ]
        install_text = "\n".join(installs)
        for tool in expected_tools:
            self.assertIn(tool, install_text)
        for line in installs:
            self.assertRegex(
                line,
                r"@v\d+\.\d+\.\d+$",
                f"tool install must be pinned to an exact version: {line}",
            )
            self.assertNotIn("@latest", line)
            self.assertNotIn("@main", line)
        self.assertIn(
            "make server-drift server-lint server-test server-cover "
            "server-security server-licences server-build",
            block,
        )
        self.assertNotIn("server/go.mod", block)
        self.assertNotIn("if [ -f server/go.mod ]", block)
        self.assertNotIn('echo "server not yet added"', block)
        self.assertNotIn("not yet added", block)

    def test_gate_app_job_uses_fvmrc_and_skip_path(self):
        block = self.jobs["gate/app"]
        self.assertIn("jq -r .flutter .fvmrc", block)
        self.assertRegex(
            block, r"uses:\s*subosito/flutter-action@[0-9a-f]{40}"
        )
        self.assertIn(
            "flutter-version: ${{ steps.flutter-version.outputs.version }}",
            block,
        )
        self.assertIn("app/pubspec.yaml", block)
        self.assertIn("make app-analyze app-test", block)
        self.assertIn('echo "app not yet added"', block)

    def test_dependabot_updates_required_ecosystems_weekly(self):
        updates = parse_dependabot_updates(
            DEPENDABOT.read_text(encoding="utf-8")
        )
        self.assertEqual(
            updates,
            {
                ("gomod", "/server"): "weekly",
                ("pub", "/app"): "weekly",
                ("github-actions", "/"): "weekly",
                ("docker", "/deploy"): "weekly",
                ("docker", "/server"): "weekly",
            },
        )

    def test_ruleset_requires_all_gates_and_protects_branch(self):
        ruleset = json.loads(RULESET.read_text(encoding="utf-8"))
        self.assertEqual(ruleset["target"], "branch")
        self.assertEqual(ruleset["enforcement"], "active")
        include = ruleset["conditions"]["ref_name"]["include"]
        self.assertIn("refs/heads/main", include)

        rules_by_type = {rule["type"]: rule for rule in ruleset["rules"]}
        self.assertIn("deletion", rules_by_type)
        self.assertIn("non_fast_forward", rules_by_type)
        self.assertIn("required_status_checks", rules_by_type)

        checks = rules_by_type["required_status_checks"]["parameters"][
            "required_status_checks"
        ]
        contexts = {check["context"] for check in checks}
        self.assertEqual(contexts, EXPECTED_GATES)

    def test_strategy_documents_ci_enforcement_and_repo_settings(self):
        text = STRATEGY.read_text(encoding="utf-8")
        for gate in EXPECTED_GATES:
            self.assertIn(gate, text)
        self.assertIn("ruleset", text.lower())
        self.assertIn("squash", text.lower())
        self.assertIn("linear history", text.lower())

    def test_strategy_documents_server_gate_commands_and_scripts(self):
        text = STRATEGY.read_text(encoding="utf-8")
        for needle in (
            "server-drift",
            "server-lint",
            "server-test",
            "server-cover",
            "server-security",
            "server-licences",
            "server-build",
            "check_server_coverage.sh",
            "check_server_licences.sh",
            "licence-allowlist.txt",
            "check_go_prints.py",
            "golangci-lint",
            "gosec",
            "govulncheck",
            "go-licenses",
            "postgres:19",
            "POSTGRES_TEST_DSN",
        ):
            self.assertIn(needle, text, f"testing strategy must mention {needle}")


if __name__ == "__main__":
    unittest.main()
