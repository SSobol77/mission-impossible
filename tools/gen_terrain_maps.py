#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Skirmish maps made from the owner's terrain models (M8-27): Green Plateau and Death Valley.

Sources (CC BY 4.0, attribution in ASSETS_LICENSES.md and the credits):
  "Big Terrain" by Dogus, "Death Valley - Terrain" by artfromheath, "Trees and bush Pack LOWPOLY" by EFX.
The models are far too large for the repository, so `--extract` reduces them once to
  source_assets/env/env_neu_<map>_height.png   16-bit height field, 601 x 601 samples over 6 x 6 km
  source_assets/env/env_neu_tree_pack.json     card meshes, 1 m high, texture coordinates in the atlas
  assets/env/<map>/terrain/env_neu_<map>_ground_albedo.jpg   colour of the whole map from above
  assets/env/tree_pack/env_neu_tree_pack_atlas.png
Everything else is generated from these files and compared by `--check`:
  terrain chunks (3 x 3, 2 km each, <= 8,000 triangles), tree meshes, map scenes, flight floors, ground heights.

Usage: gen_terrain_maps.py [--check]
       gen_terrain_maps.py --extract big_terrain.glb death_valley.glb trees.glb   (needs scipy)
"""
from __future__ import annotations

import argparse
import json
import math
import random
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from PIL import Image

import gen_border_kit as gb
import gen_iron_valley_maps as iv

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "source_assets/env"
TREES = "assets/env/tree_pack"
WORLD = 6000.0
HALF = WORLD / 2.0
SAMPLES = 601  # 10 m grid of the stored height fields
CHUNKS = 3
CELLS = 62  # per chunk side: 7,688 triangles
ALBEDO_PX = 4096

# Flight floor (TerrainFloorDef): lowest flight height over the relief, reached and left on a gentle slope.
FLOOR_HALF = 2160.0
FLOOR_CELL = 60.0
RELIEF_CELL = 30.0  # ground heights for rounds, missiles, bombs and lines of sight (M8-32)
FLOOR_CLEARANCE = 24.0
FLOOR_SLOPE = 0.22

GEN = "sky-clans tools/gen_terrain_maps.py"


# --- Extraction from the original models -----------------------------------------------------------


class Glb:
    def __init__(self, path: Path) -> None:
        data = path.read_bytes()
        size = struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20:20 + size])
        self.bin = memoryview(data)[28 + size:]

    def accessor(self, index: int) -> np.ndarray:
        acc = self.doc["accessors"][index]
        view = self.doc["bufferViews"][acc["bufferView"]]
        dtype = np.dtype({5126: "<f4", 5125: "<u4", 5123: "<u2"}[acc["componentType"]])
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        stride = view.get("byteStride", 0) or dtype.itemsize * width
        rows = np.arange(acc["count"])[:, None] * stride + np.arange(dtype.itemsize * width)
        raw = np.frombuffer(self.bin, np.uint8)[start + rows]
        return raw.copy().view(dtype).reshape(-1, width)

    def primitives(self):  # type: ignore[no-untyped-def]
        for index, mesh in enumerate(self.doc["meshes"]):
            for prim in mesh["primitives"]:
                attr = prim["attributes"]
                yield (index, self.accessor(attr["POSITION"]).astype(np.float64),
                       self.accessor(attr["TEXCOORD_0"]).astype(np.float64),
                       self.accessor(prim["indices"]).reshape(-1, 3).astype(int), prim["material"])

    def base_texture(self, material: int) -> Image.Image:
        import io
        slot = self.doc["materials"][material]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        view = self.doc["bufferViews"][self.doc["images"][self.doc["textures"][slot]["source"]]["bufferView"]]
        start = view.get("byteOffset", 0)
        return Image.open(io.BytesIO(bytes(self.bin[start:start + view["byteLength"]])))

    def mesh_transform(self, mesh: int) -> np.ndarray:
        parents = {child: i for i, node in enumerate(self.doc["nodes"]) for child in node.get("children", [])}
        node = next(i for i, n in enumerate(self.doc["nodes"]) if n.get("mesh") == mesh)
        out = np.eye(4)
        while node is not None:
            matrix = self.doc["nodes"][node].get("matrix")
            if matrix:
                out = np.array(matrix).reshape(4, 4).T @ out
            node = parents.get(node)
        return out


def save_height(key: str, grid: np.ndarray) -> None:
    low, high = float(grid.min()), float(grid.max())
    data = np.rint((grid - low) / (high - low) * 65535.0).astype(np.uint16)
    Image.fromarray(data).save(SOURCE / f"env_neu_{key}_height.png")


def extract_green_plateau(path: Path) -> None:
    """20 tiles of 500 m, z up, x -1250..1250, y -1250..750; north (+y) becomes -Z."""
    glb = Glb(path)
    grid = np.zeros((401, 501))
    mosaic = Image.new("RGB", (5 * 1024, 4 * 1024))
    for _mesh, pos, _uv, _tri, material in glb.primitives():
        grid[np.rint((750.0 - pos[:, 1]) / 5.0).astype(int), np.rint((pos[:, 0] + 1250.0) / 5.0).astype(int)] = pos[:, 2]
        # Texture row 0 lies at the southern edge of its tile.
        tile = glb.base_texture(material).convert("RGB").transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        column = round((pos[:, 0].min() + 1250.0) / 500.0)
        row = round((750.0 - pos[:, 1].max()) / 500.0)
        mosaic.paste(tile, (column * 1024, row * 1024))
    image = Image.fromarray(grid.astype(np.float32)).resize((SAMPLES, SAMPLES), Image.Resampling.BICUBIC)
    save_height("green_plateau", np.asarray(image, np.float64))
    save_albedo("green_plateau", mosaic)


def extract_death_valley(path: Path) -> None:
    """Unit square in x/z; the model's root turns y and z around."""
    from scipy.interpolate import griddata
    glb = Glb(path)
    parts = [(pos, material) for _mesh, pos, _uv, _tri, material in glb.primitives()]
    pos = np.concatenate([p for p, _m in parts])
    axis = np.linspace(-0.4995, 0.4995, SAMPLES)
    gx, gz = np.meshgrid(axis, axis)
    grid = griddata((pos[:, 0], -pos[:, 2]), -pos[:, 1], (gx, gz), "linear")
    save_height("death_valley", np.nan_to_num(grid, nan=float(np.nanmedian(grid))))
    texture = glb.base_texture(parts[0][1]).convert("RGB")
    save_albedo("death_valley", texture.transpose(Image.Transpose.FLIP_TOP_BOTTOM))


