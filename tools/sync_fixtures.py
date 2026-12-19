#!/usr/bin/env python3
"""Copy canonical fixtures to synced server and app destinations."""

import argparse
import pathlib
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]

FIXTURES = {
    "currencies": {
        "source": "api/fixtures/currencies.json",
        "destinations": [
            "server/internal/money/fixtures/currencies.json",
            "app/assets/fixtures/currencies.json",
        ],
    },
    "ledger": {
        "source": "api/fixtures/ledger/split-vectors.json",
        "destinations": [
            "server/internal/money/testdata/split-vectors.json",
            "app/test/fixtures/ledger/split-vectors.json",
        ],
    },
}

FIXTURE_ALIASES = {"split-vectors": "ledger"}


def select_fixtures(only):
    if only is None:
        return list(FIXTURES.items())
    name = FIXTURE_ALIASES.get(only, only)
    if name not in FIXTURES:
        known = ", ".join(sorted(FIXTURES))
        raise ValueError(f"unknown fixture {only!r}; expected one of: {known}")
    return [(name, FIXTURES[name])]


def sync(root, selected, check):
    drifted = False
    for name, fixture in selected:
        source_rel = fixture["source"]
        source = root / source_rel
        if not source.is_file():
            print(f"error: missing canonical fixture ({name}): {source_rel}", file=sys.stderr)
            return 1
        source_bytes = source.read_bytes()
        for dest_rel in fixture["destinations"]:
            dest = root / dest_rel
            if check:
                if not dest.is_file():
                    print(f"drift: missing {dest_rel} (from {source_rel})")
                    drifted = True
                elif dest.read_bytes() != source_bytes:
                    print(f"drift: {dest_rel} differs from {source_rel}")
                    drifted = True
            else:
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(source_bytes)
                print(f"synced {source_rel} -> {dest_rel}")
    return 1 if drifted else 0


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=pathlib.Path,
        default=REPO_ROOT,
        help="Repository root containing canonical fixtures (default: repo root)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Check that destination copies match canonical fixtures; exit 1 on drift",
    )
    parser.add_argument("--only", help="Sync only the named fixture (e.g. currencies)")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    try:
        selected = select_fixtures(args.only)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    return sync(args.root, selected, args.check)


if __name__ == "__main__":
    sys.exit(main())
