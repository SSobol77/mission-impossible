#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Grow the trees of the maps and draw them into the atlas of M8-77.

Every tree is grown here from branches and some ten thousand leaves, then drawn from the side, from half above and from
above. The game shows each tree as one card that turns to the camera and picks the drawing that fits
(assets/env/trees/env_neu_tree.gdshader), so a tree costs two triangles and still looks round. No third-party files.

  env_neu_trees_albedo.png  colour with the shade inside the crown, alpha = leaf or gap
  env_neu_trees_normal.png  R, G = direction of the surface to the right and up, B = how much light shines through

Cells of CELL pixels, eight in a row: rows 0-2 = trees 0-7 from 6, 38 and 74 degrees; row 3 = the low plants 8-11, two
drawings each (12 and 55 degrees). src/mission/tree_look.gd names the kinds in the same order.

Usage: python3 tools/gen_trees.py [--check] [--only oak_a,spruce_a --sheet /tmp/x.png]   (numpy, Pillow)
"""

from __future__ import annotations

import argparse
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets/env/trees"
ALBEDO = FOLDER / "env_neu_trees_albedo.png"
NORMAL = FOLDER / "env_neu_trees_normal.png"
CELL = 512
COLUMNS = 8
TREES = ["oak_a", "oak_b", "birch", "poplar", "spruce_a", "spruce_b", "pine", "dead"]
PLANTS = ["bush_a", "bush_b", "scrub", "sapling"]
TREE_VIEWS = [6.0, 38.0, 74.0]
PLANT_VIEWS = [12.0, 55.0]
# A cell shows this many tree heights around this height, so a wide crown and its foot fit at every angle.
TREE_FRAME = (1.12, 0.5)
PLANT_FRAME = (1.32, 0.4)
OVERSAMPLE = 2
# Another processor may round a few pixels differently: this share of the values may differ by more than this step.
TOLERANCE = 3
ROUNDED = 0.005


@dataclass
class Growth:
    """Points of a tree of height 1 that stands at the origin."""

    at: list[np.ndarray] = field(default_factory=list)
    normal: list[np.ndarray] = field(default_factory=list)
    colour: list[np.ndarray] = field(default_factory=list)
    radius: list[np.ndarray] = field(default_factory=list)
    leaf: list[np.ndarray] = field(default_factory=list)

    def add(self, at: np.ndarray, normal: np.ndarray, colour: np.ndarray, radius: np.ndarray | float, leaf: float) -> None:
        count = len(at)
        self.at.append(at)
        self.normal.append(normal)
        self.colour.append(np.broadcast_to(colour, (count, 3)).astype(float))
        self.radius.append(np.broadcast_to(np.asarray(radius, dtype=float), (count,)))
        self.leaf.append(np.full(count, leaf))

    def joined(self) -> tuple[np.ndarray, ...]:
        return tuple(np.concatenate(part) for part in (self.at, self.normal, self.colour, self.radius, self.leaf))


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def srgb(*rgb: int) -> np.ndarray:
    return np.array(rgb, dtype=float) / 255.0


def limb(tree: Growth, rng: np.random.Generator, a: np.ndarray, b: np.ndarray, ra: float, rb: float,
         colour: np.ndarray, bow: float = 0.06) -> np.ndarray:
    """A branch from a to b that bends a little; returns its points."""
    length = float(np.linalg.norm(b - a))
    steps = max(4, int(length * 420))
    t = np.linspace(0.0, 1.0, steps)[:, None]
    sag = rng.normal(0.0, bow * length, 3) * np.array([1.0, 0.5, 1.0])
    line = a + (b - a) * t + sag * np.sin(t * np.pi)
    around = 7
    radius = (ra + (rb - ra) * t[:, 0]).repeat(around)
    angle = rng.uniform(0.0, 2.0 * np.pi, steps * around)
    axis = unit((b - a)[None])[0]
    side = unit(np.cross(axis, [0.31, 0.17, 0.93])[None])[0]
    other = np.cross(axis, side)
    normal = np.cos(angle)[:, None] * side + np.sin(angle)[:, None] * other
    shade = rng.uniform(0.72, 1.12, steps * around)[:, None]
    tree.add(line.repeat(around, axis=0) + normal * radius[:, None], normal, colour * shade, np.maximum(radius * 0.55, 0.0016), 0.0)
    return line


def tuft(tree: Growth, rng: np.random.Generator, centre: np.ndarray, size: np.ndarray, count: int, colour: np.ndarray,
         middle: np.ndarray, leaf: float, droop: float = 0.0, fill: float = 0.62) -> None:
    """A cluster of leaves: dense near its skin, ragged outside; lit like a ball that belongs to the whole crown."""
    out = unit(rng.normal(size=(count, 3)))
    reach = np.clip(rng.normal(0.86, 0.17, count), 0.1, 1.28)
    inner = rng.random(count) > fill
    reach[inner] *= rng.random(int(inner.sum())) ** 0.5
    at = centre + out * reach[:, None] * size
    at[:, 1] -= droop * rng.random(count) ** 2
    crown = unit(at - middle)
    normal = unit(out * 0.62 + crown * 0.5 + rng.normal(0.0, 0.33, (count, 3)) + np.array([0.0, 0.18, 0.0]))
    tone = rng.uniform(0.78, 1.2) * rng.uniform(0.78, 1.22, count)[:, None]
    warm = rng.normal(0.0, 0.05, count)[:, None] * np.array([1.0, 0.35, -0.6])
    tree.add(at, normal, np.clip(colour * tone + warm * 0.4, 0.0, 1.0), rng.uniform(0.7, 1.25, count) * leaf, 1.0)


def broadleaf(rng: np.random.Generator, colour: np.ndarray, bark: np.ndarray, base: float, width: float, clusters: int,
              cluster: float, leaves: int, leaf: float = 0.0062, droop: float = 0.0, trunk: float = 0.028,
              fill: float = 0.62, taper: float = 0.0) -> Growth:
    tree = Growth()
    height = 0.98 - base
    middle = np.array([0.0, base + height * 0.42, 0.0])
    top = np.array([rng.normal(0, 0.02), base + height * 0.72, rng.normal(0, 0.02)])
    limb(tree, rng, np.zeros(3), top, trunk, trunk * 0.3, bark, 0.02)
    # Clusters spread evenly over an egg-shaped crown (golden angle), some inside.
    for i in range(clusters):
        up = (i + 0.5) / clusters
        angle = i * 2.39996 + rng.normal(0.0, 0.35)
        bulge = np.sin(np.pi * (0.10 + 0.84 * up) ** (0.80 + taper)) ** 0.72
        out = width * bulge * rng.uniform(0.55, 1.0) * (0.35 if i % 5 == 4 else 1.0)
        size = cluster * rng.uniform(0.72, 1.28) * (0.72 + 0.4 * bulge)
        centre = np.array([np.cos(angle) * max(out - size * 0.6, 0.0), base + size * 0.6 + up * (height - size * 1.35),
                           np.sin(angle) * max(out - size * 0.6, 0.0)])
        fork = np.array([0.0, base * 0.75 + (centre[1] - base * 0.75) * 0.52, 0.0]) + rng.normal(0.0, 0.008, 3)
        limb(tree, rng, fork, centre, trunk * 0.36, trunk * 0.1, bark * 0.8)
        shape = np.array([1.08, rng.uniform(0.66, 0.86), 1.08]) * size
        tuft(tree, rng, centre, shape, leaves // clusters, colour, middle, leaf, droop, fill)
    return tree


def spruce(rng: np.random.Generator, colour: np.ndarray, width: float, levels: int, sag: float) -> Growth:
    tree = Growth()
    bark = srgb(74, 58, 44)
    limb(tree, rng, np.zeros(3), np.array([0.0, 0.97, 0.0]), 0.017, 0.002, bark, 0.004)
    for level in range(levels):
        up = level / (levels - 1)
        y = 0.07 + 0.9 * up ** 0.93
        reach = width * (1.0 - up) ** 0.86 + 0.012
        for k in range(int(12 - 5 * up)):
            angle = level * 2.1 + k * 2.0 * np.pi / int(12 - 5 * up) + rng.normal(0.0, 0.16)
            length = reach * rng.uniform(0.72, 1.12)
            count = int(90 + 1500 * length)
            t = rng.random(count) ** 0.62
            away = np.array([np.cos(angle), 0.0, np.sin(angle)])
            side = np.array([-away[2], 0.0, away[0]])
            spread = length * 0.24 * np.sin(np.pi * np.clip(t * 0.86 + 0.1, 0.0, 1.0)) + 0.004
            across = rng.uniform(-1.0, 1.0, count) * spread
            drop = -sag * length * (t - 0.42 * t * t) - np.abs(across) * 0.38 - rng.random(count) * 0.013 * (1.0 + up)
            at = away * (t * length)[:, None] + side * across[:, None]
            at[:, 1] = y + drop
            normal = unit(away * 0.62 + side * (across / (spread + 1e-6))[:, None] * 0.34 + np.array([0.0, 0.62, 0.0])
                          + rng.normal(0.0, 0.3, (count, 3)))
            tip = 0.74 + 0.5 * t[:, None] ** 2
            tone = tip * rng.uniform(0.8, 1.18, count)[:, None] * rng.uniform(0.88, 1.12)
            tree.add(at, normal, np.clip(colour * tone, 0.0, 1.0), rng.uniform(0.0022, 0.0042, count), 1.0)
    return tree


def pine(rng: np.random.Generator) -> Growth:
    tree = Growth()
    limb(tree, rng, np.zeros(3), np.array([0.01, 0.5, 0.0]), 0.024, 0.017, srgb(104, 80, 62), 0.02)
    limb(tree, rng, np.array([0.01, 0.5, 0.0]), np.array([0.0, 0.92, 0.01]), 0.017, 0.005, srgb(176, 112, 70), 0.02)
    middle = np.array([0.0, 0.66, 0.0])
    for i in range(19):
        up = i / 18.0
        angle = i * 2.39996 + rng.normal(0.0, 0.3)
        out = 0.27 * (1.0 - up) ** 0.55 * rng.uniform(0.62, 1.1)
        centre = np.array([np.cos(angle) * out, 0.47 + 0.46 * up, np.sin(angle) * out])
        limb(tree, rng, np.array([0.0, centre[1] - 0.05, 0.0]), centre, 0.007, 0.002, srgb(140, 92, 62))
        tuft(tree, rng, centre, np.array([0.125, 0.052, 0.125]) * rng.uniform(0.75, 1.2), 2300, srgb(74, 94, 58), middle, 0.0042)
    return tree


def dead(rng: np.random.Generator) -> Growth:
    tree = Growth()
    bark = srgb(116, 104, 92)

    def grow(a: np.ndarray, way: np.ndarray, length: float, radius: float, depth: int) -> None:
        b = a + way * length
        line = limb(tree, rng, a, b, radius, radius * 0.62, bark, 0.07)
        if depth == 0:
            return
        for _ in range(3 if depth > 1 else 4):
            start = line[int(len(line) * rng.uniform(0.45, 0.98))]
            turn = unit((way + rng.normal(0.0, 0.62, 3) + np.array([0.0, 0.12, 0.0]))[None])[0]
            grow(start, turn, length * rng.uniform(0.52, 0.76), radius * 0.52, depth - 1)

    grow(np.zeros(3), np.array([0.02, 1.0, 0.0]), 0.42, 0.024, 5)
    for part in tree.at:
        part[:, 1] = np.clip(part[:, 1], 0.0, 0.99)
    return tree


def bush(rng: np.random.Generator, colour: np.ndarray, clusters: int, leaves: int, high: float) -> Growth:
    tree = Growth()
    middle = np.array([0.0, 0.1, 0.0])
    for i in range(clusters):
        angle = i * 2.39996
        out = 0.36 * np.sqrt((i + 0.3) / clusters)
        size = rng.uniform(0.11, 0.19)
        centre = np.array([np.cos(angle) * out, size * 0.7 + (high - 0.28) * rng.uniform(0.4, 1.0) * (1.0 - out * 1.7), np.sin(angle) * out])
        limb(tree, rng, np.array([centre[0] * 0.3, 0.0, centre[2] * 0.3]), centre, 0.006, 0.002, srgb(86, 70, 52))
        tuft(tree, rng, centre, np.array([1.0, 0.85, 1.0]) * size, leaves // clusters, colour, middle, 0.0085, 0.0, 0.7)
    return tree


def grown(name: str) -> Growth:
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    oak_bark, light_bark = srgb(92, 76, 60), srgb(206, 202, 192)
    if name == "oak_a":
        return broadleaf(rng, srgb(76, 100, 48), oak_bark, 0.17, 0.45, 58, 0.118, 66000, 0.0056)
    if name == "oak_b":
        return broadleaf(rng, srgb(86, 108, 50), oak_bark, 0.2, 0.41, 44, 0.118, 52000, 0.0056)
    if name == "birch":
        return broadleaf(rng, srgb(110, 128, 66), light_bark, 0.2, 0.27, 40, 0.082, 30000, 0.0052, 0.06, 0.015, 0.5)
    if name == "poplar":
        return broadleaf(rng, srgb(90, 108, 56), srgb(128, 118, 100), 0.08, 0.15, 52, 0.066, 44000, 0.0054, 0.0, 0.017, 0.62, 0.1)
    if name == "spruce_a":
        return spruce(rng, srgb(66, 84, 52), 0.235, 30, 0.42)
    if name == "spruce_b":
        return spruce(rng, srgb(72, 88, 58), 0.2, 26, 0.56)
    if name == "pine":
        return pine(rng)
    if name == "dead":
        return dead(rng)
    if name == "bush_a":
        return bush(rng, srgb(98, 116, 54), 15, 26000, 0.62)
    if name == "bush_b":
        return bush(rng, srgb(112, 114, 66), 12, 17000, 0.5)
    if name == "scrub":
        return bush(rng, srgb(138, 126, 82), 17, 11000, 0.42)
    return broadleaf(rng, srgb(96, 118, 56), oak_bark, 0.12, 0.33, 15, 0.16, 26000, 0.0085)


def openness(at: np.ndarray, leaf: np.ndarray) -> np.ndarray:
    """How much sky a leaf sees: the leaves above it and around it, counted in a coarse grid."""
    size = 44
    low, high = np.array([-0.6, 0.0, -0.6]), np.array([0.6, 1.2, 0.6])
    cell = np.clip(((at - low) / (high - low) * size).astype(int), 0, size - 1)
    grid = np.zeros((size, size, size))
    np.add.at(grid, tuple(cell[leaf > 0.5].T), 1.0)
    grid /= max(grid.max(), 1.0)
    blocked = np.zeros_like(grid)
    ways = [(0, 1, 0), (1, 1, 0), (-1, 1, 0), (0, 1, 1), (0, 1, -1), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)]
    for way in ways:
        moved, through = grid, np.zeros_like(grid)
        for _ in range(12):
            moved = np.roll(moved, tuple(-w for w in way), axis=(0, 1, 2))
            through += moved
        blocked += np.exp(-1.15 * through) * (1.5 if way[1] else 1.0)
    return (blocked / sum(1.5 if w[1] else 1.0 for w in ways))[tuple(cell.T)]


def drawn(name: str, elevation: float) -> tuple[np.ndarray, np.ndarray]:
    """RGBA colour and light data of one cell, 0..1."""
    at, normal, colour, radius, leaf = grown(name).joined()
    sky = openness(at, leaf)
    pixels = CELL * OVERSAMPLE
    span, centre = TREE_FRAME if name in TREES else PLANT_FRAME
    e = np.radians(elevation)
    right, up = np.array([1.0, 0.0, 0.0]), np.array([0.0, np.cos(e), -np.sin(e)])
    near = np.array([0.0, np.sin(e), np.cos(e)])
    middle = at - np.array([0.0, centre, 0.0])
    x = (middle @ right / span + 0.5) * pixels
    y = (0.5 - middle @ up / span) * pixels
    depth = middle @ near
    shade = (0.16 + 0.98 * np.clip(sky * 1.4, 0.0, 1.0) ** 1.15)[:, None]
    values = np.concatenate([colour * shade, (normal @ right)[:, None], (normal @ up)[:, None], (leaf * (0.35 + 0.65 * sky))[:, None]], axis=1)
    size = np.maximum(radius / span * pixels, 0.8)
    reach = int(np.ceil(size.max()))
    parts = []
    rng = np.random.default_rng(7)
    turn = rng.uniform(0.0, np.pi, len(at))
    cos, sin = np.cos(turn), np.sin(turn)
    slim = np.where(leaf > 0.5, 0.62, 1.0)
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            along = (dx * cos + dy * sin) / size
            across = (dy * cos - dx * sin) / (size * slim)
            hit = np.nonzero(along * along + across * across <= 1.0)[0]
            px, py = (x[hit] + dx).astype(int), (y[hit] + dy).astype(int)
            inside = (px >= 0) & (px < pixels) & (py >= 0) & (py < pixels)
            parts.append((py[inside] * pixels + px[inside], hit[inside]))
    place = np.concatenate([p[0] for p in parts])
    who = np.concatenate([p[1] for p in parts])
    order = np.argsort(depth[who], kind="stable")
    image = np.zeros((pixels * pixels, 6))
    cover = np.zeros(pixels * pixels)
    top = np.full(pixels * pixels, -1)
    top[place[order]] = who[order]
    seen = top >= 0
    image[seen] = values[top[seen]]
    cover[seen] = 1.0
    image = image.reshape(pixels, pixels, 6)
    cover = cover.reshape(pixels, pixels)
    small = (image * cover[..., None]).reshape(CELL, OVERSAMPLE, CELL, OVERSAMPLE, 6).mean(axis=(1, 3))
    alpha = cover.reshape(CELL, OVERSAMPLE, CELL, OVERSAMPLE).mean(axis=(1, 3))
    small, _ = bled(small, alpha)
    light = np.stack([small[..., 3] * 0.5 + 0.5, small[..., 4] * 0.5 + 0.5, small[..., 5]], axis=-1)
    return np.concatenate([small[..., :3], alpha[..., None]], axis=-1), light


def bled(weighted: np.ndarray, alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Colours without the background; gaps take the mean of their surroundings, so far mipmaps keep the leaf colour."""
    out = np.zeros_like(weighted)
    done = alpha > 0.02
    out[done] = weighted[done] / alpha[done][:, None]
    level_w, level_a = weighted, alpha
    size = len(alpha)
    step = 1
    while not done.all() and size > 1:
        size //= 2
        step *= 2
        level_w = level_w.reshape(size, 2, size, 2, -1).mean(axis=(1, 3))
        level_a = level_a.reshape(size, 2, size, 2).mean(axis=(1, 3))
        known = level_a > 1e-4
        mean = np.zeros_like(level_w)
        mean[known] = level_w[known] / level_a[known][:, None]
        big = mean.repeat(step, axis=0).repeat(step, axis=1)
        take = known.repeat(step, axis=0).repeat(step, axis=1) & ~done
        out[take] = big[take]
        done |= take
    return out, done


