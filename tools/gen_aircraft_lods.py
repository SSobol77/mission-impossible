#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the LOD1 and wreck-chunk models of every aircraft from its LOD0 (M4-10).

Reads each committed `assets/aircraft/<team>/<role>_t<n>/ac_<tm>_<role>_t<n>.glb` (built by
tools/gen_placeholder_models.py + tools/sky_art.py) and writes next to it:

  ac_<tm>_<role>_t<n>_lod1.glb   `Body` and the `Propeller*` nodes simplified by vertex clustering to
                                 at most 600 triangles in total (art bible §4), same `prop_spin`
  ac_<tm>_<role>_t<n>_wreck.glb  `Chunk1..4` (forward fuselage, rear fuselage, left wing, right
                                 wing), each clustered to at most 150 triangles, recoloured to the
                                 charred palette rows (variant 6) and centred on its own origin

Vertex clustering: positions are snapped to a cubic grid, each cell's vertices merge into their
mean, collapsed triangles are dropped and the cell size is the smallest (binary search) that meets
the budget. Faces keep their palette colour; normals are recomputed flat. The output depends only
on the LOD0 bytes, so it is deterministic.

Usage:
  gen_aircraft_lods.py            write all LOD1 and wreck files
  gen_aircraft_lods.py --check    exit 1 if a committed file differs from the generator
