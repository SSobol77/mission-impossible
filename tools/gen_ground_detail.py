#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Draw the seamless structure of grass, soil and rock that all ground shaders share (M8-76). No third-party files.

  assets/env/shared/terrain/env_neu_ground_detail.png  R grass, G soil and gravel, B rock, A broad patches; 0.5 = mean
  assets/env/shared/terrain/env_neu_ground_relief.png  slope of the surface: RG grass and soil, BA rock

Usage: python3 tools/gen_ground_detail.py [--check]   (numpy, Pillow)
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets/env/shared/terrain"
SIZE = 1024
# Another processor may round a few pixels differently: this share of the values may differ by more than this step.
TOLERANCE = 3
ROUNDED = 0.005


def lattice(cells: int, seed: int, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Gradient noise that repeats after the tile; x and y in 0..1."""
    rng = np.random.default_rng(seed)
    angle = rng.uniform(0.0, 2.0 * np.pi, (cells, cells))
    gx, gy = np.cos(angle), np.sin(angle)
    u, v = x * cells, y * cells
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    s, t = u - i, v - j
    fade_s, fade_t = s * s * s * (s * (s * 6 - 15) + 10), t * t * t * (t * (t * 6 - 15) + 10)

    def corner(di: int, dj: int) -> np.ndarray:
        a, b = (i + di) % cells, (j + dj) % cells
        return gx[b, a] * (s - di) + gy[b, a] * (t - dj)

    low = corner(0, 0) * (1 - fade_s) + corner(1, 0) * fade_s
    high = corner(0, 1) * (1 - fade_s) + corner(1, 1) * fade_s
    return (low * (1 - fade_t) + high * fade_t) * 1.5


def layered(cells: int, octaves: int, seed: int, x: np.ndarray, y: np.ndarray, gain: float = 0.5, ridged: bool = False) -> np.ndarray:
    total, weight = np.zeros_like(x), 1.0
    for octave in range(octaves):
        noise = lattice(cells << octave, seed + octave, x, y)
        total += weight * ((1.0 - 2.0 * np.abs(noise)) if ridged else noise)
        weight *= gain
    return total


def stones(cells: int, seed: int, x: np.ndarray, y: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Distance to the nearest and second nearest of scattered points, in cells, and a random number of the nearest."""
    rng = np.random.default_rng(seed)
    px, py, tone = rng.random((3, cells, cells))
    u, v = x * cells, y * cells
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    first, second, own = np.full_like(x, 9.0), np.full_like(x, 9.0), np.zeros_like(x)
    for dj in range(-1, 2):
        for di in range(-1, 2):
            a, b = (i + di) % cells, (j + dj) % cells
            apart = np.hypot(i + di + px[b, a] - u, j + dj + py[b, a] - v)
            nearer = apart < first
            second = np.where(nearer, first, np.minimum(second, apart))
            own = np.where(nearer, tone[b, a], own)
            first = np.where(nearer, apart, first)
    return first, second, own


def level(field: np.ndarray, spread: float) -> np.ndarray:
    """Mean 0.5 and the given standard deviation."""
    return np.clip(0.5 + (field - field.mean()) / field.std() * spread, 0.0, 1.0)


def slope(height: np.ndarray, strength: float) -> tuple[np.ndarray, np.ndarray]:
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    return np.clip(0.5 - dx, 0.0, 1.0), np.clip(0.5 - dy, 0.0, 1.0)


def build() -> tuple[Image.Image, Image.Image]:
    y, x = np.meshgrid((np.arange(SIZE) + 0.5) / SIZE, (np.arange(SIZE) + 0.5) / SIZE, indexing="ij")
    wx, wy = x + 0.02 * layered(6, 3, 11, x, y), y + 0.02 * layered(6, 3, 21, x, y)
    # Grass: tussocks with dark gaps, broken by short blades.
    first, second, tone = stones(84, 31, wx, wy)
    fine, _, fine_tone = stones(230, 32, wx, wy)
    tussock = (1.0 - first) * 0.7 + tone * 0.12 + (1.0 - fine) * 0.6 + fine_tone * 0.22
    grass = level(tussock, 0.6) + 0.8 * layered(9, 6, 41, x, y, 0.82)
    # Soil: clods and gravel on uneven ground.
    clod, _, clod_tone = stones(120, 51, wx, wy)
    pebble = np.where(clod_tone > 0.72, np.clip(1.0 - clod / 0.42, 0.0, 1.0) ** 0.6, 0.0)
    soil = layered(9, 6, 61, x, y, 0.84) + 0.55 * pebble
    # Rock: weathered ridges and gullies, broken by a few cracks.
    far_x, far_y = x + 0.05 * layered(4, 5, 81, x, y), y + 0.05 * layered(4, 5, 91, x, y)
    a, b, slab_tone = stones(11, 71, far_x + 0.012 * layered(16, 4, 82, x, y), far_y + 0.012 * layered(16, 4, 92, x, y))
    crack = np.clip((b - a) / 0.05, 0.0, 1.0)
    ridges = layered(5, 7, 101, far_x, far_y, 0.72, True)
    rock = ridges + 0.16 * slab_tone + 0.3 * crack + 0.5 * layered(20, 5, 121, wx, wy, 0.75)
    broad = level(layered(3, 6, 111, x, y, 0.55), 0.17)
    grass, soil, rock = level(grass, 0.17), level(soil, 0.17), level(rock, 0.17)
    detail = np.stack([grass, soil, rock, broad], axis=-1)
    relief = np.stack([*slope(0.5 * (grass + soil), 1.5), *slope(rock, 2.0)], axis=-1)
    return tuple(Image.fromarray((part * 255 + 0.5).astype(np.uint8), "RGBA") for part in (detail, relief))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare with the files, exit code 1 when they differ")
    args = parser.parse_args()
    stale = []
    for name, image in zip(("detail", "relief"), build()):
        path = FOLDER / f"env_neu_ground_{name}.png"
        if not args.check:
            image.save(path)
            continue
        old = np.asarray(Image.open(path), dtype=int) if path.exists() else np.zeros(1)
        if old.shape != (SIZE, SIZE, 4) or (np.abs(old - np.asarray(image, dtype=int)) > TOLERANCE).mean() > ROUNDED:
            stale.append(path.name)
    print(f"ground detail: stale {stale}, run tools/gen_ground_detail.py" if stale else "ground detail: up to date")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
