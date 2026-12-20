#!/usr/bin/env python3
"""Check Flutter app third-party licences and emit bundled notices.

Reads the resolved runtime dependency graph for the Android and iOS app from
pubspec.lock, .dart_tool/package_graph.json and .dart_tool/package_config.json.
Each resolved runtime package's LICENSE/LICENSE.* file is classified as an SPDX
identifier. Package pubspec platform metadata is never used to skip a package:
the only platform-only exclusions are the explicit, reviewed Linux-only entries
in tools/app-licence-exclusions.json (currently nm and dbus, MPL-2.0, pulled by
connectivity_plus 7.3.2 but never linked into Android/iOS binaries). Every
exclusion is reported in output, excluded from the shipped mobile notices, and
its dependencies are still traversed and checked; any unlisted non-allowlisted
package (including MPL-2.0) fails. A committed SPDX map
(tools/app-licence-spdx.json) supplies metadata for SDK packages whose own
package directory has no LICENSE/LICENSE.* file.

Bundled fonts are checked from app/assets/fonts/OFL-*.txt and the Lucide icon
licence from app/assets/licenses/Lucide-ISC.txt. The allowlist is
tools/app-licence-allowlist.txt (MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause,
ISC and OFL-1.1). Any unknown, missing or disallowed shipped licence fails.
The SPDX map is consulted only for packages whose resolved directory has no
LICENSE/LICENSE.* file (the Flutter SDK subpackages).

The generated app/assets/third_party_notices.json is deterministic and is
bundled for the About screen. Use --check to verify the committed file is up to
date without rewriting it.
"""

import argparse
import json
import pathlib
import re
import sys
from collections import deque
from urllib.parse import unquote, urlparse

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
LICENSE_FILE_RE = re.compile(r"^licen[cs]e(?:\..+)?$", re.IGNORECASE)

LICENCE_ORDER = [
    "MIT",
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "ISC",
    "OFL-1.1",
    "MPL-2.0",
    "GPL-2.0",
    "GPL-3.0",
    "LGPL-2.1",
    "LGPL-3.0",
    "AGPL-3.0",
]


def identify_licences(text):
    lowered = text.lower()
    found = set()
    if "mit license" in lowered or (
        "permission is hereby granted, free of charge" in lowered
        and 'the software is provided "as is"' in lowered
    ):
        found.add("MIT")
    if "apache license" in lowered and "version 2.0" in lowered:
        found.add("Apache-2.0")
    if "bsd 3-clause" in lowered or (
        "redistribution and use in source and binary forms" in lowered
        and "neither the name of" in lowered
    ):
        found.add("BSD-3-Clause")
    if "bsd 2-clause" in lowered or (
        "redistribution and use in source and binary forms" in lowered
        and "redistributions in binary form" in lowered
        and "neither the name of" not in lowered
    ):
        found.add("BSD-2-Clause")
    if "isc license" in lowered or (
        "permission to use, copy, modify, and/or distribute this software"
        " for any purpose" in lowered
    ):
        found.add("ISC")
    if "sil open font license" in lowered or "open font license" in lowered:
        found.add("OFL-1.1")
    if "mozilla public license" in lowered:
        found.add("MPL-2.0")
    if "gnu lesser general public license" in lowered:
        if "version 3" in lowered:
            found.add("LGPL-3.0")
        else:
            found.add("LGPL-2.1")
    elif "gnu general public license" in lowered:
        if "version 3" in lowered:
            found.add("GPL-3.0")
        else:
            found.add("GPL-2.0")
    if "gnu affero general public license" in lowered:
        found.add("AGPL-3.0")
    return [identifier for identifier in LICENCE_ORDER if identifier in found]


def read_allowlist(path):
    entries = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.split("#", 1)[0].strip()
        if line and line not in entries:
            entries.append(line)
    return entries


def load_exclusions(path):
    """Load the explicit reviewed platform-only exclusion list."""
    if not path.is_file():
        return {}, [f"platform-only exclusion list not found: {path}"]
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return {}, [f"could not read platform-only exclusion list: {error}"]
    if not isinstance(data, dict):
        return {}, ["platform-only exclusion list must be a JSON object"]
    entries = {}
    issues = []
    for name, entry in data.items():
        if not isinstance(name, str) or not name.strip():
            issues.append("platform-only exclusion has invalid package name")
            continue
        if not isinstance(entry, dict):
            issues.append(
                f"invalid platform-only exclusion entry for package {name}"
            )
            continue
        licence = entry.get("licence")
        reason = entry.get("reason")
        if not isinstance(licence, str) or not licence.strip():
            issues.append(
                f"platform-only exclusion for package {name} lacks a licence"
            )
            continue
        if not isinstance(reason, str) or not reason.strip():
            issues.append(
                f"platform-only exclusion for package {name} lacks a reason"
            )
            continue
        entries[name.strip()] = {
            "licence": licence.strip(),
            "reason": reason.strip(),
        }
    return entries, issues


