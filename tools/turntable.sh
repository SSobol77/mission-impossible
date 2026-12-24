#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Turntable GIFs of models for art review (M4-10). Renders each model with tools/turntable.tscn
# (xvfb + OpenGL) and encodes the frames with ffmpeg (palette pass, 12 fps, loops forever).
#   tools/turntable.sh OUT_DIR MODEL.glb [MODEL.glb ...]
# Environment: TURNTABLE_FRAMES (default 48), TURNTABLE_SIZE (default 480x360), TURNTABLE_ANIM
# (an action played from the start, e.g. gear_down).
set -euo pipefail
cd "$(dirname "$0")/.."
out_dir="$1"
shift
frames="${TURNTABLE_FRAMES:-48}"
size="${TURNTABLE_SIZE:-480x360}"
mkdir -p "$out_dir"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
for model in "$@"; do
	name="$(basename "$model" .glb)"
	res="res://${model#./}"
	timeout 300 xvfb-run -a godot --rendering-driver opengl3 --resolution "$size" --path . \
		res://tools/turntable.tscn -- --model "$res" --out "$tmp/$name" --frames "$frames" >/dev/null
	ffmpeg -loglevel error -y -framerate 12 -i "$tmp/${name}_%03d.png" \
		-vf "split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
		-loop 0 "$out_dir/$name.gif"
	echo "$out_dir/$name.gif"
done
