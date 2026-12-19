import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parents[2]
FILES = ["AGENTS.md", "CLAUDE.md", "GEMINI.md", "CONTRIBUTING.md", "SECURITY.md",
         "CODE_OF_CONDUCT.md", ".github/CODEOWNERS", ".github/PULL_REQUEST_TEMPLATE.md",
         ".github/ISSUE_TEMPLATE/bug.yml", ".github/ISSUE_TEMPLATE/feature.yml"]
class CommunityDocsTest(unittest.TestCase):
    def test_files_exist(self):
        for f in FILES:
            self.assertTrue((ROOT / f).is_file(), f)
    def test_agent_rules_cover_required_topics(self):
        text = (ROOT / "AGENTS.md").read_text().lower()
        for phrase in ["conventional commits", "50", "gate", "design source", "no personal data"]:
            self.assertIn(phrase, text)
