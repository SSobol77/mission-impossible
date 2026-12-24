#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Store screenshots (M8-05): captures every store device profile in English and Polish, then
# assembles the upload sets and the Play feature graphic with tools/store_assets.py.
#   tools/capture_store_screenshots.sh [OUT_DIR]      (default build/store; raw captures in OUT_DIR/raw)
# Per profile and language: five real screens through tools/probe_layout.tscn (campaign map,
# briefing, hangar, mission HUD with touch controls, results; throwaway save, never the player's) and
# four stills of the trailer cinematic (tools/capture_cinematic.tscn, subtitles in that language).
# Profiles (window pixels, UI height in dp) must match PROFILES in tools/store_assets.py.
# Needs godot 4.8, xvfb-run and Pillow. About 2 minutes per profile and language.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-build/store}"
RAW="$OUT/raw"
# Trailer times (s), saved in time order as trailer_1..4: opening line, citadel, citadel without
# subtitle (feature graphic key art), title card. tools/store_assets.py SHOT_ORDER picks from these.
STILLS="4,28,33,38"
PROFILES=(
  "play_phone          1920x1080  411"
  "play_tablet         2560x1600  800"
  "appstore_iphone_69  2868x1320  440"
  "appstore_ipad_13    2752x2064  1032"
)
for locale in en pl; do
  for profile in "${PROFILES[@]}"; do
    read -r name window dp <<< "$profile"
    dir="$RAW/$name/$locale"
    rm -rf "$dir"
    mkdir -p "$dir"
    env PROBE_LABEL=layout PROBE_LOCALE="$locale" PROBE_DP_HEIGHT="$dp" PROBE_SCREENSHOT_DIR="$dir" \
      PROBE_SHOTS=map,briefing,hangar,mission,results \
      timeout 600 xvfb-run -a -s "-screen 0 ${window}x24" godot --rendering-driver opengl3 --resolution "$window" \
      --path . res://tools/probe_layout.tscn -- --touch > "$dir/layout.log" 2>&1 || {
        echo "capture_store_screenshots: layout pass failed for $name/$locale (see $dir/layout.log)" >&2
        exit 1
      }
    # The trailer's stills are rendered at the profile's window size, subtitles in `locale`.
    env CAPTURE_STILLS="$STILLS" CAPTURE_STILL_DIR="$dir" CAPTURE_STILL_PREFIX=trailer CAPTURE_LOCALE="$locale" \
      timeout 600 xvfb-run -a -s "-screen 0 ${window}x24" godot --rendering-driver opengl3 --resolution "$window" \
      --fixed-fps 30 --path . res://tools/capture_cinematic.tscn > "$dir/trailer.log" 2>&1 || true
    echo "captured $name/$locale: $(ls "$dir"/*.png | wc -l) images"
  done
done
python3 tools/store_assets.py assemble "$RAW" "$OUT"
