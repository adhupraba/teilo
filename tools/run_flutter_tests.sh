#!/usr/bin/env bash
# Run Flutter app tests with bounded memory and guaranteed cgroup cleanup.
#
# The live test run is capped with MemoryMax/ MemorySwapMax=0 and a hard
# RuntimeMaxSec. Running it as a transient systemd service with
# KillMode=control-group means a timeout or abnormal exit kills the whole test
# cgroup, including detached flutter_tester children that otherwise leak and
# keep consuming hundreds of megabytes after the shell timeout fires.
#
# On systems without a systemd user manager (CI containers, macOS) it falls
# back to a normal `flutter test` invocation, using `timeout` with TERM first
# when available so the Flutter tool can clean up its own testers.
#
# All arguments are forwarded to `flutter test`. Defaults added when absent:
#   --no-pub (when .dart_tool/package_config.json exists)
#   --concurrency=${TEILO_TEST_CONCURRENCY:-2}
#   --reporter=compact
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app_dir="$repo_root/app"
flutter_bin="${FLUTTER:-flutter}"
memory_max="${TEILO_TEST_MEMORY_MAX:-3G}"
swap_max="${TEILO_TEST_MEMORY_SWAP_MAX:-0}"
timeout_secs="${TEILO_TEST_TIMEOUT_SECS:-600}"
concurrency="${TEILO_TEST_CONCURRENCY:-2}"

if [[ ! -d "$app_dir" ]]; then
	echo "error: app directory not found: $app_dir" >&2
	exit 1
fi
if ! command -v "$flutter_bin" >/dev/null 2>&1; then
	echo "error: flutter binary not found: $flutter_bin" >&2
	exit 1
fi
if ! [[ "$timeout_secs" =~ ^[0-9]+$ ]] || [[ "$timeout_secs" -le 0 ]]; then
	echo "error: TEILO_TEST_TIMEOUT_SECS must be a positive integer" >&2
	exit 2
fi

test_args=(test)
has_no_pub=0
has_concurrency=0
has_reporter=0
for arg in "$@"; do
	case "$arg" in
		--no-pub) has_no_pub=1 ;;
		--concurrency | --concurrency=*) has_concurrency=1 ;;
		--reporter | --reporter=*) has_reporter=1 ;;
		--) break ;;
	esac
done

if [[ "$has_no_pub" -eq 0 && -f "$app_dir/.dart_tool/package_config.json" ]]; then
	test_args+=(--no-pub)
fi
if [[ "$has_concurrency" -eq 0 ]]; then
	test_args+=("--concurrency=$concurrency")
fi
if [[ "$has_reporter" -eq 0 ]]; then
	test_args+=(--reporter=compact)
fi
test_args+=("$@")

use_systemd=0
if [[ "${TEILO_TEST_DISABLE_SYSTEMD:-0}" != "1" ]] &&
	[[ "$(uname -s)" == "Linux" ]] &&
	command -v systemd-run >/dev/null 2>&1 &&
	systemd-run --user --wait --pipe --collect --quiet -- true >/dev/null 2>&1; then
	use_systemd=1
fi

if [[ "$use_systemd" -eq 1 ]]; then
	"$script_dir/clean_flutter_test_orphans.sh" --quiet || true
	run_args=(
		--user --wait --pipe --collect --quiet
		"--setenv=PATH=$PATH"
		-p "MemoryMax=$memory_max"
		-p "MemorySwapMax=$swap_max"
		-p "RuntimeMaxSec=$timeout_secs"
		-p "KillMode=control-group"
		--
		bash -c 'cd "$1" && shift && exec "$@"' _ "$app_dir" "$flutter_bin" "${test_args[@]}"
	)
	if [[ "${TEILO_TEST_DRY_RUN:-0}" == "1" ]]; then
		printf 'systemd-run'
		printf ' %q' "${run_args[@]}"
		printf '\n'
		exit 0
	fi
	exec systemd-run "${run_args[@]}"
fi

if [[ "${TEILO_TEST_DRY_RUN:-0}" == "1" ]]; then
	printf 'fallback'
	printf ' %q' "$flutter_bin" "${test_args[@]}"
	printf '\n'
	exit 0
fi

cd "$app_dir"
if command -v timeout >/dev/null 2>&1; then
	exec timeout --signal=TERM --kill-after=5s "${timeout_secs}s" "$flutter_bin" "${test_args[@]}"
fi
exec "$flutter_bin" "${test_args[@]}"
