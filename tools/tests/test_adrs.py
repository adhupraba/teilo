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