def save_albedo(key: str, image: Image.Image) -> None:
    path = ROOT / albedo_path(key)
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((ALBEDO_PX, ALBEDO_PX), Image.Resampling.LANCZOS).save(path, quality=88, subsampling=0)


# Prop key -> (meshes of the pack, atlas column, atlas row)
TREE_MESHES: dict[str, tuple[tuple[str, ...], int, int]] = {
    "pine_a": (("pine1_pine2_0",), 0, 0),
    "pine_b": (("Pine2_pine3_0", "Pine2_Trunk_0"), 1, 0),
    "tree_a": (("tree2_tree2_0",), 2, 0),
    "tree_b": (("TreeSmall_tree3_0",), 3, 0),
    "bush_a": (("BushSmall_bushType1_0",), 0, 1),
    "bush_b": (("BushMed2_bush2_0",), 1, 1),
    "bush_flower": (("BushFlowerSmall_bushflower_0",), 2, 1),
}
ATLAS_CELL = 512
ATLAS_SIZE = (4 * ATLAS_CELL, 2 * ATLAS_CELL)


def extract_trees(path: Path) -> None:
    glb = Glb(path)
    names = {mesh["name"]: i for i, mesh in enumerate(glb.doc["meshes"])}
    prims = {index: (pos, uv, tri, material) for index, pos, uv, tri, material in glb.primitives()}
    atlas = Image.new("RGBA", ATLAS_SIZE)
    out = {}
    for key, (meshes, column, row) in TREE_MESHES.items():
        points, coords, faces, count = [], [], [], 0
        for name in meshes:
            pos, uv, tri, material = prims[names[name]]
            matrix = glb.mesh_transform(names[name])
            points.append(pos @ matrix[:3, :3].T + matrix[:3, 3])
            coords.append(uv)
            faces.append(tri + count)
            count += len(pos)
        cell = glb.base_texture(material).convert("RGBA").resize((ATLAS_CELL, ATLAS_CELL), Image.Resampling.LANCZOS)
        atlas.paste(cell, (column * ATLAS_CELL, row * ATLAS_CELL))
        p, t = np.concatenate(points), np.clip(np.concatenate(coords), 0.004, 0.996)
        height = p[:, 1].max() - p[:, 1].min()
        middle = (p.max(0) + p.min(0)) / 2.0
        p = (p - [middle[0], p[:, 1].min(), middle[2]]) / height
        t = (t + [column, row]) / [4.0, 2.0]
        out[key] = {"positions": np.round(p, 4).tolist(), "uvs": np.round(t, 5).tolist(),
                    "triangles": np.concatenate(faces).tolist()}
    (ROOT / TREES).mkdir(parents=True, exist_ok=True)
    atlas.save(ROOT / TREES / "env_neu_tree_pack_atlas.png")
    (SOURCE / "env_neu_tree_pack.json").write_text(json.dumps(out) + "\n", encoding="utf-8")