def cell_of(name: str, view: int) -> tuple[int, int]:
    """Column and row of a drawing in the atlas."""
    if name in TREES:
        return TREES.index(name), view
    return PLANTS.index(name) * len(PLANT_VIEWS) + view, len(TREE_VIEWS)


def job(task: tuple[str, int]) -> tuple[int, int, np.ndarray, np.ndarray]:
    name, view = task
    views = TREE_VIEWS if name in TREES else PLANT_VIEWS
    colour, light = drawn(name, views[view])
    return (*cell_of(name, view), colour, light)


def build(names: list[str]) -> tuple[Image.Image, Image.Image]:
    tasks = [(n, v) for n in names for v in range(len(TREE_VIEWS if n in TREES else PLANT_VIEWS))]
    size = (CELL * (len(TREE_VIEWS) + 1), CELL * COLUMNS)
    colour, light = np.zeros((*size, 4)), np.full((*size, 3), 0.5)
    with ProcessPoolExecutor(max_workers=4) as pool:
        for column, row, part, lit in pool.map(job, tasks):
            box = np.s_[row * CELL:(row + 1) * CELL, column * CELL:(column + 1) * CELL]
            colour[box], light[box] = part, lit
    albedo = Image.fromarray((np.clip(colour, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    normal = Image.fromarray((np.clip(light, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    return albedo, normal.resize((size[1] // 2, size[0] // 2), Image.Resampling.BOX)


def same(image: Image.Image, path: Path) -> bool:
    if not path.exists():
        return False
    old = Image.open(path)
    if old.size != image.size or old.mode != image.mode:
        return False
    return float((np.abs(np.asarray(old, dtype=int) - np.asarray(image, dtype=int)) > TOLERANCE).mean()) <= ROUNDED


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare with the files, exit code 1 when they differ")
    parser.add_argument("--only", help="kinds to draw, with --sheet")
    parser.add_argument("--sheet", type=Path, help="write a preview on grey instead of the atlas")
    args = parser.parse_args()
    names = args.only.split(",") if args.only else TREES + PLANTS
    albedo, normal = build(names)
    if args.sheet:
        sheet = Image.new("RGBA", albedo.size, (150, 156, 140, 255))
        sheet.alpha_composite(albedo)
        sheet.convert("RGB").resize((albedo.width // 2, albedo.height // 2), Image.Resampling.LANCZOS).save(args.sheet)
        return 0
    if args.check:
        stale = [p.name for p, image in ((ALBEDO, albedo), (NORMAL, normal)) if not same(image, p)]
        print(f"trees: stale {stale}, run tools/gen_trees.py" if stale else "trees: up to date")
        return 1 if stale else 0
    FOLDER.mkdir(parents=True, exist_ok=True)
    albedo.save(ALBEDO)
    normal.save(NORMAL)
    print(f"wrote {ALBEDO.relative_to(ROOT)} and {NORMAL.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
