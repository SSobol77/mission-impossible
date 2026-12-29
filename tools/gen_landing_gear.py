#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Landing gear of the aircraft with retractable wheels (M8-47, docs/assets/11-art-bible.md §4).

Writes `assets/aircraft/<team>/<type>/ac_<tm>_<type>_gear.glb` next to each model. The file holds one node per
leg, `LegLeft`, `LegRight` and `LegNose` or `LegTail`, whose origin is the hinge, and the animation `gear_up`
that folds the legs into the airframe. The rest pose is the extended gear. Biplanes and the light aircraft
keep the fixed wheels that belong to their models and have no gear file.

Where a leg meets the airframe is measured on the LOD0 mesh; the table below only says where the wheels stand.
An aircraft with a tail wheel stands nose up: `parked_pitch_deg` in `content/aircraft/<id>.tres` is that angle,
which this tool computes and writes together with the link to the gear.

`--strip` removes the wheels that were part of three third-party models (LOD0, LOD1, wreck), once.

Usage:
  gen_landing_gear.py            write the gear models and the two lines of the definitions
  gen_landing_gear.py --check    exit 1 if a committed file differs
  gen_landing_gear.py --strip    cut the built-in wheels out of falcon_t1, goshawk_t1 and condor_t1
"""

from __future__ import annotations

import argparse
import json
import math
import re
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_placeholder_models as gpm  # noqa: E402
from gen_aircraft_lods import mesh_triangles, read_accessor, read_glb  # noqa: E402
from gen_placeholder_models import Mesh, Part, Vec3, normalize, palette_uv  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
RUBBER = 22
STEEL, DARK, IVORY = gpm.METAL_LIGHT, gpm.METAL_DARK, 19
# Only the hangar and the first seconds of the own aircraft show the gear.
BUDGET = 3600
TYRE_SIDES = 18
# Hinges sit this far inside the skin.
EMBED = 0.04
# Seconds of the folding animation; the nose or tail leg starts a little later.
FOLD_S = 1.8
LATE_S = 0.25
KEYS = 7
# The folded leg shrinks towards its hinge, so that a wheel thicker than the wing never shows above it.
STOWED_SCALE = 0.3


@dataclass(frozen=True)
class Layout:
    """Where the wheels stand, in metres of the model (forward = -Z). `main` = (hinge x, wheel x, z);
    `ground` = height of the ground under the main wheels; `third` = z of the nose or tail wheel;
    `fold` = how the main legs fold: "in", "out" (sideways) or "back"."""

    main: tuple[float, float, float]
    ground: float
    third: float
    tail: bool
    radius: float
    fold: str = "in"
    twin: bool = False


LAYOUTS: dict[tuple[str, str], Layout] = {
    ("blue", "fighter_t1_la"): Layout((1.55, 1.5, -1.75), -1.85, 3.3, True, 0.40),
    ("blue", "falcon_t1"): Layout((2.24, 2.24, -1.6), -2.25, 4.3, True, 0.46),
    ("blue", "goshawk_t1"): Layout((1.0, 1.15, -1.75), -2.25, 5.2, True, 0.42, "out"),
    ("blue", "fighter_t2"): Layout((0.95, 1.0, 0.25), -1.5, -2.7, False, 0.33),
    ("blue", "fighter_t3"): Layout((1.1, 1.15, 0.45), -1.65, -3.0, False, 0.36),
    ("blue", "scout_t2"): Layout((0.24, 1.0, -1.2), -1.75, 3.2, True, 0.36, "in"),
    ("blue", "scout_t3"): Layout((1.8, 1.8, 0.2), -1.7, -3.1, False, 0.36, "back"),
    ("blue", "bomber_t1"): Layout((3.15, 3.15, -1.9), -2.75, 6.0, True, 0.62, "back"),
    ("blue", "bomber_t2"): Layout((3.5, 3.5, 0.7), -2.75, -5.6, False, 0.58, "back", True),
    ("blue", "bomber_t3"): Layout((2.4, 2.4, -0.2), -2.85, -6.6, False, 0.62, "back", True),
    ("blue", "condor_t1"): Layout((2.43, 2.43, -1.75), -3.09, -5.6, False, 0.72, "back"),
    ("red", "fighter_t1"): Layout((1.15, 1.2, -0.95), -1.55, 3.0, True, 0.36),
    ("red", "fighter_t2"): Layout((1.05, 1.1, 0.25), -1.65, -3.0, False, 0.36),
    ("red", "fighter_t3"): Layout((1.15, 1.2, 0.35), -1.75, -3.3, False, 0.39),
    ("red", "scout_t1"): Layout((1.65, 1.65, 0.1), -1.6, -2.5, False, 0.32, "back"),
    ("red", "scout_t2"): Layout((1.8, 1.8, 0.1), -1.65, -3.0, False, 0.35, "back"),
    ("red", "scout_t3"): Layout((1.8, 1.8, 0.2), -1.7, -3.1, False, 0.36, "back"),
    ("red", "bomber_t1"): Layout((3.45, 3.45, -1.9), -2.95, 6.2, True, 0.66, "back"),
    ("red", "bomber_t2"): Layout((3.95, 3.95, -0.4), -2.75, -6.4, False, 0.62, "back", True),
    ("red", "bomber_t3"): Layout((2.7, 2.7, -0.4), -3.15, -7.6, False, 0.68, "back", True),
}
# Fixed wheels of the models themselves: only the parked angle is measured.
FIXED = (("blue", "biplane_t1"), ("blue", "scout_t1"), ("blue", "stork_t1"), ("blue", "kestrel_t1"))
# Types that the Red clans build with the Blue model (M8-54): their definitions get the same gear.
SHARED = ("biplane_t1", "falcon_t1", "goshawk_t1", "stork_t1", "condor_t1", "kestrel_t1")
IDS = {"fighter_t1_la": "fighter_t1"}

# Boxes (|x| from, to, y below, z from, to) that hold the built-in wheels of third-party models.
BUILT_IN: dict[str, tuple[tuple[float, float, float, float, float], ...]] = {
    "falcon_t1": ((1.95, 2.5, -0.62, -2.5, -1.4), (0.0, 0.2, -0.35, 3.8, 4.8)),
    "goshawk_t1": ((0.85, 1.25, -0.68, -2.3, -1.4), (0.0, 0.12, -0.12, 5.75, 6.2)),
    "condor_t1": ((1.85, 2.95, -1.5, -3.05, -1.0), (0.0, 0.5, -1.45, -6.1, -3.95), (0.0, 0.2, -1.12, 5.2, 6.0),
                  (5.3, 5.8, -2.1, -4.7, -4.3)),
}

Tris = list[tuple[Vec3, Vec3, Vec3]]


def underside(tris: Tris, x: float, z: float) -> float | None:
    """Lowest point of the skin above the ground point (x, z)."""
    best: float | None = None
    for a, b, c in tris:
        d = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(d) < 1e-9:
            continue
        u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / d
        v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / d
        if u < 0.0 or v < 0.0 or u + v > 1.0:
            continue
        y = u * a[1] + v * b[1] + (1.0 - u - v) * c[1]
        best = y if best is None else min(best, y)
    return best


def lathe(mesh: Mesh, centre: Vec3, profile: list[tuple[float, float]], sides: int, colour: int, axis: int) -> None:
    """Smooth surface of revolution around the X (0) or Y (1) axis; `profile` = (along the axis, radius)."""

    def point(along: float, r: float, k: int) -> Vec3:
        a = math.tau * k / sides
        u, v = r * math.cos(a), r * math.sin(a)
        p = (along, u, v) if axis == 0 else (u, along, v)
        return (centre[0] + p[0], centre[1] + p[1], centre[2] + p[2])

    uv = palette_uv(colour)
    for (h0, r0), (h1, r1) in zip(profile, profile[1:]):
        slope = (h1 - h0, r1 - r0)
        # Outward normal of this band in (axis, radius) space.
        na, nr = -slope[1], slope[0]
        if nr < 0.0 or (nr == 0.0 and na * (h0 + h1) < 0.0):
            na, nr = -na, -nr

        def normal(k: int) -> Vec3:
            a = math.tau * k / sides
            u, v = nr * math.cos(a), nr * math.sin(a)
            return normalize((na, u, v) if axis == 0 else (u, na, v))

        for k in range(sides):
            corners = [(h0, r0, k), (h1, r1, k), (h1, r1, k + 1), (h0, r0, k + 1)]
            for tri in ((0, 1, 2), (0, 2, 3)):
                pts = [point(*corners[i]) for i in tri]
                if len({tuple(round(c, 5) for c in p) for p in pts}) < 3:
                    continue
                nrm = [normal(corners[i][2]) for i in tri]
                face = gpm.cross(gpm.sub(pts[1], pts[0]), gpm.sub(pts[2], pts[0]))
                if sum(face[i] * (nrm[0][i] + nrm[1][i] + nrm[2][i]) for i in range(3)) < 0.0:
                    pts[1], pts[2], nrm[1], nrm[2] = pts[2], pts[1], nrm[2], nrm[1]
                mesh.positions += pts
                mesh.normals += nrm
                mesh.uvs += [uv] * 3


def wheel(mesh: Mesh, centre: Vec3, radius: float) -> None:
    """Round-shouldered tyre with a grooved tread and a dished steel hub."""
    w = radius * 0.24
    r = radius
    tyre = [(-w * 0.75, r * 0.58), (-w, r * 0.72), (-w * 0.92, r * 0.88), (-w * 0.55, r * 0.985), (-w * 0.12, r),
            (0.0, r * 0.965), (w * 0.12, r), (w * 0.55, r * 0.985), (w * 0.92, r * 0.88), (w, r * 0.72),
            (w * 0.75, r * 0.58)]
    lathe(mesh, centre, tyre, TYRE_SIDES, RUBBER, 0)
    for s in (-1.0, 1.0):
        lathe(mesh, centre, [(s * w * 0.75, r * 0.58), (s * w * 0.55, r * 0.5), (s * w * 0.5, r * 0.2),
                             (s * w * 0.95, r * 0.14), (s * w * 0.95, 0.0)], 12, STEEL, 0)


def rod(mesh: Mesh, a: Vec3, b: Vec3, radius: float, colour: int, sides: int = 8) -> None:
    """Smooth cylinder between two points."""
    d = normalize(gpm.sub(b, a))
    side = normalize(gpm.cross(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.0, 0.0)))
    up = gpm.cross(d, side)
    uv = palette_uv(colour)

    def out(k: int) -> Vec3:
        t = math.tau * k / sides
        return tuple(side[i] * math.cos(t) + up[i] * math.sin(t) for i in range(3))  # type: ignore[return-value]

    for k in range(sides):
        n0, n1 = out(k), out(k + 1)
        p = [tuple(e[i] + radius * n[i] for i in range(3)) for e, n in ((a, n0), (b, n0), (b, n1), (a, n1))]
        for tri in ((0, 1, 2), (0, 2, 3)):
            pts = [p[i] for i in tri]
            nrm = [(n0, n0, n1, n1)[i] for i in tri]
            face = gpm.cross(gpm.sub(pts[1], pts[0]), gpm.sub(pts[2], pts[0]))
            if sum(face[i] * (n0[i] + n1[i]) for i in range(3)) < 0.0:
                pts[1], pts[2], nrm[1], nrm[2] = pts[2], pts[1], nrm[2], nrm[1]
            mesh.positions += pts
            mesh.normals += nrm
            mesh.uvs += [uv] * 3


def lerp(a: Vec3, b: Vec3, t: float) -> Vec3:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def main_leg(axle: Vec3, radius: float, out: float, twin: bool, door: int) -> Mesh:
    """Leg from its hinge (the origin) to `axle`: oleo cylinder, bright piston, scissor link, brace, wheel(s)
    and a door in the colour `door` on the outer side (`out` = -1 left, +1 right)."""
    mesh = Mesh()
    thick = radius * 0.2
    knee = lerp((0.0, 0.0, 0.0), axle, 0.58)
    # The piston ends beside a single wheel, between twin wheels.
    foot = axle if twin else (axle[0] - out * radius * 0.42, axle[1], axle[2])
    rod(mesh, (0.0, 0.0, 0.0), knee, thick, DARK, 10)
    rod(mesh, lerp(knee, foot, -0.04), foot, thick * 0.62, STEEL, 10)
    rod(mesh, lerp(knee, foot, -0.1), lerp(knee, foot, 0.06), thick * 1.25, STEEL, 10)
    # Scissor link behind the leg.
    back = (0.0, 0.0, radius * 0.42)
    mid = lerp(knee, foot, 0.5)
    elbow = (mid[0] + back[0], mid[1], mid[2] + back[2])
    rod(mesh, knee, elbow, thick * 0.32, DARK, 6)
    rod(mesh, elbow, lerp(knee, foot, 0.92), thick * 0.32, DARK, 6)
    # Brace towards the airframe.
    rod(mesh, lerp((0.0, 0.0, 0.0), axle, 0.45), (-out * abs(axle[1]) * 0.3, 0.0, abs(axle[1]) * 0.22), thick * 0.4,
        DARK, 6)
    if twin:
        w = radius * 0.42
        rod(mesh, (axle[0] - w, axle[1], axle[2]), (axle[0] + w, axle[1], axle[2]), thick * 0.5, STEEL, 8)
        wheel(mesh, (axle[0] - w, axle[1], axle[2]), radius)
        wheel(mesh, (axle[0] + w, axle[1], axle[2]), radius)
    else:
        rod(mesh, foot, axle, thick * 0.5, STEEL, 8)
        wheel(mesh, axle, radius)
    x = out * radius * (1.0 if twin else 0.42)
    low = lerp((0.0, 0.0, 0.0), axle, 0.72)
    a, b = (x * 0.55, 0.0, -radius * 0.72), (x * 0.55, 0.0, radius * 0.72)
    c, d = (low[0] + x, low[1], radius * 0.5), (low[0] + x, low[1], -radius * 0.5)
    t = out * 0.03
    mesh.quad(a, b, c, d, door, None, (out, 0.0, 0.0))
    inner = [(p[0] - t, p[1], p[2]) for p in (a, b, c, d)]
    mesh.quad(*inner, DARK, None, (-out, 0.0, 0.0))
    rim = [(a, b), (b, c), (c, d), (d, a)]
    middle = lerp(a, c, 0.5)
    for p, q in rim:
        mesh.quad(p, q, (q[0] - t, q[1], q[2]), (p[0] - t, p[1], p[2]), door, None, gpm.sub(lerp(p, q, 0.5), middle))
    return mesh


def third_leg(axle: Vec3, radius: float, tail: bool, twin: bool) -> Mesh:
    """Nose leg with a fork, or the short tail wheel."""
    mesh = Mesh()
    thick = radius * (0.24 if tail else 0.2)
    w = radius * 0.36
    crown = (axle[0], axle[1] + radius * 1.12, axle[2] - (radius * 0.35 if tail else 0.0))
    rod(mesh, (0.0, 0.12, 0.0), lerp((0.0, 0.0, 0.0), crown, 0.6), thick, DARK, 10)
    rod(mesh, lerp((0.0, 0.0, 0.0), crown, 0.55), crown, thick * 0.66, STEEL, 10)
    if twin:
        rod(mesh, crown, axle, thick * 0.66, STEEL, 8)
        rod(mesh, (axle[0] - w, axle[1], axle[2]), (axle[0] + w, axle[1], axle[2]), thick * 0.5, STEEL, 8)
        for s in (-1.0, 1.0):
            wheel(mesh, (axle[0] + s * w, axle[1], axle[2]), radius)
        return mesh
    rod(mesh, (crown[0] - w, crown[1], crown[2]), (crown[0] + w, crown[1], crown[2]), thick * 0.6, DARK, 8)
    for s in (-1.0, 1.0):
        rod(mesh, (crown[0] + s * w, crown[1], crown[2]), (axle[0] + s * w, axle[1], axle[2]), thick * 0.42, DARK, 6)
    rod(mesh, (axle[0] - w, axle[1], axle[2]), (axle[0] + w, axle[1], axle[2]), thick * 0.35, STEEL, 6)
    wheel(mesh, axle, radius)
    return mesh


@dataclass
class Gear:
    glb: bytes
    parked_pitch_deg: float
    triangles: int


def with_folding(glb: bytes, folds: dict[str, tuple[Vec3, float, float]]) -> bytes:
    """Adds the animation `gear_up`: node -> (axis, angle in degrees, start in seconds). In the second half of
    the turn the leg also shrinks to STOWED_SCALE."""
    size = struct.unpack_from("<I", glb, 12)[0]
    doc = json.loads(glb[20:20 + size])
    buffer = bytearray(glb[28 + size:])

    def accessor(rows: list[tuple[float, ...]], kind: str) -> int:
        flat = [c for row in rows for c in row]
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(buffer), "byteLength": 4 * len(flat)})
        buffer.extend(struct.pack(f"<{len(flat)}f", *flat))
        entry = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126, "count": len(rows), "type": kind}
        if kind == "SCALAR":
            entry |= {"min": [min(flat)], "max": [max(flat)]}
        doc["accessors"].append(entry)
        return len(doc["accessors"]) - 1

    names = [node["name"] for node in doc["nodes"]]
    animation: dict = {"name": "gear_up", "samplers": [], "channels": []}
    for name, (axis, angle, start) in folds.items():
        times, turns, sizes = [(0.0,)], [(0.0, 0.0, 0.0, 1.0)], [(1.0, 1.0, 1.0)]
        for k in range(KEYS):
            t = k / (KEYS - 1)
            half = math.radians(angle) * t * t * (3.0 - 2.0 * t) / 2.0
            stowed = max(0.0, 2.0 * t - 1.0)
            scale = round(1.0 - (1.0 - STOWED_SCALE) * stowed, 4)
            row = (*(round(c * math.sin(half), 6) for c in axis), round(math.cos(half), 6))
            when = round(start + (FOLD_S - LATE_S) * t, 4)
            if when > 0.0:
                times.append((when,))
                turns.append(row)
                sizes.append((scale, scale, scale))
        if times[-1][0] < FOLD_S:
            times.append((FOLD_S,))
            turns.append(turns[-1])
            sizes.append(sizes[-1])
        clock = accessor(times, "SCALAR")
        for path, output in (("rotation", accessor(turns, "VEC4")), ("scale", accessor(sizes, "VEC3"))):
            animation["samplers"].append({"input": clock, "output": output, "interpolation": "LINEAR"})
            animation["channels"].append({"sampler": len(animation["samplers"]) - 1,
                                          "target": {"node": names.index(name), "path": path}})
    doc["animations"] = [animation]
    doc["asset"]["generator"] = "skies-of-clans tools/gen_landing_gear.py"
    return pack_glb(doc, bytes(buffer))


def pack_glb(doc: dict, buffer: bytes) -> bytes:
    buffer += b"\0" * (-len(buffer) % 4)
    doc["buffers"] = [{"byteLength": len(buffer)}]
    text = json.dumps(doc, separators=(",", ":"), sort_keys=True).encode("utf-8")
    text += b" " * (-len(text) % 4)
    return (struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(buffer)) + struct.pack("<II", len(text), 0x4E4F534A)
            + text + struct.pack("<II", len(buffer), 0x004E4942) + buffer)


def model_path(team: str, kind: str) -> Path:
    tm = "blu" if team == "blue" else "red"
    return ROOT / "assets" / "aircraft" / team / kind / f"ac_{tm}_{kind}.glb"


def airframe(path: Path) -> Tris:
    """Triangles of everything but the propellers, in model space."""
    doc, binary = read_glb(path)
    out: Tris = []
    for node in doc["nodes"]:
        if "mesh" in node and not node["name"].startswith("Propeller"):
            t = node.get("translation", (0.0, 0.0, 0.0))
            for tri in mesh_triangles(doc, binary, node["mesh"]):
                out.append(tuple((p[0] + t[0], p[1] + t[1], p[2] + t[2]) for p in tri[:3]))  # type: ignore[arg-type]
    return out


def door_colour(team: str, kind: str) -> int:
    """Colour of the airframe's underside."""
    if kind in BUILT_IN or kind in IDS:
        return STEEL
    return IVORY if team == "blue" else gpm.RED_PRIMARY


