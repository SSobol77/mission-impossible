#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the Blue aircraft roster T1-T3 (M4-10) as binary glTF without Blender.

Nine airframes per docs/assets/11-art-bible.md §4 (Swift, Swift Mk2, Kestrel, Lancer, Lancer Jet,
Sabrewing, Pelican, Pelican II, Albatross), each as three files in
assets/aircraft/blue/<role>_t<n>/:

  ac_blu_<role>_t<n>.glb        LOD0 (<= 2,500 tris): `Body`, moving parts and sockets, animations
  ac_blu_<role>_t<n>_lod1.glb   LOD1 (<= 600 tris): `Body` + `Propeller*` / `Exhaust*`, same spin/pulse
  ac_blu_<role>_t<n>_wreck.glb  2-4 charred break-up chunks `Chunk1..n` (<= 150 tris each)

Contract (art bible §4, 12 §5): metres, +Y up, forward = -Z, origin at the centre of mass, one
material `mat_palette` with palette UVs. Node names:
  Body; Propeller[, Propeller2..] (spin about Z) or Exhaust[, Exhaust2..] (scaled by the pulse);
  GearL, GearR, GearN (hinge pivots, rest pose = retracted: aircraft are always airborne);
  FlapL, FlapR (hinge at the flap leading edge, rest 0); bombers: BayDoorL, BayDoorR (hinged at the
  outer edges, rest closed) and Turret (yaw pivot) > TurretGun (pitch pivot, guns point aft);
  sockets (empty nodes): Socket_Muzzle_L/R (guns), Socket_Engine[2..] (damage smoke),
  Socket_Camera (scouts), Socket_Rail_<n> (missile rails), Socket_Bay (bomb release),
  Socket_Pylon_<n> (glide bombs).
Animations (glTF actions): prop_spin (loop) or exhaust_pulse (loop); gear_up, gear_down; flaps
(0 -> 1, the player seeks it as a blend); bombers bay_open, bay_close. Damage state `_dmg` is a
material (palette rows offset to the charred variant), not a mesh.

Usage:
  gen_blue_aircraft.py            write all models
  gen_blue_aircraft.py --check    exit 1 if a committed model differs from the generator
