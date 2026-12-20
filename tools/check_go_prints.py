#!/usr/bin/env python3
"""Reject fmt.Print* and log.Print* calls under server/internal."""

import argparse
import pathlib
import re
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
PRINT_RE = re.compile(r"\b(?:fmt|log)\.Print(?:f|ln)?\s*\(")


def strip_line_comment(line):
    quote = None
    escaped = False
    index = 0
    while index < len(line):
        char = line[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\" and quote != "`":
                escaped = True
            elif char == quote:
                quote = None
        elif char in ('"', "'", "`"):
            quote = char
        elif char == "/" and index + 1 < len(line) and line[index + 1] == "/":
            return line[:index]
        index += 1
    return line


def check_path(root):
    issues = []
    paths = [root] if root.is_file() else sorted(root.rglob("*.go"))
    for path in paths:
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            issues.append(f"{path}: unable to read file: {exc}")
            continue
        for line_no, line in enumerate(text.splitlines(), start=1):
            if PRINT_RE.search(strip_line_comment(line)):
                try:
                    display = path.relative_to(root.parent)
                except ValueError:
                    display = path
                issues.append(
                    f"{display}:{line_no}: forbidden fmt/log Print call"
                )
    return issues


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "path",
        nargs="?",
        default=str(REPO_ROOT / "server" / "internal"),
        help="file or directory to scan (default: server/internal)",
    )
    args = parser.parse_args(argv)
    root = pathlib.Path(args.path).resolve()
    if not root.exists():
        print(f"error: path not found: {root}", file=sys.stderr)
        return 1
    issues = check_path(root)
    for issue in issues:
        print(issue)
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