# --- Map definitions -------------------------------------------------------------------------------


@dataclass
class TerrainMap:
    key: str
    title: str
    lighting: gb.Lighting
    relief_m: float  # height of the tallest point of the source
    gamma: float  # < 1 lifts the lowland, > 1 flattens it
    ring_m: float  # extra height of the mountains around the area
    seed: int
    trees: dict[str, tuple[int, float, float]]  # prop -> (count, lowest and highest scale in metres)
    forest: float  # share of the land with woods
    max_tree_height: float
    material: dict[str, str]
    grid: np.ndarray = field(default_factory=lambda: np.zeros((1, 1)))


def maps() -> list[TerrainMap]:
    return [
        TerrainMap(
            "green_plateau", "GreenPlateau",
            gb.Lighting("Color(0.22, 0.42, 0.72, 1)", "Color(0.72, 0.8, 0.86, 1)", "Color(0.3, 0.34, 0.28, 1)",
                        "Color(0.66, 0.72, 0.76, 1)", 0.8, gb._sun_basis(42.0, 215.0), "Color(1.0, 0.95, 0.85, 1)", 1.35,
                        "Color(0.7, 0.78, 0.84, 1)", 0.6, 700.0, 5200.0, 1.05),
            165.0, 1.6, 190.0, 71201,
            {"pine_a": (800, 11.0, 19.0), "pine_b": (450, 12.0, 21.0), "tree_a": (550, 9.0, 15.0),
             "tree_b": (400, 8.0, 13.0), "bush_a": (200, 2.5, 4.5), "bush_b": (100, 2.5, 4.5),
             "bush_flower": (100, 1.8, 3.0)},
            0.3, 150.0, {"brightness": "1.3", "saturation": "1.1", "detail_strength": "0.6"}),
        TerrainMap(
            "death_valley", "DeathValley",
            gb.Lighting("Color(0.25, 0.42, 0.68, 1)", "Color(0.88, 0.79, 0.66, 1)", "Color(0.42, 0.35, 0.27, 1)",
                        "Color(0.78, 0.7, 0.6, 1)", 0.75, gb._sun_basis(34.0, 235.0), "Color(1.0, 0.89, 0.72, 1)", 1.5,
                        "Color(0.86, 0.76, 0.63, 1)", 0.62, 800.0, 5600.0, 1.05),
            185.0, 0.95, 170.0, 71202,
            {"pine_a": (120, 7.0, 12.0), "bush_a": (320, 1.6, 3.2), "bush_b": (420, 1.6, 3.4)},
            0.5, 70.0, {"brightness": "1.2", "saturation": "1.2", "detail_strength": "0.6"}),
    ]


def albedo_path(key: str) -> str:
    return f"assets/env/{key}/terrain/env_neu_{key}_ground_albedo.jpg"


def chunk_path(key: str, ci: int, cj: int) -> str:
    return f"assets/env/{key}/terrain/env_neu_{key}_terrain_{ci}{cj}.glb"


# --- Relief ----------------------------------------------------------------------------------------


def wave_noise(x: np.ndarray, z: np.ndarray, seed: int, scale: float) -> np.ndarray:
    """Smooth pseudo-random field in 0..1 (sum of sines)."""
    rng = random.Random(seed)
    total = np.zeros_like(x)
    for k in range(7):
        angle, phase = rng.uniform(0.0, math.tau), rng.uniform(0.0, math.tau)
        freq = math.tau / (scale * rng.uniform(0.6, 1.8))
        total += np.sin((x * math.cos(angle) + z * math.sin(angle)) * freq + phase)
    return np.clip(0.5 + total / 7.0, 0.0, 1.0)


def bilinear(grid: np.ndarray, x: np.ndarray, z: np.ndarray, half: float) -> np.ndarray:
    n = grid.shape[0] - 1
    u = np.clip((x + half) / (2.0 * half) * n, 0.0, n)
    v = np.clip((z + half) / (2.0 * half) * n, 0.0, n)
    i, j = np.minimum(u.astype(int), n - 1), np.minimum(v.astype(int), n - 1)
    fu, fv = u - i, v - j
    top = grid[j, i] * (1.0 - fu) + grid[j, i + 1] * fu
    low = grid[j + 1, i] * (1.0 - fu) + grid[j + 1, i + 1] * fu
    return top * (1.0 - fv) + low * fv


