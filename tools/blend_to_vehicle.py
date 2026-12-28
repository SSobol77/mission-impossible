#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Blender files of the owner's tanks as plain .glb sources for gen_ground_vehicles.py (M8-67).

The Blender files (up to 250 MB) are not in the repository; `ASSETS_LICENSES.md` names them. Their modifiers are applied,
scenery, helpers and tiny parts are left out, every object gets a material of the LOOK table of
gen_ground_vehicles.py, dense objects are thinned out. The result looks along +Z with Y up, in the units of the file.

Usage (needs `bpy`, numpy and fast-simplification; scripts inside the files are never run):
  python3 -I tools/blend_to_vehicle.py TYPE FILE.blend OUT.glb
"""

from __future__ import annotations

import json
import re
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_ground_vehicles import components  # noqa: E402


@dataclass(frozen=True)
class Source:
    """`forward`: direction of the gun in the file. The first rule whose pattern matches "object|material" decides:
    a material of the LOOK table, "" for left out, "Disc:<material>" for road wheels that become plain discs and "Band"
    for a track that becomes one closed belt. Thousands of bolts and links do not survive a phone's budget."""

    forward: str
    rules: tuple[tuple[str, str], ...]
    # Smallest part that is kept, as a share of the length of the vehicle.
    smallest: float = 0.02


SOURCES: dict[str, Source] = {
    "abrams": Source("-y", (
        (r"^Cylinder\.017\|", ""),
        (r"^Cylinder\.0(1[89]|2[0-57-9]|3[0-7]|4\d|5\d)\|", "Band"),
        (r"^Cylinder\.01[01]\|", "Disc:Steel"),
        (r"^Cylinder\.071\|", "Steel"),
        (r"^Cylinder\.(09[2-9]|10\d)\|", "Gun"),
        (r"", "Paint"),
    ), 0.03),
    "assault_gun": Source("-x", (
        (r"^Plane\.00[12]\|", ""),
        (r"^Plane\.0[02]0\|", "Band"),
        (r"^Circle\.0(4[1-5]|5[0-3])\|", "Disc:Steel"),
        (r"^Circle\.0(20|23|11|57)\|", "Gun"),
        (r"", "Paint"),
    )),
    # The small fittings hang on hidden helpers of the rig and have no place without them.
    "tiger": Source("-x", (
        (r"^Track_1", "Band"),
        (r"\|Wheel,Wheel_Rubber", "Disc:Steel"),
        # The gun on its own, so that it keeps its share of the triangles.
        (r"^Tiger_Tank_Main\.002", "Paint_gun"),
        (r"^Tiger_Tank_Main", "Paint"),
        (r"", ""),
    ), 0.04),
}
OBJECT_BUDGET = 9000
TURNS = {"-y": (1, 0, 0, 1), "y": (-1, 0, 0, -1), "-x": (0, -1, 1, 0), "x": (0, 1, -1, 0)}


def outward(tris, centre):  # type: ignore[no-untyped-def]
    import numpy as np

    normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    wrong = np.einsum("ij,ij->i", normal, tris.mean(1) - centre) < 0.0
    tris[wrong] = tris[wrong][:, ::-1]
    return tris


