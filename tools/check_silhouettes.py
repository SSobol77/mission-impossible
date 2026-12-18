#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Greyscale top-down silhouette check of Red models against their Blue counterparts (M4-07).

Art bible docs/assets/11-art-bible.md §1 rule 1 and §9: every role and faction must read by its
top-down silhouette alone, in greyscale, at 48 px. Colour cannot carry it: Red primary and Blue
primary have nearly the same luma (≈ 94 vs ≈ 102 of 255).

For each pair the two models are projected onto the ground plane (X/Z) at one shared scale (the
larger of the two footprints spans 48 px, like two units side by side at minimum zoom), each centred
on its own footprint, and rasterised to a binary mask. The pair passes when the masks' intersection
over union stays below `MAX_IOU`: identical silhouettes give 1.0, the Blue T1 fighter re-skinned
in Red (the placeholder this check replaced) gives exactly 1.0.

Usage:
  check_silhouettes.py                    print IoU per pair, exit 1 if any pair is too similar
  check_silhouettes.py --sheet out.png    also write a greyscale review sheet (Red left, Blue right)
"""

from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SIZE_PX = 48
MAX_IOU = 0.80

# (Red model, Blue counterpart of the same role and tier).
PAIRS: list[tuple[str, str]] = [
    ("assets/aircraft/red/fighter_t1/ac_red_fighter_t1.glb", "assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb"),
    ("assets/aircraft/red/scout_t1/ac_red_scout_t1.glb", "assets/aircraft/blue/scout_t1/ac_blu_scout_t1.glb"),
    ("assets/aircraft/red/bomber_t1/ac_red_bomber_t1.glb", "assets/aircraft/blue/bomber_t1/ac_blu_bomber_t1.glb"),
    ("assets/ground/red/tank/gu_red_tank.glb", "assets/ground/blue/tank/gu_blu_tank.glb"),
    ("assets/ground/red/truck/gu_red_truck.glb", "assets/ground/blue/truck/gu_blu_truck.glb"),
]

Tri = tuple[tuple[float, float], tuple[float, float], tuple[float, float]]


Quat = tuple[float, float, float, float]
Vec3 = tuple[float, float, float]


def quat_mul(a: Quat, b: Quat) -> Quat:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def rotate(q: Quat, v: tuple[float, ...]) -> Vec3:
    """v rotated by the unit quaternion q (x, y, z, w), as in glTF."""
    x, y, z, w = q
    # t = 2 * cross(q.xyz, v); v' = v + w * t + cross(q.xyz, t)
    tx, ty, tz = 2 * (y * v[2] - z * v[1]), 2 * (z * v[0] - x * v[2]), 2 * (x * v[1] - y * v[0])
    return (v[0] + w * tx + (y * tz - z * ty), v[1] + w * ty + (z * tx - x * tz), v[2] + w * tz + (x * ty - y * tx))


def world_transforms(doc: dict) -> dict[int, tuple[Quat, Vec3]]:
    """Model-space (rotation, translation) of every node reachable from the default scene."""
    nodes = doc["nodes"]
    scene = doc.get("scenes", [{"nodes": list(range(len(nodes)))}])[doc.get("scene", 0)]
    out: dict[int, tuple[Quat, Vec3]] = {}
    stack: list[tuple[int, Quat, Vec3]] = [(i, (0.0, 0.0, 0.0, 1.0), (0.0, 0.0, 0.0)) for i in scene["nodes"]]
    while stack:
        index, parent_rot, parent_t = stack.pop()
        node = nodes[index]
        local_t = node.get("translation", [0.0, 0.0, 0.0])
        local_r = tuple(node.get("rotation", [0.0, 0.0, 0.0, 1.0]))
        offset = rotate(parent_rot, local_t)
        t = (parent_t[0] + offset[0], parent_t[1] + offset[1], parent_t[2] + offset[2])
        rot = quat_mul(parent_rot, local_r)  # type: ignore[arg-type]
        out[index] = (rot, t)
        stack.extend((child, rot, t) for child in node.get("children", []))
    return out


def load_footprint(path: Path) -> list[Tri]:
    """Triangles of every mesh node of a binary glTF projected onto X/Z, in model space (the rest
    translation and rotation of each node and its parents applied; the generated models use no scale)."""
    data = path.read_bytes()
    if data[:4] != b"glTF":
        raise ValueError(f"{path}: not a binary glTF file")
    json_len = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + json_len])
    bin_start = 20 + json_len + 8
    accessors, views = doc["accessors"], doc["bufferViews"]

    def read(acc_index: int) -> list[tuple[float, ...]]:
        acc = accessors[acc_index]
        view = views[acc["bufferView"]]
        comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
        fmt = {5126: "f", 5125: "I", 5123: "H"}[acc["componentType"]]
        offset = bin_start + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        flat = struct.unpack_from(f"<{acc['count'] * comps}{fmt}", data, offset)
        return [tuple(flat[i:i + comps]) for i in range(0, len(flat), comps)]

    tris: list[Tri] = []
    for node_index, (rot, t) in world_transforms(doc).items():
        node = doc["nodes"][node_index]
        if "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            pos = [rotate(rot, p) for p in read(prim["attributes"]["POSITION"])]
            idx = [i[0] for i in read(prim["indices"])] if "indices" in prim else list(range(len(pos)))
            for k in range(0, len(idx) - 2, 3):
                a, b, c = (pos[idx[k + j]] for j in range(3))
                tris.append(((a[0] + t[0], a[2] + t[2]), (b[0] + t[0], b[2] + t[2]), (c[0] + t[0], c[2] + t[2])))
    return tris


def bounds(tris: list[Tri]) -> tuple[float, float, float, float]:
    xs = [p[0] for t in tris for p in t]
    zs = [p[1] for t in tris for p in t]
    return min(xs), min(zs), max(xs), max(zs)


@dataclass
class Mask:
    size: int
    bits: list[bool]

    def count(self) -> int:
        return sum(self.bits)


def rasterise(tris: list[Tri], metres_per_px: float, size: int = SIZE_PX) -> Mask:
    """Binary top-down mask, footprint centred, +X right and -Z (forward) up."""
    x0, z0, x1, z1 = bounds(tris)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    bits = [False] * (size * size)
    half = size / 2
    for (ax, az), (bx, bz), (qx, qz) in tris:
        # Pixel coordinates (column from X, row from Z: forward = top row).
        p = [((ax - cx) / metres_per_px + half, (az - cz) / metres_per_px + half),
             ((bx - cx) / metres_per_px + half, (bz - cz) / metres_per_px + half),
             ((qx - cx) / metres_per_px + half, (qz - cz) / metres_per_px + half)]
        area = (p[1][0] - p[0][0]) * (p[2][1] - p[0][1]) - (p[2][0] - p[0][0]) * (p[1][1] - p[0][1])
        if abs(area) < 1e-9:
            continue  # vertical face, no footprint
        lo_c = max(0, int(min(q[0] for q in p)))
        hi_c = min(size - 1, int(max(q[0] for q in p)))
        lo_r = max(0, int(min(q[1] for q in p)))
        hi_r = min(size - 1, int(max(q[1] for q in p)))
        for r in range(lo_r, hi_r + 1):
            py = r + 0.5
            for c in range(lo_c, hi_c + 1):
                px = c + 0.5
                w0 = (p[1][0] - p[0][0]) * (py - p[0][1]) - (p[1][1] - p[0][1]) * (px - p[0][0])
                w1 = (p[2][0] - p[1][0]) * (py - p[1][1]) - (p[2][1] - p[1][1]) * (px - p[1][0])
                w2 = (p[0][0] - p[2][0]) * (py - p[2][1]) - (p[0][1] - p[2][1]) * (px - p[2][0])
                if (w0 >= 0 and w1 >= 0 and w2 >= 0) or (w0 <= 0 and w1 <= 0 and w2 <= 0):
                    bits[r * size + c] = True
    return Mask(size, bits)


def iou(a: Mask, b: Mask) -> float:
    inter = sum(1 for x, y in zip(a.bits, b.bits) if x and y)
    union = sum(1 for x, y in zip(a.bits, b.bits) if x or y)
    return inter / union if union else 1.0


def pair_masks(red: list[Tri], blue: list[Tri], size: int = SIZE_PX) -> tuple[Mask, Mask]:
    """Masks at one shared scale: the larger footprint extent spans `size` - 2 px."""
    extent = 0.0
    for tris in (red, blue):
        x0, z0, x1, z1 = bounds(tris)
        extent = max(extent, x1 - x0, z1 - z0)
    metres_per_px = extent / (size - 2)
    return rasterise(red, metres_per_px, size), rasterise(blue, metres_per_px, size)


def write_png(path: Path, width: int, height: int, grey: list[int]) -> None:
    """8-bit greyscale PNG without third-party libraries."""
    raw = b"".join(b"\x00" + bytes(grey[r * width:(r + 1) * width]) for r in range(height))

    def chunk(kind: bytes, payload: bytes) -> bytes:
        return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload))

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def write_sheet(path: Path, rows: list[tuple[Mask, Mask]], scale: int = 4) -> None:
    """One row per pair: Red silhouette, gap, Blue silhouette; dark units on a light field."""
    cell = SIZE_PX * scale
    gap = 8 * scale
    width = 2 * cell + 3 * gap
    height = len(rows) * (cell + gap) + gap
    grey = [224] * (width * height)
    for i, masks in enumerate(rows):
        top = gap + i * (cell + gap)
        for j, mask in enumerate(masks):
            left = gap + j * (cell + gap)
            for r in range(cell):
                for c in range(cell):
                    on = mask.bits[(r // scale) * SIZE_PX + c // scale]
                    grey[(top + r) * width + left + c] = 40 if on else 250
    write_png(path, width, height, grey)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--sheet", type=Path, help="write a greyscale review sheet PNG")
    args = parser.parse_args()
    failed = False
    rows: list[tuple[Mask, Mask]] = []
    for red_rel, blue_rel in PAIRS:
        red, blue = pair_masks(load_footprint(ROOT / red_rel), load_footprint(ROOT / blue_rel))
        score = iou(red, blue)
        ok = score < MAX_IOU
        failed |= not ok
        rows.append((red, blue))
        print(f"{'ok  ' if ok else 'FAIL'} IoU {score:.3f} (max {MAX_IOU:.2f})  {Path(red_rel).stem} vs {Path(blue_rel).stem}")
    if args.sheet:
        write_sheet(args.sheet, rows)
        print(f"sheet: {args.sheet}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