def build(team: str, kind: str, layout: Layout) -> Gear:
    path = model_path(team, kind)
    skin = airframe(path)
    hinge_x, wheel_x, z = layout.main
    top = underside(skin, hinge_x, z)
    third_top = underside(skin, 0.01, layout.third)
    if top is None or third_top is None:
        raise ValueError(f"{path.name}: no airframe above a leg")
    parts: list[Part] = []
    folds: dict[str, tuple[Vec3, float, float]] = {}
    hinge_y = round(top + EMBED, 3)
    door = door_colour(team, kind)
    for name, side in (("LegLeft", -1.0), ("LegRight", 1.0)):
        axle = (side * (wheel_x - hinge_x), layout.ground + layout.radius - hinge_y, 0.0)
        parts.append(Part(name, main_leg(axle, layout.radius, side, layout.twin, door), (side * hinge_x, hinge_y, z)))
        if layout.fold == "back":
            folds[name] = ((1.0, 0.0, 0.0), -96.0, 0.0)
        else:
            folds[name] = ((0.0, 0.0, 1.0), side * (-92.0 if layout.fold == "in" else 88.0), 0.0)
    pitch = 0.0
    third_y = round(third_top + EMBED, 3)
    if layout.tail:
        radius = round(layout.radius * 0.5, 3)
        bottom = third_top - radius * 2.3
        reach = layout.third + radius * 0.4 - z
        pitch = math.degrees(math.atan2(bottom - layout.ground, reach))
        axle = (0.0, bottom + radius - third_y, radius * 0.4)
        parts.append(Part("LegTail", third_leg(axle, radius, True, False), (0.0, third_y, layout.third)))
        folds["LegTail"] = ((1.0, 0.0, 0.0), 100.0, LATE_S)
    else:
        radius = round(layout.radius * 0.8, 3)
        axle = (0.0, layout.ground + radius - third_y, 0.0)
        parts.append(Part("LegNose", third_leg(axle, radius, False, layout.twin), (0.0, third_y, layout.third)))
        folds["LegNose"] = ((1.0, 0.0, 0.0), -98.0, LATE_S)
    triangles = sum(part.mesh.triangle_count() for part in parts)
    glb = gpm.build_glb(path.stem + "_gear", parts)
    return Gear(with_folding(glb, folds), round(pitch, 2), triangles)


