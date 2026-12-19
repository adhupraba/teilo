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
