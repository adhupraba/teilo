import os
import pathlib
import shutil
import stat
import subprocess
import tempfile
import unittest

TOOLS = pathlib.Path(__file__).resolve().parents[1]
RUNNER = TOOLS / "run_flutter_tests.sh"
CLEANER = TOOLS / "clean_flutter_test_orphans.sh"


def make_temp_repo(tmp):
    repo = pathlib.Path(tmp)
    tools = repo / "tools"
    tools.mkdir()
    shutil.copy2(RUNNER, tools / "run_flutter_tests.sh")
    shutil.copy2(CLEANER, tools / "clean_flutter_test_orphans.sh")
    app = repo / "app"
    (app / ".dart_tool").mkdir(parents=True)
    (app / ".dart_tool" / "package_config.json").write_text("{}\n", encoding="utf-8")
    fake = repo / "fake_flutter"
    fake.write_text(
        "#!/usr/bin/env bash\n"
        'printf "%s\\n" "$@" > "$FAKE_FLUTTER_ARGS"\n'
        'pwd > "$FAKE_FLUTTER_CWD"\n'
        'echo "fake flutter"\n'
        'exit "${FAKE_FLUTTER_EXIT:-0}"\n',
        encoding="utf-8",
    )
    fake.chmod(fake.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return repo, tools / "run_flutter_tests.sh", fake, app


def run_wrapper(script, repo, fake, args):
    args_file = repo / "args.txt"
    cwd_file = repo / "cwd.txt"
    env = os.environ.copy()
    env.update(
        {
            "FLUTTER": str(fake),
            "FAKE_FLUTTER_ARGS": str(args_file),
            "FAKE_FLUTTER_CWD": str(cwd_file),
            "TEILO_TEST_DISABLE_SYSTEMD": "1",
            "TEILO_TEST_TIMEOUT_SECS": "30",
        }
    )
    result = subprocess.run(
        ["bash", str(script), *args],
        cwd=repo,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    return result, args_file, cwd_file


class FlutterTestRunnerTest(unittest.TestCase):
    def test_scripts_parse(self):
        for script in (RUNNER, CLEANER):
            result = subprocess.run(
                ["bash", "-n", str(script)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)

    def test_fallback_adds_memory_safe_defaults(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo, script, fake, app = make_temp_repo(tmp)
            result, args_file, cwd_file = run_wrapper(
                script, repo, fake, ["--coverage", "test/features/foo_test.dart"]
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            args = args_file.read_text(encoding="utf-8").splitlines()
            self.assertEqual(args[0], "test")
            self.assertIn("--no-pub", args)
            self.assertIn("--concurrency=2", args)
            self.assertIn("--reporter=compact", args)
            self.assertIn("--coverage", args)
            self.assertIn("test/features/foo_test.dart", args)
            self.assertEqual(pathlib.Path(cwd_file.read_text().strip()), app)

    def test_user_overrides_defaults(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo, script, fake, _ = make_temp_repo(tmp)
            result, args_file, _ = run_wrapper(
                script,
                repo,
                fake,
                ["--concurrency=4", "--reporter=expanded", "test/unit_test.dart"],
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            args = args_file.read_text(encoding="utf-8").splitlines()
            self.assertNotIn("--concurrency=2", args)
            self.assertNotIn("--reporter=compact", args)
            self.assertIn("--concurrency=4", args)
            self.assertIn("--reporter=expanded", args)

    def test_failure_exit_code_propagates(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo, script, fake, _ = make_temp_repo(tmp)
            env_result, _, _ = run_wrapper(script, repo, fake, [])
            self.assertEqual(env_result.returncode, 0)
            args_file = repo / "args.txt"
            cwd_file = repo / "cwd.txt"
            env = os.environ.copy()
            env.update(
                {
                    "FLUTTER": str(fake),
                    "FAKE_FLUTTER_ARGS": str(args_file),
                    "FAKE_FLUTTER_CWD": str(cwd_file),
                    "TEILO_TEST_DISABLE_SYSTEMD": "1",
                    "TEILO_TEST_TIMEOUT_SECS": "30",
                    "FAKE_FLUTTER_EXIT": "3",
                }
            )
            result = subprocess.run(
                ["bash", str(script)],
                cwd=repo,
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 3)

    def test_missing_package_config_skips_no_pub(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo, script, fake, app = make_temp_repo(tmp)
            (app / ".dart_tool" / "package_config.json").unlink()
            result, args_file, _ = run_wrapper(script, repo, fake, [])
            self.assertEqual(result.returncode, 0, result.stderr)
            args = args_file.read_text(encoding="utf-8").splitlines()
            self.assertNotIn("--no-pub", args)


if __name__ == "__main__":
    unittest.main()
