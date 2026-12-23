#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the main menu background: riveted aircraft skin in the menu colour #172127.

Modelled on the fuselage of a retro airliner that has seen combat: flat, hard sheet metal, rows of
small dome rivets over the frames and stringers, lap joints and access plates, with creased dents,
scratches, gouges, worn paint and torn sheet edges. The sheet is not padded around the rivets: soft
dips there make it look like upholstery. A height field is lit from the top left. The shading is a multiplier with
mean 1, so the average colour stays the menu colour. The picture is 4:3 and covers every screen
shape: wider screens crop it at the top and bottom.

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
# Rivet lines in pixels: (position at the picture centre, rows, start, end along the line).
# Rows: 1 = single, 2 = double, 3 = double with a lap joint (sheet edge) between the rows.
FULL = (-200, 2300)
FRAMES = (
    (196, 1, *FULL), (560, 1, 300, 2300), (884, 1, -200, 905), (1010, 3, *FULL),
    (1420, 1, -200, 1180), (1640, 1, 905, 2300), (1846, 2, *FULL),
)
STRINGERS = (
    (120, 1, *FULL), (300, 2, *FULL), (610, 1, *FULL), (770, 1, 1010, 1846), (905, 1, *FULL),
    (1180, 3, *FULL), (1330, 1, -200, 1010), (1450, 1, *FULL),
)
# The fuselage is seen at a slight angle: slope of the frames (dx/dy) and of the stringers (dy/dx).
FRAME_SLOPE = -0.075
STRINGER_SLOPE = 0.03
ROW_GAP = 34
RIVET_PITCH = 31
RIVET_RADIUS = 5.6
RIVET_HEIGHT = 5.0
RIVET_GLINT = 2.0
# Access plates: left, top, width, height.
PLATES = ((640, 1212, 176, 96), (820, 846, 46, 38), (1900, 690, 112, 150))
PLATE_HEIGHT = 1.6
PLATE_RIVET_RADIUS = 3.0
WAVE_DEPTH = 4.0
# Damage: number of marks of each kind over the whole picture.
DENTS = 46
SCRATCHES = 420
GOUGES = 34
# Tears start at a sheet edge: u, v along the skin, length, half width, direction in degrees.
TEARS = (
    (1012, 352, 120, 15, 158), (1006, 1010, 150, 18, 28), (420, 1182, 130, 15, -62), (1560, 1184, 110, 13, 118),
    (1846, 560, 105, 13, 20), (205, 640, 90, 11, -20), (1290, 1178, 90, 12, -100),
)
WEAR = 0.55
LAP_HEIGHT = 1.8
# Light direction (x right, y down) and strength of the relief in the final picture.
LIGHT = (-0.6, -0.8)
RELIEF = 0.95
SHEEN = 0.2
GRAIN = 0.02
# Largest allowed difference per channel between two numpy versions (rounding of the last bit).
CHECK_TOLERANCE = 1

Line = tuple[int, int, int, int]
Rivet = tuple[float, float, float]


def waves(rng: np.random.Generator, x: np.ndarray, y: np.ndarray, shortest: float, longest: float) -> np.ndarray:
    """Smooth random undulation in about -1..1 with the given wave lengths."""
    total = np.zeros(x.shape)
    for _ in range(8):
        angle, length, phase = rng.uniform(0, np.pi), rng.uniform(shortest, longest), rng.uniform(0, 2 * np.pi)
        total += np.sin((x * np.cos(angle) + y * np.sin(angle)) * 2 * np.pi / length + phase)
    return total / 4


def rivet_rows(lines: tuple[Line, ...]) -> list[tuple[float, int, int]]:
    """Centre line, start and end of every rivet row."""
    rows: list[tuple[float, int, int]] = []
    for position, count, start, end in lines:
        offsets = (0.0,) if count == 1 else (-ROW_GAP / 2, ROW_GAP / 2)
        rows += [(position + offset, start, end) for offset in offsets]
    return rows


