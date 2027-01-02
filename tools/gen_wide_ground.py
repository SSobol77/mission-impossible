#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Seamless ground pictures for the generated land of the slim version (M8-96).

The land around a map (docs/18) has to look like the map itself, so its colour comes from the same picture: patches
without roads, rivers and buildings are cut from the ground picture of each terrain and joined along the seams where
they differ least (image quilting, Efros and Freeman 2001), wrapped at the edges, so the result tiles.

    python3 tools/gen_wide_ground.py             write assets/env/wide/env_neu_wide_ground_<biome>.webp
    python3 tools/gen_wide_ground.py --only X    one biome
    python3 tools/gen_wide_ground.py --check     compare the recorded digests of the sources, exit code 1 when stale

Needs numpy and Pillow; --check needs neither.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets/env/wide"
RECORD = ROOT / "tools/wide_ground_sources.json"
SIDE = 2048
PATCH = 640  # PATCH - OVERLAP divides SIDE
OVERLAP = 128
CANDIDATES = 90
QUALITY = 84
LANE_HALF_M = 8.0
SLIM = "assets/env/slim/env_neu_slim_ground_{}.webp"

# Biome -> source picture, metres per pixel there, brightness and saturation of its shader, and the usable parts as
# shares of the picture (left, top, right, bottom).
SOURCES: dict[str, dict[str, Any]] = {
    "border_skies": {
        "picture": SLIM.format("testmap"), "scale": 1.5625, "tone": (1.0, 1.0), "lanes": True,
        "parts": [(0.035, 0.035, 0.325, 0.385), (0.035, 0.42, 0.335, 0.965), (0.68, 0.035, 0.965, 0.465),
                  (0.70, 0.50, 0.965, 0.965)],
    },
    "iron_valley": {
        "picture": SLIM.format("iron_valley"), "scale": 1.5625, "tone": (1.0, 1.0),
        "parts": [(0.10, 0.18, 0.365, 0.60), (0.40, 0.32, 0.90, 0.59), (0.09, 0.66, 0.57, 0.86),
                  (0.63, 0.66, 0.91, 0.86)],
    },
    "ash_coast": {
        "picture": SLIM.format("ash_coast"), "scale": 1.5625, "tone": (1.0, 1.0),
        "parts": [(0.455, 0.035, 0.965, 0.475), (0.465, 0.53, 0.965, 0.965)],
    },
    "red_citadel": {
        "picture": SLIM.format("red_citadel"), "scale": 1.5625, "tone": (1.0, 1.0),
        "parts": [(0.09, 0.145, 0.465, 0.46), (0.49, 0.145, 0.91, 0.43), (0.09, 0.50, 0.49, 0.86),
                  (0.55, 0.50, 0.91, 0.86)],
    },
    "green_plateau": {
        "picture": "assets/env/green_plateau/terrain/{}", "scale": 1.465, "tone": None,
        "parts": [(0.01, 0.01, 0.99, 0.99)],
    },
    "death_valley": {
        "picture": "assets/env/death_valley/terrain/{}", "scale": 1.465, "tone": None,
        "parts": [(0.01, 0.01, 0.99, 0.99)],
    },
}


def source_path(biome: str) -> Path:
    name = SOURCES[biome]["picture"]
    if "{}" in name:
        folder = ROOT / name.format("")
        found = sorted(p for p in folder.iterdir() if p.suffix in (".jpg", ".webp", ".png"))
        if len(found) != 1:
            raise SystemExit(f"{folder}: expected one picture, found {[p.name for p in found]}")
        return found[0]
    return ROOT / name


def tone(biome: str) -> tuple[float, float]:
    """Brightness and saturation that the ground shader of the map applies to its picture."""
    fixed = SOURCES[biome]["tone"]
    if fixed is not None:
        return fixed
    values = {"brightness": 1.0, "saturation": 1.0}
    text = (ROOT / f"assets/env/{biome}/terrain/env_neu_{biome}_ground.tres").read_text(encoding="utf-8")
    for line in text.splitlines():
        for key in values:
            if line.startswith(f"shader_parameter/{key}"):
                values[key] = float(line.split("=")[1])
    return values["brightness"], values["saturation"]


