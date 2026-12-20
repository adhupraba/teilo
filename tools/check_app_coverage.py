#!/usr/bin/env python3
"""Enforce Flutter app line-coverage gates from an LCOV report.

Gates (plan Phase 3 Task 15):
  - Every non-generated Dart file under lib/core/money/ and lib/core/ledger/,
    plus lib/core/sync/sync_policy.dart, must have 100% line coverage.
  - Overall lib/ line coverage must be at least 85%.

Denominator and exclusions:
  - The coverage universe is every non-generated lib/**/*.dart file on disk.
    Each file must be represented by executable DA lines in coverage/lcov.info;
    a source file missing from LCOV is reported and fails the gate, so a new
    untested file cannot silently disappear from the denominator.
  - Genuinely zero-executable sources (export-only barrels, abstract interfaces
    and constant token tables that Dart coverage never instruments) are listed
    explicitly in tools/app-coverage-zero-code.json with a review reason. A
    listed file that is absent from disk or unexpectedly has executable LCOV
    lines fails; every other disk source needs LCOV DA records.
  - LCOV DA records are counted per executable line (max hit count if a line is
    reported more than once).
  - Excluded from both the 100% targets and the overall denominator:
    *.g.dart, *.freezed.dart and lib/l10n/generated/**.
  - The overall denominator is the sum of executable DA lines across all
    non-generated disk lib/**/*.dart files except reviewed zero-code sources.
"""

import argparse
import json
import pathlib
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
TARGET_DIRS = ("lib/core/money", "lib/core/ledger")
TARGET_FILES = ("lib/core/sync/sync_policy.dart",)
DEFAULT_MIN_OVERALL = 85.0
DEFAULT_ZERO_CODE = REPO_ROOT / "tools" / "app-coverage-zero-code.json"


def is_excluded(relative_path):
    path = relative_path.replace("\\", "/")
    return (
        path.endswith(".g.dart")
        or path.endswith(".freezed.dart")
        or path == "lib/l10n/generated"
        or path.startswith("lib/l10n/generated/")
    )


def normalize_sf(raw_path, app_root):
    raw_path = raw_path.strip().replace("\\", "/")
    if raw_path.startswith("./"):
        raw_path = raw_path[2:]
    candidate = pathlib.Path(raw_path)
    if candidate.is_absolute():
        try:
            return candidate.resolve().relative_to(app_root.resolve()).as_posix()
        except ValueError:
            return candidate.as_posix()
    return raw_path


def parse_lcov(path, app_root):
    records = {}
    current = None
    lines = {}
    text = path.read_text(encoding="utf-8")
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if line.startswith("SF:"):
            current = normalize_sf(line[3:], app_root)
            lines = records.setdefault(current, {})
        elif line.startswith("DA:") and current is not None:
            parts = line[3:].split(",")
            if len(parts) < 2:
                continue
            try:
                line_no = int(parts[0])
                hits = int(parts[1])
            except ValueError:
                continue
            lines[line_no] = max(lines.get(line_no, 0), hits)
        elif line == "end_of_record":
            current = None
            lines = {}
    return records


def collect_targets(app_root):
    targets = []
    missing = []
    for directory in TARGET_DIRS:
        path = app_root / directory
        if not path.is_dir():
            missing.append(f"{directory}/")
            continue
        found = []
        for child in sorted(path.rglob("*.dart")):
            if not child.is_file():
                continue
            rel = child.relative_to(app_root).as_posix()
            if is_excluded(rel):
                continue
            found.append(rel)
        if not found:
            missing.append(f"{directory}/")
            continue
        targets.extend(found)
    for relative in TARGET_FILES:
        if not (app_root / relative).is_file():
            missing.append(relative)
        else:
            targets.append(relative)
    return sorted(set(targets)), missing


def collect_disk_sources(app_root):
    lib_root = app_root / "lib"
    if not lib_root.is_dir():
        return []
    sources = []
    for child in sorted(lib_root.rglob("*.dart")):
        if not child.is_file():
            continue
        rel = child.relative_to(app_root).as_posix()
        if is_excluded(rel):
            continue
        sources.append(rel)
    return sources


def load_zero_code(path):
    issues = []
    if not path.is_file():
        return {}, [f"reviewed zero-code list not found: {path}"]
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return {}, [f"could not read reviewed zero-code list: {error}"]
    if not isinstance(data, dict):
        return {}, ["reviewed zero-code list must be a JSON object"]
    entries = {}
    for relative, reason in data.items():
        if not isinstance(relative, str) or not relative.strip():
            issues.append("reviewed zero-code entry has invalid path")
            continue
        if not isinstance(reason, str) or not reason.strip():
            issues.append(
                f"reviewed zero-code entry lacks a reason: {relative}"
            )
            continue
        normalized = relative.replace("\\", "/")
        if normalized.startswith("./"):
            normalized = normalized[2:]
        entries[normalized] = reason.strip()
    return entries, issues


