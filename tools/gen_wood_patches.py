#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the patches of forest of M8-71 from the owner's tree pack (tools/gen_terrain_maps.py).

A patch is a round piece of dense wood, PATCH times as wide as it is high: crossed rows of cards, each with a whole row of
trees, and a layer of leaves that closes the wood from above. Twenty triangles show some sixty trees, so a map can
carry real forests on a phone. tools/gen_woods.gd plants them.

Usage: python3 tools/gen_wood_patches.py [--check]   (numpy, Pillow)
"""

from __future__ import annotations

import argparse
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_terrain_maps as tm  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FOLDER = "assets/env/tree_pack"
ATLAS = f"{FOLDER}/env_neu_woods_atlas.png"
MATERIAL = f"{FOLDER}/env_neu_woods_material.tres"
PATCH = 6.4
SIZE = (2048, 1024)
ROW = 320  # pixels of a row of trees; two rows, then the two layers of leaves
# Tiles of the tree pack atlas (512 px, upside down): name -> column.
KINDS = {"leaf": [2, 3], "conifer": [0, 1]}
TOLERANCE = 3


def tiles() -> list[Image.Image]:
    atlas = Image.open(ROOT / FOLDER / "env_neu_tree_pack_atlas.png").convert("RGBA")
    out = []
    for column in range(4):
        tile = atlas.crop((column * 512, 0, column * 512 + 512, 512)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        out.append(tile.crop(tile.getchannel("A").point(lambda a: 255 if a > 60 else 0).getbbox()))
    return out


def shaded(image: Image.Image, light: float) -> Image.Image:
    red, green, blue, alpha = image.split()
    lit = [band.point(lambda v: min(255, int(v * light))) for band in (red, green, blue)]
    return Image.merge("RGBA", (*lit, alpha))


def stamp(sheet: Image.Image, tree: Image.Image, x: int, y: int, box: tuple[int, int]) -> None:
    """Pastes a tree; what leaves the row on the right comes in on the left."""
    for shift in (0, -box[1]):
        layer = Image.new("RGBA", (box[1], ROW))
        layer.paste(tree, (x + shift, y))
        sheet.alpha_composite(layer, (0, box[0]))


def tree_row(sheet: Image.Image, top: int, trees: list[Image.Image], rng: random.Random) -> None:
    width = sheet.width
    for light, low, high, step in [(0.45, 0.72, 0.86, 62), (0.72, 0.7, 0.95, 84), (1.0, 0.62, 1.0, 108)]:
        x = rng.randrange(step)
        while x < width:
            tree = trees[rng.randrange(len(trees))]
            height = int(ROW * rng.uniform(low, high))
            wide = int(tree.width * height / tree.height * rng.uniform(0.85, 1.0))
            image = shaded(tree.resize((wide, height), Image.Resampling.LANCZOS), light * rng.uniform(0.85, 1.1))
            if rng.random() < 0.5:
                image = image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            stamp(sheet, image, x, ROW - height, (top, width))
            x += int(step * rng.uniform(0.7, 1.3))


def leaves(sheet: Image.Image, box: tuple[int, int, int, int], trees: list[Image.Image], rng: random.Random) -> None:
    """The wood from above: round crowns, darker below the higher ones, with holes between them."""
    left, top, width, height = box
    layer = Image.new("RGBA", (width, height))
    for level in range(3):
        for _ in range(150):
            tree = trees[rng.randrange(len(trees))]
            side = rng.randrange(56, 96)
            middle = tree.crop((tree.width // 5, tree.height // 5, tree.width * 4 // 5, tree.height * 3 // 5))
            crown = middle.resize((side, side), Image.Resampling.LANCZOS).rotate(rng.uniform(0, 360))
            y, x = np.mgrid[0:side, 0:side] / (side - 1) * 2.0 - 1.0
            round_mask = (np.hypot(x, y) < 0.86).astype(np.uint8)
            alpha = Image.fromarray(np.asarray(crown.getchannel("A")) * round_mask)
            crown.putalpha(alpha)
            crown = shaded(crown, 0.55 + 0.25 * level)
            layer.alpha_composite(crown, (rng.randrange(width - side), rng.randrange(height - side)))
    # An uneven round outline, so that no wood ends in a straight line.
    y, x = np.mgrid[0:height, 0:width]
    x, y = x / (width - 1) * 2.0 - 1.0, y / (height - 1) * 2.0 - 1.0
    turn = np.arctan2(y, x)
    edge = 0.86 + sum(0.045 * np.sin(n * turn + rng.uniform(0.0, 6.28)) for n in (2, 3, 5, 9))
    data = np.asarray(layer).copy()
    data[np.hypot(x, y) > edge, 3] = 0
    sheet.paste(Image.fromarray(data, "RGBA"), (left, top))


def atlas() -> Image.Image:
    sheet = Image.new("RGBA", SIZE)
    pack = tiles()
    rng = random.Random(8071)
    for index, columns in enumerate(KINDS.values()):
        trees = [pack[column] for column in columns]
        tree_row(sheet, index * ROW, trees, rng)
        leaves(sheet, (index * 1024, 2 * ROW, 1024, SIZE[1] - 2 * ROW), trees, rng)
    # Colour below the transparent parts, so that small mipmaps get no dark or white edges.
    data = np.asarray(sheet).copy()
    solid = data[..., 3] > 127
    data[~solid, :3] = np.round(data[solid][:, :3].mean(0)).astype(np.uint8)
    data[..., 3] = np.where(solid, 255, 0)
    return Image.fromarray(data, "RGBA")


def patch_glb(kind: str) -> bytes:
    index = list(KINDS).index(kind)
    rng = random.Random(8100 + index)
    half = PATCH * 0.5
    share = PATCH * ROW / SIZE[0]
    top, bottom = index * ROW / SIZE[1] + 0.002, (index + 1) * ROW / SIZE[1] - 0.002
    pos, nrm, uvs, tri = [], [], [], []

    def quad(corners: list[tuple[float, float, float]], uv: list[tuple[float, float]], flat: bool) -> None:
        first = len(pos)
        for x, y, z in corners:
            normal = np.array([0.0, 1.0, 0.0] if flat else [x * 0.16, 0.9, z * 0.16])
            pos.append([x, y, z])
            nrm.append(np.round(normal / np.linalg.norm(normal), 5))
        uvs.extend(uv)
        tri.extend([[first, first + 1, first + 2], [first, first + 2, first + 3]])

    for along_x, count in ((True, 5), (False, 4)):
        for n in range(count):
            across = (n + 0.5) / count * PATCH - half
            lean = rng.uniform(-0.25, 0.25)
            reach = max(0.3, 1.0 - (across / half) ** 2) ** 0.5 * half * rng.uniform(0.75, 0.95)
            wide = share * reach / half
            high = rng.uniform(0.85, 1.0)
            ends = [(-reach, across - lean), (reach, across + lean)]
            (ax, az), (bx, bz) = ends if along_x else [(z, x) for x, z in ends]
            u = rng.uniform(0.0, 1.0 - wide)
            quad([(ax, 0.0, az), (bx, 0.0, bz), (bx, high, bz), (ax, high, az)],
                 [(u, bottom), (u + wide, bottom), (u + wide, top), (u, top)], False)
    edge, low, left = half * 1.05, 0.74, index * 0.5
    v0, v1 = 2 * ROW / SIZE[1] + 0.004, 0.996
    quad([(-edge, low, -edge), (edge, low, -edge), (edge, low, edge), (-edge, low, edge)],
         [(left + 0.004, v0), (left + 0.496, v0), (left + 0.496, v1), (left + 0.004, v1)], True)
    return tm.indexed_glb(f"env_neu_wood_{kind}", "Mesh", np.array(pos), np.array(nrm), np.array(uvs), np.array(tri))


def material() -> str:
    return (tm.tree_material().replace("env_neu_tree_pack_atlas", "env_neu_woods_atlas")
            .replace("env_neu_tree_pack_material", "env_neu_woods_material"))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    check = parser.parse_args().check
    stale = []
    picture = atlas()
    if not check:
        picture.save(ROOT / ATLAS)
    else:
        path = ROOT / ATLAS
        made = np.asarray(picture).astype(int)
        kept = np.asarray(Image.open(path).convert("RGBA")).astype(int) if path.is_file() else np.zeros((1, 1, 4), int)
        # Resampling may round differently in another version of Pillow.
        if made.shape != kept.shape or np.mean(np.abs(made - kept).max(2) > TOLERANCE) > 0.01:
            stale.append(ATLAS)
    files = {MATERIAL: material().encode()}
    for kind in KINDS:
        files[f"{FOLDER}/props/env_neu_wood_{kind}.glb"] = patch_glb(kind)
    for rel, data in files.items():
        path = ROOT / rel
        if check:
            if not path.is_file() or path.read_bytes() != data:
                stale.append(rel)
            continue
        path.write_bytes(data)
        settings = path.with_name(path.name + ".import")
        if path.suffix == ".glb" and not settings.is_file():
            settings.write_text(tm.import_text(MATERIAL), encoding="utf-8")
    for rel in stale:
        print(f"{rel}: differs from generator output (regenerate it)")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
