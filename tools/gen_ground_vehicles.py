#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Vehicles of both clans from the owner's models (M8-65), light enough for a phone.

The source files (2 MB, 20,000 to 37,000 triangles each) are not in the repository; `ASSETS_LICENSES.md` names them.
For every type two files are written to `assets/ground/vehicles/<type>/`:

  gu_neu_<type>.glb        near model, at most NEAR_BUDGET triangles, node `Hull` and, where it turns, `Turret`
  gu_neu_<type>_lod1.glb   far model of one mesh `Hull`, at most FAR_BUDGET triangles

Both have one surface without a texture. The vertex colour is the colour of the source (sRGB); its alpha says how much
of the clan's camouflage covers it (assets/palette/pal_neu_vehicle.gdshader). Origin on the ground, forward = -Z.

Triangles that nobody can see from outside are dropped first, then each material is simplified by its own share.

Usage:
  gen_ground_vehicles.py --source DIR [--only TYPE]   write the models (numpy, scipy, Pillow, fast-simplification)
  gen_ground_vehicles.py --check                      size, budget and contract of the committed files, no libraries
"""

from __future__ import annotations

import argparse
import io
import json
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = "assets/ground/vehicles"
NEAR_BUDGET = 5200
FAR_BUDGET = 1100
MATERIAL = "mat_vehicle"
# Metres per unit of the texture coordinate that carries the height.
HEIGHT_UNIT = 8.0


@dataclass(frozen=True)
class Vehicle:
    """`length` in metres, gun included, scales the source to the size of the real thing (0 = as it is), so that a truck
    stays smaller than a battle tank whatever the units of its file (M8-67). Parts of the source that begin above
    `turret_from` metres become the node `Turret`, which turns around (0, turret_z) of the source (forward = +Z)."""

    source: str
    length: float = 0.0
    turret_from: float = 0.0
    turret_z: float = 0.0
    # A gun turret without a hull stands on a concrete ring of this height.
    ring: float = 0.0
    # Part of the near budget: long guns and flails need more, plain trucks less.
    budget: int = NEAR_BUDGET
    # Points closer than this (m) become one in the near model; sources made of many loose parts need it.
    weld: float = 1e-5


VEHICLES: dict[str, Vehicle] = {
    "aa_tank": Vehicle("anti-aircraft-tank", turret_from=1.75, turret_z=-0.55),
    "amphibious_tank": Vehicle("amphibious-light-tank", length=6.9),
    "recon_tank": Vehicle("light-recon-tank", length=6.4),
    "battle_tank": Vehicle("modern-main-battle-tank", length=9.9),
    "heavy_tank": Vehicle("heavy-breakthrough-tank", length=9.9),
    "tank_destroyer": Vehicle("tank-destroyer", length=9.0),
    "howitzer": Vehicle("self-propelled-howitzer", length=10.4),
    "flail_tank": Vehicle("flail-mine-clearing-tank", length=8.2),
    "line_tank": Vehicle("line-tank", length=9.8, weld=0.006),
    "siege_tank": Vehicle("siege-tank", length=8.5, weld=0.006),
    "assault_gun": Vehicle("assault-gun", length=9.0, weld=0.006),
    "apc": Vehicle("armored-personnel-carrier", length=6.6),
    "truck": Vehicle("army-cargo-truck", length=5.8),
    "armoured_car": Vehicle("armored-black-suv", length=4.9),
    "gun_turret": Vehicle("modern-tank-turret", length=9.0, ring=1.6, budget=3600),
}

# Colour (sRGB, 0-1) and camouflage share of the materials of the untextured sources, and the part of the triangle
# budget that a triangle of the source is worth: tracks and wheels are half of the source and hardly seen.
LOOK: dict[str, tuple[tuple[float, float, float], float, float]] = {
    "Paint": ((0.62, 0.62, 0.62), 1.0, 1.0),
    "Steel": ((0.25, 0.25, 0.26), 0.0, 0.55),
    "Track": ((0.17, 0.16, 0.15), 0.0, 0.22),
    "Rubber": ((0.12, 0.12, 0.12), 0.0, 0.25),
    "Gun": ((0.22, 0.23, 0.24), 0.0, 1.0),
    "Lens": ((0.10, 0.20, 0.26), 0.0, 1.0),
    "Lamp": ((0.85, 0.80, 0.62), 0.0, 0.3),
    "Radar": ((0.45, 0.47, 0.46), 0.35, 1.0),
    "Wood": ((0.45, 0.32, 0.19), 0.0, 1.0),
    "Chain": ((0.30, 0.27, 0.24), 0.0, 0.3),
    "Marker": ((0.65, 0.12, 0.08), 0.0, 1.0),
}
LINK = "\n".join([
    "_subresources={", '"materials": {', '"mat_vehicle": {', '"use_external/enabled": true,',
    '"use_external/fallback_path": "res://assets/palette/pal_neu_vehicle_red.tres",',
    '"use_external/path": "res://assets/palette/pal_neu_vehicle_red.tres"', "}", "}", "}"])
CONCRETE = (0.56, 0.55, 0.51)


# --- Reading the source ---------------------------------------------------------------------------------


def read_source(path: Path):  # type: ignore[no-untyped-def]
    """[(material name, corners (n, 3, 3), corner colours (n, 3, 4) or None)] in the units of the file."""
    import numpy as np
    from PIL import Image

    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    blob = data[28 + size:]
    kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

    def values(index: int):  # type: ignore[no-untyped-def]
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        kind = np.dtype(kinds[acc["componentType"]])
        row = kind.itemsize * width[acc["type"]]
        step = view.get("byteStride") or row
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        raw = np.frombuffer(blob, np.uint8, count=step * (acc["count"] - 1) + row, offset=start)
        rows = np.lib.stride_tricks.as_strided(raw, (acc["count"], row), (step, 1)).copy()
        return rows.view(kind).reshape(acc["count"], width[acc["type"]])

    out = []
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            points = values(prim["attributes"]["POSITION"]).astype(float)
            faces = values(prim["indices"]).ravel().astype(int).reshape(-1, 3)
            material = doc["materials"][prim["material"]]
            name = material.get("name") or ""
            colours = None
            if name == "":
                image = doc["images"][doc["textures"][
                    material["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]
                view = doc["bufferViews"][image["bufferView"]]
                begin = view.get("byteOffset", 0)
                picture = np.asarray(Image.open(io.BytesIO(blob[begin:begin + view["byteLength"]])).convert("RGB"))
                uv = values(prim["attributes"]["TEXCOORD_0"])[faces]
                # A little inside the triangle, so that a corner does not take the colour beyond a seam.
                uv = (uv * 0.8 + uv.mean(1, keepdims=True) * 0.2) % 1.0
                rows, columns = picture.shape[:2]
                rgb = picture[(uv[..., 1] * (rows - 1)).astype(int), (uv[..., 0] * (columns - 1)).astype(int)] / 255.0
                colours = np.concatenate([rgb, np.ones(rgb.shape[:2] + (1,))], axis=2)
            out.append((name, points[faces], colours))
    return out


def seen(tris, views: int = 10, size: int = 420):  # type: ignore[no-untyped-def]
    """True for every triangle that is visible from above or from the side in at least one of many views."""
    import numpy as np

    spots = [(a / 10, b / 10) for a in range(11) for b in range(11 - a)]
    samples = np.concatenate([tris[:, 0] * (1 - u - v) + tris[:, 1] * u + tris[:, 2] * v for u, v in spots])
    owner = np.tile(np.arange(len(tris)), len(spots))
    extent = np.ptp(tris.reshape(-1, 3), axis=0).max()
    out = np.zeros(len(tris), bool)
    for lift in (-6.0, 12.0, 35.0, 62.0, 90.0):
        for turn in range(1 if lift == 90.0 else views):
            a, b = np.radians(360.0 * turn / views + 7.0), np.radians(lift)
            forward = np.array([np.cos(b) * np.sin(a), np.sin(b), np.cos(b) * np.cos(a)])
            right = np.array([np.cos(a), 0.0, -np.sin(a)])
            up = np.cross(forward, right)
            x = ((samples @ right) / extent * size * 0.62 + size / 2).astype(int).clip(0, size - 1)
            y = ((samples @ up) / extent * size * 0.62 + size / 2).astype(int).clip(0, size - 1)
            depth = samples @ forward
            front = np.full(size * size, -1e9)
            np.maximum.at(front, y * size + x, depth)
            out[owner[depth > front[y * size + x] - 0.012 * extent]] = True
    return out


# --- Simplifying ----------------------------------------------------------------------------------------


def components(tris):  # type: ignore[no-untyped-def]
    """Number of the connected part of every triangle."""
    import numpy as np
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    points, index = np.unique(tris.reshape(-1, 3).round(4), axis=0, return_inverse=True)
    faces = index.reshape(-1, 3)
    links = coo_matrix((np.ones(len(faces) * 2), (faces[:, [0, 1]].T.ravel(), faces[:, [1, 2]].T.ravel())),
                       shape=(len(points),) * 2)
    return connected_components(links, directed=False)[1][faces[:, 0]]


def simplify(tris, wanted: int, weld: float = 1e-5):  # type: ignore[no-untyped-def]
    """`weld` = points closer than this become one, which also closes the gaps between loose pieces."""
    import fast_simplification
    import numpy as np

    if len(tris) <= wanted or wanted < 4:
        return tris
    points, index = np.unique((tris.reshape(-1, 3) / weld).round() * weld, axis=0, return_inverse=True)
    faces = index.reshape(-1, 3)
    faces = faces[(faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])]
    if len(faces) <= wanted:
        return points[faces]
    new_points, new_faces = fast_simplification.simplify(points.astype(np.float32), faces.astype(np.int32),
                                                         target_count=wanted, agg=4)
    if weld > 0.001 and len(new_faces) > wanted * 1.1 and weld < 0.6:
        # Loose surfaces keep their borders: join more of the points.
        return simplify(tris, wanted, weld * 1.3)
    return new_points[new_faces].astype(float)


def without_small_parts(tris, smallest: float):  # type: ignore[no-untyped-def]
    import numpy as np

    part = components(tris)
    keep = np.zeros(len(tris), bool)
    for number in np.unique(part):
        mine = part == number
        if np.ptp(tris[mine].reshape(-1, 3), axis=0).max() >= smallest:
            keep |= mine
    return tris[keep]


def solid_tracks(tris):  # type: ignore[no-untyped-def]
    """One plain body per side instead of links, wheels and gaps (far model)."""
    import numpy as np
    from scipy.spatial import ConvexHull

    out = []
    side = tris[..., 0].mean(1) > 0.0
    for mine in (side, ~side):
        points = tris[mine].reshape(-1, 3)
        hull = ConvexHull(points)
        corners = points[hull.simplices]
        outward = np.einsum("ij,ij->i", np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]),
                            hull.equations[:, :3]) > 0.0
        corners[~outward] = corners[~outward][:, ::-1]
        out.append(simplify(corners, 60, 0.02))
    return np.concatenate(out)


def reduced(groups, budget: int, smallest: float, weld: float = 1e-5):  # type: ignore[no-untyped-def]
    """Groups (name, triangles, colours) brought to `budget` triangles in all, each by the worth of its material.
    A group "<material>_plain" is simple already (tools/blend_to_vehicle.py) and stays as it is."""
    import numpy as np
    from scipy.spatial import cKDTree

    kept = [(name, without_small_parts(tris, smallest) if name else tris, colours) for name, tris, colours in groups]
    plain = [name.endswith("_plain") for name, _, _ in kept]
    worth = [0.0 if fixed else len(tris) * (LOOK[name.split("_")[0]][2] if name else 1.0)
             for fixed, (name, tris, _) in zip(plain, kept)]
    share = min(1.0, (budget - sum(len(tris) for fixed, (_, tris, _) in zip(plain, kept) if fixed)) / sum(worth))
    out = []
    for (name, tris, colours), weight, fixed in zip(kept, worth, plain):
        small = tris if fixed else simplify(tris, int(weight * share), weld)
        if len(small) == 0:
            continue
        if name:
            rgb, paint, _ = LOOK[name.split("_")[0]]
            corner = np.tile(np.array([*rgb, paint]), (len(small), 3, 1))
        else:
            spots = [(u, v) for u in (0.15, 0.4, 0.7) for v in (0.15, 0.4) if u + v < 1.0]
            where = np.concatenate([tris[:, 0] * (1 - u - v) + tris[:, 1] * u + tris[:, 2] * v for u, v in spots])
            tint = np.concatenate([colours[:, 0] * (1 - u - v) + colours[:, 1] * u + colours[:, 2] * v
                                   for u, v in spots])
            inside = small * 0.7 + small.mean(1, keepdims=True) * 0.3
            corner = tint[cKDTree(where).query(inside.reshape(-1, 3), k=6)[1]].mean(1).reshape(-1, 3, 4)
        out.append((small, corner))
    return np.concatenate([a for a, _ in out]), np.concatenate([b for _, b in out])


def textured_paint(corner, tris):  # type: ignore[no-untyped-def]
    """Camouflage share of a textured vehicle: its body, not the tyres, the windows and everything below the axles."""
    import numpy as np

    rgb = corner[..., :3]
    bright = rgb.max(-1)
    height = tris[..., 1] / tris[..., 1].max()
    body = np.clip((bright - 0.13) / 0.07, 0.0, 1.0) * np.clip((height - 0.2) / 0.08, 0.0, 1.0)
    corner = corner.copy()
    # The camouflage takes the light and shade of the picture, brought to the brightness of plain paint.
    typical = np.median(bright[body > 0.5])
    corner[..., :3] = np.where(body[..., None] > 0.5, (bright / typical * 0.62).clip(0.2, 1.0)[..., None], rgb)
    corner[..., 3] = body
    return corner


def corner_normals(tris):  # type: ignore[no-untyped-def]
    """Smooth across gentle edges, hard across sharp ones."""
    import numpy as np

    face = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    unit = face / (np.linalg.norm(face, axis=1, keepdims=True) + 1e-12)
    _, index = np.unique(tris.reshape(-1, 3).round(4), axis=0, return_inverse=True)
    index = index.ravel()
    order = np.argsort(index, kind="stable")
    bounds = np.r_[0, np.flatnonzero(np.diff(index[order])) + 1, len(order)]
    out = np.repeat(unit, 3, axis=0)
    for a, b in zip(bounds, bounds[1:]):
        corners = order[a:b]
        faces = corners // 3
        close = (unit[faces] @ unit[faces].T) > 0.72
        total = close @ face[faces]
        out[corners] = total / (np.linalg.norm(total, axis=1, keepdims=True) + 1e-12)
    return out.reshape(-1, 3, 3)


# --- Writing ----------------------------------------------------------------------------------------------


def write_glb(name: str, parts) -> bytes:  # type: ignore[no-untyped-def]
    """`parts`: (node name, triangles, corner colours, translation)."""
    import numpy as np

    buffer = bytearray()
    views: list[dict] = []
    accessors: list[dict] = []

    def add(array, kind: str, component: int, target: int, **extra) -> int:  # type: ignore[no-untyped-def]
        while len(buffer) % 4:
            buffer.append(0)
        data = array.tobytes()
        views.append({"buffer": 0, "byteOffset": len(buffer), "byteLength": len(data), "target": target})
        buffer.extend(data)
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(array), "type": kind,
                          **extra})
        return len(accessors) - 1

    meshes, nodes = [], [{"name": name, "children": list(range(1, len(parts) + 1))}]
    for node_name, tris, colours, at in parts:
        rows = np.concatenate([tris.reshape(-1, 3).round(4), corner_normals(tris).reshape(-1, 3).round(3),
                               (colours.reshape(-1, 4) * 255).round()], axis=1)
        unique, index = np.unique(rows, axis=0, return_inverse=True)
        where = unique[:, :3].astype("<f4")
        attributes = {
            "POSITION": add(where, "VEC3", 5126, 34962, min=[float(v) for v in where.min(0)],
                            max=[float(v) for v in where.max(0)]),
            "NORMAL": add(unique[:, 3:6].astype("<f4"), "VEC3", 5126, 34962),
            "COLOR_0": add(unique[:, 6:].astype("u1"), "VEC4", 5121, 34962, normalized=True),
            # Height above the ground, for the dust; a turret does not know it from its own points.
            "TEXCOORD_0": add(np.stack([(where[:, 1] + at[1]) / HEIGHT_UNIT, where[:, 0] * 0.0], 1).astype("<f4"),
                              "VEC2", 5126, 34962),
        }
        meshes.append({"name": node_name, "primitives": [{
            "attributes": attributes, "indices": add(index.ravel().astype("<u2"), "SCALAR", 5123, 34963),
            "material": 0}]})
        nodes.append({"name": node_name, "mesh": len(meshes) - 1, "translation": [round(float(v), 4) for v in at]})
    doc = {
        "asset": {"version": "2.0", "generator": "skies-of-clans tools/gen_ground_vehicles.py"},
        "scene": 0, "scenes": [{"name": name, "nodes": [0]}], "nodes": nodes, "meshes": meshes,
        "materials": [{"name": MATERIAL}], "accessors": accessors, "bufferViews": views,
        "buffers": [{"byteLength": len(buffer)}],
    }
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    buffer.extend(b"\0" * (-len(buffer) % 4))
    return (struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(buffer)) + struct.pack("<I4s", len(text), b"JSON")
            + text + struct.pack("<I4s", len(buffer), b"BIN\0") + bytes(buffer))


def concrete_ring(height: float):  # type: ignore[no-untyped-def]
    """Eight-sided gun position with sloped sides, open earthwork around it."""
    import numpy as np

    out = []
    rings = [(3.6, 0.0), (3.0, height * 0.72), (2.2, height), (0.0, height)]
    for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
        for k in range(8):
            a, b = np.radians(45.0 * k + 22.5), np.radians(45.0 * k + 67.5)
            p = [np.array([r * np.sin(t), y, r * np.cos(t)]) for r, y, t in
                 ((r0, y0, a), (r0, y0, b), (r1, y1, b), (r1, y1, a))]
            out += [(p[0], p[1], p[2])] + ([(p[0], p[2], p[3])] if r1 > 0.0 else [])
    tris = np.array(out)
    colours = np.tile(np.array([*CONCRETE, 0.0]), (len(tris), 3, 1))
    colours[tris[..., 1] < 0.1, :3] *= 0.7
    return tris, colours


def build(kind: str, vehicle: Vehicle, folder: Path) -> dict[str, bytes]:
    import numpy as np

    groups = read_source(folder / f"{vehicle.source}.glb")
    everything = np.concatenate([tris for _, tris, _ in groups])
    low, high = everything.reshape(-1, 3).min(0), everything.reshape(-1, 3).max(0)
    scale = vehicle.length / (high[2] - low[2]) if vehicle.length else 1.0
    middle = np.array([0.0, low[1], 0.0])
    if vehicle.length and not vehicle.ring:
        # The middle between the tracks: a long gun does not move the hull off its place.
        base = [tris for name, tris, _ in groups if name.startswith("Track")] or [everything]
        corners = np.concatenate(base).reshape(-1, 3)
        middle[[0, 2]] = (corners.min(0)[[0, 2]] + corners.max(0)[[0, 2]]) / 2
    # Forward is -Z in the game: half a turn about the vertical axis.
    turn = np.array([-scale, scale, -scale])
    visible = seen(everything)
    moved, start = [], 0
    for name, tris, colours in groups:
        mine = visible[start:start + len(tris)]
        start += len(tris)
        if mine.any():
            moved.append((name, (tris[mine] - middle) * turn, None if colours is None else colours[mine]))
    lift = -low[1] * scale
    out: dict[str, bytes] = {}
    near = 0.10 if vehicle.weld < 0.001 else 0.25
    for suffix, budget, smallest, weld in (("", vehicle.budget, near, vehicle.weld), ("_lod1", FAR_BUDGET, 0.55, 0.05)):
        extra = []
        if vehicle.ring:
            ring, ring_colours = concrete_ring(vehicle.ring)
            extra = [("Hull", ring, ring_colours, (0.0, 0.0, 0.0))]
        shapes = moved
        if suffix and moved[0][0]:
            shapes = [(n, solid_tracks(t) if n.startswith("Track") else t, c) for n, t, c in moved
                      if n not in ("Rubber", "Lamp", "Lens", "Chain", "Steel_plain")]
        pieces = [("Hull", shapes, (0.0, 0.0, 0.0))]
        if vehicle.turret_from:
            top, bottom = [], []
            for name, tris, colours in shapes:
                part = components(tris)
                above = np.array([tris[part == n][..., 1].min() - lift >= vehicle.turret_from
                                  for n in range(part.max() + 1)])[part]
                if above.any():
                    top.append((name, tris[above], None))
                if (~above).any():
                    bottom.append((name, tris[~above], None))
            pivot = np.array([0.0, vehicle.turret_from + lift, -vehicle.turret_z])
            pieces = [("Hull", bottom, (0.0, 0.0, 0.0)),
                      ("Turret", [(n, t - pivot, c) for n, t, c in top], tuple(pivot))]
        elif vehicle.ring:
            pieces = [("Turret", shapes, (0.0, vehicle.ring, 0.0))]
        counts = [sum(len(t) for _, t, _ in groups_) for _, groups_, _ in pieces]
        left = budget - sum(len(t) for _, t, _, _ in extra)
        parts = list(extra)
        for (node, piece, at), count in zip(pieces, counts):
            # The turret is what one looks at: a larger share than its triangles.
            part_budget = left if len(pieces) == 1 else int(left * (0.45 if node == "Turret" else 0.55))
            tris, colours = reduced(piece, part_budget, smallest, weld)
            if piece[0][0] == "":
                colours = textured_paint(colours, tris)
            parts.append((node, tris, colours, at))
        if suffix:
            joined = np.concatenate([t + np.array(at) for _, t, _, at in parts])
            parts = [("Hull", joined, np.concatenate([c for _, _, c, _ in parts]), (0.0, 0.0, 0.0))]
        name = f"gu_neu_{kind}{suffix}"
        out[f"{OUT}/{kind}/{name}.glb"] = write_glb(name, parts)
    return out


# --- Check --------------------------------------------------------------------------------------------------


def inspect(data: bytes) -> tuple[int, list[str], list[float], list[float]]:
    """(triangles, mesh nodes, lowest corner, highest corner) of a written file."""
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    tris, names, low, high = 0, [], [1e9] * 3, [-1e9] * 3
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        names.append(node["name"])
        at = node.get("translation", [0.0, 0.0, 0.0])
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            tris += doc["accessors"][prim["indices"]]["count"] // 3
            box = doc["accessors"][prim["attributes"]["POSITION"]]
            low = [min(a, b + c) for a, b, c in zip(low, box["min"], at)]
            high = [max(a, b + c) for a, b, c in zip(high, box["max"], at)]
    return tris, names, low, high


def link_material(path: Path) -> None:
    """Godot's import settings: the shared material instead of a copy inside the model."""
    settings = path.with_name(path.name + ".import")
    if settings.exists():
        settings.write_text(settings.read_text().replace("_subresources={}", LINK))