def without_lanes(picture: np.ndarray, scale: float) -> np.ndarray:
    """The country lanes of the field pattern would end wherever two patches meet, so the fields beside them close over
    them. The lines are those of `farmland` in assets/palette/pal_neu_surface.gdshader."""
    import numpy as np

    def seed2(x: np.ndarray, y: np.ndarray) -> np.ndarray:
        q = np.stack([x * 0.1031, y * 0.1030, x * 0.0973]) % 1.0
        q = q + (q * (q[[1, 2, 0]] + 33.33)).sum(axis=0)
        return ((q[0] + q[1]) * q[2]) % 1.0

    def grain2(x: np.ndarray, y: np.ndarray) -> np.ndarray:
        i, j = np.floor(x), np.floor(y)
        u, v = x - i, y - j
        u, v = u * u * (3.0 - 2.0 * u), v * v * (3.0 - 2.0 * v)
        low = seed2(i, j) * (1.0 - u) + seed2(i + 1.0, j) * u
        return low * (1.0 - v) + (seed2(i, j + 1.0) * (1.0 - u) + seed2(i + 1.0, j + 1.0) * u) * v

    height, width = picture.shape[:2]
    out = picture.copy()
    for top in range(0, height, 512):  # in strips, for the memory
        rows, columns = np.mgrid[top:min(top + 512, height), 0:width]
        x = (columns + 0.5 - width / 2) * scale
        z = (rows + 0.5 - height / 2) * scale
        # mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * xz, second row, and the wander of the fields.
        across = 0.34 * x + 0.94 * z + 42.0 * grain2(x * 0.005, z * 0.005)
        lane = ((across + 70.0) / 515.0) % 1.0 - 0.5
        lane *= 515.0
        hit = np.abs(lane) < LANE_HALF_M
        side = np.where(lane[hit] >= 0.0, 1.0, -1.0) * (2.0 * LANE_HALF_M - np.abs(lane[hit])) - lane[hit]
        from_x = np.clip(np.rint(columns[hit] + 0.34 * side / scale), 0, width - 1).astype(int)
        from_z = np.clip(np.rint(rows[hit] + 0.94 * side / scale), 0, height - 1).astype(int)
        out[rows[hit], columns[hit]] = picture[from_z, from_x]
    return out


def digest(biome: str) -> str:
    sha = hashlib.sha256(source_path(biome).read_bytes())
    sha.update(repr((SOURCES[biome]["parts"], tone(biome), SIDE, PATCH, OVERLAP, CANDIDATES, LANE_HALF_M)).encode())
    return sha.hexdigest()


def cheapest_seam(cost: np.ndarray) -> np.ndarray:
    """Column of the cheapest way from the first to the last row."""
    import numpy as np

    total = cost.copy()
    for y in range(1, len(total)):
        left = np.roll(total[y - 1], 1)
        left[0] = np.inf
        right = np.roll(total[y - 1], -1)
        right[-1] = np.inf
        total[y] += np.minimum(np.minimum(left, total[y - 1]), right)
    seam = np.zeros(len(total), dtype=int)
    seam[-1] = int(np.argmin(total[-1]))
    for y in range(len(total) - 2, -1, -1):
        low = max(seam[y + 1] - 1, 0)
        seam[y] = low + int(np.argmin(total[y, low:seam[y + 1] + 2]))
    return seam


def seam_mask(cost: np.ndarray, soft: int = 5) -> np.ndarray:
    """0 before the seam, 1 behind it, with a soft step of a few pixels."""
    import numpy as np

    columns = np.arange(cost.shape[1])[None, :]
    return np.clip((columns - cheapest_seam(cost)[:, None]) / soft + 0.5, 0.0, 1.0)