def discs(tris, corners: int = 10):  # type: ignore[no-untyped-def]
    """One plain wheel (axle along X) for every group of touching parts, with a hub that stands out."""
    import numpy as np

    part = components(tris)
    boxes = [(tris[part == n].min((0, 1)), tris[part == n].max((0, 1))) for n in range(part.max() + 1)]
    boxes.sort(key=lambda box: -np.prod(box[1] - box[0] + 1e-6))
    wheels: list[tuple] = []
    for low, high in boxes:
        middle = (low + high) / 2
        reach = np.array([1.0, 0.0, 0.0]) * (high[1] - low[1])
        if not any(((middle >= a - reach) & (middle <= b + reach)).all() for a, b in wheels):
            wheels.append((low, high))
    largest = max(high[1] - low[1] for low, high in wheels)
    out = []
    for low, high in wheels:
        size, middle = high - low, (low + high) / 2
        if size[1] < largest * 0.45 or not 0.8 < size[1] / size[2] < 1.25:
            continue
        rings = []
        for x, r in ((-0.5, 0.0), (-0.5, 0.34), (-0.3, 0.5), (-0.42, 1.0), (0.42, 1.0), (0.3, 0.5), (0.5, 0.34),
                     (0.5, 0.0)):
            turn = np.arange(corners) * 2 * np.pi / corners
            rings.append(middle + np.stack([np.full(corners, x * size[0]), np.cos(turn) * r * size[1] / 2,
                                            np.sin(turn) * r * size[2] / 2], 1))
        for a, b in zip(rings, rings[1:]):
            c, d = np.roll(a, -1, 0), np.roll(b, -1, 0)
            out += [np.stack([a, c, d], 1), np.stack([a, d, b], 1)]
    wheel = np.concatenate(out)
    return wheel[np.linalg.norm(np.cross(wheel[:, 1] - wheel[:, 0], wheel[:, 2] - wheel[:, 0]), axis=1) > 1e-9]


def belt(tris, corners: int = 30):  # type: ignore[no-untyped-def]
    """The track of one side as a closed belt around the outline that it has from the side."""
    import numpy as np
    from scipy.spatial import ConvexHull

    points = tris.reshape(-1, 3)
    left, right = points[:, 0].min(), points[:, 0].max()
    hull = points[:, 1:][ConvexHull(points[:, 1:]).vertices]
    path = np.vstack([hull, hull[:1]])
    way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    at = np.linspace(0.0, way[-1], corners, endpoint=False)
    outer = np.stack([np.interp(at, way, path[:, axis]) for axis in (0, 1)], 1)
    centre = (outer.min(0) + outer.max(0)) / 2
    along = np.roll(outer, -1, 0) - np.roll(outer, 1, 0)
    inwards = np.stack([-along[:, 1], along[:, 0]], 1) / np.linalg.norm(along, axis=1, keepdims=True)
    inwards *= np.where((inwards * (centre - outer)).sum(1, keepdims=True) < 0.0, -1.0, 1.0)
    inner = outer + inwards * 0.045 * np.ptp(outer[:, 0])

    def ring(x: float, line):  # type: ignore[no-untyped-def]
        return np.column_stack([np.full(corners, x), line])

    out = []
    for a, b, facing in ((ring(left, outer), ring(right, outer), 1.0), (ring(left, inner), ring(right, inner), -1.0)):
        c, d = np.roll(a, -1, 0), np.roll(b, -1, 0)
        strip = np.concatenate([np.stack([a, c, d], 1), np.stack([a, d, b], 1)])
        strip = outward(strip, np.array([0.0, *centre]) + strip.mean(1) * np.array([1.0, 0.0, 0.0]))
        out.append(strip if facing > 0.0 else strip[:, ::-1])
    for x in (left, right):
        a, b = ring(x, outer), ring(x, inner)
        c, d = np.roll(a, -1, 0), np.roll(b, -1, 0)
        out.append(outward(np.concatenate([np.stack([a, c, d], 1), np.stack([a, d, b], 1)]),
                           np.array([(left + right) / 2, *centre]) * np.array([1.0, 0.0, 0.0])
                           + np.array([0.0, *centre])))
    return np.concatenate(out)