def parse_pubspec_lock(text):
    packages = {}
    in_packages = False
    current = None
    for raw_line in text.splitlines():
        if re.match(r"^packages:\s*$", raw_line):
            in_packages = True
            continue
        if not in_packages:
            continue
        if raw_line and not raw_line[0].isspace() and not raw_line.lstrip().startswith("#"):
            break
        name_match = re.match(r"^  ([A-Za-z0-9_-]+):\s*$", raw_line)
        if name_match:
            current = name_match.group(1)
            packages[current] = {}
            continue
        if current is None:
            continue
        field_match = re.match(
            r"^    (dependency|source|version):\s*(.+?)\s*$", raw_line
        )
        if field_match:
            key, value = field_match.groups()
            packages[current][key] = value.strip().strip("'\"")
        url_match = re.match(r"^      url:\s*(.+?)\s*$", raw_line)
        if url_match:
            packages[current]["url"] = url_match.group(1).strip().strip("'\"")
    return packages


def package_roots_from_config(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    roots = {}
    config_dir = path.resolve().parent
    for entry in data.get("packages", []):
        name = entry.get("name")
        uri = entry.get("rootUri", "")
        if not name or not isinstance(uri, str):
            continue
        if uri.startswith("file://"):
            parsed = urlparse(uri)
            root = pathlib.Path(unquote(parsed.path))
        else:
            root = (config_dir / unquote(uri)).resolve()
        roots[name] = root
    return roots


def runtime_closure(graph, package_roots, issues):
    by_name = {}
    for entry in graph.get("packages", []):
        name = entry.get("name")
        if name:
            by_name[name] = entry
    root_names = graph.get("roots") or []
    if not root_names:
        issues.append("package graph does not declare roots")
        return []
    queue = deque()
    for root_name in root_names:
        root = by_name.get(root_name)
        if root is None:
            issues.append(f"root package missing from dependency graph: {root_name}")
            continue
        queue.extend(root.get("dependencies", []))

    visited = set()
    runtime = set()
    while queue:
        name = queue.popleft()
        if name in visited:
            continue
        visited.add(name)
        node = by_name.get(name)
        if node is None:
            issues.append(f"resolved package missing from dependency graph: {name}")
            continue
        root_path = package_roots.get(name)
        if root_path is None:
            issues.append(f"resolved package missing from package config: {name}")
        elif not root_path.is_dir():
            issues.append(f"resolved package directory missing: {name}")
        # Traverse every resolved runtime dependency; platform-only exclusions
        # are applied explicitly later, never inferred from pubspec metadata.
        runtime.add(name)
        queue.extend(node.get("dependencies", []))
    return sorted(runtime)


def find_license_files(root):
    if not root.is_dir():
        return []
    return sorted(
        child
        for child in root.iterdir()
        if child.is_file() and LICENSE_FILE_RE.match(child.name)
    )


def relative_source(path, app_root):
    try:
        return path.resolve().relative_to(app_root.resolve()).as_posix()
    except ValueError:
        return path.name


def package_notices(
    name,
    root,
    override,
    lock_entry,
    allowlist,
    app_root,
    issues,
):
    files = find_license_files(root)
    if not files:
        if override is None:
            issues.append(f"missing LICENSE file for runtime package {name}")
            return []
        licence = override.get("licence")
        source = override.get("source")
        if not licence or not source:
            issues.append(f"invalid SPDX map entry for package {name}")
            return []
        if licence not in allowlist:
            issues.append(
                f"disallowed licence for package {name}: {licence}"
            )
            return []
        version = (lock_entry or {}).get("version", "")
        return [
            {
                "package": name,
                "name": name,
                "licence": licence,
                "source": source,
                "version": version,
                "kind": "package",
            }
        ]
    texts = []
    for path in files:
        try:
            texts.append(path.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            issues.append(f"could not read LICENSE file for package {name}")
            return []
    identifiers = identify_licences("\n".join(texts))
    if not identifiers:
        issues.append(f"unknown licence for runtime package {name}")
        return []
    disallowed = [item for item in identifiers if item not in allowlist]
    if disallowed:
        issues.append(
            f"disallowed licence for package {name}: {', '.join(disallowed)}"
        )
        return []
    source = f"https://pub.dev/packages/{name}"
    if lock_entry and lock_entry.get("source") == "sdk":
        source = "Flutter SDK"
    version = (lock_entry or {}).get("version", "")
    return [
        {
            "package": name,
            "name": name,
            "licence": identifier,
            "source": source,
            "version": version,
            "kind": "package",
        }
        for identifier in identifiers
    ]


def font_notices(fonts_dir, allowlist, app_root, issues):
    if not fonts_dir.is_dir():
        issues.append(f"missing font licence directory: {relative_source(fonts_dir, app_root)}")
        return []
    files = sorted(fonts_dir.glob("OFL-*.txt"))
    if not files:
        issues.append(
            "missing font OFL licence files: "
            + relative_source(fonts_dir, app_root)
        )
        return []
    notices = []
    for path in files:
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            issues.append(f"could not read font licence file: {relative_source(path, app_root)}")
            continue
        identifiers = identify_licences(text)
        if not identifiers or "OFL-1.1" not in identifiers:
            issues.append(f"font licence is not OFL-1.1: {relative_source(path, app_root)}")
            continue
        disallowed = [item for item in identifiers if item not in allowlist]
        if disallowed:
            issues.append(
                f"disallowed font licence {', '.join(disallowed)}: "
                + relative_source(path, app_root)
            )
            continue
        name = path.name[len("OFL-"):-len(".txt")]
        notices.append(
            {
                "package": name,
                "name": name,
                "licence": "OFL-1.1",
                "source": relative_source(path, app_root),
                "kind": "font",
            }
        )
    return notices


def lucide_notice(lucide_path, allowlist, app_root, issues):
    source = relative_source(lucide_path, app_root)
    if not lucide_path.is_file():
        issues.append(f"missing Lucide ISC licence: {source}")
        return None
    try:
        text = lucide_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        issues.append(f"could not read Lucide ISC licence: {source}")
        return None
    identifiers = identify_licences(text)
    if not identifiers or "ISC" not in identifiers:
        issues.append(f"Lucide licence is not ISC: {source}")
        return None
    disallowed = [item for item in identifiers if item not in allowlist]
    if disallowed:
        issues.append(
            f"disallowed Lucide licence {', '.join(disallowed)}: {source}"
        )
        return None
    return {
        "package": "Lucide",
        "name": "Lucide icons",
        "licence": "ISC",
        "source": source,
        "kind": "icons",
    }


def build_notices(
    app_root,
    package_config_path,
    package_graph_path,
    lock_path,
    spdx_map_path,
    allowlist_path,
    exclusions_path,
    fonts_dir,
    lucide_path,
):
    issues = []
    if not app_root.is_dir():
        return [], [], issues + [f"app directory not found: {app_root}"]
    if not allowlist_path.is_file():
        return [], [], issues + [f"licence allowlist not found: {allowlist_path}"]
    if not spdx_map_path.is_file():
        return [], [], issues + [f"SPDX map not found: {spdx_map_path}"]
    try:
        allowlist = read_allowlist(allowlist_path)
    except OSError as error:
        return [], [], issues + [f"could not read allowlist: {error}"]
    if not allowlist:
        return [], [], issues + [f"licence allowlist is empty: {allowlist_path}"]
    try:
        spdx_map = json.loads(spdx_map_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return [], [], issues + [f"could not read SPDX map: {error}"]
    if not isinstance(spdx_map, dict):
        return [], [], issues + ["SPDX map must be a JSON object"]
    exclusions, exclusion_issues = load_exclusions(exclusions_path)
    issues.extend(exclusion_issues)

    for label, path in (
        ("package config", package_config_path),
        ("package graph", package_graph_path),
        ("pubspec.lock", lock_path),
    ):
        if not path.is_file():
            issues.append(f"{label} not found: {path}")
    if issues:
        return [], [], issues

    try:
        package_roots = package_roots_from_config(package_config_path)
    except (OSError, json.JSONDecodeError) as error:
        return [], [], issues + [f"could not read package config: {error}"]
    try:
        graph = json.loads(package_graph_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return [], [], issues + [f"could not read package graph: {error}"]
    try:
        lock = parse_pubspec_lock(lock_path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as error:
        return [], [], issues + [f"could not read pubspec.lock: {error}"]

    runtime = runtime_closure(graph, package_roots, issues)
    notices = []
    exclusion_reports = []
    for name in runtime:
        if name not in lock:
            issues.append(f"resolved package missing from pubspec.lock: {name}")
            continue
        if name in exclusions:
            entry = exclusions[name]
            exclusion_reports.append(
                {
                    "package": name,
                    "licence": entry["licence"],
                    "reason": entry["reason"],
                }
            )
            continue
        root = package_roots.get(name)
        if root is None:
            continue
        override = spdx_map.get(name)
        if override is not None and not isinstance(override, dict):
            issues.append(f"invalid SPDX map entry for package {name}")
            continue
        notices.extend(
            package_notices(
                name,
                root,
                override,
                lock.get(name),
                allowlist,
                app_root,
                issues,
            )
        )

    notices.extend(font_notices(fonts_dir, allowlist, app_root, issues))
    lucide = lucide_notice(lucide_path, allowlist, app_root, issues)
    if lucide is not None:
        notices.append(lucide)
    notices.sort(
        key=lambda notice: (
            notice["package"],
            notice["name"],
            notice["licence"],
            notice["source"],
            notice.get("kind", ""),
        )
    )
    exclusion_reports.sort(key=lambda entry: entry["package"])
    return notices, exclusion_reports, issues


def render_notices(notices):
    data = {"schemaVersion": 1, "notices": notices}
    return json.dumps(data, indent=2, sort_keys=True, ensure_ascii=True) + "\n"


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-root", default=str(REPO_ROOT / "app"))
    parser.add_argument("--package-config", default=None)
    parser.add_argument("--package-graph", default=None)
    parser.add_argument("--lockfile", default=None)
    parser.add_argument(
        "--spdx-map", default=str(REPO_ROOT / "tools" / "app-licence-spdx.json")
    )
    parser.add_argument(
        "--allowlist",
        default=str(REPO_ROOT / "tools" / "app-licence-allowlist.txt"),
    )
    parser.add_argument(
        "--exclusions",
        default=str(REPO_ROOT / "tools" / "app-licence-exclusions.json"),
    )
    parser.add_argument("--fonts-dir", default=None)
    parser.add_argument("--lucide-license", default=None)
    parser.add_argument("--output", default=None)
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify the committed notices file is up to date without writing it",
    )
    args = parser.parse_args(argv)

    app_root = pathlib.Path(args.app_root).resolve()
    package_config = (
        pathlib.Path(args.package_config).resolve()
        if args.package_config
        else app_root / ".dart_tool" / "package_config.json"
    )
    package_graph = (
        pathlib.Path(args.package_graph).resolve()
        if args.package_graph
        else app_root / ".dart_tool" / "package_graph.json"
    )
    lock_path = (
        pathlib.Path(args.lockfile).resolve()
        if args.lockfile
        else app_root / "pubspec.lock"
    )
    fonts_dir = (
        pathlib.Path(args.fonts_dir).resolve()
        if args.fonts_dir
        else app_root / "assets" / "fonts"
    )
    lucide_path = (
        pathlib.Path(args.lucide_license).resolve()
        if args.lucide_license
        else app_root / "assets" / "licenses" / "Lucide-ISC.txt"
    )
    output_path = (
        pathlib.Path(args.output).resolve()
        if args.output
        else app_root / "assets" / "third_party_notices.json"
    )

    notices, exclusion_reports, issues = build_notices(
        app_root,
        package_config,
        package_graph,
        lock_path,
        pathlib.Path(args.spdx_map).resolve(),
        pathlib.Path(args.allowlist).resolve(),
        pathlib.Path(args.exclusions).resolve(),
        fonts_dir,
        lucide_path,
    )
    for report in exclusion_reports:
        print(
            "excluded reviewed platform-only package: "
            f"{report['package']} ({report['licence']}) - {report['reason']}"
        )
    if issues:
        for issue in issues:
            print(f"error: {issue}")
        return 1

    rendered = render_notices(notices)
    if args.check:
        if not output_path.is_file():
            print(f"error: third-party notices missing: {output_path}")
            return 1
        existing = output_path.read_text(encoding="utf-8")
        if existing != rendered:
            print(f"error: third-party notices are out of date: {output_path}")
            return 1
        print(
            f"app licences ok: {len(notices)} notices verified "
            f"({output_path}); {len(exclusion_reports)} reviewed "
            "platform-only exclusions reported"
        )
        return 0

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(rendered, encoding="utf-8")
    print(
        f"app licences ok: wrote {len(notices)} notices to {output_path}; "
        f"{len(exclusion_reports)} reviewed platform-only exclusions reported"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
