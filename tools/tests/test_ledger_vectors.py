import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "api" / "fixtures" / "ledger" / "split-vectors.json"

MEMBERS = [
    "00000000-0000-7000-8000-000000000001",
    "00000000-0000-7000-8000-000000000002",
    "00000000-0000-7000-8000-000000000003",
    "00000000-0000-7000-8000-000000000004",
]
A, B, C, D = MEMBERS
MODES = {"equal", "exact", "percent", "shares"}

REQUIRED_CASES = {
    "equal-three-way-1000": {A: 334, B: 333, C: 333},
    "equal-one-way-1000": {A: 1000},
    "smallest-unit-tie": {A: 1, B: 0},
    "percent-3333-3333-3334": {A: 333, B: 333, C: 334},
    "shares-2-1-1-1000": {A: 500, B: 250, C: 250},
    "shares-rounding-100": {A: 34, B: 33, C: 33},
    "shares-zero-weight": {A: 0, B: 50, C: 50},
    "jpy-equal-500": {A: 167, B: 167, C: 166},
    "kwd-equal-12345": {A: 4115, B: 4115, C: 4115},
    "exact-400-600": {A: 400, B: 600},
}


class LedgerVectorsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.doc = json.loads(FIXTURE.read_text(encoding="utf-8"))

    def test_schema_and_members(self):
        self.assertEqual(set(self.doc), {"version", "members", "cases"})
        self.assertIs(type(self.doc["version"]), int)
        self.assertEqual(self.doc["version"], 1)
        members = self.doc["members"]
        self.assertEqual(members, MEMBERS)
        self.assertEqual(members, sorted(members))
        self.assertEqual(len(members), len(set(members)))
        self.assertIsInstance(self.doc["cases"], list)
        self.assertTrue(self.doc["cases"])

    def test_cases_schema_and_unique_names(self):
        cases = self.doc["cases"]
        names = [case["name"] for case in cases]
        self.assertEqual(len(names), len(set(names)), "case names must be unique")
        for case in cases:
            with self.subTest(case=case.get("name")):
                self.assertEqual(
                    set(case),
                    {"name", "mode", "total", "inputs", "expected"},
                )
                self.assertIsInstance(case["name"], str)
                self.assertTrue(case["name"])
                self.assertIn(case["mode"], MODES)
                self.assertIs(type(case["total"]), int)
                self.assertGreaterEqual(case["total"], 0)
                self.assertIsInstance(case["inputs"], list)
                self.assertTrue(case["inputs"])
                self.assertIsInstance(case["expected"], dict)

                inputs = case["inputs"]
                user_ids = [item["user_id"] for item in inputs]
                self.assertEqual(
                    len(user_ids), len(set(user_ids)), "inputs must be unique users"
                )
                for user_id in user_ids:
                    self.assertIn(user_id, self.doc["members"])

                expected = case["expected"]
                self.assertEqual(set(expected), set(user_ids))
                for amount in expected.values():
                    self.assertIs(type(amount), int)
                    self.assertGreaterEqual(amount, 0)

                total = case["total"]
                if case["mode"] == "exact":
                    amounts = []
                    for item in inputs:
                        self.assertEqual(set(item), {"user_id", "amount_minor"})
                        self.assertIs(type(item["amount_minor"]), int)
                        self.assertGreaterEqual(item["amount_minor"], 0)
                        amounts.append(item["amount_minor"])
                    self.assertEqual(
                        expected, {item["user_id"]: item["amount_minor"] for item in inputs}
                    )
                    self.assertEqual(sum(amounts), total)
                    self.assertEqual(sum(expected.values()), total)
                else:
                    weights = []
                    for item in inputs:
                        self.assertEqual(set(item), {"user_id", "weight"})
                        self.assertIs(type(item["weight"]), int)
                        self.assertGreaterEqual(item["weight"], 0)
                        weights.append(item["weight"])
                    if case["mode"] == "equal":
                        self.assertTrue(all(weight == 1 for weight in weights))
                    if case["mode"] == "percent":
                        self.assertTrue(all(weight <= 10000 for weight in weights))
                        self.assertEqual(sum(weights), 10000)
                    if case["mode"] == "shares":
                        self.assertTrue(all(weight <= 1_000_000 for weight in weights))
                        self.assertGreater(sum(weights), 0)
                    self.assertEqual(sum(expected.values()), total)

    def test_required_cases_have_exact_expected_allocations(self):
        by_name = {case["name"]: case for case in self.doc["cases"]}
        self.assertTrue(set(REQUIRED_CASES).issubset(by_name), by_name.keys())
        for name, expected in REQUIRED_CASES.items():
            with self.subTest(case=name):
                self.assertEqual(by_name[name]["expected"], expected)


if __name__ == "__main__":
    unittest.main()