"""

from __future__ import annotations

import argparse
import json
import math
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_placeholder_models import (  # noqa: E402  (path set up above)
    GRID,
    Mesh,
    Part,
    SpinAnimation,
    build_glb,
    normalize,
    cross,
    sub,
    write_outputs,
)

ROOT = Path(__file__).resolve().parent.parent
TEAMS = (("blue", "blu"), ("red", "red"))
ROLES = ("scout", "fighter", "bomber")
LOD1_BUDGET = 600
CHUNK_BUDGET = 150
# Rows per palette variant band; the charred band is variant 6 (art bible §2).
CHARRED_ROW_OFFSET = 2 * 6
# Share of the half span inside which a triangle belongs to the fuselage, not a wing chunk.
FUSELAGE_SHARE = 0.16
MIN_CHUNK_TRIANGLES = 4

Tri = tuple[tuple[float, float, float], tuple[float, float, float], tuple[float, float, float], tuple[float, float]]


def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    if data[:4] != b"glTF":
        raise ValueError(f"{path}: not a binary glTF file")
    json_len = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + json_len])
    return doc, data[20 + json_len + 8:]


def read_accessor(doc: dict, binary: bytes, index: int) -> list[tuple]:
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    fmt = {5126: "f", 5125: "I", 5123: "H"}[acc["componentType"]]
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    flat = struct.unpack_from(f"<{acc['count'] * comps}{fmt}", binary, offset)
    return [tuple(flat[i:i + comps]) for i in range(0, len(flat), comps)]


def mesh_triangles(doc: dict, binary: bytes, mesh_index: int) -> list[Tri]:
    """Triangles of one glTF mesh with the face UV (palette swatch) of their first corner."""
    tris: list[Tri] = []
    for prim in doc["meshes"][mesh_index]["primitives"]:
        pos = read_accessor(doc, binary, prim["attributes"]["POSITION"])
        uvs = read_accessor(doc, binary, prim["attributes"]["TEXCOORD_0"])
        idx = [i[0] for i in read_accessor(doc, binary, prim["indices"])] if "indices" in prim else list(
            range(len(pos)))
        for k in range(0, len(idx) - 2, 3):
            a, b, c = idx[k], idx[k + 1], idx[k + 2]
            tris.append((pos[a], pos[b], pos[c], uvs[a]))
    return tris


def cluster(tris: list[Tri], cell: float) -> list[Tri]:
    """Vertex clustering on a cubic grid of size `cell`; drops collapsed and repeated triangles
    (a repeat is the same corners in the same winding, so two-sided thin surfaces keep both faces)."""
    if cell <= 0.0:
        return list(tris)

    def key(p: tuple[float, float, float]) -> tuple[int, int, int]:
        return (math.floor(p[0] / cell), math.floor(p[1] / cell), math.floor(p[2] / cell))

    sums: dict[tuple[int, int, int], list[float]] = {}
    for tri in tris:
        for p in tri[:3]:
            s = sums.setdefault(key(p), [0.0, 0.0, 0.0, 0.0])
            s[0] += p[0]
            s[1] += p[1]
            s[2] += p[2]
            s[3] += 1.0
    mean = {k: (round(s[0] / s[3], 5), round(s[1] / s[3], 5), round(s[2] / s[3], 5)) for k, s in sums.items()}
    out: list[Tri] = []
    seen: set[tuple] = set()
    for a, b, c, uv in tris:
        ka, kb, kc = key(a), key(b), key(c)
        if ka == kb or kb == kc or ka == kc:
            continue
        # Same triangle in the same winding, whatever corner it starts at.
        rot = min((ka, kb, kc), (kb, kc, ka), (kc, ka, kb))
        if rot in seen:
            continue
        seen.add(rot)
        out.append((mean[ka], mean[kb], mean[kc], uv))
    return out


def simplify(tris: list[Tri], budget: int) -> list[Tri]:
    """Smallest clustering cell (within 1 %) that brings `tris` to at most `budget` triangles."""
    if len(tris) <= budget:
        return list(tris)
    lo, hi = 0.0, 0.05
    while len(cluster(tris, hi)) > budget:
        lo, hi = hi, hi * 2.0
    while hi - lo > hi * 0.01:
        mid = (lo + hi) / 2.0
        if len(cluster(tris, mid)) > budget:
            lo = mid
        else:
            hi = mid
    return cluster(tris, hi)


def to_mesh(tris: list[Tri], offset: tuple[float, float, float] = (0.0, 0.0, 0.0),
            charred: bool = False) -> Mesh:
    mesh = Mesh()
    for a, b, c, uv in tris:
        pa, pb, pc = (tuple(round(p[k] - offset[k], 5) for k in range(3)) for p in (a, b, c))
        n = normalize(cross(sub(pb, pa), sub(pc, pa)))
        face_uv = uv
        if charred:
            row = math.floor(uv[1] * GRID) % 2 + CHARRED_ROW_OFFSET
            face_uv = (uv[0], (row + 0.5) / GRID)
        for p in (pa, pb, pc):
            mesh.positions.append(p)  # type: ignore[arg-type]
            mesh.normals.append(n)
            mesh.uvs.append(face_uv)
    return mesh


def node_parts(doc: dict, binary: bytes) -> list[tuple[str, tuple[float, float, float], list[Tri]]]:
    """(name, translation, triangles) of each mesh child of the root node."""
    root = doc["nodes"][doc["scenes"][doc.get("scene", 0)]["nodes"][0]]
    parts = []
    for child in root.get("children", []):
        node = doc["nodes"][child]
        if "mesh" in node:
            t = tuple(node.get("translation", [0.0, 0.0, 0.0]))
            parts.append((node["name"], t, mesh_triangles(doc, binary, node["mesh"])))
    return parts


def lod1_glb(name: str, doc: dict, binary: bytes) -> bytes:
    parts = node_parts(doc, binary)
    props = [p for p in parts if p[0].startswith("Propeller")]
    body = [p for p in parts if not p[0].startswith("Propeller")]
    # Propellers become a few blades each; the body gets the rest of the budget.
    prop_tris = [simplify(tris, 24) for _name, _t, tris in props]
    budget = LOD1_BUDGET - sum(len(t) for t in prop_tris)
    out: list[Part] = []
    body_tris = [tri for _name, _t, tris in body for tri in tris]
    out.append(Part("Body", to_mesh(simplify(body_tris, budget))))
    for (pname, t, _tris), simple in zip(props, prop_tris):
        out.append(Part(pname, to_mesh(simple), t))
    anims = None
    if props:
        anims = [SpinAnimation("prop_spin", props[0][0], tuple(p[0] for p in props[1:]))]
    return build_glb(name, out, anims)


def chunk_of(tri: Tri, half_span: float, z_split: float) -> int:
    cx = (tri[0][0] + tri[1][0] + tri[2][0]) / 3.0
    cz = (tri[0][2] + tri[1][2] + tri[2][2]) / 3.0
    if cx < -half_span * FUSELAGE_SHARE:
        return 2
    if cx > half_span * FUSELAGE_SHARE:
        return 3
    return 0 if cz < z_split else 1


def wreck_glb(name: str, doc: dict, binary: bytes) -> bytes:
    body = [tri for pname, _t, tris in node_parts(doc, binary) if not pname.startswith("Propeller") for tri in tris]
    xs = [p[0] for tri in body for p in tri[:3]]
    half_span = (max(xs) - min(xs)) / 2.0
    fuselage_z = sorted((tri[0][2] + tri[1][2] + tri[2][2]) / 3.0 for tri in body
                        if chunk_of(tri, half_span, 0.0) < 2)
    z_split = fuselage_z[len(fuselage_z) // 2] if fuselage_z else 0.0
    groups: list[list[Tri]] = [[], [], [], []]
    for tri in body:
        groups[chunk_of(tri, half_span, z_split)].append(tri)
    parts: list[Part] = []
    for group in groups:
        if len(group) < MIN_CHUNK_TRIANGLES:
            continue
        simple = simplify(group, CHUNK_BUDGET)
        pts = [p for tri in simple for p in tri[:3]]
        centre = tuple(round((min(p[k] for p in pts) + max(p[k] for p in pts)) / 2.0, 4) for k in range(3))
        parts.append(Part(f"Chunk{len(parts) + 1}", to_mesh(simple, centre, charred=True), centre))
    return build_glb(name, parts)


def outputs() -> dict[str, bytes]:
    result: dict[str, bytes] = {}
    for team, tm in TEAMS:
        for role in ROLES:
            for tier in (1, 2, 3):
                key = f"ac_{tm}_{role}_t{tier}"
                folder = f"assets/aircraft/{team}/{role}_t{tier}"
                doc, binary = read_glb(ROOT / folder / f"{key}.glb")
                result[f"{folder}/{key}_lod1.glb"] = lod1_glb(f"{key}_lod1", doc, binary)
                result[f"{folder}/{key}_wreck.glb"] = wreck_glb(f"{key}_wreck", doc, binary)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
