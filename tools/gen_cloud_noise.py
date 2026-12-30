#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Draw the seamless noise of the volumetric clouds (M8-99, docs/19-clouds-and-light.md). No third-party files.

  assets/env/sky/env_neu_cloud_shape.png    96 slices of 96 x 96, 12 per row, imported as a 3D texture:
                                            R = billows (rounded cells broken by gradient noise), G = fine curls
  assets/env/sky/env_neu_cloud_weather.png  the sky from above, repeats after `CloudSkyDef.weather_width`:
                                            R = where clouds stand, as a rank: the share of the sky with R > 1 - c is c
                                            G = how high they grow, B = the thin upper layer (a rank too), A = its streaks

Usage: python3 tools/gen_cloud_noise.py [--check]   (numpy, Pillow)
"""

from __future__ import annotations

import argparse
import itertools
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_ground_detail import layered  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets/env/sky"
SIDE = 96
PER_ROW = 12
WEATHER = 512
# Another processor may round a few pixels differently: this share of the values may differ by more than this step.
TOLERANCE = 3
ROUNDED = 0.005


def grid() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    line = (np.arange(SIDE, dtype=np.float32) + 0.5) / SIDE
    z, y, x = np.meshgrid(line, line, line, indexing="ij")
    return x, y, z


def cells(count: int, seed: int, at: tuple[np.ndarray, np.ndarray, np.ndarray]) -> np.ndarray:
    """1 at scattered points, falling to 0 between them; repeats after the tile."""
    rng = np.random.default_rng(seed)
    points = rng.random((3, count, count, count)).astype(np.float32)
    u, v, w = (axis * count for axis in at)
    i, j, k = (np.floor(axis).astype(int) for axis in (u, v, w))
    nearest = np.full_like(u, 9.0)
    for di, dj, dk in itertools.product((-1, 0, 1), repeat=3):
        a, b, c = (i + di) % count, (j + dj) % count, (k + dk) % count
        px, py, pz = (points[axis][c, b, a] for axis in range(3))
        nearest = np.minimum(nearest, (i + di + px - u) ** 2 + (j + dj + py - v) ** 2 + (k + dk + pz - w) ** 2)
    return 1.0 - np.clip(np.sqrt(nearest), 0.0, 1.0)


def gradient(count: int, seed: int, at: tuple[np.ndarray, np.ndarray, np.ndarray]) -> np.ndarray:
    rng = np.random.default_rng(seed)
    way = rng.normal(size=(3, count, count, count)).astype(np.float32)
    way /= np.sqrt((way**2).sum(axis=0))
    u, v, w = (axis * count for axis in at)
    i, j, k = (np.floor(axis).astype(int) for axis in (u, v, w))
    s, t, r = u - i, v - j, w - k
    fs, ft, fr = (f * f * f * (f * (f * 6 - 15) + 10) for f in (s, t, r))
    total = np.zeros_like(u)
    for di, dj, dk in itertools.product((0, 1), repeat=3):
        a, b, c = (i + di) % count, (j + dj) % count, (k + dk) % count
        dot = way[0][c, b, a] * (s - di) + way[1][c, b, a] * (t - dj) + way[2][c, b, a] * (r - dk)
        total += dot * (fs if di else 1 - fs) * (ft if dj else 1 - ft) * (fr if dk else 1 - fr)
    return total


def rank(field: np.ndarray) -> np.ndarray:
    """Every value once, evenly from 0 to 1: a threshold then cuts off an exact share of the area."""
    order = np.empty(field.size)
    order[np.argsort(field, axis=None, kind="stable")] = np.linspace(0.0, 1.0, field.size)
    return order.reshape(field.shape)


def spread(field: np.ndarray, low: float = 0.5, high: float = 99.5) -> np.ndarray:
    a, b = np.percentile(field, (low, high))
    return np.clip((field - a) / (b - a), 0.0, 1.0)


def shape() -> np.ndarray:
    at = grid()
    soft = sum(gradient(4 << octave, 10 + octave, at) * 0.5**octave for octave in range(3))
    round_ = 0.62 * cells(4, 20, at) + 0.26 * cells(8, 21, at) + 0.12 * cells(16, 22, at)
    billows = spread(spread(round_) + 0.55 * soft)
    curls = spread(0.6 * cells(6, 30, at) + 0.27 * cells(12, 31, at) + 0.13 * cells(24, 32, at))
    volume = np.stack([billows, curls, np.zeros_like(curls)], axis=-1)
    rows = SIDE // PER_ROW
    sheet = volume.reshape(rows, PER_ROW, SIDE, SIDE, 3).transpose(0, 2, 1, 3, 4)
    return sheet.reshape(rows * SIDE, PER_ROW * SIDE, 3)


def weather() -> np.ndarray:
    y, x = np.meshgrid((np.arange(WEATHER) + 0.5) / WEATHER, (np.arange(WEATHER) + 0.5) / WEATHER, indexing="ij")
    wx, wy = x + 0.02 * layered(5, 3, 11, x, y), y + 0.02 * layered(5, 3, 21, x, y)
    stand = rank(layered(9, 2, 31, wx, wy, 0.6) + 0.7 * layered(19, 4, 41, wx, wy, 0.55))
    grow = spread(layered(8, 3, 51, wx, wy, 0.5) + 0.35 * (stand - 0.5))
    # The upper layer: a field of small ripples in larger patches, drawn out along the wind.
    patches = layered(3, 3, 61, x, wy, 0.6)
    ripples = layered(26, 3, 71, x + 0.012 * layered(9, 3, 81, x, y), y + 0.02 * layered(6, 3, 91, x, y), 0.6)
    upper = rank(patches + 0.42 * ripples)
    streaks = spread(layered(7, 5, 101, wx + 0.05 * layered(3, 2, 111, x, y), wy, 0.7, True))
    return np.stack([stand, grow, upper, streaks], axis=-1)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare with the files, exit code 1 when they differ")
    args = parser.parse_args()
    stale = []
    FOLDER.mkdir(parents=True, exist_ok=True)
    for name, field, mode in (("shape", shape(), "RGB"), ("weather", weather(), "RGBA")):
        path = FOLDER / f"env_neu_cloud_{name}.png"
        pixels = (field * 255 + 0.5).astype(np.uint8)
        if not args.check:
            Image.fromarray(pixels, mode).save(path, optimize=True)
            continue
        old = np.asarray(Image.open(path), dtype=int) if path.exists() else np.zeros(1)
        if old.shape != pixels.shape or (np.abs(old - pixels.astype(int)) > TOLERANCE).mean() > ROUNDED:
            stale.append(path.name)
    print(f"cloud noise: stale {stale}, run tools/gen_cloud_noise.py" if stale else "cloud noise: up to date")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