def vertex_grid(spec: TerrainMap) -> np.ndarray:
    """Heights of all terrain vertices (row = z, column = x), the only relief the game uses."""
    raw = np.asarray(Image.open(SOURCE / f"env_neu_{spec.key}_height.png"), np.float64) / 65535.0
    axis = np.linspace(-HALF, HALF, CHUNKS * CELLS + 1)
    x, z = np.meshgrid(axis, axis)
    # Mean over a cell instead of a point sample: no spikes from single rocks.
    share = sum(bilinear(raw, x + dx, z + dz, HALF) for dx in (-9.0, 0.0, 9.0) for dz in (-9.0, 0.0, 9.0)) / 9.0
    height = spec.relief_m * share**spec.gamma
    edge = np.clip((np.hypot(x, z) - 2350.0) / 750.0, 0.0, 1.0)
    edge = edge * edge * (3.0 - 2.0 * edge)
    height += edge * spec.ring_m * (0.35 + 0.9 * wave_noise(x, z, spec.seed, 900.0))
    return np.round(height, 3)


def flight_floor(grid: np.ndarray) -> np.ndarray:
    """Lowest flight height on a 60 m grid: the relief plus clearance, widened to cones of the slope limit."""
    n = int(2 * FLOOR_HALF / FLOOR_CELL) + 1
    axis = np.linspace(-FLOOR_HALF, FLOOR_HALF, n)
    x, z = np.meshgrid(axis, axis)
    steps = np.linspace(-FLOOR_CELL, FLOOR_CELL, 5)
    peak = np.max([bilinear(grid, x + dx, z + dz, HALF) for dx in steps for dz in steps], axis=0) + FLOOR_CLEARANCE
    floor = peak.copy()
    reach = int(peak.max() / FLOOR_SLOPE / FLOOR_CELL) + 1
    for dj in range(-reach, reach + 1):
        for di in range(-reach, reach + 1):
            drop = math.hypot(di, dj) * FLOOR_CELL * FLOOR_SLOPE
            if drop > peak.max():
                continue
            src = peak[max(0, -dj):n - max(0, dj), max(0, -di):n - max(0, di)] - drop
            dst = floor[max(0, dj):n - max(0, -dj), max(0, di):n - max(0, -di)]
            np.maximum(dst, src, out=dst)
    # Round the ridges, never below the clearance.
    for _ in range(3):
        padded = np.pad(floor, 1, mode="edge")
        smooth = sum(padded[1 + dj:n + 1 + dj, 1 + di:n + 1 + di] for dj in (-1, 0, 1) for di in (-1, 0, 1)) / 9.0
        floor = np.maximum(smooth, peak)
    return np.round(floor, 1)


# --- glTF ------------------------------------------------------------------------------------------


def indexed_glb(name: str, node: str, pos: np.ndarray, nrm: np.ndarray, uv: np.ndarray, tri: np.ndarray) -> bytes:
    blobs = [(pos.astype("<f4"), "VEC3", 34962), (nrm.astype("<f4"), "VEC3", 34962), (uv.astype("<f4"), "VEC2", 34962),
             (tri.reshape(-1, 1).astype("<u2"), "SCALAR", 34963)]
    buffer, views, accessors = bytearray(), [], []
    for data, kind, target in blobs:
        raw = data.tobytes()
        views.append({"buffer": 0, "byteOffset": len(buffer), "byteLength": len(raw), "target": target})
        accessors.append({"bufferView": len(views) - 1, "componentType": 5126 if kind != "SCALAR" else 5123,
                          "count": len(data), "type": kind})
        buffer.extend(raw + b"\0" * (-len(raw) % 4))
    accessors[0]["min"] = [float(v) for v in blobs[0][0].min(0)]
    accessors[0]["max"] = [float(v) for v in blobs[0][0].max(0)]
    doc = {
        "asset": {"version": "2.0", "generator": GEN}, "scene": 0, "scenes": [{"name": name, "nodes": [0]}],
        "nodes": [{"name": name, "children": [1]}, {"name": node, "mesh": 0}],
        "meshes": [{"name": node, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2},
                                                  "indices": 3, "material": 0}]}],
        "materials": [{"name": "mat_external", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.95}}],
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(buffer)}],
    }
    text = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    text += b" " * (-len(text) % 4)
    head = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(buffer))
    return head + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(buffer), b"BIN\0") + bytes(buffer)


