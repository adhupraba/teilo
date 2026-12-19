#!/usr/bin/env python3
"""Validate commit messages against the repository commit policy."""

import argparse
import re
import subprocess
import sys

SUBJECT_RE = re.compile(
    r"^(feat|fix|chore|docs|test|refactor|perf|build|ci|revert)"
    r"(\([a-z0-9-]+\))?: .+$"
)
MAX_SUBJECT_LEN = 50
MAX_BODY_BULLETS = 5


def read_commits(revision_range, no_merges, cwd):
    command = [
        "git",
        "log",
        "--format=%H%x1f%s%x1f%b%x1e",
    ]
    if no_merges:
        command.append("--no-merges")
    command.extend([revision_range, "--"])
    result = subprocess.run(
        command,
        cwd=cwd,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        print(result.stderr.strip() or "git log failed", file=sys.stderr)
        return None
    commits = []
    for chunk in result.stdout.split("\x1e"):
        chunk = chunk.lstrip("\n")
        if not chunk.strip():
            continue
        fields = chunk.split("\x1f", 2)
        if len(fields) != 3:
            continue
        sha, subject, body = fields
        commits.append((sha.strip(), subject.strip(), body))
    return commits


def validate_commit(sha, subject, body):
    label = sha[:7] if sha else "commit"
    issues = []
    if not SUBJECT_RE.match(subject):
        issues.append(f"{label}: subject does not match Conventional Commits")
    if len(subject) > MAX_SUBJECT_LEN:
        issues.append(
            f"{label}: subject exceeds {MAX_SUBJECT_LEN} characters"
        )
    if subject.endswith("."):
        issues.append(f"{label}: subject ends with a trailing period")
    bullets = [line for line in body.splitlines() if line.startswith("- ")]
    if len(bullets) > MAX_BODY_BULLETS:
        issues.append(
            f"{label}: body has more than {MAX_BODY_BULLETS} bullet lines"
        )
    return issues


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--range", required=True, dest="revision_range")
    parser.add_argument("--no-merges", action="store_true")
    parser.add_argument("--root", default=".")
    args = parser.parse_args(argv)

    commits = read_commits(
        args.revision_range,
        args.no_merges,
        args.root,
    )
    if commits is None:
        return 1
    issues = []
    for sha, subject, body in commits:
        issues.extend(validate_commit(sha, subject, body))
    for issue in issues:
        print(issue)
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