def fixed_pitch(team: str, kind: str) -> float:
    """Angle at which a model with its own wheels rests on them: the ground line under main and tail wheel."""
    points = sorted({(round(p[2], 3), round(p[1], 3)) for tri in airframe(model_path(team, kind)) for p in tri})
    main = min(points, key=lambda p: p[1])
    # The ground touches the main wheel and one more point; everything else lies above that line.
    best = 90.0
    for zz, y in points:
        if zz > main[0] + 1.5:
            best = min(best, math.degrees(math.atan2(y - main[1], zz - main[0])))
    has_nose_wheel = any(zz < main[0] - 1.0 and y < main[1] + 0.25 for zz, y in points)
    return 0.0 if has_nose_wheel else round(best, 2)


def owners(team: str, kind: str) -> tuple[str, ...]:
    """The clans whose definition uses this model."""
    return (team, "red") if kind in SHARED else (team,)


def definition(team: str, kind: str, pitch: float, gear: bool, owner: str = "") -> tuple[Path, str]:
    """The definition of `owner` (default: the clan of the model) with its gear link and parked angle."""
    path = ROOT / "content" / "aircraft" / f"{owner or team}_{IDS.get(kind, kind)}.tres"
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'\[ext_resource [^\n]*id="gear_model"\]\n', "", text)
    text = re.sub(r"(gear_scene|parked_pitch_deg) = [^\n]*\n", "", text)
    lines = ""
    if gear:
        model = model_path(team, kind)
        link = f"res://{model.parent.relative_to(ROOT).as_posix()}/{model.stem}_gear.glb"
        anchor = text.index("\n[resource]")
        head = text[:anchor].rstrip("\n")
        text = f'{head}\n[ext_resource type="PackedScene" path="{link}" id="gear_model"]\n{text[anchor:]}'
        lines += 'gear_scene = ExtResource("gear_model")\n'
    if pitch != 0.0:
        lines += f"parked_pitch_deg = {pitch}\n"
    return path, re.sub(r"(wreck_scene = [^\n]*\n)", lambda m: m.group(1) + lines, text, count=1)


