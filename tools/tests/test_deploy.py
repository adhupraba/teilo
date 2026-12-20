import pathlib
import re
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
MAKEFILE = ROOT / "Makefile"
COMPOSE = ROOT / "deploy" / "docker-compose.yml"
ENV_EXAMPLE = ROOT / "deploy" / ".env.example"
DOCKERFILE = ROOT / "server" / "Dockerfile"

REQUIRED_ENV_NAMES = [
    "TEILO_ADDR",
    "TEILO_DATABASE_URL",
    "TEILO_PUBLIC_URL",
    "TEILO_AUTH_ISSUER",
    "TEILO_AUTH_JWKS_URL",
    "TEILO_AUTH_AUDIENCE",
    "TEILO_SUPABASE_URL",
    "TEILO_SUPABASE_PUBLISHABLE_KEY",
    "TEILO_SUPABASE_SECRET_KEY",
    "TEILO_FCM_CREDENTIALS_FILE",
    "TEILO_WORKER_ENABLED",
    "TEILO_LOG_LEVEL",
    "TEILO_LOG_FORMAT",
    "TEILO_ADMIN_ADDR",
    "TEILO_RATE_LIMIT_DEFAULT",
    "TEILO_RATE_LIMIT_MUTATIONS",
    "TEILO_RATE_LIMIT_INVITE_ACCEPT",
    "TEILO_RATE_LIMIT_CONFIG",
    "TEILO_CHANGE_LOG_RETENTION_DAYS",
    "TEILO_TRUSTED_PROXY_HEADERS",
    "TEILO_OTEL_OTLP_ENDPOINT",
    "TEILO_ANDROID_PACKAGE_NAME",
    "TEILO_ANDROID_SHA256_CERT_FINGERPRINT",
    "TEILO_IOS_BUNDLE_ID",
    "TEILO_IOS_TEAM_ID",
]

REQUIRED_MAKE_TARGETS = [
    "help",
    "check",
    "api-lint",
    "tool-test",
    "docs-check",
    "pii-check",
    "sync-fixtures",
    "sync-fixtures-check",
    "server-dev",
    "server-generate",
    "server-test",
    "server-lint",
    "server-cover",
    "server-security",
    "server-licences",
    "server-build",
    "server-drift",
    "app-run",
    "app-test",
    "app-analyze",
    "e2e",
]


def recipe_lines(text, target):
    lines = text.splitlines()
    prefix = f"{target}:"
    for index, line in enumerate(lines):
        if line.startswith(prefix):
            body = []
            for recipe_line in lines[index + 1:]:
                if not recipe_line.startswith("\t"):
                    break
                body.append(recipe_line.strip())
            return body
    return None


def indented_block(text, key, indent):
    lines = text.splitlines()
    header = " " * indent + f"{key}:"
    for index, line in enumerate(lines):
        if line.rstrip() == header:
            body = []
            for child in lines[index + 1:]:
                if child.strip() and not child.lstrip().startswith("#"):
                    child_indent = len(child) - len(child.lstrip(" "))
                    if child_indent <= indent:
                        break
                body.append(child)
            return "\n".join(body)
    return None


