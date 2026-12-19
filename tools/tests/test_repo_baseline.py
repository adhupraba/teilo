import json, pathlib, unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class RepoBaselineTest(unittest.TestCase):
    def test_required_root_files_exist(self):
        for name in ["LICENSE", ".editorconfig", ".gitattributes", ".gitignore",
                     ".fvmrc", ".go-version", "VERSION", "README.md"]:
            self.assertTrue((ROOT / name).is_file(), name)

    def test_toolchain_pins(self):
        self.assertEqual(json.loads((ROOT / ".fvmrc").read_text()), {"flutter": "3.50.3"})
        self.assertEqual((ROOT / ".go-version").read_text().strip(), "1.27.5")
        self.assertEqual((ROOT / "VERSION").read_text().strip(), "0.1.0")

    def test_mit_licence(self):
        text = (ROOT / "LICENSE").read_text()
        self.assertIn("MIT License", text)
        self.assertIn("Permission is hereby granted", text)

    def test_env_example_not_ignored(self):
        import subprocess
        r = subprocess.run(["git", "check-ignore", "-q", "deploy/.env.example"], cwd=ROOT)
        self.assertNotEqual(r.returncode, 0, "deploy/.env.example must not be ignored")