"""

from __future__ import annotations

import argparse
import math
import sys
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_placeholder_models import (  # noqa: E402  (path set up above)
    BLUE_ACCENT,
    BLUE_DARK,
    BLUE_PRIMARY,
    METAL_DARK,
    METAL_LIGHT,
    Channel,
    KeyAnimation,
    Mesh,
    Part,
    SpinAnimation,
    Vec3,
    box,
    build_glb,
    loft,
    merge,
    panel,
    propeller,
    ring,
    translated,
    write_outputs,
)

CHARRED = 6
GEAR_TIME = 1.2
FLAP_TIME = 1.0
FLAP_DEG = 35.0
BAY_TIME = 0.8
BAY_DEG = 80.0
PULSE_TIME = 0.4


def quat_x(deg: float) -> tuple[float, float, float, float]:
    a = math.radians(deg) / 2
    return (math.sin(a), 0.0, 0.0, math.cos(a))


def quat_z(deg: float) -> tuple[float, float, float, float]:
    a = math.radians(deg) / 2
    return (0.0, 0.0, math.sin(a), math.cos(a))


IDENTITY = (0.0, 0.0, 0.0, 1.0)


@dataclass
class Engine:
    """One engine: tractor/pusher propeller (`radius` = blade length) or jet (`radius` = nozzle)."""

    kind: str  # "prop" or "jet"
    x: float
    y: float
    z: float  # propeller plane or nozzle exit
    radius: float
    blades: int = 2
    nacelle: tuple[float, float] = (0.0, 0.0)  # (front z, back z) of a wing nacelle; (0, 0) = none


@dataclass
class Airframe:
    """Parametric Blue airframe: rounded fuselage stations, tapered wing, tail, engines and details.
    Every LOD and the wreck chunks are built from the same numbers."""

    key: str  # "<role>_t<n>"
    title: str
    span: float
    # Fuselage stations front to back: (z, half width, half height, centre y).
    fuselage: list[tuple[float, float, float, float]]
    # Wing: root leading/trailing z, tip leading/trailing z, root x, y, dihedral (deg), thickness root/tip.
    wing: tuple[float, float, float, float, float, float, float, float, float]
    # Horizontal tail: root le/te z, tip le/te z, half span, y.
    htail: tuple[float, float, float, float, float, float]
    # Vertical tail(s): x positions, root le/te z, tip le/te z, base y, top y.
    fins: tuple[tuple[float, ...], float, float, float, float, float, float]
    canopy: list[tuple[float, float, float, float]]
    engines: list[Engine]
    gear: list[tuple[str, float, float, float, float]]  # (node, x, y hinge, z, leg length)
    guns: list[tuple[float, float, float]] = field(default_factory=list)  # muzzle positions
    rails: list[tuple[float, float, float]] = field(default_factory=list)
    pylons: list[tuple[float, float, float]] = field(default_factory=list)
    bay: tuple[float, float, float, float] | None = None  # (front z, back z, half width, bottom y)
    turret: tuple[float, float, float] | None = None  # rear turret pivot
    camera: tuple[float, float, float] | None = None
    extras: Callable[[Mesh, int], None] | None = None
    accent: int = BLUE_ACCENT
    primary: int = BLUE_PRIMARY

    def sides(self, lod: int) -> int:
        return 12 if lod == 0 else 6

    def wing_points(self) -> tuple[Vec3, Vec3, Vec3, Vec3]:
        """Right-wing (x > 0) root le, root te, tip le, tip te."""
        rle, rte, tle, tte, rx, y, dih, _t0, _t1 = self.wing
        half = self.span / 2
        tip_y = y + (half - rx) * math.tan(math.radians(dih))
        return (rx, y, rle), (rx, y, rte), (half, tip_y, tle), (half, tip_y, tte)


def mirror_x(p: Vec3, side: float) -> Vec3:
    return (p[0] * side, p[1], p[2])


def lerp3(a: Vec3, b: Vec3, t: float) -> Vec3:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def ellipse_ring(z: float, rx: float, ry: float, y0: float, sides: int, x0: float = 0.0) -> list[Vec3]:
    return [(x0 + p[0], p[1], p[2]) for p in ring(z, rx, ry, sides, y0)]


# --- Shared parts ------------------------------------------------------------------------------------


def fuselage(mesh: Mesh, af: Airframe, lod: int, stations: list[tuple[float, float, float, float]] | None = None) -> None:
    secs = [ring(z, rx, ry, af.sides(lod), y0) for z, rx, ry, y0 in (stations or af.fuselage)]
    loft(mesh, secs, af.primary, METAL_LIGHT)


def canopy(mesh: Mesh, af: Airframe, lod: int) -> None:
    secs = [ring(z, rx, ry, 8 if lod == 0 else 4, y0) for z, rx, ry, y0 in af.canopy]
    loft(mesh, secs, af.accent, BLUE_DARK, cap_front=False, cap_back=False)


def wing_halves(mesh: Mesh, af: Airframe, sides: tuple[float, ...] = (-1.0, 1.0), flap_cut: bool = True) -> None:
    """Both wing panels; with `flap_cut` the inboard trailing edge leaves room for the flap parts."""
    rle, rte, tle, tte = af.wing_points()
    t0, t1 = af.wing[7], af.wing[8]
    for side in sides:
        if flap_cut:
            # Inboard: shortened trailing edge (the flap sits behind it); outboard: full chord.
            flap_out = 0.45
            mid_le, mid_te = lerp3(rle, tle, flap_out), lerp3(rte, tte, flap_out)
            chord_root = rte[2] - rle[2]
            cut_root = (rte[0], rte[1], rte[2] - chord_root * 0.25)
            chord_mid = mid_te[2] - mid_le[2]
            cut_mid = (mid_te[0], mid_te[1], mid_te[2] - chord_mid * 0.25)
            tm = t0 + (t1 - t0) * flap_out
            panel(mesh, mirror_x(rle, side), mirror_x(cut_root, side), mirror_x(mid_le, side), mirror_x(cut_mid, side),
                  t0, tm, af.primary, METAL_LIGHT)
            panel(mesh, mirror_x(mid_le, side), mirror_x(mid_te, side), mirror_x(tle, side), mirror_x(tte, side),
                  tm, t1, af.primary, METAL_LIGHT)
        else:
            panel(mesh, mirror_x(rle, side), mirror_x(rte, side), mirror_x(tle, side), mirror_x(tte, side),
                  t0, t1, af.primary, METAL_LIGHT)


def flap_mesh(af: Airframe, side: float) -> tuple[Mesh, Vec3]:
    """Flap of one wing around its hinge (leading edge of the flap) at the returned origin."""
    rle, rte, tle, tte = af.wing_points()
    flap_out = 0.45
    mid_te = lerp3(rte, tte, flap_out)
    mid_le = lerp3(rle, tle, flap_out)
    root_h = (rte[0], rte[1], rte[2] - (rte[2] - rle[2]) * 0.25)
    mid_h = (mid_te[0], mid_te[1], mid_te[2] - (mid_te[2] - mid_le[2]) * 0.25)
    hinge = mirror_x(root_h, side)
    flap = Mesh()

    def rel(p: Vec3) -> Vec3:
        q = mirror_x(p, side)
        return (q[0] - hinge[0], q[1] - hinge[1], q[2] - hinge[2])

    panel(flap, rel(root_h), rel(rte), rel(mid_h), rel(mid_te), af.wing[7] * 0.5, af.wing[7] * 0.35, af.primary,
          METAL_LIGHT)
    return flap, hinge


def tail(mesh: Mesh, af: Airframe, lod: int) -> None:
    rle, rte, tle, tte, half, y = af.htail
    for side in (-1.0, 1.0):
        panel(mesh, (0.0, y, rle), (0.0, y, rte), (side * half, y + 0.05, tle), (side * half, y + 0.05, tte),
              0.16 * (af.span / 10.0) ** 0.5, 0.06, af.primary, METAL_LIGHT)
    xs, frle, frte, ftle, ftte, base, top = af.fins
    for x in xs:
        panel(mesh, (x, base, frle), (x, base, frte), (x, top, ftle), (x, top, ftte), 0.16, 0.06, af.primary, None,
              vertical=True)
        if lod == 0:
            # Dark fin cap (Blue panel line colour).
            cap = top + (top - base) * 0.1
            panel(mesh, (x, top, ftle), (x, top, ftte), (x, cap, ftle + (ftte - ftle) * 0.25), (x, cap, ftte), 0.06,
                  0.04, BLUE_DARK, None, vertical=True)


def emblem(mesh: Mesh, x: float, y: float, z: float, r: float, lod: int) -> None:
    """Blue clan emblem on a top surface: a circle with a stylised falcon wing inside (art bible §3)."""
    up = (0.0, 1.0, 0.0)
    if lod > 0:
        pts = [(x + r * math.sin(2 * math.pi * i / 6), y, z + r * math.cos(2 * math.pi * i / 6)) for i in range(6)]
        for i in range(1, 5):
            mesh.tri(pts[0], pts[i], pts[i + 1], BLUE_ACCENT, None, up)
        return
    n = 10
    inner, outer = r * 0.78, r
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p = [(x + rr * math.sin(a), y, z + rr * math.cos(a)) for rr, a in ((inner, a0), (outer, a0), (outer, a1),
                                                                          (inner, a1))]
        mesh.quad(p[0], p[1], p[2], p[3], BLUE_ACCENT, None, up)
    # Falcon wing: three swept feathers from the lower left to the upper right.
    for k in range(3):
        off = (k - 1) * r * 0.22
        root = (x - r * 0.45, y, z + r * 0.35 + off * 0.3)
        tip = (x + r * 0.55, y, z - r * 0.25 + off)
        mesh.tri(root, (tip[0], y, tip[2] + r * 0.16), tip, BLUE_DARK if k == 1 else BLUE_ACCENT, None, up)


def wing_emblems(mesh: Mesh, af: Airframe, lod: int) -> None:
    rle, rte, tle, tte = af.wing_points()
    t = 0.68
    le, te = lerp3(rle, tle, t), lerp3(rte, tte, t)
    centre = lerp3(le, te, 0.5)
    r = min((te[2] - le[2]) * 0.38, af.span * 0.06)
    thickness = af.wing[7] + (af.wing[8] - af.wing[7]) * t
    for side in (-1.0, 1.0):
        emblem(mesh, side * centre[0], centre[1] + thickness * 0.5 + 0.02, centre[2], r, lod)


def nacelle(mesh: Mesh, e: Engine, lod: int, colour: int = BLUE_DARK) -> None:
    front, back = e.nacelle
    if front == back:
        return
    n = 10 if lod == 0 else 6
    r = max(e.radius * 0.38, 0.45) if e.kind == "prop" else e.radius * 1.15
    secs = [ellipse_ring(front, r * 0.8, r * 0.8, e.y, n, e.x), ellipse_ring(front + (back - front) * 0.2, r, r, e.y, n, e.x),
            ellipse_ring(back - (back - front) * 0.25, r * 0.9, r * 0.9, e.y, n, e.x),
            ellipse_ring(back, r * 0.35, r * 0.35, e.y + r * 0.2, n, e.x)]
    loft(mesh, secs, colour, METAL_DARK)


def exhaust_mesh(e: Engine, lod: int) -> Mesh:
    """Cyan engine glow cone (Blue engine glow) around the nozzle exit at the part origin."""
    m = Mesh()
    n = 8 if lod == 0 else 5
    loft(m, [ring(0.0, e.radius, e.radius, n), ring(e.radius * 1.4, e.radius * 0.55, e.radius * 0.55, n),
             ring(e.radius * 2.6, 0.02, 0.02, n)], BLUE_ACCENT, None)
    return m


def nozzle(mesh: Mesh, e: Engine, lod: int) -> None:
    n = 10 if lod == 0 else 6
    loft(mesh, [ellipse_ring(e.z - e.radius * 1.2, e.radius * 1.15, e.radius * 1.15, e.y, n, e.x),
                ellipse_ring(e.z, e.radius, e.radius, e.y, n, e.x)], METAL_DARK, None, cap_front=False, cap_back=False)


def gear_leg(length: float, lod: int) -> Mesh:
    """Leg hanging down from the hinge at the origin, wheel at the bottom (rest pose rotates it up)."""
    m = Mesh()
    w = 0.06 + length * 0.03
    box(m, (-w, -length, -w), (w, 0.0, w), METAL_DARK)
    wr = 0.18 + length * 0.12
    if lod == 0:
        loft(m, [ellipse_ring(-wr, 0.08, wr * 0.9, -length, 6), ellipse_ring(wr, 0.08, wr * 0.9, -length, 6)],
             METAL_DARK, None)
    return m


def bay_door(af: Airframe, side: float) -> tuple[Mesh, Vec3]:
    front, back, half_w, bottom = af.bay
    hinge = (side * half_w, bottom, front)
    m = Mesh()
    box(m, (min(0.0, -side * half_w), -0.05, 0.0), (max(0.0, -side * half_w), 0.0, back - front), BLUE_DARK)
    return m, hinge


def turret_parts(af: Airframe, lod: int) -> tuple[Mesh, Mesh]:
    dome = Mesh()
    n = 8 if lod == 0 else 5
    loft(dome, [ring(-0.55, 0.15, 0.15, n, 0.25), ring(-0.35, 0.6, 0.5, n, 0.2), ring(0.4, 0.55, 0.45, n, 0.2),
                ring(0.6, 0.12, 0.12, n, 0.25)], BLUE_ACCENT, BLUE_DARK)
    guns = Mesh()
    for gx in (-0.16, 0.16):
        box(guns, (gx - 0.05, -0.05, 0.0), (gx + 0.05, 0.05, 1.6), METAL_DARK)
    return dome, guns


def engine_parts(af: Airframe, lod: int) -> tuple[list[Part], list[str], list[str]]:
    """Propeller / exhaust parts and their node names (props, exhausts)."""
    parts: list[Part] = []
    props: list[str] = []
    exhausts: list[str] = []
    for i, e in enumerate(af.engines):
        suffix = "" if i == 0 else str(i + 1)
        if e.kind == "prop":
            name = "Propeller" + suffix
            blades = e.blades if lod == 0 else 2
            parts.append(Part(name, propeller(e.radius, max(e.radius * 0.18, 0.2), af.accent, blades=blades,
                                              pusher=False), (e.x, e.y, e.z)))
            props.append(name)
        else:
            name = "Exhaust" + suffix
            parts.append(Part(name, exhaust_mesh(e, lod), (e.x, e.y, e.z)))
            exhausts.append(name)
    return parts, props, exhausts


def engine_animations(props: list[str], exhausts: list[str]) -> list[SpinAnimation | KeyAnimation]:
    anims: list[SpinAnimation | KeyAnimation] = []
    if props:
        anims.append(SpinAnimation("prop_spin", props[0], tuple(props[1:])))
    if exhausts:
        times = [0.0, PULSE_TIME / 2, PULSE_TIME]
        values = [(1.0, 1.0, 1.0), (1.12, 1.12, 1.35), (1.0, 1.0, 1.0)]
        anims.append(KeyAnimation("exhaust_pulse", [Channel(n, "scale", times, values) for n in exhausts]))
    return anims


def build_body(af: Airframe, lod: int) -> Mesh:
    body = Mesh()
    fuselage(body, af, lod)
    canopy(body, af, lod)
    wing_halves(body, af, flap_cut=lod == 0)
    tail(body, af, lod)
    for e in af.engines:
        nacelle(body, e, lod)
        if e.kind == "jet":
            nozzle(body, e, lod)
    wing_emblems(body, af, lod)
    if af.extras is not None:
        af.extras(body, lod)
    if lod == 0:
        for gx, gy, gz in af.guns:
            box(body, (gx - 0.05, gy - 0.05, gz), (gx + 0.05, gy + 0.05, gz + 0.7), METAL_DARK)
        for rx, ry, rz in af.rails:
            box(body, (rx - 0.06, ry, rz - 0.2), (rx + 0.06, ry + 0.12, rz + 1.6), METAL_DARK)
        for px, py, pz in af.pylons:
            box(body, (px - 0.08, py, pz - 0.3), (px + 0.08, py + 0.3, pz + 1.2), METAL_DARK)
    return body


def lod0_glb(af: Airframe) -> bytes:
    name = f"ac_blu_{af.key}"
    parts: list[Part] = [Part("Body", build_body(af, 0))]
    eparts, props, exhausts = engine_parts(af, 0)
    parts += eparts
    anims = engine_animations(props, exhausts)
    # Landing gear: rest pose retracted (rotated about X), gear_up / gear_down move between the poses.
    gear_channels_up: list[Channel] = []
    gear_channels_down: list[Channel] = []
    for node, gx, gy, gz, length in af.gear:
        fold = -90.0 if node == "GearN" else 90.0
        parts.append(Part(node, gear_leg(length, 0), (gx, gy, gz), rotation=quat_x(fold)))
        gear_channels_up.append(Channel(node, "rotation", [0.0, GEAR_TIME], [IDENTITY, quat_x(fold)]))
        gear_channels_down.append(Channel(node, "rotation", [0.0, GEAR_TIME], [quat_x(fold), IDENTITY]))
    anims.append(KeyAnimation("gear_up", gear_channels_up))
    anims.append(KeyAnimation("gear_down", gear_channels_down))
    flap_channels: list[Channel] = []
    for node, side in (("FlapL", -1.0), ("FlapR", 1.0)):
        flap, hinge = flap_mesh(af, side)
        parts.append(Part(node, flap, hinge))
        flap_channels.append(Channel(node, "rotation", [0.0, FLAP_TIME], [IDENTITY, quat_x(FLAP_DEG)]))
    anims.append(KeyAnimation("flaps", flap_channels))
    if af.bay is not None:
        opened, closed = [], []
        for node, side in (("BayDoorL", -1.0), ("BayDoorR", 1.0)):
            door, hinge = bay_door(af, side)
            parts.append(Part(node, door, hinge))
            angle = BAY_DEG * side
            opened.append(Channel(node, "rotation", [0.0, BAY_TIME], [IDENTITY, quat_z(angle)]))
            closed.append(Channel(node, "rotation", [0.0, BAY_TIME], [quat_z(angle), IDENTITY]))
        anims.append(KeyAnimation("bay_open", opened))
        anims.append(KeyAnimation("bay_close", closed))
        front, back, _w, bottom = af.bay
        parts.append(Part("Socket_Bay", None, (0.0, bottom - 0.1, (front + back) / 2)))
    if af.turret is not None:
        dome, guns = turret_parts(af, 0)
        parts.append(Part("Turret", dome, af.turret))
        parts.append(Part("TurretGun", guns, (0.0, 0.3, 0.2), parent="Turret"))
    for i, (gx, gy, gz) in enumerate(af.guns[:2]):
        parts.append(Part("Socket_Muzzle_L" if i == 0 else "Socket_Muzzle_R", None, (gx, gy, gz - 0.05)))
    for i, e in enumerate(af.engines):
        z = e.nacelle[1] if e.nacelle[0] != e.nacelle[1] else e.z + (0.6 if e.kind == "prop" else 0.0)
        parts.append(Part("Socket_Engine" + ("" if i == 0 else str(i + 1)), None, (e.x, e.y, z)))
    if af.camera is not None:
        parts.append(Part("Socket_Camera", None, af.camera))
    for i, p in enumerate(af.rails):
        parts.append(Part(f"Socket_Rail_{i + 1}", None, p))
    for i, p in enumerate(af.pylons):
        parts.append(Part(f"Socket_Pylon_{i + 1}", None, p))
    return build_glb(name, parts, anims)


def lod1_glb(af: Airframe) -> bytes:
    parts: list[Part] = [Part("Body", build_body(af, 1))]
    eparts, props, exhausts = engine_parts(af, 1)
    parts += eparts
    return build_glb(f"ac_blu_{af.key}_lod1", parts, engine_animations(props, exhausts))


def wreck_glb(af: Airframe) -> bytes:
    """Charred break-up chunks: front fuselage (with the canopy and the engines on it), rear fuselage
    with the tail, and the two wings. Every chunk is modelled around its own centre (part origin)."""
    split = (af.wing[0] + af.wing[1]) / 2
    front_st = [s for s in af.fuselage if s[0] < split]
    back_st = [s for s in af.fuselage if s[0] >= split]
    mid = min(af.fuselage, key=lambda s: abs(s[0] - split))
    front_st = front_st + [(split, mid[1], mid[2], mid[3])]
    back_st = [(split, mid[1], mid[2], mid[3])] + back_st

    def chunk(build: Callable[[Mesh], None]) -> tuple[Mesh, Vec3]:
        m = Mesh(variant=CHARRED)
        build(m)
        n = len(m.positions)
        c = (sum(p[0] for p in m.positions) / n, sum(p[1] for p in m.positions) / n, sum(p[2] for p in m.positions) / n)
        return translated(m, (-c[0], -c[1], -c[2])), c

    def front(m: Mesh) -> None:
        loft(m, [ring(z, rx, ry, 6, y0) for z, rx, ry, y0 in front_st], af.primary, METAL_LIGHT)
        loft(m, [ring(z, rx, ry, 4, y0) for z, rx, ry, y0 in af.canopy[:3]], af.accent, None)

    def back(m: Mesh) -> None:
        loft(m, [ring(z, rx, ry, 5, y0) for z, rx, ry, y0 in back_st], af.primary, METAL_LIGHT)
        rle, rte, tle, tte, half, y = af.htail
        panel(m, (-half, y, tle), (-half, y, tte), (half, y, tle), (half, y, tte), 0.12, 0.12, af.primary, None)
        xs, frle, frte, ftle, ftte, base, top = af.fins
        panel(m, (xs[0], base, frle), (xs[0], base, frte), (xs[0], top, ftle), (xs[0], top, ftte), 0.14, 0.06,
              af.primary, None, vertical=True)

    def wing(side: float) -> Callable[[Mesh], None]:
        def build(m: Mesh) -> None:
            wing_halves(m, af, sides=(side,), flap_cut=False)
            for e in af.engines:
                if e.nacelle[0] != e.nacelle[1] and e.x * side > 0:
                    nacelle(m, e, 1)
        return build

    parts = []
    for name, builder in (("Chunk1", front), ("Chunk2", back), ("Chunk3", wing(-1.0)), ("Chunk4", wing(1.0))):
        mesh, centre = chunk(builder)
        parts.append(Part(name, mesh, centre))
    return build_glb(f"ac_blu_{af.key}_wreck", parts)


# --- The nine airframes ------------------------------------------------------------------------------


def swift_extras(camera_z: float) -> Callable[[Mesh, int], None]:
    def extras(m: Mesh, lod: int) -> None:
        # Camera pod under the nose: rounded capsule with a dark lens.
        n = 8 if lod == 0 else 4
        loft(m, [ring(camera_z - 0.45, 0.05, 0.05, n, -0.72), ring(camera_z - 0.3, 0.26, 0.24, n, -0.72),
                 ring(camera_z + 0.5, 0.24, 0.22, n, -0.70), ring(camera_z + 0.8, 0.06, 0.06, n, -0.62)],
             METAL_LIGHT, METAL_DARK)
        if lod == 0:
            box(m, (-0.12, -0.84, camera_z - 0.5), (0.12, -0.62, camera_z - 0.38), BLUE_DARK)
            # Wing struts of the high wing.
            for side in (-1.0, 1.0):
                panel(m, (side * 0.55, -0.45, -0.2), (side * 0.55, -0.45, 0.15), (side * 2.6, 0.75, -0.3),
                      (side * 2.6, 0.75, 0.0), 0.08, 0.06, METAL_DARK, None, vertical=False)
    return extras


def sensor_pods(m: Mesh, lod: int, half: float, y: float, z: float) -> None:
    n = 8 if lod == 0 else 4
    for side in (-1.0, 1.0):
        loft(m, [ellipse_ring(z - 0.9, 0.05, 0.05, y, n, side * half), ellipse_ring(z - 0.6, 0.2, 0.2, y, n, side * half),
                 ellipse_ring(z + 0.5, 0.18, 0.18, y, n, side * half), ellipse_ring(z + 0.8, 0.05, 0.05, y, n, side * half)],
             BLUE_ACCENT, BLUE_DARK)


def swift_mk2_extras(m: Mesh, lod: int) -> None:
    swift_extras(-2.3)(m, lod)
    sensor_pods(m, lod, 6.0, 0.95, -0.6)


def kestrel_extras(m: Mesh, lod: int) -> None:
    # Dorsal radar disc on a short pylon (rounded saucer) and the decoy drone bay doors underneath.
    n = 14 if lod == 0 else 6
    cx, cy, cz, r = 0.0, 1.55, 1.4, 2.1
    top = [(cx + r * math.sin(2 * math.pi * i / n), cy, cz + r * math.cos(2 * math.pi * i / n)) for i in range(n)]
    hub_top, hub_bot = (cx, cy + 0.22, cz), (cx, cy - 0.18, cz)
    for i in range(n):
        a, b = top[i], top[(i + 1) % n]
        m.tri(hub_top, a, b, BLUE_ACCENT if i % 2 == 0 else BLUE_DARK, None, (0.0, 1.0, 0.0))
        m.tri(hub_bot, a, b, BLUE_DARK, None, (0.0, -1.0, 0.0))
    box(m, (-0.12, 0.65, cz - 0.4), (0.12, cy - 0.1, cz + 0.4), METAL_DARK)
    if lod == 0:
        box(m, (-0.45, -0.86, -0.6), (0.45, -0.80, 1.2), BLUE_DARK)


def sabrewing_extras(m: Mesh, lod: int) -> None:
    # Canards just behind the cockpit.
    for side in (-1.0, 1.0):
        panel(m, (side * 0.55, 0.1, -3.4), (side * 0.55, 0.1, -2.5), (side * 1.9, 0.15, -2.9),
              (side * 1.9, 0.15, -2.55), 0.1, 0.05, BLUE_PRIMARY, METAL_LIGHT)
    if lod == 0:
        # Intake lips either side of the cockpit (rounded Blue intakes).
        for side in (-1.0, 1.0):
            loft(m, [ellipse_ring(-2.2, 0.32, 0.38, -0.05, 8, side * 0.82), ellipse_ring(-1.4, 0.36, 0.42, -0.05, 8,
                                                                                    side * 0.82)],
                 BLUE_DARK, METAL_DARK, cap_front=True, cap_back=False)


def pelican_extras(glass_z: float, length: float) -> Callable[[Mesh, int], None]:
    def extras(m: Mesh, lod: int) -> None:
        # Glass bomb-aimer nose (accent glazing) under the cockpit.
        n = 10 if lod == 0 else 5
        loft(m, [ring(glass_z, 0.1, 0.1, n, -0.2), ring(glass_z + 0.5, 0.95, 0.85, n, -0.15),
                 ring(glass_z + length, 1.15, 1.05, n, -0.05)], BLUE_ACCENT, BLUE_DARK, cap_back=False)
    return extras


def albatross_extras(m: Mesh, lod: int) -> None:
    pelican_extras(-12.4, 1.6)(m, lod)


AIRFRAMES: list[Airframe] = [
    Airframe(
        key="scout_t1", title="Swift", span=11.0,
        fuselage=[(-3.3, 0.38, 0.42, 0.0), (-2.9, 0.55, 0.6, 0.02), (-1.5, 0.62, 0.72, 0.08), (0.6, 0.55, 0.62, 0.1),
                  (2.4, 0.32, 0.38, 0.15), (3.9, 0.12, 0.16, 0.25)],
        wing=(-1.0, 0.6, -0.65, 0.2, 0.4, 0.78, 1.5, 0.22, 0.1),
        htail=(3.0, 3.85, 3.4, 3.9, 1.9, 0.28),
        fins=((0.0,), 2.6, 3.9, 3.4, 3.95, 0.35, 1.6),
        canopy=[(-1.9, 0.05, 0.05, 0.62), (-1.5, 0.4, 0.34, 0.62), (0.3, 0.38, 0.3, 0.66), (1.0, 0.06, 0.06, 0.66)],
        engines=[Engine("prop", 0.0, 0.0, -3.38, 1.15, blades=2)],
        gear=[("GearL", -0.7, -0.5, -0.9, 0.9), ("GearR", 0.7, -0.5, -0.9, 0.9)],
        guns=[(-0.35, -0.2, -2.9), (0.35, -0.2, -2.9)],
        camera=(0.0, -0.82, -2.8),
        extras=swift_extras(-2.3),
    ),
    Airframe(
        key="scout_t2", title="Swift Mk2", span=12.0,
        fuselage=[(-3.7, 0.3, 0.32, 0.0), (-3.3, 0.52, 0.56, 0.02), (-1.6, 0.64, 0.74, 0.08), (0.8, 0.56, 0.64, 0.1),
                  (2.7, 0.32, 0.38, 0.15), (4.3, 0.12, 0.16, 0.25)],
        wing=(-1.05, 0.65, -0.6, 0.2, 0.4, 0.78, 1.5, 0.22, 0.1),
        htail=(3.3, 4.2, 3.7, 4.3, 2.1, 0.28),
        fins=((0.0,), 2.9, 4.3, 3.7, 4.35, 0.35, 1.75),
        canopy=[(-1.9, 0.05, 0.05, 0.64), (-1.5, 0.42, 0.34, 0.64), (0.4, 0.4, 0.3, 0.68), (1.1, 0.06, 0.06, 0.68)],
        engines=[Engine("prop", 0.0, 0.0, -3.8, 1.3, blades=4)],
        gear=[("GearL", -0.75, -0.5, -0.9, 0.95), ("GearR", 0.75, -0.5, -0.9, 0.95)],
        guns=[(-0.38, -0.2, -3.1), (0.38, -0.2, -3.1)],
        camera=(0.0, -0.82, -2.8),
        extras=swift_mk2_extras,
    ),
    Airframe(
        key="scout_t3", title="Kestrel", span=13.0,
        fuselage=[(-5.6, 0.1, 0.1, 0.05), (-4.8, 0.45, 0.48, 0.05), (-2.8, 0.75, 0.78, 0.1), (0.8, 0.8, 0.8, 0.12),
                  (3.6, 0.62, 0.62, 0.15), (5.2, 0.5, 0.5, 0.15)],
        wing=(-1.4, 1.4, -0.2, 1.4, 0.6, 0.2, 2.0, 0.32, 0.12),
        htail=(3.9, 5.2, 4.7, 5.3, 2.4, 0.35),
        fins=((0.0,), 3.4, 5.1, 4.6, 5.4, 0.6, 2.3),
        canopy=[(-4.0, 0.05, 0.05, 0.6), (-3.6, 0.42, 0.36, 0.62), (-2.0, 0.42, 0.34, 0.68), (-1.2, 0.06, 0.06, 0.7)],
        engines=[Engine("jet", 0.0, 0.15, 5.25, 0.42)],
        gear=[("GearL", -1.0, -0.5, 0.0, 1.0), ("GearR", 1.0, -0.5, 0.0, 1.0), ("GearN", 0.0, -0.55, -4.0, 0.9)],
        guns=[(-0.4, -0.15, -4.4), (0.4, -0.15, -4.4)],
        camera=(0.0, -0.75, -4.6),
        extras=kestrel_extras,
    ),
    Airframe(
        key="fighter_t1", title="Lancer", span=10.0,
        fuselage=[(-3.55, 0.48, 0.52, 0.0), (-3.0, 0.62, 0.66, 0.02), (-1.6, 0.70, 0.76, 0.05), (0.2, 0.62, 0.70, 0.05),
                  (2.0, 0.42, 0.50, 0.08), (3.6, 0.16, 0.22, 0.15)],
        wing=(-1.4, 0.5, -0.75, 0.15, 0.5, -0.38, 4.0, 0.26, 0.1),
        htail=(2.6, 3.55, 3.1, 3.6, 1.8, 0.18),
        fins=((0.0,), 2.3, 3.6, 3.15, 3.65, 0.3, 1.55),
        canopy=[(-1.3, 0.05, 0.05, 0.78), (-0.9, 0.32, 0.30, 0.72), (0.1, 0.30, 0.28, 0.70), (0.8, 0.06, 0.06, 0.70)],
        engines=[Engine("prop", 0.0, 0.0, -3.62, 1.25, blades=3)],
        gear=[("GearL", -1.3, -0.45, -1.0, 0.8), ("GearR", 1.3, -0.45, -1.0, 0.8)],
        guns=[(-2.2, -0.36, -1.9), (2.2, -0.36, -1.9)],
    ),
    Airframe(
        key="fighter_t2", title="Lancer Jet", span=10.0,
        fuselage=[(-4.6, 0.12, 0.12, 0.0), (-3.9, 0.48, 0.5, 0.0), (-2.0, 0.72, 0.74, 0.05), (1.0, 0.72, 0.72, 0.05),
                  (3.6, 0.5, 0.5, 0.1), (4.4, 0.42, 0.42, 0.1)],
        wing=(-1.3, 0.9, -0.5, 0.5, 0.6, -0.2, 2.0, 0.24, 0.1),
        htail=(3.0, 4.2, 3.8, 4.3, 2.0, 0.3),
        fins=((0.0,), 2.4, 4.2, 3.7, 4.4, 0.4, 1.9),
        canopy=[(-3.2, 0.05, 0.05, 0.55), (-2.8, 0.38, 0.32, 0.58), (-1.4, 0.38, 0.30, 0.64), (-0.7, 0.06, 0.06, 0.66)],
        engines=[Engine("jet", 0.0, 0.1, 4.45, 0.4)],
        gear=[("GearL", -1.2, -0.5, 0.2, 0.9), ("GearR", 1.2, -0.5, 0.2, 0.9), ("GearN", 0.0, -0.5, -3.2, 0.8)],
        guns=[(-0.35, -0.1, -4.0), (0.35, -0.1, -4.0)],
        rails=[(-3.4, -0.42, -0.6), (3.4, -0.42, -0.6)],
    ),
    Airframe(
        key="fighter_t3", title="Sabrewing", span=11.0,
        fuselage=[(-5.4, 0.1, 0.1, 0.0), (-4.5, 0.5, 0.5, 0.02), (-2.4, 0.8, 0.72, 0.05), (1.5, 0.86, 0.7, 0.05),
                  (4.2, 0.62, 0.55, 0.08), (5.0, 0.5, 0.48, 0.08)],
        # Swept delta: long root chord, short tip chord far aft.
        wing=(-1.8, 3.9, 2.4, 4.0, 0.7, -0.15, 0.0, 0.3, 0.08),
        htail=(4.2, 5.0, 4.9, 5.1, 0.9, 0.2),
        fins=((0.0,), 2.2, 4.9, 4.4, 5.3, 0.45, 2.4),
        canopy=[(-3.9, 0.05, 0.05, 0.52), (-3.5, 0.4, 0.34, 0.55), (-2.0, 0.4, 0.3, 0.62), (-1.2, 0.06, 0.06, 0.62)],
        engines=[Engine("jet", 0.0, 0.08, 5.05, 0.46)],
        gear=[("GearL", -1.3, -0.5, 1.8, 0.9), ("GearR", 1.3, -0.5, 1.8, 0.9), ("GearN", 0.0, -0.5, -3.6, 0.8)],
        guns=[(-0.42, -0.12, -4.5), (0.42, -0.12, -4.5)],
        rails=[(-2.4, -0.3, 1.0), (2.4, -0.3, 1.0), (-4.2, -0.25, 2.6), (4.2, -0.25, 2.6)],
        extras=sabrewing_extras,
    ),
    Airframe(
        key="bomber_t1", title="Pelican", span=22.0,
        fuselage=[(-7.2, 0.9, 0.85, -0.05), (-6.2, 1.25, 1.2, 0.0), (-3.0, 1.4, 1.4, 0.05), (2.5, 1.2, 1.25, 0.1),
                  (6.0, 0.6, 0.7, 0.3), (8.2, 0.22, 0.28, 0.5)],
        wing=(-2.6, 1.0, -0.6, 0.9, 1.3, 0.1, 3.0, 0.7, 0.2),
        htail=(5.8, 7.9, 7.0, 8.1, 4.2, 0.55),
        fins=((-4.2, 4.2), 6.6, 8.0, 7.5, 8.2, 0.0, 2.2),
        canopy=[(-6.2, 0.08, 0.08, 1.15), (-5.6, 0.75, 0.5, 1.15), (-3.8, 0.7, 0.45, 1.25), (-3.0, 0.1, 0.1, 1.25)],
        engines=[Engine("prop", -4.2, 0.0, -3.9, 1.8, blades=3, nacelle=(-3.6, 2.2)),
                 Engine("prop", 4.2, 0.0, -3.9, 1.8, blades=3, nacelle=(-3.6, 2.2))],
        gear=[("GearL", -4.2, -0.8, -0.8, 1.4), ("GearR", 4.2, -0.8, -0.8, 1.4)],
        bay=(-1.8, 1.8, 0.7, -1.32),
        turret=(0.0, 0.3, 7.6),
        extras=pelican_extras(-7.6, 1.3),
    ),
    Airframe(
        key="bomber_t2", title="Pelican II", span=24.0,
        fuselage=[(-7.8, 0.9, 0.85, -0.05), (-6.8, 1.3, 1.25, 0.0), (-3.0, 1.55, 1.55, 0.05), (3.0, 1.35, 1.4, 0.1),
                  (6.6, 0.65, 0.75, 0.3), (8.8, 0.22, 0.28, 0.5)],
        wing=(-2.8, 1.1, -0.6, 1.0, 1.45, 0.1, 3.0, 0.75, 0.2),
        htail=(6.2, 8.5, 7.5, 8.7, 4.6, 0.6),
        fins=((-4.6, 4.6), 7.1, 8.6, 8.0, 8.8, 0.0, 2.4),
        canopy=[(-6.8, 0.08, 0.08, 1.2), (-6.2, 0.8, 0.52, 1.2), (-4.2, 0.75, 0.48, 1.32), (-3.4, 0.1, 0.1, 1.32)],
        engines=[Engine("prop", -4.6, 0.0, -4.5, 1.9, blades=4, nacelle=(-4.2, 2.6)),
                 Engine("prop", 4.6, 0.0, -4.5, 1.9, blades=4, nacelle=(-4.2, 2.6))],
        gear=[("GearL", -4.6, -0.8, -0.8, 1.5), ("GearR", 4.6, -0.8, -0.8, 1.5)],
        bay=(-2.4, 2.6, 0.8, -1.47),
        turret=(0.0, 0.35, 8.2),
        extras=pelican_extras(-8.2, 1.4),
    ),
    Airframe(
        key="bomber_t3", title="Albatross", span=28.0,
        fuselage=[(-12.0, 0.9, 0.85, -0.05), (-10.8, 1.3, 1.25, 0.0), (-6.0, 1.6, 1.6, 0.05), (4.0, 1.5, 1.5, 0.1),
                  (9.0, 0.8, 0.85, 0.3), (12.0, 0.3, 0.35, 0.55)],
        # Swept wing with four podded jets.
        wing=(-3.6, 1.4, 2.6, 4.6, 1.5, 0.3, 2.0, 0.8, 0.2),
        htail=(8.8, 11.6, 11.2, 12.2, 5.0, 0.7),
        fins=((0.0,), 7.8, 11.8, 11.2, 12.6, 0.8, 4.6),
        canopy=[(-10.8, 0.08, 0.08, 1.2), (-10.2, 0.8, 0.52, 1.2), (-8.2, 0.75, 0.48, 1.35), (-7.4, 0.1, 0.1, 1.35)],
        engines=[Engine("jet", -5.0, -0.9, 2.6, 0.5, nacelle=(-1.8, 2.6)),
                 Engine("jet", 5.0, -0.9, 2.6, 0.5, nacelle=(-1.8, 2.6)),
                 Engine("jet", -9.0, -0.55, 4.2, 0.45, nacelle=(-0.2, 4.2)),
                 Engine("jet", 9.0, -0.55, 4.2, 0.45, nacelle=(-0.2, 4.2))],
        gear=[("GearL", -2.2, -1.2, 0.5, 1.4), ("GearR", 2.2, -1.2, 0.5, 1.4), ("GearN", 0.0, -1.2, -9.5, 1.2)],
        bay=(-3.0, 2.4, 0.85, -1.52),
        turret=(0.0, 0.4, 12.0),
        pylons=[(-3.2, -0.9, -0.6), (3.2, -0.9, -0.6), (-7.0, -0.7, 0.8), (7.0, -0.7, 0.8)],
        extras=albatross_extras,
    ),
]


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for af in AIRFRAMES:
        base = f"assets/aircraft/blue/{af.key}/ac_blu_{af.key}"
        out[f"{base}.glb"] = lod0_glb(af)
        out[f"{base}_lod1.glb"] = lod1_glb(af)
        out[f"{base}_wreck.glb"] = wreck_glb(af)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
