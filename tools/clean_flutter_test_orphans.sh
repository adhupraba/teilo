#!/usr/bin/env bash
# Stop leaked Flutter test scopes left behind when a timeout kills the test
# runner while a detached flutter_tester keeps the scope cgroup alive.
#
# Only scopes whose description matches this repository's `flutter test`
# invocation AND whose entire cgroup consists of flutter_tester processes are
# stopped, so active test runs and unrelated user units are left alone.
set -euo pipefail

quiet=0
if [[ "${1:-}" == "--quiet" ]]; then
	quiet=1
elif [[ $# -gt 0 ]]; then
	echo "usage: clean_flutter_test_orphans.sh [--quiet]" >&2
	exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app_dir="$repo_root/app"

if [[ "${TEILO_TEST_DISABLE_SYSTEMD:-0}" == "1" ]]; then
	exit 0
fi
if ! command -v systemctl >/dev/null 2>&1; then
	exit 0
fi
if ! systemctl --user list-units >/dev/null 2>&1; then
	exit 0
fi

while IFS= read -r unit; do
	[[ -n "$unit" ]] || continue
	description="$(systemctl --user show -p Description --value "$unit" 2>/dev/null || true)"
	if [[ "$description" != *"flutter test"* || "$description" != *"$app_dir"* ]]; then
		continue
	fi
	cgroup="$(systemctl --user show -p ControlGroup --value "$unit" 2>/dev/null || true)"
	[[ -n "$cgroup" ]] || continue
	procs_file="/sys/fs/cgroup${cgroup}/cgroup.procs"
	[[ -r "$procs_file" ]] || continue

	pids=()
	while IFS= read -r pid; do
		[[ -n "$pid" ]] && pids+=("$pid")
	done <"$procs_file"
	[[ ${#pids[@]} -gt 0 ]] || continue

	only_testers=1
	for pid in "${pids[@]}"; do
		comm="$(cat "/proc/$pid/comm" 2>/dev/null || true)"
		if [[ "$comm" != "flutter_tester" ]]; then
			only_testers=0
			break
		fi
	done
	if [[ "$only_testers" -ne 1 ]]; then
		continue
	fi

	if [[ "$quiet" -ne 1 ]]; then
		echo "stopping leaked Flutter test scope $unit (pids: ${pids[*]})" >&2
	fi
	systemctl --user stop "$unit" >/dev/null 2>&1 || true
done < <(
	systemctl --user list-units --type=scope --state=running --no-pager --plain --no-legend 2>/dev/null |
		awk 'NF > 0 { print $1 }'
)
