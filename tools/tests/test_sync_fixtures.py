import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SYNC = ROOT / "tools" / "sync_fixtures.py"


def write_json(path, doc):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")


class SyncFixturesTest(unittest.TestCase):
    def run_sync(self, *args):
        return subprocess.run(
            [sys.executable, str(SYNC), *args],
            capture_output=True,
            text=True,
        )

    def make_workspace(self, tmp):
        root = pathlib.Path(tmp)
        currencies = {"cldr_version": "49.0.0", "currencies": []}
        ledger = {"version": 1, "vectors": []}
        write_json(root / "api/fixtures/currencies.json", currencies)
        write_json(root / "api/fixtures/ledger/split-vectors.json", ledger)
        return root, currencies, ledger

    def test_only_currencies_copies_and_checks(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _, _ = self.make_workspace(tmp)
            result = self.run_sync("--root", tmp, "--only", "currencies")
            self.assertEqual(result.returncode, 0, result.stderr)
            source = (root / "api/fixtures/currencies.json").read_bytes()
            for dest in [
                "server/internal/money/fixtures/currencies.json",
                "app/assets/fixtures/currencies.json",
            ]:
                self.assertEqual((root / dest).read_bytes(), source, dest)
            # --only currencies must not copy the ledger fixture.
            self.assertFalse((root / "server/internal/money/testdata/split-vectors.json").exists())
            self.assertFalse((root / "app/test/fixtures/ledger/split-vectors.json").exists())

            check = self.run_sync("--root", tmp, "--only", "currencies", "--check")
            self.assertEqual(check.returncode, 0, check.stdout + check.stderr)

            copy = root / "app/assets/fixtures/currencies.json"
            copy.write_text('{"cldr_version":"49.0.0","currencies":[]}\n', encoding="utf-8")
            drift = self.run_sync("--check", "--root", tmp, "--only", "currencies")
            self.assertEqual(drift.returncode, 1)
            self.assertIn("currencies.json", drift.stdout + drift.stderr)

    def test_check_detects_missing_destination(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _, _ = self.make_workspace(tmp)
            result = self.run_sync("--check", "--root", tmp, "--only", "currencies")
            self.assertEqual(result.returncode, 1)

    def test_full_sync_copies_both_fixtures(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _, _ = self.make_workspace(tmp)
            result = self.run_sync("--root", tmp)
            self.assertEqual(result.returncode, 0, result.stderr)
            pairs = [
                (
                    "api/fixtures/currencies.json",
                    "server/internal/money/fixtures/currencies.json",
                ),
                (
                    "api/fixtures/currencies.json",
                    "app/assets/fixtures/currencies.json",
                ),
                (
                    "api/fixtures/ledger/split-vectors.json",
                    "server/internal/money/testdata/split-vectors.json",
                ),
                (
                    "api/fixtures/ledger/split-vectors.json",
                    "app/test/fixtures/ledger/split-vectors.json",
                ),
            ]
            for source, dest in pairs:
                self.assertEqual(
                    (root / dest).read_bytes(),
                    (root / source).read_bytes(),
                    dest,
                )
            check = self.run_sync("--check", "--root", tmp)
            self.assertEqual(check.returncode, 0, check.stdout + check.stderr)

    def test_check_reports_ledger_drift(self):
        with tempfile.TemporaryDirectory() as tmp:
            root, _, _ = self.make_workspace(tmp)
            self.assertEqual(self.run_sync("--root", tmp).returncode, 0)
            (root / "server/internal/money/testdata/split-vectors.json").write_text(
                "{}\n", encoding="utf-8"
            )
            result = self.run_sync("--check", "--root", tmp)
            self.assertEqual(result.returncode, 1)
            self.assertIn("split-vectors.json", result.stdout + result.stderr)

    def test_repository_copies_match_canonical(self):
        check = self.run_sync("--check", "--only", "currencies")
        self.assertEqual(check.returncode, 0, check.stdout + check.stderr)


if __name__ == "__main__":
    unittest.main()
