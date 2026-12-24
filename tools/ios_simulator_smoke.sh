#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Smoke test of the iOS build in the iOS Simulator (macOS + Xcode only; docs/09-testing-qa.md §7).
# For each device class (iPhone, iPad) it picks the newest available simulator of the newest iOS
# runtime, boots it, installs the app built by `tools/export_ios.sh --simulator` and runs:
#   1. menu:      a normal start; after MENU_SECONDS the app must still be running (no crash at
#                 boot), screenshot of the main menu.
#   2. benchmark: a start with the user argument --benchmark (worst-case mission on autopilot,
#                 BenchmarkLauncher); screenshots during the run; the PerfCapture CSV is copied
#                 from the app's data container when the run ends.
# The simulator runs the Compatibility renderer (OpenGL ES), devices run Mobile on Metal: visuals
# and frame times are not device results.
# Usage: tools/ios_simulator_smoke.sh <app> <out_dir> [iphone] [ipad]
# Environment: MENU_SECONDS (default 25), BENCH_SECONDS (PerfCapture length, default 60),
#              BENCH_TIMEOUT (default 300), LAUNCH_ATTEMPTS (default 6, 20 s apart),
#              RUN_BENCHMARK=1 (default 0: the simulator draws OpenGL ES on the CPU, one 3D frame
#              takes seconds, so on the CI runner the benchmark does not get past loading)
# Exit status: 0 when every device passed the menu check; 1 otherwise. A missing benchmark CSV is
# reported in the summary but does not fail the run.
set -euo pipefail