def strip(kind: str) -> None:
    """Drops the triangles of the built-in wheels from the three files of a model."""
    boxes = BUILT_IN[kind]
    path = model_path("blue", kind)
    for suffix in ("", "_lod1", "_wreck"):
        file = path.with_name(path.stem + suffix + ".glb")
        doc, binary = read_glb(file)
        buffer = bytearray(binary)
        removed = 0
        for node in doc["nodes"]:
            if "mesh" not in node or node["name"].startswith("Propeller"):
                continue
            t = node.get("translation", [0.0, 0.0, 0.0])
            prim = doc["meshes"][node["mesh"]]["primitives"][0]
            pos = [tuple(p[i] + t[i] for i in range(3)) for p in read_accessor(doc, binary, prim["attributes"]["POSITION"])]
            idx = [i[0] for i in read_accessor(doc, binary, prim["indices"])]
            keep: list[int] = []
            for k in range(0, len(idx), 3):
                tri = [pos[i] for i in idx[k:k + 3]]
                c = [sum(p[i] for p in tri) / 3.0 for i in range(3)]
                if any(x0 <= abs(c[0]) <= x1 and c[1] < y and z0 <= c[2] <= z1 for x0, x1, y, z0, z1 in boxes):
                    removed += 1
                else:
                    keep += idx[k:k + 3]
            acc = doc["accessors"][prim["indices"]]
            view = doc["bufferViews"][acc["bufferView"]]
            fmt = {5125: "I", 5123: "H"}[acc["componentType"]]
            struct.pack_into(f"<{len(keep)}{fmt}", buffer, view.get("byteOffset", 0) + acc.get("byteOffset", 0), *keep)
            acc["count"] = len(keep)
            for key in ("min", "max"):
                acc.pop(key, None)
        if removed:
            file.write_bytes(pack_glb(doc, bytes(buffer)))
        print(f"gen_landing_gear: {file.name}: {removed} triangles of built-in wheels removed")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare instead of writing")
    parser.add_argument("--strip", action="store_true", help="cut the built-in wheels out of the third-party models")
    args = parser.parse_args()
    if args.strip:
        for kind in BUILT_IN:
            strip(kind)
    outputs: dict[str, bytes] = {}
    for (team, kind), layout in LAYOUTS.items():
        gear = build(team, kind, layout)
        if gear.triangles > BUDGET:
            raise ValueError(f"{team} {kind}: {gear.triangles} triangles, budget {BUDGET}")
        model = model_path(team, kind)
        outputs[model.with_name(model.stem + "_gear.glb").relative_to(ROOT).as_posix()] = gear.glb
        for owner in owners(team, kind):
            path, text = definition(team, kind, gear.parked_pitch_deg, True, owner)
            outputs[path.relative_to(ROOT).as_posix()] = text.encode("utf-8")
        if not args.check:
            print(f"gen_landing_gear: {team} {kind}: {gear.triangles} triangles, parked {gear.parked_pitch_deg} deg")
    for team, kind in FIXED:
        for owner in owners(team, kind):
            path, text = definition(team, kind, fixed_pitch(team, kind), False, owner)
            outputs[path.relative_to(ROOT).as_posix()] = text.encode("utf-8")
    return gpm.write_outputs(outputs, args.check)


if __name__ == "__main__":
    sys.exit(main())
