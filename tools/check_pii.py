#!/usr/bin/env python3
"""Scan text files for personal home paths and non-synthetic email addresses."""

import argparse
import os
import pathlib
import re
import subprocess
import sys

SKIP_DIRS = {".git", "build", ".dart_tool", "node_modules"}

HOME_PATH_RE = re.compile(
    r"(?<![A-Za-z0-9._-])/(?:home|Users)/[^/\s`'\"<>]+/"
)
EMAIL_RE = re.compile(
    r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"
)
ALLOWLIST_DOMAINS = ("example.com", "example.org", "example.net")
ASSET_SCALE_RE = re.compile(r"@[1-4]x\.(?:png|jpe?g|webp|gif)$", re.IGNORECASE)


def is_skipped(display_path):
    normalized = display_path.replace("\\", "/")
    parts = pathlib.PurePosixPath(normalized).parts
    return any(part in SKIP_DIRS for part in parts)


def is_allowed_email(email, display_path):
    email_lower = email.lower()
    local, _, domain = email_lower.partition("@")
    for allowed in ALLOWLIST_DOMAINS:
        if domain == allowed or domain.endswith("." + allowed):
            return True
    normalized = display_path.replace("\\", "/")
    in_github = ".github/" in f"/{normalized}" or normalized.startswith(".github/")
    if in_github and (
        "[bot]" in local
        or local.startswith("dependabot")
        or domain in ("users.noreply.github.com", "noreply.github.com")
    ):
        return True
    return False


def scan_file(display_path, fs_path):
    try:
        raw = fs_path.read_bytes()
    except OSError:
        return []
    if b"\x00" in raw:
        return []
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return []
    issues = []
    for line_no, line in enumerate(text.splitlines(), start=1):
        for _ in HOME_PATH_RE.finditer(line):
            issues.append(f"{display_path}:{line_no}: home path")
        for match in EMAIL_RE.finditer(line):
            if ASSET_SCALE_RE.search(match.group(0)):
                continue
            if not is_allowed_email(match.group(0), display_path):
                issues.append(f"{display_path}:{line_no}: email address")
    return issues


def git_diff_files(base_rev, worktree, cwd):
    revision = base_rev if worktree else f"{base_rev}...HEAD"
    command = [
        "git",
        "diff",
        "--name-only",
        "-z",
        "--diff-filter=ACMR",
        revision,
    ]
    result = subprocess.run(
        command,
        cwd=cwd,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0:
        stderr = result.stderr.decode("utf-8", errors="replace").strip()
        print(stderr or "git diff failed", file=sys.stderr)
        return None
    return [
        os.fsdecode(entry)
        for entry in result.stdout.split(b"\0")
        if entry
    ]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--files", nargs="*", default=[])
    parser.add_argument("--git-diff", metavar="BASE_REV")
    parser.add_argument("--worktree", action="store_true")
    parser.add_argument("--root", default=".")
    args = parser.parse_args(argv)

    root = pathlib.Path(args.root).resolve()
    targets = []
    if args.files:
        targets.extend((name, name) for name in args.files)
    if args.git_diff:
        changed = git_diff_files(args.git_diff, args.worktree, root)
        if changed is None:
            return 1
        targets.extend((name, name) for name in changed)

    issues = []
    seen = set()
    for display_path, requested_path in targets:
        key = (display_path, requested_path)
        if key in seen or is_skipped(display_path):
            continue
        seen.add(key)
        candidate = pathlib.Path(requested_path)
        if not candidate.is_absolute():
            candidate = root / candidate
        if candidate.is_dir():
            continue
        issues.extend(scan_file(display_path, candidate))

    for issue in issues:
        print(issue)
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
