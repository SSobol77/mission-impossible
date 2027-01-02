#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Layout pass (M6-08) for the emulator AVD set of docs/09-testing-qa.md §6: runs
# tools/probe_layout.tscn once per screen shape (landscape window pixels, height in dp, cutout).
# Usage: [LOCALES="en ru zh-Hans pseudo"] tools/probe_layout.sh [OUT_DIR]
#   (screenshots + layout.jsonl; exit 1 on any issue). LOCALES (M7-08) repeats every shape per language
#   tag of i18n/*.json or "pseudo" (pseudolocalised English, +35 % text); default "en".
#   SLIM=1 (M8-110) shows the computer screens of the slim version instead: its instruments differ.
#   TEXT_SCALE=1.5 (M7-09) runs every screen with the accessibility text scale.
set -u
OUT="${1:-build/layout}"
mkdir -p "$OUT"
: > "$OUT/layout.jsonl"
status=0
# label            window      dp   cutout (left,top,right,bottom window px)
PROFILES=(
  "low_phone_20x9    1600x720   360  -"
  "enlarged_phone    2340x1080  320  -"
  "medium_phone_20x9 2400x1080  411  -"
  "notch_phone       2340x1080  411  110,0,0,0"
  "phone_16x9        1920x1080  411  -"
  "tablet_16x10      2560x1600  800  -"
  "tablet_4x3        2048x1536  768  -"
)
# Computer screens (M8-21): only the flight, with the instruments of a computer (PROBE_VIEW=above: seen from above).
FLIGHT_SHOTS="mission,mission_radio,dogfight,test_flight,mp_duel"
PROFILES+=(
  "computer_16x9     1920x1080  1080 -"
  "computer_small    1366x768   768  -"
  "computer_21x9     2560x1080  1080 -"
  "computer_4x3      1600x1200  1200 -"
)
read -r -a LOCALE_LIST <<< "${LOCALES:-en}"
for locale in "${LOCALE_LIST[@]}"; do
for profile in "${PROFILES[@]}"; do
  read -r label window dp cutout <<< "$profile"
  if [ "$locale" != "en" ]; then label="${label}_${locale}"; fi
  if [ -n "${TEXT_SCALE:-}" ]; then label="${label}_x${TEXT_SCALE}"; fi
  cut_env=()
  if [ "$cutout" != "-" ]; then cut_env=(PROBE_CUTOUT_PX="$cutout"); fi
  if [ -n "${SLIM:-}" ] && [[ "$label" != computer_* ]]; then continue; fi
  touch=(--touch)
  shots="${PROBE_SHOTS:-}"
  if [[ "$label" == computer_* ]]; then touch=(${SLIM:+--slim}); shots="${shots:-$FLIGHT_SHOTS}"; fi
  if [ -n "$shots" ]; then cut_env+=(PROBE_SHOTS="$shots"); fi
  log="$OUT/$label.log"
  env PROBE_LABEL="$label" PROBE_LOCALE="$locale" PROBE_TEXT_SCALE="${TEXT_SCALE:-}" PROBE_DP_HEIGHT="$dp" PROBE_SCREENSHOT_DIR="$OUT" "${cut_env[@]}" \
    xvfb-run -a -s "-screen 0 ${window}x24" godot --rendering-driver opengl3 --resolution "$window" \
    --path . res://tools/probe_layout.tscn -- "${touch[@]}" > "$log" 2>&1 || status=1
  grep '^{' "$log" >> "$OUT/layout.jsonl"
  grep '^probe_layout' "$log" || { echo "probe_layout $label: no summary (see $log)"; status=1; }
done
done
exit $status
