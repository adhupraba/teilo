import pathlib
import subprocess
import sys
import tempfile
import unittest

TOOLS = pathlib.Path(__file__).resolve().parents[1]
CHECK_PII = TOOLS / "check_pii.py"
CHECK_COMMITS = TOOLS / "check_commits.py"
CHECK_DOCS = TOOLS / "check_docs.py"


def run_script(script, *args, cwd=None):
    return subprocess.run(
        [sys.executable, str(script), *args],
        cwd=cwd,
        capture_output=True,
        text=True,
        check=False,
    )


def git(repo, *args):
    result = subprocess.run(
        ["git", *args],
        cwd=repo,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {result.stderr}")
    return result


def init_repo(repo):
    git(repo, "init")
    git(repo, "config", "user.name", "Test User")
    git(repo, "config", "user.email", "test@example.com")
    git(repo, "config", "commit.gpgsign", "false")


def commit_file(repo, path, content, message):
    target = repo / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(content, encoding="utf-8")
    git(repo, "add", path)
    git(repo, "commit", "-m", message)


def commit_empty(repo, message, body=None):
    args = ["commit", "--allow-empty", "-m", message]
    if body is not None:
        args.extend(["-m", body])
    git(repo, *args)


class PiiToolTest(unittest.TestCase):
    def test_home_path_rejected(self):
        bad_home = "/" + "home/" + "alice" + "/x"
        with tempfile.TemporaryDirectory() as tmp:
            sample = pathlib.Path(tmp) / "sample.txt"
            sample.write_text(f"path={bad_home}\n", encoding="utf-8")
            result = run_script(CHECK_PII, "--files", str(sample))
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn(f"{sample}:1:", result.stdout)
            self.assertNotIn("alice", result.stdout)

    def test_synthetic_example_email_allowed(self):
        with tempfile.TemporaryDirectory() as tmp:
            sample = pathlib.Path(tmp) / "sample.txt"
            sample.write_text("alice@example.com\n", encoding="utf-8")
            result = run_script(CHECK_PII, "--files", str(sample))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_ios_asset_scale_filenames_allowed(self):
        with tempfile.TemporaryDirectory() as tmp:
            sample = pathlib.Path(tmp) / "Contents.json"
            sample.write_text(
                '{"filename":"Icon-App-29x29@3x.png"}\n'
                '{"filename":"LaunchImage@2x.png"}\n',
                encoding="utf-8",
            )
            result = run_script(CHECK_PII, "--files", str(sample))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_real_email_rejected_without_echoing_it(self):
        bad_email = "real.person" + "@" + "gmail.com"
        with tempfile.TemporaryDirectory() as tmp:
            sample = pathlib.Path(tmp) / "sample.txt"
            sample.write_text(f"contact: {bad_email}\n", encoding="utf-8")
            result = run_script(CHECK_PII, "--files", str(sample))
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn(f"{sample}:1:", result.stdout)
            self.assertNotIn(bad_email, result.stdout)

    def test_deleted_or_missing_file_skipped(self):
        with tempfile.TemporaryDirectory() as tmp:
            missing = pathlib.Path(tmp) / "deleted.txt"
            result = run_script(CHECK_PII, "--files", str(missing))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_plan_documents_are_scanned(self):
        bad_home = "/" + "home/" + "alice" + "/x"
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            leak = root / "docs/superpowers/plans/leak.md"
            leak.parent.mkdir(parents=True)
            leak.write_text(f"{bad_home}\n", encoding="utf-8")
            result = run_script(
                CHECK_PII,
                "--root",
                str(root),
                "--files",
                "docs/superpowers/plans/leak.md",
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("docs/superpowers/plans/leak.md:1:", result.stdout)

    def test_git_diff_detects_added_and_ignores_deleted(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            commit_file(repo, "notes.txt", "synthetic\n", "chore: add notes")
            base = git(repo, "rev-parse", "HEAD").stdout.strip()
            git(repo, "rm", "notes.txt")
            git(repo, "commit", "-m", "chore: remove notes")
            result = run_script(CHECK_PII, "--git-diff", base, cwd=repo)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            after_delete = git(repo, "rev-parse", "HEAD").stdout.strip()
            bad_home = "/" + "home/" + "alice" + "/x"
            commit_file(repo, "leak.txt", f"{bad_home}\n", "chore: add leak")
            result = run_script(CHECK_PII, "--git-diff", after_delete, cwd=repo)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("leak.txt:1:", result.stdout)

    def test_git_diff_handles_non_ascii_filename(self):
        bad_home = "/" + "home/" + "alice" + "/x"
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            commit_file(repo, "README.md", "synthetic\n", "chore: init")
            base = git(repo, "rev-parse", "HEAD").stdout.strip()
            commit_file(
                repo,
                "docs/café.md",
                f"{bad_home}\n",
                "chore: add unicode leak",
            )
            result = run_script(CHECK_PII, "--git-diff", base, cwd=repo)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("docs/café.md:1:", result.stdout)


class CommitToolTest(unittest.TestCase):
    def test_conventional_subject_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            commit_empty(repo, "feat: add thing")
            result = run_script(CHECK_COMMITS, "--range", "HEAD", cwd=repo)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_long_subject_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            commit_empty(
                repo,
                "feat: this subject is intentionally far too long for the rule",
            )
            result = run_script(CHECK_COMMITS, "--range", "HEAD", cwd=repo)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_more_than_five_body_bullets_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            body = "\n".join(f"- bullet {n}" for n in range(1, 7))
            commit_empty(repo, "feat: add thing", body=body)
            result = run_script(CHECK_COMMITS, "--range", "HEAD", cwd=repo)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_invalid_format_and_trailing_dot_fail(self):
        for subject in ["Add thing", "feat: add thing."]:
            with self.subTest(subject=subject), tempfile.TemporaryDirectory() as tmp:
                repo = pathlib.Path(tmp)
                init_repo(repo)
                commit_empty(repo, subject)
                result = run_script(CHECK_COMMITS, "--range", "HEAD", cwd=repo)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_no_merges_skips_merge_commit(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = pathlib.Path(tmp)
            init_repo(repo)
            commit_empty(repo, "chore: init")
            git(repo, "checkout", "-b", "feature")
            commit_empty(repo, "feat: add feature")
            git(repo, "checkout", "-")
            git(repo, "merge", "--no-ff", "-m", "Merge branch 'feature'", "feature")
            base = git(repo, "rev-parse", "HEAD~1").stdout.strip()
            failed = run_script(
                CHECK_COMMITS, "--range", f"{base}..HEAD", cwd=repo
            )
            self.assertEqual(failed.returncode, 1, failed.stdout + failed.stderr)
            passed = run_script(
                CHECK_COMMITS,
                "--range",
                f"{base}..HEAD",
                "--no-merges",
                cwd=repo,
            )
            self.assertEqual(passed.returncode, 0, passed.stdout + passed.stderr)


class DocsToolTest(unittest.TestCase):
    def test_existing_relative_link_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            docs = root / "docs"
            docs.mkdir()
            (docs / "guide.md").write_text("# Guide\n", encoding="utf-8")
            (docs / "README.md").write_text(
                "# Docs\n\nSee [Guide](guide.md).\n", encoding="utf-8"
            )
            result = run_script(
                CHECK_DOCS, "--root", str(root), "--links-only"
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_missing_relative_link_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            docs = root / "docs"
            docs.mkdir()
            (docs / "README.md").write_text(
                "# Docs\n\nSee [Missing](missing.md).\n", encoding="utf-8"
            )
            result = run_script(
                CHECK_DOCS, "--root", str(root), "--links-only"
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("missing.md", result.stdout)

    def test_links_in_code_fences_ignored(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            docs = root / "docs"
            docs.mkdir()
            (docs / "README.md").write_text(
                "# Docs\n\n```md\n[Missing](missing.md)\n```\n",
                encoding="utf-8",
            )
            result = run_script(
                CHECK_DOCS, "--root", str(root), "--links-only"
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