def parts(kind: str, path: Path):  # type: ignore[no-untyped-def]
    """{material: [triangles (n, 3, 3)]} with Y up and forward = +Z."""
    import bpy
    import fast_simplification
    import numpy as np

    source = SOURCES[kind]
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    for thing in bpy.data.objects:
        for modifier in thing.modifiers:
            modifier.show_viewport = modifier.show_render
            if modifier.type == "SUBSURF":
                modifier.levels = min(modifier.levels, 1)
    graph = bpy.context.evaluated_depsgraph_get()
    found = []
    for thing in bpy.data.objects:
        if thing.type != "MESH":
            continue
        label = f"{thing.name}|{','.join(m.name for m in thing.data.materials if m)}"
        look = next(name for pattern, name in source.rules if re.search(pattern, label))
        if look == "" or thing.hide_render:
            continue
        shape = thing.evaluated_get(graph)
        mesh = shape.to_mesh()
        if mesh is None or len(mesh.polygons) == 0:
            continue
        mesh.calc_loop_triangles()
        points = np.empty(len(mesh.vertices) * 3)
        mesh.vertices.foreach_get("co", points)
        faces = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32)
        mesh.loop_triangles.foreach_get("vertices", faces)
        matrix = np.array(shape.matrix_world)
        points = points.reshape(-1, 3) @ matrix[:3, :3].T + matrix[:3, 3]
        faces = faces.reshape(-1, 3)
        if np.linalg.det(matrix[:3, :3]) < 0.0:
            faces = faces[:, ::-1]
        if len(faces) > OBJECT_BUDGET and not look.startswith(("Band", "Disc")):
            points, faces = fast_simplification.simplify(points.astype(np.float32), faces.copy(),
                                                         target_count=OBJECT_BUDGET, agg=5)
        a, b, c, d = TURNS[source.forward]
        flat = np.stack([points[:, 0] * a + points[:, 1] * b, points[:, 0] * c + points[:, 1] * d, points[:, 2]], 1)
        found.append((label, look, np.stack([flat[:, 0], flat[:, 2], -flat[:, 1]], 1)[faces]))
        shape.to_mesh_clear()
    tracks = [tris for _, look, tris in found if look == "Band"]
    if tracks:
        tracks_all = np.concatenate(tracks)
        side = tracks_all[..., 0].mean(1) > (tracks_all[..., 0].min() + tracks_all[..., 0].max()) / 2
        found = [entry for entry in found if entry[1] != "Band"]
        found += [("belt", "Track_plain", belt(tracks_all[mine])) for mine in (side, ~side)]
    found = [(label, look[5:] + "_plain", discs(tris)) if look.startswith("Disc:") else (label, look, tris)
             for label, look, tris in found]
    length = np.ptp(np.concatenate([t.reshape(-1, 3) for _, _, t in found]), axis=0).max()
    out: dict[str, list] = {}
    for label, look, tris in found:
        size = np.ptp(tris.reshape(-1, 3), axis=0)
        print(f"{label:50} {look:7} {len(tris):6} " + " ".join(
            f"{low:.2f}..{high:.2f}" for low, high in zip(tris.min((0, 1)), tris.max((0, 1)))))
        if size.max() >= source.smallest * length:
            out.setdefault(look, []).append(tris)
    return out


def write(groups, path: Path) -> None:  # type: ignore[no-untyped-def]
    import numpy as np

    blob, views, accessors, prims = bytearray(), [], [], []
    for number, tris in enumerate(groups.values()):
        points, index = np.unique(np.concatenate(tris).reshape(-1, 3).round(5), axis=0, return_inverse=True)
        for array, kind, width in ((points.astype("<f4"), 5126, "VEC3"), (index.ravel().astype("<u4"), 5125, "SCALAR")):
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": array.nbytes})
            accessors.append({"bufferView": len(views) - 1, "componentType": kind, "count": len(array), "type": width})
            blob += array.tobytes()
        prims.append({"attributes": {"POSITION": len(accessors) - 2}, "indices": len(accessors) - 1,
                      "material": number})
    doc = {"asset": {"version": "2.0", "generator": "blend_to_vehicle.py"}, "meshes": [{"primitives": prims}],
           "materials": [{"name": name} for name in groups], "nodes": [{"mesh": 0}], "accessors": accessors,
           "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
                     + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def main() -> int:
    arguments = sys.argv[1:]
    if len(arguments) != 3 or arguments[0] not in SOURCES:
        print(__doc__, file=sys.stderr)
        return 2
    groups = parts(arguments[0], Path(arguments[1]))
    write(groups, Path(arguments[2]))
    print({name: sum(len(t) for t in tris) for name, tris in groups.items()})
    return 0


if __name__ == "__main__":
    sys.exit(main())