class DeployTest(unittest.TestCase):
    def test_env_example_lists_exact_teilo_names(self):
        text = ENV_EXAMPLE.read_text(encoding="utf-8")
        assignments = {}
        for raw in text.splitlines():
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            match = re.match(r"^(TEILO_[A-Z0-9_]+)=(.*)$", line)
            self.assertIsNotNone(match, f"not a TEILO_* assignment: {line}")
            name, value = match.groups()
            self.assertNotIn(name, assignments, f"duplicate env var: {name}")
            assignments[name] = value
        self.assertEqual(set(assignments), set(REQUIRED_ENV_NAMES))
        self.assertEqual(assignments["TEILO_WORKER_ENABLED"], "true")
        self.assertEqual(assignments["TEILO_FCM_CREDENTIALS_FILE"], "")
        for secret in (
            "TEILO_SUPABASE_PUBLISHABLE_KEY",
            "TEILO_SUPABASE_SECRET_KEY",
        ):
            self.assertIn("replace", assignments[secret].lower())

    def test_env_example_matches_spec_defaults(self):
        env_text = ENV_EXAMPLE.read_text(encoding="utf-8")
        compose_text = COMPOSE.read_text(encoding="utf-8")
        expected = {
            "TEILO_RATE_LIMIT_DEFAULT": "600",
            "TEILO_RATE_LIMIT_MUTATIONS": "120",
            "TEILO_RATE_LIMIT_INVITE_ACCEPT": "20",
            "TEILO_RATE_LIMIT_CONFIG": "120",
            "TEILO_CHANGE_LOG_RETENTION_DAYS": "90",
        }
        for name, value in expected.items():
            with self.subTest(name=name):
                self.assertRegex(env_text, rf"(?m)^{name}={re.escape(value)}$")
                self.assertIn(f'"${{{name}:-{value}}}"', compose_text)

    def test_env_example_not_ignored(self):
        result = subprocess.run(
            ["git", "check-ignore", "-q", "deploy/.env.example"],
            cwd=ROOT,
            check=False,
        )
        self.assertNotEqual(result.returncode, 0, "deploy/.env.example must not be ignored")

    def test_compose_skeleton(self):
        text = COMPOSE.read_text(encoding="utf-8")
        services = indented_block(text, "services", 0)
        self.assertIsNotNone(services, "missing top-level services block")
        for service in ("postgres", "migrate", "api"):
            self.assertIsNotNone(
                indented_block(services, service, 2),
                f"missing compose service {service}",
            )
        postgres = indented_block(services, "postgres", 2)
        migrate = indented_block(services, "migrate", 2)
        api = indented_block(services, "api", 2)

        self.assertIn("postgres:19", postgres)
        self.assertIn("pg_isready", postgres)
        self.assertRegex(postgres, r"(?m)^\s+healthcheck:\s*$")
        self.assertRegex(
            postgres,
            r"(?m)^\s+-\s+teilo_pgdata:/var/lib/postgresql\s*$",
        )
        self.assertNotIn("teilo_pgdata:/var/lib/postgresql/data", postgres)

        top_volumes = indented_block(text, "volumes", 0)
        self.assertIsNotNone(top_volumes, "missing top-level volumes block")
        self.assertRegex(
            top_volumes,
            r"(?m)^  teilo_pgdata:\s*$",
            "teilo_pgdata named volume missing from top-level volumes block",
        )

        self.assertRegex(migrate, r"(?m)^\s+context:\s+\.\./server\s*$")
        self.assertRegex(api, r"(?m)^\s+context:\s+\.\./server\s*$")
        self.assertRegex(
            migrate,
            r'(?m)^\s+command:\s*\[\s*"migrate"\s*,\s*"up"\s*\]\s*$',
        )
        self.assertRegex(
            api,
            r'(?m)^\s+command:\s*\[\s*"serve"\s*\]\s*$',
        )
        self.assertIn("image: teilo-server:local", migrate)
        self.assertIn("image: teilo-server:local", api)

        migrate_depends = indented_block(migrate, "depends_on", 4)
        self.assertIsNotNone(migrate_depends)
        migrate_postgres = indented_block(migrate_depends, "postgres", 6)
        self.assertIsNotNone(migrate_postgres)
        self.assertIn("condition: service_healthy", migrate_postgres)

        api_depends = indented_block(api, "depends_on", 4)
        self.assertIsNotNone(api_depends)
        api_migrate = indented_block(api_depends, "migrate", 6)
        api_postgres = indented_block(api_depends, "postgres", 6)
        self.assertIsNotNone(api_migrate)
        self.assertIsNotNone(api_postgres)
        self.assertIn("condition: service_completed_successfully", api_migrate)
        self.assertIn("condition: service_healthy", api_postgres)

        self.assertIn("8080:8080", api)
        self.assertIn("TEILO_DATABASE_URL", api)
        self.assertIn("TEILO_WORKER_ENABLED", api)
        self.assertNotIn("signoz", text.lower())

    def test_makefile_variables_and_phony_targets(self):
        text = MAKEFILE.read_text(encoding="utf-8")
        self.assertIn("PYTHON ?= python3", text)
        self.assertIn("GO ?= go", text)
        self.assertIn("FLUTTER ?= flutter", text)
        self.assertRegex(text, r"(?m)^\.PHONY:")
        phony_tokens = []
        lines = text.splitlines()
        for index, line in enumerate(lines):
            if not line.startswith(".PHONY:"):
                continue
            chunk = line[len(".PHONY:"):].replace("\\", " ").split()
            phony_tokens.extend(chunk)
            for continuation in lines[index + 1:]:
                if not continuation.startswith("\t"):
                    break
                phony_tokens.extend(continuation.replace("\\", " ").split())
        for target in REQUIRED_MAKE_TARGETS:
            self.assertIn(target, phony_tokens, f"missing .PHONY target {target}")
            self.assertRegex(
                text,
                rf"(?m)^{re.escape(target)}:(?:\s|$)",
                f"missing Make target {target}",
            )

    def test_tool_test_recipe_is_direct(self):
        recipe = "\n".join(recipe_lines(MAKEFILE.read_text(encoding="utf-8"), "tool-test"))
        self.assertIn("python3 -m unittest discover -s tools/tests", recipe)
        self.assertNotIn("make tool-test", recipe)

    def test_check_prerequisites_and_key_recipes(self):
        text = MAKEFILE.read_text(encoding="utf-8")
        check = recipe_lines(text, "check")
        self.assertIsNotNone(check)
        check_header = re.search(r"(?m)^check:(.*)$", text).group(1).split()
        if check_header:
            for target in (
                "tool-test",
                "api-lint",
                "sync-fixtures-check",
                "docs-check",
                "pii-check",
            ):
                self.assertIn(target, check_header)
        else:
            combined = "\n".join(check)
            self.assertIn("python3 -m unittest discover -s tools/tests", combined)
            self.assertIn("vacuum@v0.43.2 lint api/openapi.yaml", combined)
            self.assertIn("tools/sync_fixtures.py --check", combined)
            self.assertIn("tools/check_docs.py", combined)
            self.assertIn("tools/check_pii.py", combined)
        api_lint = "\n".join(recipe_lines(text, "api-lint"))
        self.assertIn("go run github.com/daveshanley/vacuum@v0.43.2 lint api/openapi.yaml", api_lint)
        sync_check = "\n".join(recipe_lines(text, "sync-fixtures-check"))
        self.assertIn("python3 tools/sync_fixtures.py --check", sync_check)
        pii = "\n".join(recipe_lines(text, "pii-check"))
        self.assertIn("tools/check_pii.py", pii)
        self.assertIn("git ls-files", pii)

    def test_server_make_targets_are_wired_and_pinned(self):
        text = MAKEFILE.read_text(encoding="utf-8")
        for pin in (
            "golangci-lint@v2.16.0",
            "govulncheck@v1.11.0",
            "gosec@v2.30.0",
            "go-licenses/v2@v2.0.1",
            "sqlc@v1.31.1",
            "oapi-codegen@v2.9.0",
            "vacuum@v0.43.2",
        ):
            self.assertIn(pin, text, f"missing pinned tool {pin} in Makefile")
        recipes = {
            "server-generate": ["sqlc", "oapi-codegen"],
            "server-lint": [
                "gofmt",
                "vet ./...",
                "golangci-lint@v2.16.0",
                "check_go_prints.py",
            ],
            "server-test": ["test -race ./...", "TEILO_TEST_POSTGRES_IMAGE"],
            "server-cover": [
                "-coverpkg=./internal/...",
                "-coverprofile",
                "check_server_coverage.sh",
            ],
            "server-security": [
                "govulncheck@v1.11.0",
                "gosec@v2.30.0",
                "-exclude-generated",
            ],
            "server-licences": ["check_server_licences.sh"],
            "server-build": ["build ./..."],
        }
        for target, needles in recipes.items():
            recipe = "\n".join(recipe_lines(text, target) or [])
            self.assertTrue(recipe, f"missing recipe for {target}")
            for needle in needles:
                self.assertIn(needle, recipe, f"{target} recipe missing {needle}")
        drift = "\n".join(recipe_lines(text, "server-drift") or [])
        self.assertIn("git diff --exit-code", drift)
        header = re.search(r"(?m)^server-drift:(.*)$", text).group(1)
        self.assertIn("server-generate", header + "\n" + drift)

    def test_server_dockerfile_static_nonroot_pinned_base(self):
        self.assertTrue(DOCKERFILE.is_file(), "server/Dockerfile is missing")
        text = DOCKERFILE.read_text(encoding="utf-8")
        self.assertIn("golang:1.27.5", text)
        self.assertIn("CGO_ENABLED=0", text)
        self.assertIn("-X main.version=", text)
        self.assertIn("EXPOSE 8080", text)
        self.assertRegex(text, r"(?m)^USER nonroot$")
        self.assertRegex(text, r'(?m)^ENTRYPOINT \["/teilo"\]$')
        self.assertRegex(
            text,
            r"gcr\.io/distroless/static-debian12:nonroot@sha256:[0-9a-f]{64}",
        )
        self.assertNotIn("@latest", text)
        final_stage = text.rsplit("FROM ", 1)[1]
        self.assertIn("distroless", final_stage)

    def test_placeholder_targets_fail_clearly(self):
        for target in (
            "server-dev",
            "app-run",
            "app-test",
            "app-analyze",
            "e2e",
        ):
            recipe = "\n".join(recipe_lines(MAKEFILE.read_text(encoding="utf-8"), target))
            self.assertIn("exit 1", recipe, target)


if __name__ == "__main__":
    unittest.main()