def import_text(material: str) -> str:
    """Import settings that matter; Godot fills in the rest. Without LODs neighbouring chunks keep the same edge."""
    return (
        '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n'
        "meshes/generate_lods=false\nmeshes/ensure_tangents=false\n"
        '_subresources={\n"materials": {\n"mat_external": {\n"use_external/enabled": true,\n'
        f'"use_external/fallback_path": "res://{material}",\n"use_external/path": "res://{material}"\n}}\n}}\n}}\n'
    )


def terrain_chunk(spec: TerrainMap, ci: int, cj: int) -> bytes:
    grid, cell = spec.grid, WORLD / (CHUNKS * CELLS)
    slope_z, slope_x = np.gradient(grid, cell)
    rows, cols = np.meshgrid(np.arange(CELLS + 1) + cj * CELLS, np.arange(CELLS + 1) + ci * CELLS, indexing="ij")
    rows, cols = rows.ravel(), cols.ravel()
    x, z = cols * cell - HALF, rows * cell - HALF
    pos = np.stack([x, grid[rows, cols], z], 1)
    nrm = np.stack([-slope_x[rows, cols], np.ones(len(x)), -slope_z[rows, cols]], 1)
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
    uv = np.stack([(x + HALF) / WORLD, (z + HALF) / WORLD], 1)
    j, i = np.meshgrid(np.arange(CELLS), np.arange(CELLS), indexing="ij")
    a = (j * (CELLS + 1) + i).ravel()
    b, c, d = a + 1, a + CELLS + 1, a + CELLS + 2
    even = ((i + j) % 2 == 0).ravel()[:, None]
    tri = np.concatenate([np.where(even, np.stack([a, c, d], 1), np.stack([a, c, b], 1)),
                          np.where(even, np.stack([a, d, b], 1), np.stack([b, c, d], 1))])
    return indexed_glb(Path(chunk_path(spec.key, ci, cj)).stem, "Ground", pos, np.round(nrm, 5), uv, tri)


def tree_glb(key: str, mesh: dict) -> bytes:
    """Cards with normals that point up and out, so both sides are lit alike."""
    pos = np.array(mesh["positions"])
    out = pos * [1.0, 0.0, 1.0]
    nrm = out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6) * 0.6 + [0.0, 1.0, 0.0]
    nrm = np.round(nrm / np.linalg.norm(nrm, axis=1, keepdims=True), 5)
    return indexed_glb(f"env_neu_tree_pack_{key}", "Mesh", pos, nrm, np.array(mesh["uvs"]), np.array(mesh["triangles"]))


# --- Vegetation ------------------------------------------------------------------------------------


def slope_at(grid: np.ndarray, x: float, z: float) -> float:
    def h(px: float, pz: float) -> float:
        return float(bilinear(grid, np.array([px]), np.array([pz]), HALF)[0])
    return math.hypot(h(x + 20.0, z) - h(x - 20.0, z), h(x, z + 20.0) - h(x, z - 20.0)) / 40.0


