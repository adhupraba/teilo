import importlib.util
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CLDR_FIXTURE = pathlib.Path(__file__).resolve().parent / "fixtures" / "cldr"
GENERATOR = ROOT / "tools" / "generate_currencies.py"


def load_generator():
    spec = importlib.util.spec_from_file_location("generate_currencies", GENERATOR)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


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

    def test_offline_generator_uses_local_cldr_fixture(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = pathlib.Path(tmp) / "currencies.json"
            result = subprocess.run(
                [
                    sys.executable,
                    str(GENERATOR),
                    "--version",
                    "49.0.0",
                    "--cldr-json-dir",
                    str(CLDR_FIXTURE),
                    "--out",
                    str(out),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            doc = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(doc["cldr_version"], "49.0.0")
        rows = doc["currencies"]
        self.assertEqual([r["code"] for r in rows], ["EUR", "JPY", "KWD"])
        by = {r["code"]: r for r in rows}
        # EUR is not listed in fractions and falls back to DEFAULT digit "2".
        self.assertEqual(by["EUR"], {"code": "EUR", "name": "Euro", "symbol": "€", "exponent": 2})
        self.assertEqual(by["JPY"]["exponent"], 0)
        self.assertEqual(by["JPY"]["name"], "Japanese Yen")
        self.assertEqual(by["JPY"]["symbol"], "¥")
        # KWD has _tender "false" but is still a current currency.
        self.assertEqual(by["KWD"]["exponent"], 3)
        # Missing symbol falls back to the ISO code.
        self.assertEqual(by["KWD"]["symbol"], "KWD")
        self.assertNotIn("DEM", by)

    def test_missing_name_and_symbol_fall_back_to_code(self):
        generator = load_generator()
        fixture = generator.build_fixture(
            currency_data={
                "region": {"ZZ": [{"XTS": {"_from": "2000-01-01"}}]},
                "fractions": {"DEFAULT": {"_digits": "2"}},
            },
            currencies={},
            version="49.0.0",
        )
        self.assertEqual(
            fixture["currencies"],
            [{"code": "XTS", "name": "XTS", "symbol": "XTS", "exponent": 2}],
        )

    def test_requires_three_letter_uppercase_code(self):
        generator = load_generator()
        with self.assertRaises(ValueError):
            generator.build_fixture(
                currency_data={
                    "region": {"ZZ": [{"euro": {"_from": "2000-01-01"}}]},
                    "fractions": {"DEFAULT": {"_digits": "2"}},
                },
                currencies={},
                version="49.0.0",
            )


if __name__ == "__main__":
    unittest.main()
