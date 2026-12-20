#!/usr/bin/env bash
# Enforce the server coverage gates from a Go coverage profile:
#   - internal/... line coverage >= 90.0%
#   - internal/money line coverage == 100.0%
# Uses `go tool cover -func` on filtered copies of the profile so the totals are
# statement-weighted line coverage for exactly those package trees. Files
# carrying the standard "Code generated ... DO NOT EDIT." header are excluded.
set -euo pipefail

usage() {
	echo "usage: check_server_coverage.sh <coverage-profile> [server-dir]" >&2
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
	usage
	exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
profile="$1"
server_dir="${2:-$script_dir/../server}"
GO="${GO:-go}"
internal_min="${INTERNAL_MIN:-90.0}"
money_min="${MONEY_MIN:-100.0}"

if [[ ! -f "$profile" ]]; then
	echo "error: coverage profile not found: $profile" >&2
	exit 1
fi
if [[ ! -d "$server_dir" ]]; then
	echo "error: server directory not found: $server_dir" >&2
	exit 1
fi

profile_abs="$(cd "$(dirname "$profile")" && pwd)/$(basename "$profile")"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

module_path=""
if [[ -f "$server_dir/go.mod" ]]; then
	module_path="$(awk '$1 == "module" { print $2; exit }' "$server_dir/go.mod")"
fi

# Collect profile file names that map to generated Go sources.
generated_files="$tmp_dir/generated_files"
: > "$generated_files"
awk 'NR > 1 { file = $1; sub(/:.*/, "", file); print file }' "$profile_abs" |
	sort -u |
	while IFS= read -r file; do
		rel="$file"
		if [[ -n "$module_path" && "$file" == "$module_path/"* ]]; then
			rel="${file#"$module_path"/}"
		fi
		src="$server_dir/$rel"
		if [[ -f "$src" ]] &&
			grep -qE '^// Code generated .* DO NOT EDIT\.$' "$src"; then
			printf '%s\n' "$file" >> "$generated_files"
		fi
	done

filter_profile() {
	local output="$1"
	local pattern="$2"
	awk -v genfile="$generated_files" -v pattern="$pattern" '
		BEGIN {
			while ((getline line < genfile) > 0) generated[line] = 1
		}
		NR == 1 { print; next }
		{
			file = $1
			sub(/:.*/, "", file)
			if (!(file in generated) && file ~ pattern) print
		}
	' "$profile_abs" > "$output"
}

internal_profile="$tmp_dir/internal.out"
money_profile="$tmp_dir/money.out"
filter_profile "$internal_profile" '(^|/)internal/'
filter_profile "$money_profile" '(^|/)internal/money/'

if [[ "$(wc -l < "$internal_profile")" -le 1 ]]; then
	echo "error: coverage profile has no non-generated internal/... entries" >&2
	exit 1
fi
if [[ "$(wc -l < "$money_profile")" -le 1 ]]; then
	echo "error: coverage profile has no non-generated internal/money entries (required 100.0%)" >&2
	exit 1
fi

coverage_total() {
	local filtered="$1"
	local total
	total="$(
		cd "$server_dir" &&
			"$GO" tool cover -func="$filtered" |
			awk '/^total:/ { gsub(/%/, "", $NF); print $NF }'
	)"
	if [[ -z "$total" ]]; then
		echo "error: could not compute coverage total for $filtered" >&2
		return 1
	fi
	printf '%s\n' "$total"
}

internal_pct="$(coverage_total "$internal_profile")"
money_pct="$(coverage_total "$money_profile")"

printf 'internal coverage: %s%% (minimum %.1f%%)\n' "$internal_pct" "$internal_min"
printf 'internal/money coverage: %s%% (required %.1f%%)\n' "$money_pct" "$money_min"

status=0
if awk -v got="$internal_pct" -v min="$internal_min" \
	'BEGIN { exit !(got + 0 < min + 0) }'; then
	echo "error: internal/... coverage ${internal_pct}% is below the ${internal_min}% minimum" >&2
	status=1
fi
if awk -v got="$money_pct" -v min="$money_min" \
	'BEGIN { exit !(got + 0 < min + 0) }'; then
	echo "error: internal/money coverage ${money_pct}% is below the required ${money_min}%" >&2
	status=1
fi

exit "$status"
