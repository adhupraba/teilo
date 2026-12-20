import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "check_app_coverage.py"
ZERO_CODE = ROOT / "tools" / "app-coverage-zero-code.json"


def write_file(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def lcov_record(path, lines):
    body = [f"SF:{path}"]
    for line_no, hits in lines.items():
        body.append(f"DA:{line_no},{hits}")
    body.append(f"LF:{len(lines)}")
    body.append(f"LH:{sum(1 for hits in lines.values() if hits > 0)}")
    body.append("end_of_record")
    return "\n".join(body)


def make_app(root, target_lines=None, other_lines=None, extra_records=()):
    target_files = {
        "lib/core/money/money.dart": 2,
        "lib/core/ledger/ledger.dart": 2,
        "lib/core/sync/sync_policy.dart": 2,
    }
    for rel, count in target_files.items():
        write_file(root / rel, "// source\n" * count)
    if target_lines:
        for rel in target_lines:
            if rel not in target_files:
                write_file(root / rel, "// source\n")
    if other_lines is None:
        other_lines = {i: 1 if i <= 85 else 0 for i in range(1, 101)}
    write_file(root / "lib/other.dart", "// source\n")
    records = []
    for rel, count in target_files.items():
        lines = {i: 1 for i in range(1, count + 1)}
        if target_lines and rel in target_lines:
            lines = target_lines[rel]
        records.append(lcov_record(rel, lines))
    records.append(lcov_record("lib/other.dart", other_lines))
    records.extend(extra_records)
    lcov = root / "coverage" / "lcov.info"
    write_file(lcov, "\n".join(records) + "\n")
    return lcov


def run_script(app_root, lcov=None, *extra):
    args = [sys.executable, str(SCRIPT), "--app-root", str(app_root)]
    if lcov is not None:
        args.extend(["--lcov", str(lcov)])
    args.extend(extra)
    return subprocess.run(
        args,
        capture_output=True,
        text=True,
        check=False,
    )


class AppCoverageScriptTest(unittest.TestCase):
    def test_script_is_executable(self):
        self.assertTrue(SCRIPT.is_file(), "missing app coverage script")
        self.assertTrue(os.access(SCRIPT, os.X_OK))

    def test_passes_with_targets_at_100_and_overall_above_threshold(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("100.0%", output)
            self.assertIn("overall", output.lower())

    def test_passes_at_exactly_85_percent_overall(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            # 20 covered target lines + 82 of 100 other lines = 102/120 = 85.0%.
            target_lines = {
                "lib/core/money/money.dart": {i: 1 for i in range(1, 8)},
                "lib/core/ledger/ledger.dart": {i: 1 for i in range(1, 8)},
                "lib/core/sync/sync_policy.dart": {i: 1 for i in range(1, 7)},
            }
            lines = {i: 1 if i <= 82 else 0 for i in range(1, 101)}
            lcov = make_app(
                root, target_lines=target_lines, other_lines=lines
            )
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("85.0%", result.stdout)

    def test_fails_when_overall_below_threshold(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lines = {i: 1 if i <= 84 else 0 for i in range(1, 101)}
            lcov = make_app(root, other_lines=lines)
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("85", result.stdout + result.stderr)

    def test_fails_when_pure_target_below_100(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(
                root,
                target_lines={"lib/core/ledger/ledger.dart": {1: 1, 2: 0}},
            )
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("lib/core/ledger/ledger.dart", output)
            self.assertIn("100", output)

    def test_fails_when_required_target_path_is_missing_on_disk(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            (root / "lib/core/sync/sync_policy.dart").unlink()
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("missing target", result.stdout + result.stderr)

            money_dir = root / "lib/core/money"
            for child in money_dir.iterdir():
                child.unlink()
            money_dir.rmdir()
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("missing target", result.stdout + result.stderr)

    def test_fails_when_target_is_missing_from_lcov(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            text = lcov.read_text(encoding="utf-8")
            text = text.replace(
                lcov_record("lib/core/sync/sync_policy.dart", {1: 1, 2: 1}),
                "",
            )
            lcov.write_text(text, encoding="utf-8")
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("sync_policy.dart", result.stdout + result.stderr)

    def test_ignores_generated_and_localization_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            extra = (
                lcov_record("lib/core/money/money.g.dart", {1: 0}),
                lcov_record("lib/core/api/models/code.freezed.dart", {1: 0}),
                lcov_record("lib/l10n/generated/app_localizations.dart", {1: 0}),
            )
            lcov = make_app(root, extra_records=extra)
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("85.8%", output)
            self.assertIn("(91/106 lines", output)

    def test_missing_lcov_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            make_app(root)
            result = run_script(root, root / "coverage" / "missing.info")
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_fails_when_disk_source_is_missing_from_lcov(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            write_file(root / "lib/untested.dart", "void untested() {}\n")
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            output = result.stdout + result.stderr
            self.assertIn("lib/untested.dart", output)
            self.assertIn("missing", output.lower())

    def test_reviewed_zero_code_file_is_excluded_only_when_listed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            write_file(root / "lib/barrel.dart", "export 'other.dart';\n")
            zero_code = root / "zero_code.json"
            write_file(
                zero_code,
                json.dumps(
                    {"lib/barrel.dart": "Export-only barrel; no executable statements."}
                ),
            )
            without = run_script(root, lcov)
            self.assertEqual(
                without.returncode, 1, without.stdout + without.stderr
            )
            self.assertIn("lib/barrel.dart", without.stdout + without.stderr)

            with_flag = run_script(
                root, lcov, "--zero-code", str(zero_code)
            )
            self.assertEqual(
                with_flag.returncode, 0, with_flag.stdout + with_flag.stderr
            )

    def test_reviewed_zero_code_file_with_lcov_lines_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            extra = (lcov_record("lib/barrel.dart", {1: 1}),)
            lcov = make_app(root, extra_records=extra)
            write_file(root / "lib/barrel.dart", "export 'other.dart';\n")
            zero_code = root / "zero_code.json"
            write_file(
                zero_code,
                json.dumps(
                    {"lib/barrel.dart": "Export-only barrel; no executable statements."}
                ),
            )
            result = run_script(root, lcov, "--zero-code", str(zero_code))
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("lib/barrel.dart", result.stdout + result.stderr)

    def test_reviewed_zero_code_entry_missing_from_disk_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            zero_code = root / "zero_code.json"
            write_file(
                zero_code,
                json.dumps({"lib/ghost.dart": "Reviewed file no longer present."}),
            )
            result = run_script(root, lcov, "--zero-code", str(zero_code))
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("lib/ghost.dart", result.stdout + result.stderr)

    def test_generated_disk_files_absent_from_lcov_are_ignored(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "app"
            lcov = make_app(root)
            write_file(root / "lib/core/money/money.g.dart", "// generated\n")
            write_file(root / "lib/core/api/models/code.freezed.dart", "// generated\n")
            write_file(
                root / "lib/l10n/generated/app_localizations.dart",
                "// generated\n",
            )
            result = run_script(root, lcov)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_repo_zero_code_list_is_reviewed_and_documented(self):
        self.assertTrue(ZERO_CODE.is_file(), "missing reviewed zero-code list")
        data = json.loads(ZERO_CODE.read_text(encoding="utf-8"))
        self.assertIsInstance(data, dict)
        self.assertTrue(data)
        self.assertNotIn("lib/main.dart", data)
        for relative, reason in data.items():
            self.assertIsInstance(reason, str)
            self.assertTrue(reason.strip(), relative)
            self.assertTrue((ROOT / "app" / relative).is_file(), relative)


if __name__ == "__main__":
    unittest.main()
