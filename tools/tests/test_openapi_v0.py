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