def to_skin(x: np.ndarray, y: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Picture coordinates to coordinates along the tilted frames and stringers."""
    return x - FRAME_SLOPE * (y - HEIGHT / 2), y - STRINGER_SLOPE * (x - WIDTH / 2)


def to_picture(u: float, v: float) -> tuple[float, float]:
    """Inverse of `to_skin` for one point."""
    du, dv = u - WIDTH / 2, v - HEIGHT / 2
    scale = 1 - FRAME_SLOPE * STRINGER_SLOPE
    return WIDTH / 2 + (du + FRAME_SLOPE * dv) / scale, HEIGHT / 2 + (dv + STRINGER_SLOPE * du) / scale


def rivets(rng: np.random.Generator) -> list[Rivet]:
    """Centre and radius of every rivet; rows leave out rivets that would collide at crossings."""
    placed: list[Rivet] = []
    cells: dict[tuple[int, int], list[tuple[float, float]]] = {}

    def place(px: float, py: float, radius: float) -> None:
        cell = (int(px // RIVET_PITCH), int(py // RIVET_PITCH))
        near = [q for dx in (-1, 0, 1) for dy in (-1, 0, 1) for q in cells.get((cell[0] + dx, cell[1] + dy), [])]
        if all(np.hypot(px - qx, py - qy) >= RIVET_PITCH * 0.6 for qx, qy in near):
            cells.setdefault(cell, []).append((px, py))
            placed.append((px, py, radius))

    def on_plate(u: float, v: float) -> bool:
        return any(left - 8 < u < left + w + 8 and top - 8 < v < top + h + 8 for left, top, w, h in PLATES)

    for lines, along_stringer in ((STRINGERS, True), (FRAMES, False)):
        for row, start, end in rivet_rows(lines):
            for along in range(start, end + 1, RIVET_PITCH):
                u, v = (along, row) if along_stringer else (row, along)
                if not on_plate(u, v):
                    px, py = to_picture(u, v)
                    place(px + rng.normal(0, 0.7), py + rng.normal(0, 0.7), RIVET_RADIUS)
    for left, top, w, h in PLATES:
        for u in (left + 9, left + w / 2, left + w - 9) if w > 100 else (left + 9, left + w - 9):
            for v in (top + 9, top + h - 9):
                placed.append((*to_picture(u, v), PLATE_RIVET_RADIUS))
    return placed


def add_rivets(height: np.ndarray, tone: np.ndarray, points: list[Rivet]) -> None:
    """Domes in the height field, their glint and their cast shadow."""
    size = 26
    for cx, cy, radius in points:
        x0, x1 = max(int(cx) - size, 0), min(int(cx) + size + 1, WIDTH)
        y0, y1 = max(int(cy) - size, 0), min(int(cy) + size + 1, HEIGHT)
        if x0 >= x1 or y0 >= y1:
            continue
        yy, xx = np.mgrid[y0:y1, x0:x1]
        distance = np.hypot(xx - cx, yy - cy)
        scale = radius / RIVET_RADIUS
        height[y0:y1, x0:x1] += np.sqrt(np.clip(1 - (distance / radius) ** 2, 0, 1)) * RIVET_HEIGHT * scale
        shadow = np.hypot(xx - cx + LIGHT[0] * radius * 0.9, yy - cy + LIGHT[1] * radius * 0.9)
        outside = np.clip(distance - radius + 0.5, 0, 1)
        glint = np.hypot(xx - cx - LIGHT[0] * radius * 0.42, yy - cy - LIGHT[1] * radius * 0.42)
        tone[y0:y1, x0:x1] += RIVET_GLINT * scale * np.exp(-((glint / (radius * 0.36)) ** 2))
        tone[y0:y1, x0:x1] -= 0.5 * outside * np.clip(1.25 - (shadow / radius) ** 2, 0, 1)


def window(cx: float, cy: float, reach: float) -> tuple[slice, slice, np.ndarray, np.ndarray] | None:
    """Slices and coordinates relative to (cx, cy) of a square part of the picture, or None outside."""
    x0, x1 = max(int(cx - reach), 0), min(int(cx + reach) + 1, WIDTH)
    y0, y1 = max(int(cy - reach), 0), min(int(cy + reach) + 1, HEIGHT)
    if x0 >= x1 or y0 >= y1:
        return None
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float64)
    return slice(y0, y1), slice(x0, x1), xx - cx, yy - cy


def add_dents(rng: np.random.Generator, height: np.ndarray) -> None:
    """Buckled sheet: hard, slightly bent creases with one steep and one shallow side."""
    for _ in range(DENTS):
        cx, cy, half = rng.uniform(0, WIDTH), rng.uniform(0, HEIGHT), rng.uniform(40, 150)
        depth, angle, bow = rng.uniform(3, 8), rng.uniform(0, np.pi), rng.uniform(-0.25, 0.25)
        steep, shallow = rng.uniform(6, 14), rng.uniform(24, 60)
        area = window(cx, cy, half * 1.1 + shallow * 2)
        if area is None:
            continue
        rows, cols, dx, dy = area
        along = (dx * np.cos(angle) + dy * np.sin(angle)) / half
        across = dy * np.cos(angle) - dx * np.sin(angle) - bow * half * along**2
        across += 2.5 * np.sin(along * 7 + cx)
        fold = np.where(across > 0, np.exp(-across / steep), np.exp(across / shallow))
        height[rows, cols] -= depth * fold * np.clip(1 - along**2, 0, 1) ** 1.5


def add_stroke(
    height: np.ndarray, tone: np.ndarray, start: tuple[float, float], end: tuple[float, float], width: float, power: float
) -> None:
    """One straight scratch: a bright line of bare metal, a dark groove beside it, thin ends."""
    centre = ((start[0] + end[0]) / 2, (start[1] + end[1]) / 2)
    half = np.hypot(end[0] - start[0], end[1] - start[1]) / 2
    area = window(*centre, half + 4 * width + 2)
    if area is None or half == 0:
        return
    rows, cols, dx, dy = area
    tx, ty = (end[0] - start[0]) / (2 * half), (end[1] - start[1]) / (2 * half)
    along, across = dx * tx + dy * ty, dy * tx - dx * ty
    fade = np.sqrt(np.clip(1.02 - (along / half) ** 2, 0, 1))
    tone[rows, cols] += power * fade * np.exp(-((across / width) ** 2))
    tone[rows, cols] -= 0.5 * power * fade * np.exp(-(((across - 1.9 * width) / width) ** 2))
    height[rows, cols] -= 0.25 * power * fade * np.exp(-((across / width) ** 2))


def add_scratches(rng: np.random.Generator, height: np.ndarray, tone: np.ndarray) -> None:
    """Fine scratches along the airflow and jerky gouges made of several strokes."""
    for _ in range(SCRATCHES):
        x, y = rng.uniform(0, WIDTH), rng.uniform(0, HEIGHT)
        angle, length = rng.normal(0.05, 0.35), 18 * np.exp(rng.uniform(0, 2.3))
        end = (x + length * np.cos(angle), y + length * np.sin(angle))
        add_stroke(height, tone, (x, y), end, rng.uniform(0.6, 1.0), rng.uniform(0.2, 0.8))
    for _ in range(GOUGES):
        x, y, angle = rng.uniform(0, WIDTH), rng.uniform(0, HEIGHT), rng.normal(0.1, 0.6)
        width, power = rng.uniform(0.8, 1.5), rng.uniform(0.8, 1.6)
        for _ in range(int(rng.integers(2, 6))):
            angle += rng.normal(0, 0.4)
            length = rng.uniform(10, 45)
            end = (x + length * np.cos(angle), y + length * np.sin(angle))
            add_stroke(height, tone, (x, y), end, width, power)
            x, y = end[0] - 5 * np.cos(angle), end[1] - 5 * np.sin(angle)


def add_tears(rng: np.random.Generator, height: np.ndarray, tone: np.ndarray) -> None:
    """Ripped sheet: a jagged dark opening whose bent rim shows bare metal."""
    for u, v, length, half_width, degrees in TEARS:
        cx, cy = to_picture(u, v)
        area = window(cx, cy, length * 1.3)
        if area is None:
            continue
        rows, cols, dx, dy = area
        angle = np.radians(degrees)
        along = (dx * np.cos(angle) + dy * np.sin(angle)) / length
        across = dy * np.cos(angle) - dx * np.sin(angle)
        # Jagged outline: independent saw teeth on both lips, narrowing to a point.
        knots = np.linspace(0, 1, 15)
        lips = [np.interp(along, knots, half_width * (1 - knots) ** 0.8 * rng.uniform(0.35, 1.2, 15)) for _ in range(2)]
        bend = np.interp(along, knots, rng.normal(0, half_width * 0.35, 15) * np.sqrt(knots))
        side = across - bend
        gap = np.where(side > 0, side - lips[0], -side - lips[1])
        gap = np.where((along < 0) | (along > 1), np.maximum(gap, 0) + 60 * np.maximum(-along, along - 1), gap)
        rim = np.exp(-np.maximum(gap, 0) / 7)
        height[rows, cols] += np.where(gap > 0, 6.0 * rim, 0.0)
        tone[rows, cols] += np.where(gap > 0, 1.5 * np.exp(-((gap - 1.2) / 1.5) ** 2), 0.0)
        tone[rows, cols] -= np.where(gap <= 0, 3.0, 0.0)


def wear(rng: np.random.Generator, x: np.ndarray, y: np.ndarray, edges: np.ndarray) -> np.ndarray:
    """Chipped paint: speckles of bare metal, denser close to the rivet rows and sheet edges."""
    fine = rng.normal(0, 1, (HEIGHT, WIDTH))
    for axis in (0, 1):
        fine = (fine + np.roll(fine, 1, axis) + np.roll(fine, 2, axis)) / np.sqrt(3)
    patches = waves(rng, x, y, 60, 260) + 0.6 * waves(rng, x, y, 14, 50)
    return np.clip(fine + 1.3 * patches + 1.4 * np.exp(-edges / 14) - 3.6, 0, 1)


def render() -> Image.Image:
    rng = np.random.default_rng(SEED)
    y, x = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float64)
    u, v = to_skin(x, y)
    height = WAVE_DEPTH * waves(rng, x, y, 240, 700)
    tone = 1.0 + SHEEN * waves(rng, x * 1.4, y * 0.8, 700, 1700)
    # Neighbouring sheets reflect a little differently; a lap joint has an edge and a thin shadow.
    for axis, lines in ((u, FRAMES), (v, STRINGERS)):
        for position, count, _start, _end in lines:
            if count == 3:
                height += LAP_HEIGHT / (1 + np.exp(np.clip((axis - position) * 1.6, -60, 60)))
                tone += np.where(axis < position, 0.05, -0.05)
                tone -= 0.3 * np.exp(-(((axis - position - 2.5) / 1.8) ** 2))
    edges = np.full(x.shape, np.inf)
    for across, along, lines in ((u, v, FRAMES), (v, u, STRINGERS)):
        for row, start, end in rivet_rows(lines):
            beyond = np.maximum(np.maximum(start - along, along - end), 0)
            edges = np.minimum(edges, np.hypot(across - row, beyond))
    tone += WEAR * wear(rng, x, y, edges)
    add_dents(rng, height)
    add_scratches(rng, height, tone)
    for left, top, w, h in PLATES:
        inside = np.minimum(np.minimum(u - left, left + w - u), np.minimum(v - top, top + h - v))
        height += PLATE_HEIGHT / (1 + np.exp(np.clip(-inside * 1.8, -60, 60)))
        tone += np.where(inside > 0, 0.06, 0.0)
        tone -= 0.3 * np.exp(-(((inside + 2) / 1.6) ** 2))
    add_rivets(height, tone, rivets(rng))
    add_tears(rng, height, tone)
    slope_y, slope_x = np.gradient(height)
    lit = -(slope_x * LIGHT[0] + slope_y * LIGHT[1])
    lit = np.where(lit > 0, 1.5, 0.75) * np.tanh(lit * 1.3) * RELIEF
    # Rolling grain of the sheet: short horizontal streaks.
    streaks = np.cumsum(rng.normal(0, 1, (HEIGHT, WIDTH + 40)), axis=1)
    grain = (streaks[:, 40:] - streaks[:, :-40]) / np.sqrt(40)
    shade = np.clip(tone + lit + GRAIN * grain, 0.12, 4.0)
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
