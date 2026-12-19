#!/usr/bin/env python3
"""Generate the canonical currency fixture from pinned Unicode CLDR JSON."""

import argparse
import json
import pathlib
import re
import sys
import urllib.request

CLDR_JSON_BASE = "https://raw.githubusercontent.com/unicode-org/cldr-json/{version}/cldr-json/"
CURRENCY_DATA_PATH = "cldr-core/supplemental/currencyData.json"
CURRENCIES_PATH = "cldr-numbers-full/main/en/currencies.json"
CODE_RE = re.compile(r"^[A-Z]{3}$")


def _fetch_json(url):
    request = urllib.request.Request(url, headers={"User-Agent": "teilo-generate-currencies/1.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.loads(response.read().decode("utf-8"))


def load_local_cldr(cldr_json_dir):
    root = pathlib.Path(cldr_json_dir)
    currency_data = json.loads((root / CURRENCY_DATA_PATH).read_text(encoding="utf-8"))
    currencies = json.loads((root / CURRENCIES_PATH).read_text(encoding="utf-8"))
    return currency_data, currencies


def load_downloaded_cldr(version):
    base = CLDR_JSON_BASE.format(version=version)
    return _fetch_json(base + CURRENCY_DATA_PATH), _fetch_json(base + CURRENCIES_PATH)


def extract_currencies(currencies_doc):
    """Return the English currency map from CLDR numbers JSON."""
    if "main" not in currencies_doc:
        return currencies_doc
    locale = currencies_doc["main"]["en"]
    if "currencies" in locale:
        return locale["currencies"]
    return locale["numbers"]["currencies"]


def build_fixture(currency_data, currencies, version):
    """Build the canonical fixture document from CLDR currencyData and names."""
    data = currency_data.get("supplemental", currency_data).get("currencyData", currency_data)
    region = data.get("region", {})
    fractions = data.get("fractions", {})

    codes = set()
    for entries in region.values():
        for entry in entries:
            for code, attributes in entry.items():
                if isinstance(attributes, dict) and "_to" in attributes:
                    continue
                if not CODE_RE.fullmatch(code):
                    raise ValueError(f"invalid ISO 4217 code: {code!r}")
                codes.add(code)

    currency_names = extract_currencies(currencies)
    rows = []
    for code in sorted(codes):
        fraction = fractions.get(code)
        digits = fraction.get("_digits") if isinstance(fraction, dict) else None
        if digits is None:
            digits = fractions.get("DEFAULT", {}).get("_digits")
        if digits is None:
            raise ValueError("CLDR currencyData fractions is missing DEFAULT _digits")
        names = currency_names.get(code) or {}
        name = names.get("displayName") or code
        symbol = names.get("symbol") or code
        rows.append(
            {
                "code": code,
                "name": name,
                "symbol": symbol,
                "exponent": int(digits),
            }
        )
    return {"cldr_version": version, "currencies": rows}


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="Generate api/fixtures/currencies.json from Unicode CLDR JSON."
    )
    parser.add_argument("--version", required=True, help="CLDR release version, e.g. 49.0.0")
    parser.add_argument(
        "--cldr-json-dir",
        type=pathlib.Path,
        help="Local cldr-json root containing cldr-core/ and cldr-numbers-full/",
    )
    parser.add_argument("--out", required=True, type=pathlib.Path, help="Output fixture path")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    if args.cldr_json_dir is not None:
        currency_data, currencies = load_local_cldr(args.cldr_json_dir)
    else:
        currency_data, currencies = load_downloaded_cldr(args.version)
    fixture = build_fixture(currency_data, currencies, args.version)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        json.dumps(fixture, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(fixture['currencies'])} currencies to {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
