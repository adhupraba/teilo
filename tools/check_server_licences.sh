#!/usr/bin/env bash
# Check the Go server's dependency licences against the repository allowlist.
# Usage: check_server_licences.sh [server-dir] [allowlist-file]
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
server_dir="${1:-$repo_root/server}"
allowlist="${2:-$repo_root/tools/licence-allowlist.txt}"
GO="${GO:-go}"

if [[ ! -d "$server_dir" ]]; then
	echo "error: server directory not found: $server_dir" >&2
	exit 1
fi
if [[ ! -f "$allowlist" ]]; then
	echo "error: licence allowlist not found: $allowlist" >&2
	exit 1
fi

mapfile -t entries < <(
	awk '{
		sub(/#.*/, "")
		gsub(/^[ \t\r]+|[ \t\r]+$/, "")
		if (length($0) > 0) print
	}' "$allowlist"
)
if [[ ${#entries[@]} -eq 0 ]]; then
	echo "error: licence allowlist is empty: $allowlist" >&2
	exit 1
fi

allowed="$(IFS=,; echo "${entries[*]}")"

if [[ -n "${GO_LICENSES:-}" ]]; then
	read -r -a license_cmd <<< "$GO_LICENSES"
elif command -v go-licenses >/dev/null 2>&1; then
	license_cmd=(go-licenses)
else
	license_cmd=(
		"$GO" run
		"${GO_LICENSES_PACKAGE:-github.com/google/go-licenses/v2@v2.0.1}"
	)
fi

module_path=""
if [[ -f "$server_dir/go.mod" ]]; then
	module_path="$(awk '$1 == "module" { print $2; exit }' "$server_dir/go.mod")"
fi

cd "$server_dir"
args=(check ./... --allowed_licenses="$allowed")
if [[ -n "$module_path" ]]; then
	args+=(--ignore "$module_path")
fi
"${license_cmd[@]}" "${args[@]}"