def scatter(spec: TerrainMap) -> dict[str, list[tuple[float, float, float, float, float]]]:
    rng = np.random.default_rng(spec.seed)
    slope_z, slope_x = np.gradient(spec.grid, WORLD / (CHUNKS * CELLS))
    steep = np.hypot(slope_x, slope_z)
    out = {}
    for index, (key, (count, low, high)) in enumerate(spec.trees.items()):
        x, z = rng.uniform(-2700.0, 2700.0, (2, count * 60))
        height = bilinear(spec.grid, x, z, HALF)
        woods = wave_noise(x, z, spec.seed + 10 + index // 2, 700.0)
        keep = (woods > 1.0 - spec.forest) & (bilinear(steep, x, z, HALF) < 0.32) & (height < spec.max_tree_height)
        for px, pz in aa_sites(spec):
            keep &= np.hypot(x - px, z - pz) > 45.0
        chosen = np.flatnonzero(keep)[:count]
        if len(chosen) < count:
            raise RuntimeError(f"{spec.key}/{key}: placed {len(chosen)} of {count}")
        yaw, size = rng.uniform(0.0, 360.0, count), rng.uniform(low, high, count)
        out[key] = [(round(float(x[k]), 1), round(float(height[k]) - 0.25, 2), round(float(z[k]), 1),
                     round(float(yaw[n]), 1), round(float(size[n]), 2)) for n, k in enumerate(chosen)]
    return out


def aa_sites(spec: TerrainMap) -> list[tuple[float, float]]:
    """Six level sites for AA guns around the middle of the map, at least 500 m apart."""
    rng = random.Random(spec.seed)
    sites: list[tuple[float, float]] = []
    limit = 0.05
    while len(sites) < 6:
        for _ in range(400):
            x, z = round(rng.uniform(-1000.0, 1000.0)), round(rng.uniform(-1100.0, 700.0))
            if slope_at(spec.grid, x, z) < limit and all(math.hypot(x - a, z - b) > 500.0 for a, b in sites):
                sites.append((float(x), float(z)))
                if len(sites) == 6:
                    break
        limit += 0.02
    return sites


# --- Resources -------------------------------------------------------------------------------------


def ground_material(spec: TerrainMap) -> str:
    params = "".join(f"shader_parameter/{k} = {v}\n" for k, v in spec.material.items())
    return (
        '[gd_resource type="ShaderMaterial" load_steps=3 format=3]\n\n'
        '[ext_resource type="Shader" path="res://assets/env/shared/terrain/env_neu_photo_ground.gdshader" id="1_ground"]\n'
        f'[ext_resource type="Texture2D" path="res://{albedo_path(spec.key)}" id="2_albedo"]\n\n[resource]\n'
        f'resource_name = "env_neu_{spec.key}_ground"\nshader = ExtResource("1_ground")\n'
        f'shader_parameter/albedo_map = ExtResource("2_albedo")\n{params}'
    )


def tree_material() -> str:
    return (
        '[gd_resource type="StandardMaterial3D" load_steps=2 format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://{TREES}/env_neu_tree_pack_atlas.png" id="1_atlas"]\n\n[resource]\n'
        'resource_name = "env_neu_tree_pack_material"\ntransparency = 2\nalpha_scissor_threshold = 0.4\ncull_mode = 2\n'
        'specular_mode = 2\nalbedo_color = Color(1.4, 1.4, 1.3, 1)\nalbedo_texture = ExtResource("1_atlas")\nroughness = 1.0\n'
    )


def ground_grid(grid: np.ndarray) -> np.ndarray:
    """Height of the ground on a 30 m grid over the flying area."""
    axis = np.linspace(-FLOOR_HALF, FLOOR_HALF, int(2 * FLOOR_HALF / RELIEF_CELL) + 1)
    x, z = np.meshgrid(axis, axis)
    return np.round(bilinear(grid, x, z, HALF), 1)


def height_resource(floor: np.ndarray, cell: float) -> str:
    """A TerrainFloorDef over the flying area."""
    values = ", ".join(f"{v:g}" for v in floor.ravel())
    return (
        '[gd_resource type="Resource" script_class="TerrainFloorDef" load_steps=2 format=3]\n\n'
        '[ext_resource type="Script" path="res://src/data/terrain_floor_def.gd" id="1_floor"]\n\n[resource]\n'
        f'script = ExtResource("1_floor")\norigin = Vector2({-FLOOR_HALF:g}, {-FLOOR_HALF:g})\ncell_size = {cell}\n'
        f"columns = {floor.shape[1]}\nheights = PackedFloat32Array({values})\n"
    )


# Height (m) at which a fight begins in the slim version (M8-101, docs/17-flight-physics.md §10).
MEETING_HEIGHTS: dict[str, float] = {"green_plateau": 4500.0, "death_valley": 6000.0}


def skirmish_resource(spec: TerrainMap) -> str:
    """SkirmishMapDef: the opening positions of the test flight map, AA guns on level ground."""
    sites = ", ".join(f"{x:g}, {float(bilinear(spec.grid, np.array([x]), np.array([z]), HALF)[0]):.2f}, {z:g}"
                      for x, z in aa_sites(spec))
    return (
        '[gd_resource type="Resource" script_class="SkirmishMapDef" load_steps=3 format=3]\n\n'
        '[ext_resource type="Script" path="res://src/data/skirmish_map_def.gd" id="1_def"]\n'
        f'[ext_resource type="Texture2D" path="res://assets/ui/maps/ui_neu_map_{spec.key}.jpg" id="2_picture"]\n\n[resource]\n'
        f'script = ExtResource("1_def")\nid = &"{spec.key}"\nname_key = "MAP_{spec.key.upper()}"\n'
        'picture = ExtResource("2_picture")\n'
        f'map_path = "res://content/maps/{spec.key}/map.tscn"\nplayer_spawn = Vector2(0, 1200)\nplayer_heading = 0.0\n'
        "enemy_spawn = Vector2(0, -900)\nenemy_heading = 180.0\n"
        f"meeting_height = {MEETING_HEIGHTS[spec.key]:.1f}\narena_center = Vector2(0, 0)\n"
        f"aa_positions = PackedVector3Array({sites})\n"
    )


def map_text(spec: TerrainMap, mission: iv.MapSpec | None = None) -> str:
    """Scene of the map; with `mission` the scene of a mission on it, with its markers and light."""
    def height(x: float, z: float) -> float:
        return float(bilinear(spec.grid, np.array([x]), np.array([z]), HALF)[0])

    trees = scatter(spec) if mission is None else mission_trees(spec, mission)
    scene = mission or iv.MapSpec(spec.key, spec.title, "day", [])
    scene.landmark_height_m = float(spec.grid.max())
    site = iv.Site(spec.key, "tree_pack", TREES, lambda ci, cj: chunk_path(spec.key, ci, cj), [],
                   f"assets/env/{spec.key}/terrain/env_neu_{spec.key}_ground.tres", {"day": spec.lighting, "dusk": gb.LIGHTING["dusk"]},
                   height, height, list(trees), set())
    text = iv.map_scene(scene, trees, site)
    floor = f'[ext_resource type="Resource" path="res://content/maps/{spec.key}/flight_floor.tres" id="floor_r"]\n'
    floor += f'[ext_resource type="Resource" path="res://content/maps/{spec.key}/relief.tres" id="relief_r"]\n\n'
    text = text.replace("\n\n[sub_resource", "\n" + floor + "[sub_resource", 1)
    return text.replace("metadata/biome", 'metadata/flight_floor = ExtResource("floor_r")\nmetadata/relief = ExtResource("relief_r")\nmetadata/biome', 1)


# --- Mission maps (M8-34) --------------------------------------------------------------------------

LANE_CLEARANCE = 14.0  # no trees on the way of a convoy
CONVOY_VALLEY = [(800.0, -1950.0), (650.0, -1500.0), (520.0, -1000.0), (450.0, -500.0), (620.0, -100.0), (700.0, 300.0),
                 (600.0, 800.0)]


def mission_maps() -> dict[str, list[iv.MapSpec]]:
    """Missions flown on the terrain maps: map key -> scenes with markers and lanes."""
    ground, air, area = iv.ground, iv.air, iv.area
    return {
        "green_plateau": [
            iv.MapSpec("m21", "M21PlateauDepotMap", "day", [
                iv.player(-100.0, 1700.0, 0.0),
                ground("Depots", "depots", -1100.0, -1450.0, 120.0),
                ground("FuelTanks", "fuel_tanks", -820.0, -1720.0, 40.0),
                ground("AaRim", "aa_rim", -330.0, -1250.0, 170.0),
                ground("AaDepot", "aa_depot", -1100.0, -1450.0, 330.0),
                area("AreaDepot", "area_depot", -1050.0, -1500.0, 500.0),
                air("SpawnRedFighters", "spawn_red_fighters", 1700.0, -1700.0, 225.0),
            ]),
            iv.MapSpec("m22", "M22PlateauShieldMap", "dusk", [
                iv.player(-160.0, 860.0, 0.0),
                ground("DepotAsset", "depot_asset", -160.0, 560.0, 0.0, 0, 0.0),
                area("AreaDepot", "area_depot", -160.0, 560.0, 300.0, 0),
                air("SpawnWaveNorth", "spawn_wave_north", 200.0, -1900.0, 193.0),
                air("SpawnEscortNorth", "spawn_escort_north", 420.0, -1950.0, 193.0),
                air("SpawnWaveWest", "spawn_wave_west", -1950.0, -1250.0, 137.0),
                air("SpawnEscortWest", "spawn_escort_west", -1950.0, -1450.0, 137.0),
                air("SpawnWatcher", "spawn_watcher", 1100.0, -700.0, 270.0),
            ]),
        ],
        "death_valley": [
            iv.MapSpec("m23", "M23ValleyConvoyMap", "dusk", [
                iv.player(450.0, 1850.0, 0.0),
                ground("ConvoyStart", "convoy_start", *CONVOY_VALLEY[0], 0.0, 1, 195.0),
                area("AreaExitSouth", "area_exit_south", *CONVOY_VALLEY[-1], 130.0),
                area("AreaConvoy", "area_convoy", 550.0, -500.0, 900.0),
                ground("AaNorth", "aa_north", 380.0, -1250.0, 40.0),
                ground("AaSouth", "aa_south", 480.0, 420.0, 40.0),
                air("SpawnRedFighters", "spawn_red_fighters", -1700.0, -1700.0, 135.0),
            ], [("LaneConvoy", "lane_convoy_curve", "lane_convoy", 1, CONVOY_VALLEY)]),
            iv.MapSpec("m24", "M24ValleyReconMap", "day", [
                iv.player(-200.0, 1700.0, 0.0),
                ground("RadarNorth", "radar_north", 700.0, -1700.0, 0.0),
                ground("SamNorth", "sam_north", -520.0, -1470.0, 0.0),
                ground("CampWest", "camp_west", -1850.0, -250.0, 0.0),
                ground("AaWest", "aa_west", -1780.0, -90.0, 40.0),
                ground("DepotCentre", "depot_centre", 350.0, -300.0, 0.0),
                ground("AaCentre", "aa_centre", 480.0, -160.0, 40.0),
                ground("FuelEast", "fuel_east", 1750.0, -220.0, 35.0),
                area("TargetRadar", "target_radar", 700.0, -1700.0, 60.0),
                area("TargetCamp", "target_camp", -1850.0, -250.0, 60.0),
                area("TargetDepot", "target_depot", 350.0, -300.0, 60.0),
                area("TargetFuel", "target_fuel", 1750.0, -220.0, 60.0),
                air("SpawnWatcher", "spawn_watcher", 1200.0, -1000.0, 225.0),
            ]),
        ],
    }


def mission_trees(spec: TerrainMap, mission: iv.MapSpec) -> dict[str, list[tuple[float, float, float, float, float]]]:
    """The woods of the map without the trees on unit sites and convoy lanes."""
    keep_out = iv.marker_clearances(mission.markers)
    for _node, _curve, _marker, _team, points in mission.lanes:
        keep_out += [(x, z, LANE_CLEARANCE) for x, z in gb.polyline_points(points, 10.0)]
    return {key: [tree for tree in items if all(math.hypot(tree[0] - x, tree[2] - z) > r for x, z, r in keep_out)]
            for key, items in scatter(spec).items()}


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    tree_mat = f"{TREES}/env_neu_tree_pack_material.tres"
    out[tree_mat] = tree_material().encode()
    for key, mesh in json.loads((SOURCE / "env_neu_tree_pack.json").read_text(encoding="utf-8")).items():
        out[f"{TREES}/props/env_neu_tree_pack_{key}.glb"] = tree_glb(key, mesh)
    for spec in maps():
        spec.grid = vertex_grid(spec)
        for ci in range(CHUNKS):
            for cj in range(CHUNKS):
                out[chunk_path(spec.key, ci, cj)] = terrain_chunk(spec, ci, cj)
        out[f"assets/env/{spec.key}/terrain/env_neu_{spec.key}_ground.tres"] = ground_material(spec).encode()
        out[f"content/maps/{spec.key}/flight_floor.tres"] = height_resource(flight_floor(spec.grid), FLOOR_CELL).encode()
        out[f"content/maps/{spec.key}/relief.tres"] = height_resource(ground_grid(spec.grid), RELIEF_CELL).encode()
        out[f"content/maps/{spec.key}/skirmish.tres"] = skirmish_resource(spec).encode()
        out[f"content/maps/{spec.key}/map.tscn"] = map_text(spec).encode()
        for mission in mission_maps()[spec.key]:
            out[f"content/missions/{mission.mission}/map.tscn"] = map_text(spec, mission).encode()
    return out


def write(files: dict[str, bytes], check: bool) -> int:
    failed = False
    for rel, data in files.items():
        path = ROOT / rel
        if check:
            if not path.is_file() or path.read_bytes() != data:
                print(f"{rel}: differs from generator output (regenerate it)")
                failed = True
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        settings = path.with_name(path.name + ".import")
        if path.suffix == ".glb" and not settings.is_file():
            ground = f"{path.parent.relative_to(ROOT)}/{path.stem.rsplit('_terrain_', 1)[0]}_ground.tres"
            settings.write_text(import_text(f"{TREES}/env_neu_tree_pack_material.tres" if TREES in rel else ground),
                                encoding="utf-8")
    return 1 if failed else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    parser.add_argument("--extract", nargs=3, type=Path, metavar="GLB", help="reduce the three original models")
    args = parser.parse_args()
    if args.extract:
        extract_green_plateau(args.extract[0])
        extract_death_valley(args.extract[1])
        extract_trees(args.extract[2])
    return write(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
