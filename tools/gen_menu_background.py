#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the main menu background: hammered, riveted aircraft skin in the menu colour #172127.

A height field (panel lap joints, dome rivets, hammer dimples, slow panel waviness) is lit from the
top left. The shading is a multiplier with mean 1, so the average colour stays the menu colour.
The picture is 4:3 and covers every screen shape: wider screens crop it at the top and bottom.

Usage:
  gen_menu_background.py            write assets/ui/screens/ui_neu_menu_skin.png
  gen_menu_background.py --check    exit 1 if the committed picture differs from the generator (CI)
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "ui" / "screens" / "ui_neu_menu_skin.png"
WIDTH, HEIGHT = 2048, 1536
BASE = (0x17, 0x21, 0x27)
SEED = 1940
# Seams in pixels: frames (vertical) and stringers (horizontal), uneven like on a real fuselage.
FRAMES = (330, 742, 1106, 1530, 1846)
STRINGERS = (214, 520, 866, 1130, 1392)
RIVET_PITCH = 27
RIVET_RADIUS = 5.0
RIVET_OFFSET = 15
# Hammer marks: one dimple per jittered grid cell.
DIMPLE_CELL = 46
DIMPLE_DEPTH = 3.6
# Higher = sharper ridges between the marks (soft metal has rounded ones).
DIMPLE_SHARPNESS = 9.0
WAVE_DEPTH = 5.0
SEAM_DEPTH = 1.7
RIVET_HEIGHT = 2.1
# Light direction (x right, y down) and strength of the relief in the final picture.
LIGHT = (-0.55, -0.83)
RELIEF = 0.62
GRAIN = 0.012
# Largest allowed difference per channel between two numpy versions (rounding of the last bit).
CHECK_TOLERANCE = 1


def dimples(rng: np.random.Generator, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Overlapping shallow bowls: smooth minimum of the squared distances to the hammer blows."""
    cols, rows = WIDTH // DIMPLE_CELL + 3, HEIGHT // DIMPLE_CELL + 3
    jitter = rng.uniform(0.1, 0.9, (rows, cols, 2))
    depth = rng.uniform(0.6, 1.0, (rows, cols))
    col, row = (x // DIMPLE_CELL).astype(int) + 1, (y // DIMPLE_CELL).astype(int) + 1
    total = np.zeros(x.shape)
    for dr in (-1, 0, 1):
        for dc in (-1, 0, 1):
            r, c = row + dr, col + dc
            px = (c - 1 + jitter[r, c, 0]) * DIMPLE_CELL
            py = (r - 1 + jitter[r, c, 1]) * DIMPLE_CELL
            distance = ((x - px) ** 2 + (y - py) ** 2) / DIMPLE_CELL**2 / depth[r, c]
            total += np.exp(-DIMPLE_SHARPNESS * distance)
    return -np.log(total) / DIMPLE_SHARPNESS


def panel_waves(rng: np.random.Generator, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Slow bulges of the sheet between its frames."""
    waves = np.zeros(x.shape)
    for _ in range(7):
        angle, length, phase = rng.uniform(0, np.pi), rng.uniform(260, 620), rng.uniform(0, 2 * np.pi)
        waves += np.sin((x * np.cos(angle) + y * np.sin(angle)) * 2 * np.pi / length + phase)
    return waves / 7


def rivet_rows(height: np.ndarray) -> None:
    """Adds a dome for every rivet on both sides of each seam."""
    centres: set[tuple[int, int]] = set()
    for frame in FRAMES:
        for y in range(RIVET_PITCH // 2, HEIGHT, RIVET_PITCH):
            if all(abs(y - s) > RIVET_OFFSET + RIVET_RADIUS for s in STRINGERS):
                centres.update({(frame - RIVET_OFFSET, y), (frame + RIVET_OFFSET, y)})
    for stringer in STRINGERS:
        for x in range(RIVET_PITCH // 2, WIDTH, RIVET_PITCH):
            if all(abs(x - f) > RIVET_OFFSET + RIVET_RADIUS for f in FRAMES):
                centres.update({(x, stringer - RIVET_OFFSET), (x, stringer + RIVET_OFFSET)})
    size = int(RIVET_RADIUS) + 3
    for cx, cy in sorted(centres):
        x0, x1 = max(cx - size, 0), min(cx + size + 1, WIDTH)
        y0, y1 = max(cy - size, 0), min(cy + size + 1, HEIGHT)
        yy, xx = np.mgrid[y0:y1, x0:x1]
        distance = np.hypot(xx - cx, yy - cy)
        dome = np.sqrt(np.clip(1 - (distance / RIVET_RADIUS) ** 2, 0, 1)) * RIVET_HEIGHT
        ring = -0.8 * np.exp(-((distance - RIVET_RADIUS - 1.2) ** 2))
        height[y0:y1, x0:x1] += dome + ring


def render() -> Image.Image:
    rng = np.random.default_rng(SEED)
    y, x = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float64)
    height = DIMPLE_DEPTH * 2.2 * dimples(rng, x, y) + WAVE_DEPTH * panel_waves(rng, x, y)
    # Each sheet overlaps the next one: a step down at the seam with a thin gap.
    tone = np.ones((HEIGHT, WIDTH))
    panel_tone = rng.uniform(-0.05, 0.05, (len(STRINGERS) + 1, len(FRAMES) + 1))
    tone += panel_tone[np.searchsorted(STRINGERS, y[:, 0])][:, np.searchsorted(FRAMES, x[0])]
    for axis, seams in ((x, FRAMES), (y, STRINGERS)):
        for seam in seams:
            height += SEAM_DEPTH * np.exp(-np.maximum(seam - axis, 0) / 9) * (axis <= seam)
            tone -= 0.38 * np.exp(-(((axis - seam - 1) / 1.3) ** 2))
    rivet_rows(height)
    slope_y, slope_x = np.gradient(height)
    lit = -(slope_x * LIGHT[0] + slope_y * LIGHT[1])
    lit = np.tanh(lit * 1.1) * RELIEF
    # Rolling grain of the sheet: short horizontal streaks.
    noise = rng.normal(0, 1, (HEIGHT, WIDTH + 24))
    streaks = np.cumsum(noise, axis=1)
    grain = (streaks[:, 24:] - streaks[:, :-24]) / np.sqrt(24)
    shade = np.clip(tone + lit + GRAIN * grain, 0.25, 2.2)
    shade /= shade.mean()
    pixels = np.clip(np.rint(shade[..., None] * np.array(BASE)), 0, 255).astype(np.uint8)
    return Image.fromarray(pixels, "RGB")


def check(picture: Image.Image) -> list[str]:
    if not OUT.exists():
        return [f"{OUT.relative_to(ROOT)} is missing: run tools/gen_menu_background.py"]
    with Image.open(OUT) as committed:
        if committed.size != picture.size or committed.mode != picture.mode:
            return [f"{OUT.relative_to(ROOT)}: {committed.size} {committed.mode}, expected {picture.size} RGB"]
        difference = np.abs(np.asarray(committed).astype(int) - np.asarray(picture).astype(int)).max()
    if difference > CHECK_TOLERANCE:
        return [f"{OUT.relative_to(ROOT)} differs from the generator: run tools/gen_menu_background.py"]
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify instead of writing")
    args = parser.parse_args()
    picture = render()
    if args.check:
        problems = check(picture)
        for problem in problems:
            print(f"gen_menu_background: {problem}")
        if not problems:
            print("gen_menu_background: OK")
        return 1 if problems else 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    picture.save(OUT)
    print(f"gen_menu_background: wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
