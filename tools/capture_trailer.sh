#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
# Store trailer VID-TRAILER (M7-11, docs/assets/12-vfx-animation-video.md §6): captures the
# `trailer` cinematic with Godot Movie Maker mode (MJPEG AVI + WAV, fixed frame rate, so the clip
# is smooth whatever the machine's speed) and encodes it with ffmpeg to H.264 MP4 for the stores.
#
# Usage: tools/capture_trailer.sh OUT.mp4 [WIDTHxHEIGHT] [FPS]
#   default 1920x1080 at 60 fps (Movie Maker records the 1920x1080 project viewport; ffmpeg scales to
#   the requested size); CINEMATIC=<id> captures another cinematic, CAPTURE_LOCALE=pl
#   changes the subtitle language, CAPTURE_TIER=medium the quality tier.
# Needs godot (4.8), ffmpeg with libx264 and, without a display, xvfb-run.
set -euo pipefail

out="${1:?usage: capture_trailer.sh OUT.mp4 [WIDTHxHEIGHT] [FPS]}"
size="${2:-1920x1080}"
fps="${3:-60}"
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

run=(godot)
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null; then
  run=(xvfb-run -a -s "-screen 0 ${size}x24" godot)
fi
"${run[@]}" --rendering-driver opengl3 --resolution "$size" --fixed-fps "$fps" \
  --write-movie "$work/capture.avi" --path "$root" res://tools/capture_cinematic.tscn

# H.264 High profile, yuv420p (store players), constant quality, AAC audio, fast start for streaming.
ffmpeg -hide_banner -loglevel error -y -i "$work/capture.avi" \
  -vf "scale=${size/x/:}:flags=lanczos" -c:v libx264 -preset slow -crf 18 -profile:v high -pix_fmt yuv420p -r "$fps" \
  -c:a aac -b:a 192k -movflags +faststart "$out"
echo "capture_trailer: wrote $out ($(du -h "$out" | cut -f1))"