app="${1:?usage: ios_simulator_smoke.sh <app> <out_dir> [iphone] [ipad]}"
out="${2:?usage: ios_simulator_smoke.sh <app> <out_dir> [iphone] [ipad]}"
shift 2
kinds=("$@")
[ ${#kinds[@]} -gt 0 ] || kinds=(iphone ipad)
MENU_SECONDS="${MENU_SECONDS:-25}"
BENCH_SECONDS="${BENCH_SECONDS:-60}"
BENCH_TIMEOUT="${BENCH_TIMEOUT:-300}"
LAUNCH_ATTEMPTS="${LAUNCH_ATTEMPTS:-6}"
RUN_BENCHMARK="${RUN_BENCHMARK:-0}"

[ "$(uname -s)" = Darwin ] || { echo "ios_simulator_smoke: needs macOS with Xcode" >&2; exit 2; }
[ -d "$app" ] || { echo "ios_simulator_smoke: no app at $app" >&2; exit 2; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")
mkdir -p "$out"
# Absolute: the simulator's launchd opens the --stdout/--stderr files itself, with / as its working
# directory, so a relative path makes every launch fail with EROFS ("Read-only file system").
out=$(cd "$out" && pwd)
summary="$out/summary.md"
{
	echo "# iOS Simulator smoke test"
	echo
	echo "App \`$bundle\`, $(xcodebuild -version | head -n 1)."
	echo
	echo "| Device | Runtime | Menu start | Benchmark | Notes |"
	echo "|---|---|---|---|---|"
} >"$summary"
touch "$summary.start"

# Prints "<udid>\t<name>\t<runtime>" of the newest available device of the class, or nothing.
pick_device() {
	xcrun simctl list devices available -j | python3 -c '
import json, re, sys
kind = sys.argv[1]
data = json.load(sys.stdin)["devices"]
def version(runtime):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
best = None
for runtime, devices in data.items():
    if "SimRuntime.iOS" not in runtime:
        continue
    for d in devices:
        name = d["name"]
        if kind == "iphone" and not name.startswith("iPhone"):
            continue
        if kind == "ipad" and not name.startswith("iPad"):
            continue
        # Prefer the newest runtime, then plain models (no "SE"/"mini"), then the longest name
        # within a family (Pro Max / 13-inch) to exercise the largest layout.
        key = (version(runtime), "SE" not in name and "mini" not in name, len(name))
        if best is None or key > best[0]:
            best = (key, d["udid"], name, runtime.rsplit(".", 1)[-1])
if best:
    print(f"{best[1]}\t{best[2]}\t{best[3]}")
' "$1"
}

app_running() {
	# No "launchctl list | grep -q": grep stops at the match, launchctl dies of SIGPIPE and pipefail
	# would report a running app as gone.
	local jobs
	jobs=$(xcrun simctl spawn "$1" launchctl list 2>/dev/null || true)
	[[ "$jobs" == *"UIKitApplication:$bundle"* ]]
}

# Prints a progress line with the elapsed time, so that a slow or stuck step shows in the CI log.
step() {
	echo "[$((SECONDS / 60))m$((SECONDS % 60))s] $*"
}

# Starts the app: launch <udid> <log prefix> [app arguments]. SpringBoard refuses launches
# (FBSOpenApplicationServiceErrorDomain) while a freshly booted device is still busy, so a refused
# launch is repeated; a crash after the start is not hidden, because app_running checks it later.
launch() {
	local udid="$1" log="$2" attempt
	shift 2
	for ((attempt = 1; attempt <= LAUNCH_ATTEMPTS; attempt++)); do
		if xcrun simctl launch --terminate-running-process --stdout="$log.stdout.log" \
			--stderr="$log.stderr.log" "$udid" "$bundle" "$@" >"$log.launch.log" 2>&1; then
			step "launched (attempt $attempt)"
			return 0
		fi
		step "launch attempt $attempt refused: $(head -n 1 "$log.launch.log")"
		sleep 20
	done
	return 1
}

# Why did it not start or stay up: crash reports of the app and the system log lines about it.
diagnose() {
	local udid="$1" dir="$2" report
	step "diagnosis for $bundle"
	cat "$dir"/*.launch.log "$dir"/*.stdout.log "$dir"/*.stderr.log 2>/dev/null | tail -n 60 || true
	xcrun simctl spawn "$udid" log show --last 5m --style compact \
		--predicate "eventMessage CONTAINS \"$bundle\" OR process IN {\"$executable\", \"runningboardd\"}" \
		>"$dir/system.log" 2>&1 || true
	grep -iE "error|fault|denied|crash|exit|terminat|dyld|watchdog" "$dir/system.log" | tail -n 40 || true
	find "$HOME/Library/Logs/DiagnosticReports" -name "$executable*" -newer "$summary.start" \
		-print 2>/dev/null | while read -r report; do
		cp "$report" "$dir/" || true
		echo "--- crash report $(basename "$report")"
		python3 -c '
import json, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
crash = json.loads(text.split("\n", 1)[1])
print(crash.get("exception"), crash.get("termination"), crash.get("asi", ""))
images = crash.get("usedImages", [])
for thread in crash.get("threads", []):
    if thread.get("triggered"):
        for frame in thread["frames"][:25]:
            image = images[frame["imageIndex"]].get("name", "?")
            print("  ", image, frame.get("symbol", hex(frame["imageOffset"])))
' "$report" || head -c 6000 "$report"
	done
}

failed=0
for kind in "${kinds[@]}"; do
	line=$(pick_device "$kind")
	if [ -z "$line" ]; then
		echo "| $kind | — | **FAIL** | — | no available simulator |" >>"$summary"
		failed=1
		continue
	fi
	IFS=$'\t' read -r udid name runtime <<<"$line"
	dir="$out/$kind"
	mkdir -p "$dir"
	echo "== $kind: $name ($runtime) $udid"
	xcrun simctl boot "$udid" 2>/dev/null || true
	xcrun simctl bootstatus "$udid" -b >/dev/null
	step "booted"
	xcrun simctl uninstall "$udid" "$bundle" 2>/dev/null || true
	xcrun simctl install "$udid" "$app"
	step "installed"

	# 1. Normal start: the main menu must come up and stay up.
	if ! launch "$udid" "$dir/menu"; then
		diagnose "$udid" "$dir"
		echo "| $name | $runtime | **FAIL** | — | the simulator refused to launch the app |" >>"$summary"
		failed=1
		xcrun simctl shutdown "$udid" 2>/dev/null || true
		continue
	fi
	sleep "$MENU_SECONDS"
	xcrun simctl io "$udid" screenshot "$dir/menu.png" >/dev/null 2>&1 || true
	if app_running "$udid"; then
		menu="PASS"
	else
		menu="**FAIL**"
		failed=1
		diagnose "$udid" "$dir"
	fi
	xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
	errors=$(cat "$dir"/menu.*.log 2>/dev/null | grep -cE "SCRIPT ERROR|^ERROR:" || true)

	# 2. Benchmark (opt-in): Godot reads user arguments after "--" from argv.
	bench="not run"
	if [ "$RUN_BENCHMARK" = 1 ]; then
		bench="no CSV"
		launch "$udid" "$dir/bench" -- --benchmark "--perf-seconds=$BENCH_SECONDS" || bench="not launched"
		start=$(date +%s)
		shot=0
		while app_running "$udid"; do
			elapsed=$(($(date +%s) - start))
			if [ "$shot" -lt 3 ] && [ "$elapsed" -ge $((20 + shot * 25)) ]; then
				xcrun simctl io "$udid" screenshot "$dir/bench-$shot.png" >/dev/null 2>&1 || true
				shot=$((shot + 1))
			fi
			if [ "$elapsed" -ge "$BENCH_TIMEOUT" ]; then
				bench="timeout"
				break
			fi
			sleep 5
		done
		xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
		data=$(xcrun simctl get_app_container "$udid" "$bundle" data 2>/dev/null || true)
		if [ -n "$data" ]; then
			csv=$(find "$data" -path "*perf*" -name "*.csv" -print 2>/dev/null | sort | tail -n 1)
			if [ -n "$csv" ]; then
				cp "$csv" "$dir/"
				bench="CSV \`$(basename "$csv")\`"
			fi
			find "$data" -name "*.log" -path "*logs*" -exec cp {} "$dir/" \; 2>/dev/null || true
		fi
	fi
	echo "| $name | $runtime | $menu | $bench | $errors error lines in the menu log |" >>"$summary"
	step "$kind done: menu $menu, benchmark $bench"
	xcrun simctl shutdown "$udid" 2>/dev/null || true
done
rm -f "$summary.start"

cat "$summary"
exit "$failed"
