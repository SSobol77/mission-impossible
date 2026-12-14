#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate low-poly placeholder models as binary glTF (.glb) without Blender.

The models follow the art-bible contract (docs/assets/11-art-bible.md §4, 12 §5):
  * metres, +Y up, forward = -Z, origin at the centre of mass;
  * one material, colours come from palette UVs (pal_neu_main.png: base colour i, variant k ->
    swatch column i % 16, row 2k + i // 16);
  * flat shading (vertices are not shared between faces);
  * aircraft carry a separate `Propeller` node and a looping `prop_spin` animation.

Placeholders are replaced by real Blender assets later; the file names and node contract stay.

Usage:
  gen_placeholder_models.py            write all models
  gen_placeholder_models.py --check    exit 1 if a committed model differs from the generator
"""

from __future__ import annotations

import argparse
import json
import math
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Base colour indices in the palette (order of the art-bible §2 table).
BLUE_PRIMARY, BLUE_ACCENT, BLUE_DARK = 0, 1, 2
RED_PRIMARY, RED_ACCENT, RED_DARK = 3, 4, 5
METAL_LIGHT, METAL_DARK = 6, 7
OBJECTIVE_YELLOW = 17
GRID = 16

Vec3 = tuple[float, float, float]


def palette_uv(colour: int, variant: int = 0) -> tuple[float, float]:
    col = colour % GRID
    row = 2 * variant + colour // GRID
    return ((col + 0.5) / GRID, (row + 0.5) / GRID)


def sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a: Vec3, b: Vec3) -> Vec3:
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def normalize(v: Vec3) -> Vec3:
    n = math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2)
    return (0.0, 1.0, 0.0) if n < 1e-12 else (v[0] / n, v[1] / n, v[2] / n)


@dataclass
class Mesh:
    """Flat-shaded triangle soup with per-face palette colour."""

    positions: list[Vec3] = field(default_factory=list)
    normals: list[Vec3] = field(default_factory=list)
    uvs: list[tuple[float, float]] = field(default_factory=list)

    def tri(self, a: Vec3, b: Vec3, c: Vec3, colour: int, underside: int | None = None,
            outward: Vec3 | None = None) -> None:
        """Triangle, counter-clockwise = front face (glTF). If `outward` is given the winding is
        flipped when needed so the face normal points along it. `underside` recolours downward faces."""
        n = normalize(cross(sub(b, a), sub(c, a)))
        if outward is not None and n[0] * outward[0] + n[1] * outward[1] + n[2] * outward[2] < 0:
            b, c = c, b
            n = (-n[0], -n[1], -n[2])
        if underside is not None and n[1] < -0.35:
            colour = underside
        uv = palette_uv(colour)
        for p in (a, b, c):
            self.positions.append(p)
            self.normals.append(n)
            self.uvs.append(uv)

    def quad(self, a: Vec3, b: Vec3, c: Vec3, d: Vec3, colour: int, underside: int | None = None,
             outward: Vec3 | None = None) -> None:
        self.tri(a, b, c, colour, underside, outward)
        self.tri(a, c, d, colour, underside, outward)

    def triangle_count(self) -> int:
        return len(self.positions) // 3


def ring(z: float, rx: float, ry: float, sides: int, y0: float = 0.0) -> list[Vec3]:
    # Starts at the top and goes clockwise seen from the front (-Z looking at +Z).
    return [(rx * math.sin(2 * math.pi * i / sides), y0 + ry * math.cos(2 * math.pi * i / sides), z)
            for i in range(sides)]


def loft(mesh: Mesh, sections: list[list[Vec3]], colour: int, underside: int | None, cap_front: bool = True,
         cap_back: bool = True) -> None:
    """Skin consecutive rings (ordered from front, -Z, to back, +Z) and optionally cap the ends."""
    sides = len(sections[0])

    def centre_of(sec: list[Vec3]) -> Vec3:
        return (sum(p[0] for p in sec) / sides, sum(p[1] for p in sec) / sides, sum(p[2] for p in sec) / sides)

    for s in range(len(sections) - 1):
        f, b = sections[s], sections[s + 1]
        cf, cb = centre_of(f), centre_of(b)
        axis_mid = ((cf[0] + cb[0]) / 2, (cf[1] + cb[1]) / 2, (cf[2] + cb[2]) / 2)
        for i in range(sides):
            j = (i + 1) % sides
            face_mid = tuple((f[i][k] + b[i][k] + b[j][k] + f[j][k]) / 4 for k in range(3))
            mesh.quad(f[i], b[i], b[j], f[j], colour, underside, sub(face_mid, axis_mid))
    if cap_front:
        centre = centre_of(sections[0])
        for i in range(sides):
            mesh.tri(centre, sections[0][i], sections[0][(i + 1) % sides], colour, underside, (0.0, 0.0, -1.0))
    if cap_back:
        last = sections[-1]
        centre = centre_of(last)
        for i in range(sides):
            mesh.tri(centre, last[i], last[(i + 1) % sides], colour, underside, (0.0, 0.0, 1.0))


def box(mesh: Mesh, lo: Vec3, hi: Vec3, colour: int, underside: int | None = None) -> None:
    x0, y0, z0 = lo
    x1, y1, z1 = hi
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    mid = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    for a, b, c, d in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)):
        face_mid = tuple((v[a][k] + v[b][k] + v[c][k] + v[d][k]) / 4 for k in range(3))
        mesh.quad(v[a], v[b], v[c], v[d], colour, underside, sub(face_mid, mid))


def panel(mesh: Mesh, root_le: Vec3, root_te: Vec3, tip_le: Vec3, tip_te: Vec3, thickness_root: float,
          thickness_tip: float, colour: int, underside: int | None, vertical: bool = False) -> None:
    """Tapered slab between a root chord and a tip chord (wing, stabiliser or fin)."""

    def offset(p: Vec3, t: float) -> tuple[Vec3, Vec3]:
        if vertical:
            return (p[0] - t / 2, p[1], p[2]), (p[0] + t / 2, p[1], p[2])
        return (p[0], p[1] - t / 2, p[2]), (p[0], p[1] + t / 2, p[2])

    rl0, rl1 = offset(root_le, thickness_root)
    rt0, rt1 = offset(root_te, thickness_root * 0.4)
    tl0, tl1 = offset(tip_le, thickness_tip)
    tt0, tt1 = offset(tip_te, thickness_tip * 0.4)
    faces = [
        (rl1, tl1, tt1, rt1), (rl0, rt0, tt0, tl0),  # top / bottom (or the two sides)
        (rl0, tl0, tl1, rl1), (rt0, rt1, tt1, tt0),  # leading / trailing edge
        (tl0, tt0, tt1, tl1), (rl0, rl1, rt1, rt0),  # tip / root caps
    ]
    for a, b, c, d in faces:
        # Every face points away from the panel's centre, whichever side of the aircraft it is on.
        centre = tuple((a[k] + b[k] + c[k] + d[k]) / 4 for k in range(3))
        mid = tuple((root_le[k] + root_te[k] + tip_le[k] + tip_te[k]) / 4 for k in range(3))
        mesh.quad(a, b, c, d, colour, underside, sub(centre, mid))


def build_blue_fighter_t1(
    primary: int = BLUE_PRIMARY, accent: int = BLUE_ACCENT, dark: int = BLUE_DARK
) -> tuple[Mesh, Mesh, Vec3]:
    """AC-BLU-FTR-T1 "Lancer": single prop, low wing, rounded Blue shape language, 10 m span.

    The colour arguments re-skin the same airframe (placeholder Red fighter until its own model, M7)."""
    body = Mesh()
    sides = 10
    fuselage = [
        ring(-3.55, 0.48, 0.52, sides, 0.0),
        ring(-3.0, 0.62, 0.66, sides, 0.02),
        ring(-1.6, 0.70, 0.76, sides, 0.05),
        ring(0.2, 0.62, 0.70, sides, 0.05),
        ring(2.0, 0.42, 0.50, sides, 0.08),
        ring(3.6, 0.16, 0.22, sides, 0.15),
    ]
    loft(body, fuselage, primary, METAL_LIGHT, cap_front=True, cap_back=True)
    # Engine cowling ring in dark blue just behind the spinner.
    loft(body, [ring(-3.62, 0.50, 0.54, sides), ring(-3.45, 0.52, 0.56, sides)], dark, None)
    # Canopy: small loft on top of the fuselage, accent colour.
    canopy = [
        ring(-1.3, 0.05, 0.05, 8, 0.78),
        ring(-0.9, 0.32, 0.30, 8, 0.72),
        ring(0.1, 0.30, 0.28, 8, 0.70),
        ring(0.8, 0.06, 0.06, 8, 0.70),
    ]
    loft(body, canopy, accent, dark, cap_front=False, cap_back=False)
    # Low wing with 4 degrees dihedral, slightly swept trailing edge (span 10 m).
    dihedral = math.tan(math.radians(4.0))
    for side in (-1.0, 1.0):
        panel(body, (0.0, -0.38, -1.4), (0.0, -0.38, 0.5), (side * 5.0, -0.38 + 5.0 * dihedral, -0.75),
              (side * 5.0, -0.38 + 5.0 * dihedral, 0.15), 0.26, 0.10, primary, METAL_LIGHT)
        # Wing gun pods (dark metal) at 2.2 m.
        box(body, (side * 2.2 - 0.07, -0.42, -1.9), (side * 2.2 + 0.07, -0.30, -1.2), METAL_DARK)
        # Horizontal stabiliser.
        panel(body, (0.0, 0.18, 2.6), (0.0, 0.18, 3.55), (side * 1.8, 0.20, 3.1), (side * 1.8, 0.20, 3.6),
              0.12, 0.06, primary, METAL_LIGHT)
    # Vertical fin with dark tip band.
    panel(body, (0.0, 0.30, 2.3), (0.0, 0.30, 3.6), (0.0, 1.55, 3.15), (0.0, 1.55, 3.65), 0.14, 0.06,
          primary, None, vertical=True)
    panel(body, (0.0, 1.55, 3.15), (0.0, 1.55, 3.65), (0.0, 1.75, 3.35), (0.0, 1.75, 3.7), 0.06, 0.04,
          dark, None, vertical=True)
    # Fixed landing gear legs (placeholder, no gear animation yet).
    for side in (-1.0, 1.0):
        box(body, (side * 1.3 - 0.05, -1.05, -1.1), (side * 1.3 + 0.05, -0.45, -0.95), METAL_DARK)
        box(body, (side * 1.3 - 0.08, -1.25, -1.25), (side * 1.3 + 0.08, -0.95, -0.8), METAL_DARK)

    # Propeller: spinner + two blades, modelled around its own origin (node placed at the nose).
    prop = Mesh()
    spinner = [ring(-0.35, 0.02, 0.02, 8), ring(-0.2, 0.18, 0.18, 8), ring(0.05, 0.24, 0.24, 8)]
    loft(prop, spinner, accent, None, cap_front=True, cap_back=True)
    for side in (-1.0, 1.0):
        panel(prop, (0.0, side * 0.15, -0.12), (0.0, side * 0.15, 0.0), (0.0, side * 1.25, -0.08),
              (0.0, side * 1.25, 0.0), 0.06, 0.03, METAL_DARK, None, vertical=True)
    prop_origin = (0.0, 0.0, -3.62)
    return body, prop, prop_origin


def quat_z(angle: float) -> tuple[float, float, float, float]:
    return (0.0, 0.0, math.sin(angle / 2), math.cos(angle / 2))


@dataclass
class Part:
    """One child node of the model root: a named mesh at a translation."""

    name: str
    mesh: Mesh
    translation: Vec3 = (0.0, 0.0, 0.0)


@dataclass
class SpinAnimation:
    """Looping rotation about the Z axis of one part (e.g. `prop_spin`), one revolution per second."""

    name: str
    part: str


def build_glb(name: str, parts: list[Part], animations: list[SpinAnimation] | None = None) -> bytes:
    """Binary glTF with a root node `name`, one child node per part, one shared material
    `mat_palette` (mapped to the palette material in the .import) and optional spin animations."""
    buffer = bytearray()
    views: list[dict] = []
    accessors: list[dict] = []

    def add_view(data: bytes, target: int | None) -> int:
        while len(buffer) % 4:
            buffer.append(0)
        view = {"buffer": 0, "byteOffset": len(buffer), "byteLength": len(data)}
        if target is not None:
            view["target"] = target
        buffer.extend(data)
        views.append(view)
        return len(views) - 1

    def add_accessor(values: list, kind: str, target: int | None, with_bounds: bool = False) -> int:
        comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[kind]
        flat = [float(c) for v in values for c in (v if isinstance(v, tuple) else (v,))]
        view = add_view(struct.pack(f"<{len(flat)}f", *flat), target)
        acc = {"bufferView": view, "componentType": 5126, "count": len(values), "type": kind}
        if with_bounds:
            acc["min"] = [min(flat[i::comps]) for i in range(comps)]
            acc["max"] = [max(flat[i::comps]) for i in range(comps)]
        accessors.append(acc)
        return len(accessors) - 1

    def add_mesh(mesh: Mesh) -> dict:
        pos = add_accessor([tuple(round(c, 5) for c in p) for p in mesh.positions], "VEC3", 34962, True)
        nrm = add_accessor([tuple(round(c, 5) for c in n) for n in mesh.normals], "VEC3", 34962)
        uv = add_accessor(mesh.uvs, "VEC2", 34962)
        count = len(mesh.positions)
        if count <= 65535:
            idx_view = add_view(struct.pack(f"<{count}H", *range(count)), 34963)
            comp = 5123
        else:
            idx_view = add_view(struct.pack(f"<{count}I", *range(count)), 34963)
            comp = 5125
        accessors.append({"bufferView": idx_view, "componentType": comp, "count": count, "type": "SCALAR"})
        return {"attributes": {"POSITION": pos, "NORMAL": nrm, "TEXCOORD_0": uv}, "indices": len(accessors) - 1,
                "material": 0}

    meshes = [{"name": part.name, "primitives": [add_mesh(part.mesh)]} for part in parts]
    nodes: list[dict] = [{"name": name, "children": list(range(1, len(parts) + 1))}]
    for i, part in enumerate(parts):
        node = {"name": part.name, "mesh": i}
        if part.translation != (0.0, 0.0, 0.0):
            node["translation"] = list(part.translation)
        nodes.append(node)
    doc: dict = {
        "asset": {"version": "2.0", "generator": "sky-clans tools/gen_placeholder_models.py"},
        "scene": 0,
        "scenes": [{"name": name, "nodes": [0]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": [{"name": "mat_palette", "pbrMetallicRoughness": {
            "baseColorFactor": [1.0, 1.0, 1.0, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.85}}],
    }
    if animations:
        names = [part.name for part in parts]
        doc["animations"] = []
        for anim in animations:
            # One revolution per second, linear quaternion keys every 90 degrees.
            t_acc = add_accessor([i * 0.25 for i in range(5)], "SCALAR", None, True)
            r_acc = add_accessor([quat_z(-i * math.pi / 2) for i in range(5)], "VEC4", None)
            doc["animations"].append({
                "name": anim.name,
                "samplers": [{"input": t_acc, "output": r_acc, "interpolation": "LINEAR"}],
                "channels": [{"sampler": 0, "target": {"node": names.index(anim.part) + 1, "path": "rotation"}}],
            })
    doc["buffers"] = [{"byteLength": len(buffer)}]
    doc["bufferViews"] = views
    doc["accessors"] = accessors
    json_bytes = json.dumps(doc, separators=(",", ":"), sort_keys=True).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    while len(buffer) % 4:
        buffer.append(0)
    total = 12 + 8 + len(json_bytes) + 8 + len(buffer)
    out = struct.pack("<III", 0x46546C67, 2, total)
    out += struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
    out += struct.pack("<II", len(buffer), 0x004E4942) + bytes(buffer)
    return out


def blue_fighter_t1_glb() -> bytes:
    body, prop, origin = build_blue_fighter_t1()
    return build_glb("ac_blu_fighter_t1", [Part("Body", body), Part("Propeller", prop, origin)],
                     [SpinAnimation("prop_spin", "Propeller")])


def red_fighter_t1_glb() -> bytes:
    body, prop, origin = build_blue_fighter_t1(RED_PRIMARY, RED_ACCENT, RED_DARK)
    return build_glb("ac_red_fighter_t1", [Part("Body", body), Part("Propeller", prop, origin)],
                     [SpinAnimation("prop_spin", "Propeller")])


def build_red_aa_gun() -> tuple[Mesh, Mesh, Vec3, Mesh]:
    """GU-RED-AA light AA gun: sandbag ring base, yaw turret with twin barrels (art bible §6).

    Returns (base, turret, turret_origin, rubble). The turret part is the yaw
    pivot; barrels point along -Z at a fixed 35 degree elevation (pitch is visual only in 2.5D).
    Rubble is the `destroyed` state mesh shown when the unit dies.
    """
    base = Mesh()
    sides = 10
    # Octagonal sandbag ring and a concrete pad.
    box(base, (-2.4, 0.0, -2.4), (2.4, 0.15, 2.4), METAL_LIGHT)
    for i in range(sides):
        a0 = 2 * math.pi * i / sides
        a1 = 2 * math.pi * (i + 1) / sides
        r_in, r_out, h = 1.9, 2.3, 0.7
        p = [(math.cos(a) * r, y, math.sin(a) * r) for a in (a0, a1) for r in (r_in, r_out) for y in (0.15, h)]
        # p: (a0,in,lo) (a0,in,hi) (a0,out,lo) (a0,out,hi) (a1,in,lo) (a1,in,hi) (a1,out,lo) (a1,out,hi)
        base.quad(p[2], p[6], p[7], p[3], RED_DARK, None, (math.cos((a0 + a1) / 2), 0.0, math.sin((a0 + a1) / 2)))
        base.quad(p[1], p[3], p[7], p[5], RED_DARK, None, (0.0, 1.0, 0.0))
        base.quad(p[0], p[1], p[5], p[4], RED_DARK, None, (-math.cos((a0 + a1) / 2), 0.0, -math.sin((a0 + a1) / 2)))
    turret = Mesh()
    # Rotating mount, shield and twin barrels around the yaw pivot.
    loft(turret, [ring(0.0, 0.9, 0.9, sides, 0.0)], RED_PRIMARY, None, cap_front=False, cap_back=False)
    box(turret, (-0.9, 0.0, -0.9), (0.9, 0.5, 0.9), RED_PRIMARY)
    box(turret, (-1.0, 0.5, -1.0), (1.0, 1.3, -0.8), RED_ACCENT)
    box(turret, (-0.35, 0.5, -0.4), (0.35, 1.1, 0.6), METAL_DARK)
    elev = math.radians(35.0)
    for side in (-0.22, 0.22):
        length = 2.6
        y0, z0 = 0.95, -0.4
        y1, z1 = y0 + math.sin(elev) * length, z0 - math.cos(elev) * length
        w = 0.07
        # Barrel as a thin box sheared along the elevation (quads on four sides).
        corners0 = [(side - w, y0 - w, z0), (side + w, y0 - w, z0), (side + w, y0 + w, z0), (side - w, y0 + w, z0)]
        corners1 = [(side - w, y1 - w, z1), (side + w, y1 - w, z1), (side + w, y1 + w, z1), (side - w, y1 + w, z1)]
        for k in range(4):
            a, b = corners0[k], corners0[(k + 1) % 4]
            c, d = corners1[(k + 1) % 4], corners1[k]
            mid = ((a[0] + c[0]) / 2 - side, (a[1] + c[1]) / 2 - (y0 + y1) / 2, 0.0)
            turret.quad(a, b, c, d, METAL_DARK, None, mid)
    turret_origin = (0.0, 0.15, 0.0)
    rubble = Mesh()
    # Destroyed state: flattened ring, tilted shield plate and a broken barrel stub.
    box(rubble, (-2.4, 0.0, -2.4), (2.4, 0.12, 2.4), METAL_DARK)
    box(rubble, (-1.6, 0.12, -1.2), (0.4, 0.45, 0.6), RED_DARK)
    box(rubble, (0.2, 0.12, -0.6), (1.4, 0.3, 1.5), METAL_DARK)
    box(rubble, (-0.6, 0.12, 0.8), (0.3, 0.55, 1.1), RED_DARK)
    return base, turret, turret_origin, rubble


def red_aa_gun_glb() -> bytes:
    base, turret, origin, _rubble = build_red_aa_gun()
    return build_glb("gu_red_aa_gun", [Part("Base", base), Part("Turret", turret, origin)])


def red_aa_gun_destroyed_glb() -> bytes:
    _base, _turret, _origin, rubble = build_red_aa_gun()
    return build_glb("gu_red_aa_gun_destroyed", [Part("Rubble", rubble)])


def build_red_sam_site() -> tuple[Mesh, Mesh, Vec3, Mesh]:
    """GU-RED-SAM SAM site: revetment pad, yaw launcher with two missile rails (art bible §6).

    Returns (base, launcher, launcher_origin, rubble); the launcher part is the yaw pivot, rails
    point along -Z at a fixed 40 degree elevation.
    """
    base = Mesh()
    box(base, (-3.2, 0.0, -3.2), (3.2, 0.2, 3.2), METAL_LIGHT)
    for lo, hi in (((-3.2, 0.2, -3.2), (3.2, 0.9, -2.7)), ((-3.2, 0.2, 2.7), (3.2, 0.9, 3.2)),
                   ((-3.2, 0.2, -2.7), (-2.7, 0.9, 2.7)), ((2.7, 0.2, -2.7), (3.2, 0.9, 2.7))):
        box(base, lo, hi, RED_DARK)
    launcher = Mesh()
    box(launcher, (-1.0, 0.0, -1.0), (1.0, 0.6, 1.0), RED_PRIMARY)
    box(launcher, (-0.3, 0.6, -0.3), (0.3, 1.3, 0.3), METAL_DARK)
    elev = math.radians(40.0)
    for side in (-0.6, 0.6):
        length = 4.2
        y0, z0 = 1.2, 1.2
        y1, z1 = y0 + math.sin(elev) * length, z0 - math.cos(elev) * length
        w = 0.18
        corners0 = [(side - w, y0 - w, z0), (side + w, y0 - w, z0), (side + w, y0 + w, z0), (side - w, y0 + w, z0)]
        corners1 = [(side - w, y1 - w, z1), (side + w, y1 - w, z1), (side + w, y1 + w, z1), (side - w, y1 + w, z1)]
        for k in range(4):
            a, b = corners0[k], corners0[(k + 1) % 4]
            c, d = corners1[(k + 1) % 4], corners1[k]
            mid = ((a[0] + c[0]) / 2 - side, (a[1] + c[1]) / 2 - (y0 + y1) / 2, 0.0)
            launcher.quad(a, b, c, d, METAL_LIGHT if k % 2 else RED_ACCENT, None, mid)
    launcher_origin = (0.0, 0.2, 0.0)
    rubble = Mesh()
    box(rubble, (-3.2, 0.0, -3.2), (3.2, 0.15, 3.2), METAL_DARK)
    box(rubble, (-1.8, 0.15, -0.8), (0.6, 0.6, 1.4), RED_DARK)
    box(rubble, (0.4, 0.15, -2.2), (1.2, 0.4, 1.6), METAL_DARK)
    return base, launcher, launcher_origin, rubble


def red_sam_site_glb() -> bytes:
    base, launcher, origin, _rubble = build_red_sam_site()
    return build_glb("gu_red_sam_site", [Part("Base", base), Part("Turret", launcher, origin)])


def red_sam_site_destroyed_glb() -> bytes:
    _base, _launcher, _origin, rubble = build_red_sam_site()
    return build_glb("gu_red_sam_site_destroyed", [Part("Rubble", rubble)])


def build_red_radar() -> tuple[Mesh, Mesh, Vec3, Mesh]:
    """GU-RED-RADAR radar station: cabin and mast, rotating antenna (yaw pivot `Turret`).

    Returns (base, antenna, antenna_origin, rubble). The antenna is spun in code (not an animation:
    the glTF spin helper rotates about Z).
    """
    base = Mesh()
    box(base, (-2.6, 0.0, -2.0), (2.6, 0.2, 2.0), METAL_LIGHT)
    box(base, (-2.2, 0.2, -1.6), (0.6, 2.2, 1.6), RED_PRIMARY)
    box(base, (-2.3, 2.2, -1.7), (0.7, 2.4, 1.7), RED_DARK)
    box(base, (1.2, 0.2, -0.25), (1.7, 5.0, 0.25), METAL_DARK)
    antenna = Mesh()
    box(antenna, (-0.2, 0.0, -0.2), (0.2, 0.5, 0.2), METAL_DARK)
    # Curved reflector approximated by three tilted slats.
    for i, (y, tilt) in enumerate(((0.5, -0.35), (1.0, 0.0), (1.5, 0.35))):
        box(antenna, (-2.2, y, -0.5 + tilt * 0.4), (2.2, y + 0.45, -0.3 + tilt * 0.4), RED_ACCENT if i == 1 else METAL_LIGHT)
    antenna_origin = (1.45, 5.0, 0.0)
    rubble = Mesh()
    box(rubble, (-2.6, 0.0, -2.0), (2.6, 0.15, 2.0), METAL_DARK)
    box(rubble, (-2.2, 0.15, -1.6), (0.4, 0.9, 1.6), RED_DARK)
    box(rubble, (-0.5, 0.15, 0.6), (3.8, 0.5, 1.1), METAL_DARK)
    return base, antenna, antenna_origin, rubble


def red_radar_glb() -> bytes:
    base, antenna, origin, _rubble = build_red_radar()
    return build_glb("gu_red_radar", [Part("Base", base), Part("Turret", antenna, origin)])


def red_radar_destroyed_glb() -> bytes:
    _base, _antenna, _origin, rubble = build_red_radar()
    return build_glb("gu_red_radar_destroyed", [Part("Rubble", rubble)])


def build_target_drone(primary: int = OBJECTIVE_YELLOW, fin: int = RED_ACCENT) -> tuple[Mesh, Mesh, Vec3]:
    """DR-NEU-TGT target drone: bright yellow airframe, orange tail fin, pusher prop (art bible §5).

    Physical span 3 m; the art bible's 1.5x readability scale-up for drones is baked into the
    placeholder (span 4.5 m), so it renders at the intended size without a per-model scale.
    The colour arguments re-skin the airframe (placeholder Watcher until its own model, M4-11)."""
    k = 1.5
    body = Mesh()
    sides = 6
    fuselage = [
        ring(-1.3 * k, 0.05 * k, 0.05 * k, sides),
        ring(-1.0 * k, 0.16 * k, 0.16 * k, sides),
        ring(0.4 * k, 0.16 * k, 0.16 * k, sides),
        ring(1.0 * k, 0.09 * k, 0.09 * k, sides),
    ]
    loft(body, fuselage, primary, METAL_LIGHT, cap_front=True, cap_back=True)
    for side in (-1.0, 1.0):
        # Straight high wing and a small stabiliser.
        panel(body, (0.0, 0.12 * k, -0.45 * k), (0.0, 0.12 * k, 0.05 * k), (side * 1.5 * k, 0.14 * k, -0.35 * k),
              (side * 1.5 * k, 0.14 * k, 0.0), 0.06 * k, 0.03 * k, primary, METAL_LIGHT)
        panel(body, (0.0, 0.05 * k, 0.75 * k), (0.0, 0.05 * k, 1.0 * k), (side * 0.45 * k, 0.05 * k, 0.85 * k),
              (side * 0.45 * k, 0.05 * k, 1.0 * k), 0.03 * k, 0.02 * k, primary, None)
    # Orange tail fin.
    panel(body, (0.0, 0.1 * k, 0.6 * k), (0.0, 0.1 * k, 1.0 * k), (0.0, 0.5 * k, 0.85 * k), (0.0, 0.5 * k, 1.02 * k),
          0.04 * k, 0.02 * k, fin, None, vertical=True)
    # Pusher propeller behind the tail cone.
    prop = Mesh()
    for side in (-1.0, 1.0):
        panel(prop, (0.0, side * 0.04 * k, -0.02 * k), (0.0, side * 0.04 * k, 0.02 * k),
              (0.0, side * 0.35 * k, -0.01 * k), (0.0, side * 0.35 * k, 0.01 * k), 0.03 * k, 0.015 * k,
              METAL_DARK, None, vertical=True)
    prop_origin = (0.0, 0.0, 1.05 * k)
    return body, prop, prop_origin


def target_drone_glb() -> bytes:
    body, prop, origin = build_target_drone()
    return build_glb("dr_neu_target_drone", [Part("Body", body), Part("Propeller", prop, origin)],
                     [SpinAnimation("prop_spin", "Propeller")])


def scaled(mesh: Mesh, k: float) -> Mesh:
    """Uniformly scaled copy (normals are unchanged by a uniform scale)."""
    out = Mesh()
    out.positions = [(p[0] * k, p[1] * k, p[2] * k) for p in mesh.positions]
    out.normals = list(mesh.normals)
    out.uvs = list(mesh.uvs)
    return out


def red_bomber_t1_glb() -> bytes:
    """Placeholder AC-RED-BMR-T1 "Bison": the T1 airframe at 2.4x (24 m span) in Red dark/primary,
    so bombers read as large and distinct from the escorts until the real twin-engine model (M4)."""
    k = 2.4
    body, prop, origin = build_blue_fighter_t1(RED_DARK, RED_ACCENT, RED_PRIMARY)
    return build_glb("ac_red_bomber_t1", [Part("Body", scaled(body, k)),
                                          Part("Propeller", scaled(prop, k), (origin[0] * k, origin[1] * k, origin[2] * k))],
                     [SpinAnimation("prop_spin", "Propeller")])


def blue_bomber_t1_glb() -> bytes:
    """Placeholder AC-BLU-BMR-T1: the T1 airframe at 2.4x (24 m span) in Blue dark/primary, the
    player's bomber for the M4-02 kit until the real roster model (M4-10)."""
    k = 2.4
    body, prop, origin = build_blue_fighter_t1(BLUE_DARK, BLUE_ACCENT, BLUE_PRIMARY)
    return build_glb("ac_blu_bomber_t1", [Part("Body", scaled(body, k)),
                                          Part("Propeller", scaled(prop, k), (origin[0] * k, origin[1] * k, origin[2] * k))],
                     [SpinAnimation("prop_spin", "Propeller")])


def red_watcher_glb() -> bytes:
    body, prop, origin = build_target_drone(RED_PRIMARY, RED_DARK)
    return build_glb("dr_red_watcher", [Part("Body", body), Part("Propeller", prop, origin)],
                     [SpinAnimation("prop_spin", "Propeller")])


PALETTE_MATERIAL = "res://assets/palette/pal_neu_material.tres"
SUBRESOURCES = (
    '_subresources={\n"materials": {\n"mat_palette": {\n"use_external/enabled": true,\n'
    f'"use_external/fallback_path": "{PALETTE_MATERIAL}",\n"use_external/path": "{PALETTE_MATERIAL}"\n}}\n}}\n}}\n'
)
MINIMAL_IMPORT = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n' + SUBRESOURCES


def palette_import_problem(glb: Path, fix: bool) -> str | None:
    """Checks (and with `fix`, writes) the .import mapping of glTF material `mat_palette` to the
    shared palette material. A missing .import is created minimal; Godot fills in the rest."""
    imp = glb.with_name(glb.name + ".import")
    if not imp.is_file():
        if fix:
            imp.write_text(MINIMAL_IMPORT, encoding="utf-8")
            return None
        return f"{imp.relative_to(ROOT)}: missing (run the generator, then godot --import)"
    text = imp.read_text(encoding="utf-8")
    if f'"use_external/path": "{PALETTE_MATERIAL}"' in text:
        return None
    if not fix:
        return f"{imp.relative_to(ROOT)}: mat_palette not mapped to {PALETTE_MATERIAL}"
    start = text.find("_subresources=")
    if start < 0:
        text = text.rstrip("\n") + "\n" + SUBRESOURCES
    else:
        # The default block is `_subresources={}` (single line); replace through the matching brace.
        depth, end = 0, start
        for end in range(text.index("{", start), len(text)):
            depth += {"{": 1, "}": -1}.get(text[end], 0)
            if depth == 0:
                break
        text = text[:start] + SUBRESOURCES.rstrip("\n") + text[end + 1:]
    imp.write_text(text, encoding="utf-8")
    return None


def write_outputs(outputs: dict[str, bytes], check: bool) -> int:
    """Writes (or with `check`, compares) generated files; returns a process exit code."""
    failed = False
    for rel, data in outputs.items():
        path = ROOT / rel
        if check:
            if not path.is_file() or path.read_bytes() != data:
                print(f"{rel}: differs from generator output (regenerate it)")
                failed = True
            elif path.suffix == ".glb" and (problem := palette_import_problem(path, fix=False)):
                print(problem)
                failed = True
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        if path.suffix == ".glb":
            palette_import_problem(path, fix=True)
        print(f"{rel}: {len(data)} bytes")
    return 1 if failed else 0


MODELS = {
    "assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb": blue_fighter_t1_glb,
    "assets/aircraft/red/fighter_t1/ac_red_fighter_t1.glb": red_fighter_t1_glb,
    "assets/ground/red/aa/gu_red_aa_gun.glb": red_aa_gun_glb,
    "assets/ground/red/aa/gu_red_aa_gun_destroyed.glb": red_aa_gun_destroyed_glb,
    "assets/ground/red/sam/gu_red_sam_site.glb": red_sam_site_glb,
    "assets/ground/red/sam/gu_red_sam_site_destroyed.glb": red_sam_site_destroyed_glb,
    "assets/ground/red/radar/gu_red_radar.glb": red_radar_glb,
    "assets/ground/red/radar/gu_red_radar_destroyed.glb": red_radar_destroyed_glb,
    "assets/drones/neutral/target/dr_neu_target_drone.glb": target_drone_glb,
    "assets/drones/red/watcher/dr_red_watcher.glb": red_watcher_glb,
    "assets/aircraft/red/bomber_t1/ac_red_bomber_t1.glb": red_bomber_t1_glb,
    "assets/aircraft/blue/bomber_t1/ac_blu_bomber_t1.glb": blue_bomber_t1_glb,
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs({rel: build() for rel, build in MODELS.items()}, args.check)


if __name__ == "__main__":
    sys.exit(main())
