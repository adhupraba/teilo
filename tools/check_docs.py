#!/usr/bin/env python3
"""Check required documents and relative Markdown links in the repository."""

import argparse
import pathlib
import re
import sys
import urllib.parse

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
SKIP_DIRS = {".git", "build", ".dart_tool", "node_modules"}

REQUIRED_DOCS = [
    "docs/README.md",
    "docs/requirements.md",
    "docs/architecture.md",
    "docs/testing/strategy.md",
    "docs/testing/performance.md",
    "docs/observability.md",
    "docs/privacy.md",
    "docs/accessibility.md",
    "docs/i18n.md",
    "docs/self-hosting.md",
    "docs/progress.md",
    "docs/roadmap.md",
    "docs/glossary.md",
    "docs/verify-register.md",
]

LINK_RE = re.compile(r"!?\[[^\]\n]*\]\(([^)\n]+)\)")
INLINE_CODE_RE = re.compile(r"`+[^`]*`+")


def markdown_files(root):
    files = []
    for path in root.rglob("*.md"):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        parts = rel.parts
        if any(part in SKIP_DIRS for part in parts):
            continue
        if any(
            part.startswith(".") and part != ".github" for part in parts
        ):
            continue
        files.append(path)
    return sorted(files)


def check_required_docs(root):
    issues = []
    for rel in REQUIRED_DOCS:
        path = root / rel
        if not path.is_file():
            issues.append(f"{rel}: missing required document")
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            issues.append(f"{rel}: unreadable document")
            continue
        if not text.lstrip().startswith("# "):
            issues.append(f"{rel}:1: does not start with '# '")
    return issues


def extract_target(raw_target):
    target = raw_target.strip()
    if target.startswith("<"):
        end = target.find(">")
        if end != -1:
            target = target[1:end].strip()
    else:
        target = target.split()[0]
    if target.startswith(("http://", "https://", "mailto:", "tel:", "#", "//")):
        return None
    target = target.split("#", 1)[0].split("?", 1)[0]
    if not target:
        return None
    return urllib.parse.unquote(target)


def check_links(root, path):
    issues = []
    rel = path.relative_to(root).as_posix()
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return issues
    in_fence = False
    for line_no, line in enumerate(text.splitlines(), start=1):
        stripped = line.lstrip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        clean_line = INLINE_CODE_RE.sub("", line)
        for match in LINK_RE.finditer(clean_line):
            target = extract_target(match.group(1))
            if target is None:
                continue
            if not (path.parent / target).exists():
                issues.append(
                    f"{rel}:{line_no}: unresolved relative link {target}"
                )
    return issues


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=str(REPO_ROOT))
    parser.add_argument("--links-only", action="store_true")
    args = parser.parse_args(argv)

    root = pathlib.Path(args.root).resolve()
    issues = []
    if not args.links_only:
        issues.extend(check_required_docs(root))
    for path in markdown_files(root):
        issues.extend(check_links(root, path))
    for issue in issues:
        print(issue)
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