def check_coverage(
    lcov_path,
    app_root,
    min_overall=DEFAULT_MIN_OVERALL,
    zero_code_path=None,
):
    issues = []
    targets, missing = collect_targets(app_root)
    for entry in missing:
        issues.append(f"missing target path: {entry}")

    zero_code = {}
    if zero_code_path is not None:
        zero_code, zero_issues = load_zero_code(zero_code_path)
        issues.extend(zero_issues)

    if not lcov_path.is_file():
        issues.append(f"LCOV report not found: {lcov_path}")
        return issues

    try:
        records = parse_lcov(lcov_path, app_root)
    except (OSError, UnicodeDecodeError) as error:
        issues.append(f"could not read LCOV report {lcov_path}: {error}")
        return issues

    disk_sources = collect_disk_sources(app_root)
    disk_source_set = set(disk_sources)
    for relative, _reason in sorted(zero_code.items()):
        if relative not in disk_source_set:
            issues.append(
                f"reviewed zero-code entry missing from disk: {relative}"
            )
        elif records.get(relative):
            issues.append(
                f"reviewed zero-code file has executable LCOV lines: {relative}"
            )

    for relative in targets:
        lines = records.get(relative)
        if not lines:
            issues.append(f"target missing from LCOV report: {relative}")
            continue
        total = len(lines)
        covered = sum(1 for hits in lines.values() if hits > 0)
        percentage = (covered / total * 100.0) if total else 0.0
        print(
            f"target {relative}: {percentage:.1f}% "
            f"({covered}/{total} lines; required 100.0%)"
        )
        if total == 0 or covered != total:
            issues.append(
                f"target line coverage below 100.0%: {relative} "
                f"({percentage:.1f}%, {covered}/{total})"
            )

    overall_total = 0
    overall_covered = 0
    reviewed_zero_count = 0
    for relative in disk_sources:
        if relative in zero_code:
            reviewed_zero_count += 1
            continue
        lines = records.get(relative)
        if not lines:
            issues.append(
                f"missing executable source from LCOV report: {relative}"
            )
            continue
        overall_total += len(lines)
        overall_covered += sum(1 for hits in lines.values() if hits > 0)

    if reviewed_zero_count:
        print(
            f"reviewed zero-executable sources excluded from denominator: "
            f"{reviewed_zero_count}"
        )

    if overall_total == 0:
        issues.append("no non-generated lib/ lines found in LCOV report")
    else:
        overall_percentage = overall_covered / overall_total * 100.0
        print(
            f"overall lib/ line coverage: {overall_percentage:.1f}% "
            f"({overall_covered}/{overall_total} lines; "
            f"minimum {min_overall:.1f}%)"
        )
        if overall_percentage + 1e-9 < min_overall:
            issues.append(
                f"overall lib/ line coverage {overall_percentage:.1f}% is below "
                f"the {min_overall:.1f}% minimum"
            )

    return issues


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--lcov",
        default=None,
        help="LCOV report path (default: <app-root>/coverage/lcov.info)",
    )
    parser.add_argument(
        "--app-root",
        default=str(REPO_ROOT / "app"),
        help="Flutter app directory (default: app/)",
    )
    parser.add_argument(
        "--min-overall",
        type=float,
        default=DEFAULT_MIN_OVERALL,
        help="Minimum overall lib/ line coverage percentage (default: 85.0)",
    )
    parser.add_argument(
        "--zero-code",
        default=None,
        help=(
            "Reviewed zero-executable source list JSON (defaults to "
            "tools/app-coverage-zero-code.json for the repository app/)"
        ),
    )
    args = parser.parse_args(argv)

    app_root = pathlib.Path(args.app_root).resolve()
    lcov_path = (
        pathlib.Path(args.lcov).resolve()
        if args.lcov
        else app_root / "coverage" / "lcov.info"
    )
    if not app_root.is_dir():
        print(f"error: app directory not found: {args.app_root}")
        return 1

    zero_code_path = None
    if args.zero_code:
        zero_code_path = pathlib.Path(args.zero_code).resolve()
    elif app_root == (REPO_ROOT / "app").resolve():
        zero_code_path = DEFAULT_ZERO_CODE

    issues = check_coverage(
        lcov_path,
        app_root,
        args.min_overall,
        zero_code_path,
    )
    for issue in issues:
        print(f"error: {issue}")
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
