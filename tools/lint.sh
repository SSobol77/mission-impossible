#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Format check + lint for all project GDScript (excluding addons). Non-zero exit on any problem.
set -euo pipefail
cd "$(dirname "$0")/.."

mapfile -t files < <(find src tests tools -name '*.gd' -not -path '*/addons/*' 2>/dev/null | sort)
if [ "${#files[@]}" -eq 0 ]; then
	echo "lint: no GDScript files found"
	exit 0
fi

status=0
echo "gdformat --check (${#files[@]} files)"
gdformat --check --line-length=120 "${files[@]}" || status=1
echo "gdlint"
gdlint "${files[@]}" || status=1

if [ "$status" -ne 0 ]; then
	echo "lint: FAILED (run 'gdformat --line-length=120 <file>' to fix formatting)" >&2
fi
exit "$status"