def problems(root: Path = ROOT) -> list[str]:
    out: list[str] = []
    for kind, vehicle in VEHICLES.items():
        for suffix, budget in (("", vehicle.budget), ("_lod1", FAR_BUDGET)):
            path = root / OUT / kind / f"gu_neu_{kind}{suffix}.glb"
            if not path.exists():
                out.append(f"{path.name}: missing")
                continue
            settings = path.with_name(path.name + ".import")
            if settings.exists() and "pal_neu_vehicle_red.tres" not in settings.read_text():
                out.append(f"{settings.name}: write the model again to link its material")
            tris, names, low, high = inspect(path.read_bytes())
            wanted = ["Hull"] + (["Turret"] if not suffix and (vehicle.turret_from or vehicle.ring) else [])
            if names != wanted:
                out.append(f"{path.name}: nodes {names}, expected {wanted}")
            if tris > budget * 1.15:
                out.append(f"{path.name}: {tris} triangles, budget {budget}")
            if abs(low[1]) > 0.12:
                out.append(f"{path.name}: lowest point at {low[1]:.2f} m, not on the ground")
            if not 4.5 <= high[2] - low[2] <= 12.5 or not 2.0 <= high[0] - low[0] <= 9.0:
                out.append(f"{path.name}: {high[0] - low[0]:.1f} x {high[2] - low[2]:.1f} m is no vehicle")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", type=Path, help="folder with the owner's .glb files")
    parser.add_argument("--only", help="one type")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.check:
        if args.source is None:
            parser.error("--source is needed to write the models")
        for kind, vehicle in VEHICLES.items():
            if args.only in (None, kind):
                for path, data in build(kind, vehicle, args.source).items():
                    target = ROOT / path
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(data)
                    link_material(target)
                    print(f"{path}: {inspect(data)[0]} triangles, {len(data) // 1024} KiB")
    found = problems()
    for line in found:
        print(line, file=sys.stderr)
    print("ground vehicles: " + ("OK" if not found else f"{len(found)} problems"))
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