def quilt(picture: np.ndarray, parts: list[tuple[int, int, int, int]], seed: int) -> np.ndarray:
    import numpy as np

    rng = np.random.default_rng(seed)
    step = PATCH - OVERLAP
    count = SIDE // step
    assert count * step == SIDE
    out = np.zeros((SIDE, SIDE, 3), dtype=np.float32)
    done = np.zeros((SIDE, SIDE), dtype=bool)
    areas = np.array([(r - l - PATCH) * (b - t - PATCH) for l, t, r, b in parts], dtype=float)
    assert (areas > 0).all(), "a part is smaller than a patch"
    for row in range(count):
        for column in range(count):
            ys = (np.arange(PATCH) + row * step) % SIDE
            xs = (np.arange(PATCH) + column * step) % SIDE
            there = out[np.ix_(ys, xs)]
            known = done[np.ix_(ys, xs)]
            best, best_cost = None, np.inf
            for _ in range(CANDIDATES if known.any() else 1):
                l, t, r, b = parts[rng.choice(len(parts), p=areas / areas.sum())]
                x, y = rng.integers(l, r - PATCH), rng.integers(t, b - PATCH)
                patch = picture[y:y + PATCH, x:x + PATCH]
                difference = ((patch[::4, ::4] - there[::4, ::4]) ** 2).sum(axis=2)
                cost = float(difference[known[::4, ::4]].mean()) if known.any() else 0.0
                if cost < best_cost:
                    best, best_cost = patch, cost
            error = ((best - there) ** 2).sum(axis=2)
            mask = np.ones((PATCH, PATCH), dtype=np.float32)
            inner = slice(OVERLAP, PATCH - OVERLAP)
            if known[inner, :OVERLAP].any():
                mask[:, :OVERLAP] = np.minimum(mask[:, :OVERLAP], seam_mask(error[:, :OVERLAP]))
            if known[inner, -OVERLAP:].any():
                mask[:, -OVERLAP:] = np.minimum(mask[:, -OVERLAP:], seam_mask(error[:, -OVERLAP:][:, ::-1])[:, ::-1])
            if known[:OVERLAP, inner].any():
                mask[:OVERLAP] = np.minimum(mask[:OVERLAP], seam_mask(error[:OVERLAP].T).T)
            if known[-OVERLAP:, inner].any():
                mask[-OVERLAP:] = np.minimum(mask[-OVERLAP:], seam_mask(error[-OVERLAP:][::-1].T).T[::-1])
            mask = np.where(known, mask, 1.0)[..., None]
            out[np.ix_(ys, xs)] = there * (1.0 - mask) + best * mask
            done[np.ix_(ys, xs)] = True
    return out


def make(biome: str) -> None:
    import numpy as np
    from PIL import Image

    Image.MAX_IMAGE_PIXELS = None
    image = Image.open(source_path(biome)).convert("RGB")
    picture = np.asarray(image, dtype=np.float32) / 255.0
    brightness, saturation = tone(biome)
    linear = np.where(picture <= 0.04045, picture / 12.92, ((picture + 0.055) / 1.055) ** 2.4) * brightness
    grey = (linear * np.array([0.299, 0.587, 0.114])).sum(axis=2, keepdims=True)
    linear = np.clip(grey + (linear - grey) * saturation, 0.0, 1.0)
    picture = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055).astype(np.float32)
    height, width = picture.shape[:2]
    parts = [(int(l * width), int(t * height), int(r * width), int(b * height))
             for l, t, r, b in SOURCES[biome]["parts"]]
    if SOURCES[biome].get("lanes"):
        picture = without_lanes(picture, SOURCES[biome]["scale"])
    out = quilt(picture, parts, seed=96)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"env_neu_wide_ground_{biome}.webp"
    Image.fromarray((np.clip(out, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(path, quality=QUALITY, method=6)
    print(f"{path.relative_to(ROOT)}: {path.stat().st_size // 1024} KB")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", choices=sorted(SOURCES))
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    record: dict[str, str] = json.loads(RECORD.read_text(encoding="utf-8")) if RECORD.exists() else {}
    if args.check:
        stale = [b for b in SOURCES
                 if record.get(b) != digest(b) or not (OUT_DIR / f"env_neu_wide_ground_{b}.webp").exists()]
        for biome in stale:
            print(f"stale: wide ground of {biome} (run tools/gen_wide_ground.py)", file=sys.stderr)
        return 1 if stale else 0
    for biome in [args.only] if args.only else list(SOURCES):
        make(biome)
        record[biome] = digest(biome)
    RECORD.write_text(json.dumps(record, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
