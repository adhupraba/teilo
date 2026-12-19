import os
import pathlib
import stat
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
COVERAGE_SCRIPT = ROOT / "tools" / "check_server_coverage.sh"
LICENCE_SCRIPT = ROOT / "tools" / "check_server_licences.sh"
PRINT_SCRIPT = ROOT / "tools" / "check_go_prints.py"
ALLOWLIST = ROOT / "tools" / "licence-allowlist.txt"
GOLANGCI = ROOT / "server" / ".golangci.yml"
ARCHITECTURE = ROOT / "docs" / "architecture.md"

ALLOWED_LICENCES = {
    "MIT",
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "ISC",
}


def write_file(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def make_go_module(root, files):
    write_file(root / "go.mod", "module example.com/sample\n\ngo 1.27.5\n")
    for name, content in files.items():
        write_file(root / name, content)


def cover_profile(root):
    result = subprocess.run(
        ["go", "test", "./...", "-coverprofile=coverage.out"],
        cwd=root,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(result.stdout + result.stderr)
    return root / "coverage.out"


class ServerCoverageScriptTest(unittest.TestCase):
    def run_coverage(self, profile, server_dir):
        return subprocess.run(
            [str(COVERAGE_SCRIPT), str(profile), str(server_dir)],
            capture_output=True,
            text=True,
            check=False,
        )

    def test_coverage_script_is_executable(self):
        self.assertTrue(COVERAGE_SCRIPT.is_file(), "missing coverage script")
        self.assertTrue(os.access(COVERAGE_SCRIPT, os.X_OK))

    def test_coverage_script_passes_complete_sample(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            make_go_module(
                root,
                {
                    "internal/money/money.go": (
                        "package money\n\n"
                        "func Add(a, b int) int { return a + b }\n"
                    ),
                    "internal/money/money_test.go": (
                        "package money\n\n"
                        "import \"testing\"\n\n"
                        "func TestAdd(t *testing.T) {\n"
                        "\tif Add(1, 2) != 3 {\n"
                        "\t\tt.Fatal(\"bad sum\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                    "internal/pay/pay.go": (
                        "package pay\n\n"
                        "func Fee(x int) int {\n"
                        "\tif x > 0 {\n"
                        "\t\treturn 1\n"
                        "\t}\n"
                        "\treturn 0\n"
                        "}\n"
                    ),
                    "internal/pay/pay_test.go": (
                        "package pay\n\n"
                        "import \"testing\"\n\n"
                        "func TestFee(t *testing.T) {\n"
                        "\tif Fee(1) != 1 || Fee(0) != 0 {\n"
                        "\t\tt.Fatal(\"bad fee\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                },
            )
            profile = cover_profile(root)
            result = self.run_coverage(profile, root)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("internal", result.stdout)
            self.assertIn("100.0%", result.stdout)

    def test_coverage_script_fails_below_internal_threshold(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            make_go_module(
                root,
                {
                    "internal/money/money.go": (
                        "package money\n\n"
                        "func Add(a, b int) int { return a + b }\n"
                    ),
                    "internal/money/money_test.go": (
                        "package money\n\n"
                        "import \"testing\"\n\n"
                        "func TestAdd(t *testing.T) {\n"
                        "\tif Add(1, 2) != 3 {\n"
                        "\t\tt.Fatal(\"bad sum\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                    "internal/pay/pay.go": (
                        "package pay\n\n"
                        "func Fee(x int) int {\n"
                        "\tif x > 0 {\n"
                        "\t\treturn 1\n"
                        "\t}\n"
                        "\treturn 0\n"
                        "}\n"
                    ),
                    "internal/pay/pay_test.go": (
                        "package pay\n\n"
                        "import \"testing\"\n\n"
                        "func TestPlaceholder(t *testing.T) {}\n"
                    ),
                },
            )
            profile = cover_profile(root)
            result = self.run_coverage(profile, root)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("internal", result.stdout + result.stderr)
            self.assertIn("minimum 90.0%", result.stdout + result.stderr)

    def test_coverage_script_requires_money_100_percent(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            make_go_module(
                root,
                {
                    "internal/money/money.go": (
                        "package money\n\n"
                        "func Add(a, b int) int { return a + b }\n\n"
                        "func Sub(a, b int) int {\n"
                        "\tif a >= b {\n"
                        "\t\treturn a - b\n"
                        "\t}\n"
                        "\treturn b - a\n"
                        "}\n"
                    ),
                    "internal/money/money_test.go": (
                        "package money\n\n"
                        "import \"testing\"\n\n"
                        "func TestAdd(t *testing.T) {\n"
                        "\tif Add(1, 2) != 3 {\n"
                        "\t\tt.Fatal(\"bad sum\")\n"
                        "\t}\n"
                        "\tif Sub(3, 1) != 2 {\n"
                        "\t\tt.Fatal(\"bad difference\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                },
            )
            profile = cover_profile(root)
            result = self.run_coverage(profile, root)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("internal/money", result.stdout + result.stderr)
            self.assertIn("100.0%", result.stdout + result.stderr)

    def test_coverage_script_ignores_generated_sources(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            make_go_module(
                root,
                {
                    "internal/money/money.go": (
                        "package money\n\n"
                        "func Add(a, b int) int { return a + b }\n"
                    ),
                    "internal/money/money_test.go": (
                        "package money\n\n"
                        "import \"testing\"\n\n"
                        "func TestAdd(t *testing.T) {\n"
                        "\tif Add(1, 2) != 3 {\n"
                        "\t\tt.Fatal(\"bad sum\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                    "internal/money/generated.gen.go": (
                        "// Code generated by test. DO NOT EDIT.\n\n"
                        "package money\n\n"
                        "func GeneratedOnly() int {\n"
                        "\treturn 42\n"
                        "}\n"
                    ),
                },
            )
            profile = cover_profile(root)
            result = self.run_coverage(profile, root)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("100.0%", result.stdout)

    def test_coverage_script_fails_when_money_package_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            make_go_module(
                root,
                {
                    "internal/pay/pay.go": "package pay\n\nfunc Fee() int { return 1 }\n",
                    "internal/pay/pay_test.go": (
                        "package pay\n\n"
                        "import \"testing\"\n\n"
                        "func TestFee(t *testing.T) {\n"
                        "\tif Fee() != 1 {\n"
                        "\t\tt.Fatal(\"bad fee\")\n"
                        "\t}\n"
                        "}\n"
                    ),
                },
            )
            profile = cover_profile(root)
            result = self.run_coverage(profile, root)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("internal/money", result.stdout + result.stderr)


class ServerLicenceScriptTest(unittest.TestCase):
    def make_fake_go_licenses(self, tmp, exit_code=0):
        bin_dir = pathlib.Path(tmp) / "bin"
        log_file = pathlib.Path(tmp) / "args.txt"
        fake = bin_dir / "go-licenses"
        write_file(
            fake,
            "#!/bin/sh\n"
            'printf "%s\\n" "$@" > "$FAKE_GO_LICENSES_ARGS"\n'
            'exit "${FAKE_GO_LICENSES_EXIT:-0}"\n',
        )
        fake.chmod(fake.stat().st_mode | stat.S_IXUSR)
        env = os.environ.copy()
        env["PATH"] = f"{bin_dir}{os.pathsep}{env.get('PATH', '')}"
        env["FAKE_GO_LICENSES_ARGS"] = str(log_file)
        env["FAKE_GO_LICENSES_EXIT"] = str(exit_code)
        return log_file, env

    def test_licence_script_is_executable_and_allowlist_matches_policy(self):
        self.assertTrue(LICENCE_SCRIPT.is_file(), "missing licence script")
        self.assertTrue(os.access(LICENCE_SCRIPT, os.X_OK))
        self.assertTrue(ALLOWLIST.is_file(), "missing licence allowlist")
        entries = []
        for raw in ALLOWLIST.read_text(encoding="utf-8").splitlines():
            line = raw.split("#", 1)[0].strip()
            if line:
                entries.append(line)
        self.assertEqual(set(entries), ALLOWED_LICENCES)
        self.assertEqual(len(entries), len(ALLOWED_LICENCES))

    def test_licence_script_invokes_go_licenses_check_with_allowlist(self):
        with tempfile.TemporaryDirectory() as tmp:
            log_file, env = self.make_fake_go_licenses(tmp)
            server_dir = pathlib.Path(tmp) / "server"
            server_dir.mkdir()
            write_file(
                server_dir / "go.mod",
                "module example.com/testserver\n\ngo 1.27.5\n",
            )
            allowlist = pathlib.Path(tmp) / "allowlist.txt"
            write_file(
                allowlist,
                "# comment\nMIT\nApache-2.0\n\nBSD-2-Clause\nBSD-3-Clause\nISC\n",
            )
            result = subprocess.run(
                [str(LICENCE_SCRIPT), str(server_dir), str(allowlist)],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            args = log_file.read_text(encoding="utf-8").splitlines()
        self.assertEqual(
            args,
            [
                "check",
                "./...",
                "--allowed_licenses=MIT,Apache-2.0,BSD-2-Clause,BSD-3-Clause,ISC",
                "--ignore",
                "example.com/testserver",
            ],
        )

    def test_licence_script_propagates_go_licenses_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            _, env = self.make_fake_go_licenses(tmp, exit_code=7)
            server_dir = pathlib.Path(tmp) / "server"
            server_dir.mkdir()
            result = subprocess.run(
                [str(LICENCE_SCRIPT), str(server_dir), str(ALLOWLIST)],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(result.returncode, 0)


class GoPrintCheckTest(unittest.TestCase):
    def test_print_checker_rejects_fmt_and_log_print_in_internal(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write_file(
                root / "internal" / "pkg" / "a.go",
                "package pkg\n\n"
                "import (\n\t\"fmt\"\n\t\"log\"\n)\n\n"
                "func f() {\n\tfmt.Println(\"debug\")\n\tlog.Printf(\"debug\")\n}\n",
            )
            result = subprocess.run(
                [sys.executable, str(PRINT_SCRIPT), str(root)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("a.go:9:", result.stdout)
            self.assertIn("a.go:10:", result.stdout)

    def test_print_checker_allows_structured_logging_and_errors(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write_file(
                root / "internal" / "pkg" / "a.go",
                "package pkg\n\n"
                "import (\n\t\"fmt\"\n\t\"log/slog\"\n)\n\n"
                "func f() error {\n"
                "\tslog.Info(\"ok\")\n"
                "\treturn fmt.Errorf(\"failed\")\n"
                "}\n",
            )
            result = subprocess.run(
                [sys.executable, str(PRINT_SCRIPT), str(root)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_repository_server_internal_has_no_print_calls(self):
        result = subprocess.run(
            [sys.executable, str(PRINT_SCRIPT), str(ROOT / "server" / "internal")],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class LintConfigTest(unittest.TestCase):
    def test_golangci_v2_config_enables_required_linters_and_formatters(self):
        self.assertTrue(GOLANGCI.is_file(), "missing server/.golangci.yml")
        text = GOLANGCI.read_text(encoding="utf-8")
        self.assertRegex(text, r'(?m)^version:\s*["\']?2["\']?\s*$')
        self.assertRegex(text, r"(?m)^linters:\s*$")
        self.assertRegex(text, r"(?m)^formatters:\s*$")
        for linter in (
            "govet",
            "staticcheck",
            "errcheck",
            "ineffassign",
            "unused",
            "bodyclose",
            "rowserrcheck",
        ):
            self.assertRegex(
                text,
                rf"(?m)^\s*-\s*{linter}\s*$",
                f"missing linter {linter}",
            )
        for formatter in ("gofmt", "goimports"):
            self.assertRegex(
                text,
                rf"(?m)^\s*-\s*{formatter}\s*$",
                f"missing formatter {formatter}",
            )


class ArchitectureDocsTest(unittest.TestCase):
    def test_architecture_documents_server_package_map(self):
        text = ARCHITECTURE.read_text(encoding="utf-8")
        for needle in (
            "internal/apperr",
            "internal/idempotency",
            "internal/maintenance",
            "internal/testdb",
            "internal/sync",
            "internal/money",
            "Sync protocol summary",
            "API surface",
        ):
            self.assertIn(needle, text)


if __name__ == "__main__":
    unittest.main()
