#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Run all gdUnit4 tests headless. JUnit XML + HTML reports in build/reports/.
# Usage: tools/run_tests.sh [res://tests/path ...]   (default: res://tests)
# Godot binary: $GODOT_BIN, else `godot` in PATH.
set -uo pipefail
cd "$(dirname "$0")/.."

GODOT_BIN="${GODOT_BIN:-$(command -v godot || true)}"
if [ -z "$GODOT_BIN" ]; then
	echo "run_tests: Godot binary not found (set GODOT_BIN)" >&2
	exit 2
fi

targets=("$@")
[ "${#targets[@]}" -eq 0 ] && targets=("res://tests")
args=()
for t in "${targets[@]}"; do args+=(-a "$t"); done

mkdir -p build/reports
# Import first so that class_name caches and resources exist on a clean checkout.
"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true

"$GODOT_BIN" --headless --path . -s -d --remote-debug tcp://127.0.0.1:0 \
	res://addons/gdUnit4/bin/GdUnitCmdTool.gd "${args[@]}" -rd build/reports --ignoreHeadlessMode -c
status=$?

# Copy the newest JUnit report to a stable path for CI.
latest=$(find build/reports -name 'results.xml' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
[ -n "$latest" ] && cp "$latest" build/reports/junit.xml

if [ "$status" -ne 0 ]; then
	echo "run_tests: FAILED (exit $status)" >&2
fi
exit "$status"
