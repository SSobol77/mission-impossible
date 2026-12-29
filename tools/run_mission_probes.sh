#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Every scripted mission probe of the CI, several side by side: the simulation runs on game time (--fixed-fps), so the
# result does not depend on the load of the machine. Prints the result line of each probe; exit 1 when one fails.
# Usage: tools/run_mission_probes.sh [parallel runs, default 3]. GODOT_BIN names the engine (default: godot).
# PROBE_ARGS go to the game, e.g. PROBE_ARGS="-- --slim" for the slim version with its segment physics (M8-83).
set -euo pipefail
cd "$(dirname "$0")/.."
export GODOT_BIN="${GODOT_BIN:-godot}"

# <scene> <mission> <least stars> [variables of the probe]. The seeds are winning ones: a probe shows that a mission can
# be completed, not how hard it is. M18-M20 need a human pilot beyond the interception of M18 (their stages are covered
# by tests/integration/mission/test_act_four_missions.gd). At M04 the fighter must reach three stars guns-first.
PROBES="
route m01 0
roles m03 0
roles m04 0
roles m04 3 PROBE_ROLES=fighter PROBE_PRIMARY=last
roles m05 0 PROBE_SEED=44017 PROBE_AIRCRAFT=blue_fighter_t1,blue_biplane_t1,blue_scout_t1
roles m06 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_fighter_t2,blue_bomber_t2
route m07 0
roles m08 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_bomber_t2
roles m08 0 PROBE_AIRCRAFT=blue_fighter_t2
roles m10 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_fighter_t2
roles m10 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_bomber_t2 PROBE_SEED=5
route m11 0
roles m12 0 PROBE_AIRCRAFT=blue_fighter_t3,blue_bomber_t2 PROBE_SEED=36079
roles m14 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_bomber_t2
route m16 0
roles m17 0 PROBE_AIRCRAFT=blue_fighter_t3
roles m02 0 PROBE_AIRCRAFT=blue_biplane_t1 PROBE_SEED=3
roles m09 0 PROBE_AIRCRAFT=blue_fighter_t2 PROBE_SEED=2
roles m13 0 PROBE_AIRCRAFT=blue_fighter_t2 PROBE_SEED=1
roles m15 0 PROBE_AIRCRAFT=blue_fighter_t3 PROBE_SEED=3
roles m18 0 PROBE_AIRCRAFT=blue_fighter_t2 PROBE_SEED=1
roles m21 0 PROBE_AIRCRAFT=blue_bomber_t1
roles m22 0 PROBE_AIRCRAFT=blue_fighter_t2 PROBE_SEED=1
roles m23 0 PROBE_AIRCRAFT=blue_fighter_t2
roles m23 0 PROBE_PRIMARY=first PROBE_AIRCRAFT=blue_bomber_t2
route m24 0
"

probe() {
	local scene=$1 mission=$2 stars=$3 log status=0
	shift 3
	log=$(mktemp)
	env "PROBE_MISSION=res://content/missions/$mission/mission.tres" "$@" timeout 900 "$GODOT_BIN" --headless \
		--fixed-fps 60 --path . "res://tools/probe_mission_$scene.tscn" ${PROBE_ARGS:-} >"$log" 2>&1 || status=$?
	if [ "$stars" -gt 0 ] && ! grep -q "\"stars\":$stars" "$log"; then
		status=1
	fi
	if [ "$status" -eq 0 ]; then
		echo "ok   $mission $*"
	else
		echo "FAIL $mission $* (exit $status)"
		grep -E "ERROR" -A3 "$log" | head -20 || true
	fi
	grep '"mission"' "$log" || true
	rm -f "$log"
	return "$((status != 0))"
}
export -f probe

grep -v '^$' <<<"$PROBES" | xargs -P "${1:-3}" -L 1 bash -c 'probe "$@"' probe
