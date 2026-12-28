#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the Border Skies biome kit (ENV-BORDER) and the Act I mission maps M00-M05 (M5-11).

The kit follows docs/assets/11-art-bible.md §6 and §8 and docs/assets/15-mission-maps.md §2-§3:
  * terrain: the M1 test terrain chunks (`gen_test_map`), so every mission marker, lane and verified
    objective timing stays where it was; the Border Skies farmland material (field parcels, furrows,
    meadows, woods, river banks, cloud shade) is drawn by the shared palette shader
    (`assets/palette/pal_neu_surface.gdshader`, M4-10 art pass) on the grass and field palette slots;
  * a road network (one terrain-hugging ribbon mesh, including the southern Blue airfield runway);
  * 16 MultiMesh-friendly props (<= 300 triangles each) placed through `PropScatter` (one draw call per
    prop type): farmsteads with barns, silos, wells, carts, crates, fences, orchards, hay bales and
    haystacks, windmills on the hills, telegraph poles along the roads, oak groves, poplar rows, bushes;
  * landmarks (<= 8,000 triangles): castle hill, church, a gated stone bridge (intact and ruined, each
    fitted to its river crossing) and a gas holder; the stone dam comes from `tools/sky_art.py`;
  * GU-*-DEPOT / FACTORY / AIRFIELD structures for both clans, intact and destroyed (<= 3,000 triangles);
  * the six Act I map scenes with their landmark, scenery structures and lighting preset.

Everything is deterministic, so `--check` verifies in CI that the committed files match the generator.

Usage:
  gen_border_kit.py            write all files
  gen_border_kit.py --check    exit 1 if a committed file differs from the generator
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_test_map as tm  # noqa: E402  (path set up above)
from gen_placeholder_models import (  # noqa: E402
    BLUE_DARK,
    METAL_DARK,
    METAL_LIGHT,
    Mesh,
    Part,
    Vec3,
    box,
    build_glb,
    chevron,
    cylinder_x,
    palette_uv,
    write_outputs,
)

# Palette indices (docs/assets/11-art-bible.md §2, in table order).
GRASS, FIELD, EARTH, ROCK, WATER = 8, 9, 10, 11, 12
IVORY, NAVY, GLASS, TYRE, WINE, BRASS, CANVAS, SLATE, TILE, STONE, TIMBER, FOAM, LEAF = range(19, 32)
# Palette variants (tools/gen_palette.py): shades 85/70/55 %, tints 115/130 %, charred.
SHADE, SHADE2, SHADE3, TINT, TINT2, CHAR, CHAR2 = 1, 2, 3, 4, 5, 6, 7

SEED = 20261218
KIT = "assets/env/border_skies"
TERRAIN_DIR = f"{KIT}/terrain"
PROPS_DIR = f"{KIT}/props"
LANDMARK_DIR = f"{KIT}/landmarks"
SKY_ART_DAM = "assets/env/border/landmarks/env_neu_dam.glb"
SKY_ART_VILLAGE = "assets/env/border/landmarks/env_neu_village.glb"
WATER_GLB = f"{tm.TERRAIN_DIR}/env_neu_testmap_water.glb"
BOUNDS_TRES = f"{tm.MAP_DIR}/bounds.tres"
ROAD_WIDTH = 7.0
RUNWAY_WIDTH = 30.0
ROAD_STEP = 20.0
ROAD_LIFT = 0.35

# Rendering facts the landmark check uses (src/flight/camera_rig.tscn, content/flight/altitude_bands.tres).
CAMERA_FOV_DEG = 50.0
REFERENCE_HEIGHT_PX = 1080
HIGH_BAND_M = 300.0
MIN_LANDMARK_PX = 8.0

# ---------------------------------------------------------------------------------------------------
# Terrain


def terrain_y(x: float, z: float) -> float:
    """Height of the rendered (piecewise linear) terrain mesh, which differs from the analytic
    `tm.height` by up to a few metres between the 50 m vertices. Props and roads sit on this."""
    gx = (x + tm.HALF_WORLD) / tm.CELL
    gz = (z + tm.HALF_WORLD) / tm.CELL
    i = min(max(int(math.floor(gx)), 0), tm.CHUNKS * tm.CELLS - 1)
    j = min(max(int(math.floor(gz)), 0), tm.CHUNKS * tm.CELLS - 1)
    u, v = gx - i, gz - j
    xa, za = -tm.HALF_WORLD + i * tm.CELL, -tm.HALF_WORLD + j * tm.CELL
    xb, zb = xa + tm.CELL, za + tm.CELL
    h00, h10, h01, h11 = tm.height(xa, za), tm.height(xb, za), tm.height(xa, zb), tm.height(xb, zb)
    if (i + j) % 2 == 0:  # diagonal p00-p11 (tm.terrain_chunk alternates it per cell)
        if v >= u:
            return h00 + v * (h01 - h00) + u * (h11 - h01)
        return h00 + u * (h10 - h00) + v * (h11 - h10)
    if u + v <= 1.0:  # diagonal p01-p10
        return h00 + u * (h10 - h00) + v * (h01 - h00)
    return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


def river_slope(z: float) -> float:
    """d river_x / d z."""
    return 350.0 / 800.0 * math.cos(z / 800.0) + 150.0 / 310.0 * math.cos(z / 310.0 + 1.3)


# Road network as (x, z) polylines over the whole terrain (playable area and decorative ring). The east
# road follows the Red convoy lane of the test map; the crossings meet the ford (M03) and the bridgehead
# bridge (M05). The runway of the southern Blue airfield (M00, M05) is listed separately: it is wider.
ROADS: list[list[tuple[float, float]]] = [
    [(950.0, -2950.0), (900.0, -1600.0), (700.0, -800.0), (650.0, 0.0), (800.0, 900.0), (820.0, 1500.0),
     (700.0, 2200.0), (600.0, 2950.0)],
    [(-1000.0, -2950.0), (-820.0, -1500.0), (-950.0, -500.0), (-700.0, 400.0), (-900.0, 1400.0),
     (-800.0, 2950.0)],
    [(-700.0, 400.0), (-300.0, 140.0), (144.0, 0.0), (650.0, 0.0), (1400.0, -150.0), (2950.0, -100.0)],
    [(-820.0, -1500.0), (-276.0, -1500.0), (300.0, -1560.0), (900.0, -1600.0)],
    [(-950.0, -500.0), (-1700.0, -650.0), (-2950.0, -600.0)],
    [(820.0, 1500.0), (1100.0, 1250.0), (1060.0, 1100.0)],
]
RUNWAY: list[tuple[float, float]] = [(1060.0, 1100.0), (1060.0, 1900.0)]
AIRFIELD_SOUTH = (1130.0, 1450.0)


# Pontoon bridge over the ford (M8-65): the road and the lane of M03 cross the river on it. The name of its
# `Deck` mesh tells src/mission/ground/ground_surface.gd that vehicles drive there.
CROSSING_ROAD = 2
PONTOON_Z = 0.0
PONTOON_WIDTH = 6.0
PONTOON_DECK = 1.0  # top of the deck above the water
TRACK_CLEARANCE = 6.0  # props to the middle of a track
PONTOON_STEP = 6.0  # between two floats


def polyline_points(line: list[tuple[float, float]], step: float) -> list[tuple[float, float]]:
    out: list[tuple[float, float]] = []
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        n = max(1, int(math.ceil(math.hypot(x1 - x0, z1 - z0) / step)))
        out += [(x0 + (x1 - x0) * k / n, z0 + (z1 - z0) * k / n) for k in range(n)]
    out.append(line[-1])
    return out


def segment_distance(px: float, pz: float, a: tuple[float, float], b: tuple[float, float]) -> float:
    dx, dz = b[0] - a[0], b[1] - a[1]
    length2 = dx * dx + dz * dz
    t = 0.0 if length2 == 0.0 else max(0.0, min(1.0, ((px - a[0]) * dx + (pz - a[1]) * dz) / length2))
    return math.hypot(px - (a[0] + t * dx), pz - (a[1] + t * dz))


def road_distance(x: float, z: float) -> float:
    best = min(segment_distance(x, z, a, b) for line in ROADS for a, b in zip(line, line[1:]))
    return min(best, segment_distance(x, z, RUNWAY[0], RUNWAY[1]) - (RUNWAY_WIDTH - ROAD_WIDTH) / 2)


def ribbon(mesh: Mesh, line: list[tuple[float, float]], width: float, colour: int, variant: int,
           fine: bool = False) -> None:
    """Terrain-hugging strip along `line`. `fine`: short pieces with a middle line, so that no crown of a hill
    cuts through the road where vehicles drive on it."""
    pts = polyline_points(line, ROAD_STEP / 4 if fine else ROAD_STEP)
    uv = palette_uv(colour, variant)

    def edge(k: int, side: float) -> Vec3:
        x, z = pts[k]
        a, b = pts[max(k - 1, 0)], pts[min(k + 1, len(pts) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dz) or 1.0
        ex, ez = x + side * width / 2 * dz / n, z - side * width / 2 * dx / n
        return (ex, max(terrain_y(ex, ez), tm.WATER_Y) + ROAD_LIFT, ez)

    for k in range(len(pts) - 1):
        start = len(mesh.positions)
        for left, right in ((-1.0, 0.0), (0.0, 1.0)) if fine else ((-1.0, 1.0),):
            mesh.quad(edge(k, left), edge(k, right), edge(k + 1, right), edge(k + 1, left), colour, None,
                      (0.0, 1.0, 0.0))
        for i in range(start, len(mesh.uvs)):
            mesh.uvs[i] = uv


def pontoon_y(x: float) -> float:
    """Height of the deck of the pontoon bridge: level on its floats, on the bank just above the ground."""
    bank = max(terrain_y(x, PONTOON_Z + side * PONTOON_WIDTH / 2) for side in (-1.0, 0.0, 1.0))
    return max(tm.WATER_Y + PONTOON_DECK, bank + ROAD_LIFT + 0.05)


def pontoon_ends() -> tuple[float, float]:
    """x of both ends: the first metre on each bank where the ground is a ramp's height above the deck."""
    middle = round(tm.river_x(PONTOON_Z))
    ends = []
    for side in (-1, 1):
        x = float(middle)
        while terrain_y(x, PONTOON_Z) < tm.WATER_Y + PONTOON_DECK + 0.8:
            x += side
        ends.append(x)
    return ends[0], ends[1]


def crossing_roads() -> list[list[tuple[float, float]]]:
    """The road over the ford in two halves that end on the ramps of the pontoon bridge."""
    west, east = pontoon_ends()
    line = ROADS[CROSSING_ROAD]
    k = next(i for i, (_x, z) in enumerate(line) if z == PONTOON_Z)
    return [[*line[:k], (west + 2.0, PONTOON_Z)], [(east - 2.0, PONTOON_Z), *line[k + 1:]]]


def road_mesh() -> Mesh:
    mesh = Mesh()
    for k, line in enumerate(ROADS):
        if k != CROSSING_ROAD:
            ribbon(mesh, line, ROAD_WIDTH, EARTH, 0)
            continue
        west, east = crossing_roads()
        ribbon(mesh, west[:-1], ROAD_WIDTH, EARTH, 0)
        ribbon(mesh, west[-2:], ROAD_WIDTH, EARTH, 0, True)
        ribbon(mesh, east[:2], ROAD_WIDTH, EARTH, 0, True)
        ribbon(mesh, east[1:], ROAD_WIDTH, EARTH, 0)
    ribbon(mesh, RUNWAY, RUNWAY_WIDTH, SLATE, SHADE)
    return mesh


# ---------------------------------------------------------------------------------------------------
# Shape helpers


def recolour(mesh: Mesh, start: int, colour: int, variant: int) -> None:
    uv = palette_uv(colour, variant)
    for k in range(start, len(mesh.uvs)):
        mesh.uvs[k] = uv


def shaded_box(mesh: Mesh, lo: Vec3, hi: Vec3, colour: int, variant: int = 0) -> None:
    start = len(mesh.positions)
    box(mesh, lo, hi, colour)
    recolour(mesh, start, colour, variant)


def rings_solid(mesh: Mesh, centre: Vec3, profile: list[tuple[float, float]], sides: int, colour: int,
                variant: int = 0, phase: float = 0.0) -> None:
    """Solid of revolution about the vertical axis through `centre`: `profile` lists (y offset, radius)
    from bottom to top; a zero radius closes the solid with a fan."""
    cx, cy, cz = centre
    start = len(mesh.positions)

    def ring_at(y: float, r: float) -> list[Vec3]:
        return [(cx + r * math.cos(phase + math.tau * k / sides), cy + y, cz + r * math.sin(phase + math.tau * k / sides))
                for k in range(sides)]

    rings = [ring_at(y, r) for y, r in profile]
    for (ya, ra), (yb, rb), lo, hi in zip(profile, profile[1:], rings, rings[1:]):
        mid_y = cy + (ya + yb) / 2
        for k in range(sides):
            n = (k + 1) % sides
            out_mid = ((lo[k][0] + lo[n][0] + hi[k][0] + hi[n][0]) / 4 - cx,
                       0.0 if ra != rb else 0.0, (lo[k][2] + lo[n][2] + hi[k][2] + hi[n][2]) / 4 - cz)
            if rb == 0.0:
                mesh.tri(lo[k], lo[n], hi[0], colour, None, (out_mid[0], ya - yb + 1e-3 + (ra - rb), out_mid[2]))
            elif ra == 0.0:
                mesh.tri(lo[0], hi[n], hi[k], colour, None, (out_mid[0], -1.0, out_mid[2]))
            else:
                face_y = (lo[k][1] + hi[k][1]) / 2 - mid_y
                mesh.quad(lo[k], lo[n], hi[n], hi[k], colour, None, (out_mid[0], face_y + (ra - rb), out_mid[2]))
    if profile[-1][1] > 0.0:  # flat top cap
        top = rings[-1]
        apex = (cx, cy + profile[-1][0], cz)
        for k in range(sides):
            mesh.tri(apex, top[k], top[(k + 1) % sides], colour, None, (0.0, 1.0, 0.0))
    recolour(mesh, start, colour, variant)


def blob(mesh: Mesh, centre: Vec3, radius: float, height: float, sides: int, colour: int, variant: int = 0,
         phase: float = 0.0) -> None:
    """Low-poly foliage lobe: 6 x `sides` triangles."""
    h = height / 2
    rings_solid(mesh, (centre[0], centre[1] - h, centre[2]),
                [(0.0, 0.0), (0.4 * h, 0.8 * radius), (1.1 * h, radius), (1.64 * h, 0.62 * radius), (2.0 * h, 0.0)],
                sides, colour, variant, phase)


def gable_roof(mesh: Mesh, x0: float, x1: float, z0: float, z1: float, y: float, rise: float, colour: int,
               variant: int, gable_colour: int, gable_variant: int, overhang: float = 0.4,
               along_z: bool = False) -> None:
    """Pitched roof over the rectangle; the ridge runs along X (or along Z with `along_z`)."""
    start = len(mesh.positions)
    if along_z:
        xm = (x0 + x1) / 2
        a, b = (x0 - overhang, y, z0 - overhang), (x0 - overhang, y, z1 + overhang)
        c, d = (x1 + overhang, y, z1 + overhang), (x1 + overhang, y, z0 - overhang)
        r0, r1 = (xm, y + rise, z0 - overhang), (xm, y + rise, z1 + overhang)
        mesh.quad(a, b, r1, r0, colour, None, (-1.0, 1.0, 0.0))
        mesh.quad(d, r0, r1, c, colour, None, (1.0, 1.0, 0.0))
        recolour(mesh, start, colour, variant)
        start = len(mesh.positions)
        mesh.tri((x0, y, z0), (x1, y, z0), (xm, y + rise, z0), gable_colour, None, (0.0, 0.0, -1.0))
        mesh.tri((x0, y, z1), (x1, y, z1), (xm, y + rise, z1), gable_colour, None, (0.0, 0.0, 1.0))
    else:
        zm = (z0 + z1) / 2
        a, b = (x0 - overhang, y, z0 - overhang), (x1 + overhang, y, z0 - overhang)
        c, d = (x1 + overhang, y, z1 + overhang), (x0 - overhang, y, z1 + overhang)
        r0, r1 = (x0 - overhang, y + rise, zm), (x1 + overhang, y + rise, zm)
        mesh.quad(a, r0, r1, b, colour, None, (0.0, 1.0, -1.0))
        mesh.quad(d, c, r1, r0, colour, None, (0.0, 1.0, 1.0))
        recolour(mesh, start, colour, variant)
        start = len(mesh.positions)
        mesh.tri((x0, y, z0), (x0, y, z1), (x0, y + rise, zm), gable_colour, None, (-1.0, 0.0, 0.0))
        mesh.tri((x1, y, z0), (x1, y, z1), (x1, y + rise, zm), gable_colour, None, (1.0, 0.0, 0.0))
    recolour(mesh, start, gable_colour, gable_variant)


def pyramid(mesh: Mesh, cx: float, cz: float, half: float, y: float, rise: float, colour: int, variant: int) -> None:
    start = len(mesh.positions)
    apex = (cx, y + rise, cz)
    corners = [(cx - half, y, cz - half), (cx + half, y, cz - half), (cx + half, y, cz + half), (cx - half, y, cz + half)]
    for k in range(4):
        a, b = corners[k], corners[(k + 1) % 4]
        mesh.tri(a, b, apex, colour, None, ((a[0] + b[0]) / 2 - cx, 0.5, (a[2] + b[2]) / 2 - cz))
    recolour(mesh, start, colour, variant)


def rotated_y(mesh: Mesh, start: int, yaw: float, pivot: Vec3 = (0.0, 0.0, 0.0)) -> None:
    """Rotate vertices from `start` about the vertical axis through `pivot` (radians, Godot convention)."""
    c, s = math.cos(yaw), math.sin(yaw)
    for k in range(start, len(mesh.positions)):
        x, y, z = mesh.positions[k]
        dx, dz = x - pivot[0], z - pivot[2]
        mesh.positions[k] = (pivot[0] + c * dx + s * dz, y, pivot[2] - s * dx + c * dz)
        nx, ny, nz = mesh.normals[k]
        mesh.normals[k] = (c * nx + s * nz, ny, -s * nx + c * nz)


def rotated_z(mesh: Mesh, start: int, angle: float, pivot: Vec3) -> None:
    c, s = math.cos(angle), math.sin(angle)
    for k in range(start, len(mesh.positions)):
        x, y, z = mesh.positions[k]
        dx, dy = x - pivot[0], y - pivot[1]
        mesh.positions[k] = (pivot[0] + c * dx - s * dy, pivot[1] + s * dx + c * dy, z)
        nx, ny, nz = mesh.normals[k]
        mesh.normals[k] = (c * nx - s * ny, s * nx + c * ny, nz)


# ---------------------------------------------------------------------------------------------------
# Props (<= 300 triangles, single palette material, origin on the ground)


def oak() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 0.42), (3.6, 0.3)], 5, TIMBER, SHADE2)
    blob(m, (0.0, 5.2, 0.0), 3.3, 4.2, 6, LEAF, 0, 0.2)
    blob(m, (-1.7, 4.5, 1.0), 2.4, 3.1, 6, LEAF, TINT, 0.9)
    blob(m, (1.6, 4.7, -0.9), 2.5, 3.3, 6, LEAF, SHADE, 1.7)
    return m


def bush() -> Mesh:
    m = Mesh()
    blob(m, (0.0, 0.9, 0.0), 1.5, 1.9, 5, LEAF, SHADE, 0.3)
    blob(m, (0.9, 0.7, 0.6), 1.1, 1.4, 5, LEAF, 0, 1.1)
    return m


def orchard_tree() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.3, 0.0), [(0.0, 0.22), (2.0, 0.16)], 5, TIMBER, SHADE)
    blob(m, (0.0, 2.9, 0.0), 1.7, 2.2, 7, LEAF, TINT, 0.4)
    return m


def barn() -> Mesh:
    m = Mesh()
    shaded_box(m, (-6.0, 0.0, -4.0), (6.0, 5.0, 4.0), TIMBER, 0)
    gable_roof(m, -6.0, 6.0, -4.0, 4.0, 5.0, 3.6, TILE, SHADE2, TIMBER, SHADE)
    shaded_box(m, (-1.8, 0.0, 3.95), (1.8, 3.8, 4.15), TIMBER, SHADE3)  # double door
    shaded_box(m, (-0.7, 5.3, 3.95), (0.7, 6.5, 4.15), TIMBER, SHADE3)  # hayloft door
    shaded_box(m, (-6.05, 0.0, -4.05), (6.05, 0.6, 4.05), STONE, SHADE)  # plinth
    return m


def windmill() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.5, 0.0), [(0.0, 3.4), (11.5, 2.1)], 8, STONE, TINT)
    rings_solid(m, (0.0, 11.0, 0.0), [(0.0, 2.6), (3.4, 0.0)], 8, TILE, SHADE)
    shaded_box(m, (-0.5, 10.4, -3.4), (0.5, 11.4, -2.0), TIMBER, SHADE2)  # axle housing
    hub = (0.0, 10.9, -3.5)
    for k in range(4):
        start = len(m.positions)
        shaded_box(m, (-0.12, 0.5, -3.62), (0.12, 8.6, -3.42), TIMBER, SHADE2)  # stock
        shaded_box(m, (0.12, 2.0, -3.6), (1.45, 8.4, -3.5), CANVAS, TINT)  # sail cloth
        for k2 in range(start, len(m.positions)):  # lift the blade so it starts at the hub
            x, y, z = m.positions[k2]
            m.positions[k2] = (x, y + hub[1], z)
        rotated_z(m, start, math.radians(20.0 + 90.0 * k), (0.0, hub[1], 0.0))
    shaded_box(m, (-0.4, 10.5, -3.75), (0.4, 11.3, -3.3), TIMBER, SHADE3)  # hub cap
    shaded_box(m, (-0.8, 0.0, -3.35), (0.8, 2.2, -3.05), TIMBER, SHADE3)  # door
    return m


def hay_bale() -> Mesh:
    m = Mesh()
    start = len(m.positions)
    cylinder_x(m, (0.0, 0.75, 0.0), 0.75, 1.25, 8, CANVAS)
    recolour(m, start, CANVAS, TINT)
    return m


def haystack() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.3, 0.0), [(0.0, 2.3), (1.4, 2.4), (3.0, 1.6), (4.4, 0.0)], 8, CANVAS, SHADE)
    rings_solid(m, (0.0, 3.4, 0.0), [(0.0, 0.08), (2.2, 0.06)], 4, TIMBER, SHADE2)  # pole
    return m


def fence() -> Mesh:
    """10 m section along X, centred on the origin."""
    m = Mesh()
    for x in (-4.9, -1.65, 1.65, 4.9):
        shaded_box(m, (x - 0.08, -0.3, -0.08), (x + 0.08, 1.3, 0.08), TIMBER, SHADE2)
    for y in (0.55, 1.05):
        shaded_box(m, (-5.0, y, -0.05), (5.0, y + 0.14, 0.05), TIMBER, SHADE)
    return m


def telegraph_pole() -> Mesh:
    m = Mesh()
    shaded_box(m, (-0.13, -0.5, -0.13), (0.13, 9.0, 0.13), TIMBER, SHADE2)
    shaded_box(m, (-1.2, 8.2, -0.09), (1.2, 8.42, 0.09), TIMBER, SHADE2)
    for x in (-1.0, 0.0, 1.0):
        shaded_box(m, (x - 0.07, 8.42, -0.07), (x + 0.07, 8.68, 0.07), GLASS, TINT)
    return m


def well() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.2, 0.0), [(0.0, 1.25), (1.0, 1.25)], 8, STONE, 0)
    rings_solid(m, (0.0, 0.79, 0.0), [(0.0, 0.95), (0.03, 0.95)], 8, WATER, SHADE)
    for x in (-1.1, 1.1):
        shaded_box(m, (x - 0.09, 0.8, -0.09), (x + 0.09, 2.6, 0.09), TIMBER, SHADE2)
    shaded_box(m, (-1.1, 2.0, -0.05), (1.1, 2.12, 0.05), TIMBER, SHADE3)  # windlass
    gable_roof(m, -1.3, 1.3, -0.9, 0.9, 2.6, 0.9, TILE, SHADE, TIMBER, SHADE2, 0.2)
    return m


def silo() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 3.0), (14.4, 3.0)], 12, STONE, TINT)
    rings_solid(m, (0.0, 14.0, 0.0), [(0.0, 3.15), (1.2, 2.5), (2.6, 0.0)], 12, SLATE, 0)
    shaded_box(m, (-0.6, 0.0, -3.1), (0.6, 13.0, -2.9), TIMBER, SHADE2)  # chute
    return m


def cart() -> Mesh:
    m = Mesh()
    shaded_box(m, (-1.0, 0.8, -1.9), (1.0, 1.05, 1.9), TIMBER, 0)  # bed
    for side in (-1.0, 1.0):
        shaded_box(m, (side * 1.0 - 0.06, 1.05, -1.9), (side * 1.0 + 0.06, 1.6, 1.9), TIMBER, SHADE)
    for x in (-0.35, 0.35):
        shaded_box(m, (x - 0.06, 0.75, -4.0), (x + 0.06, 0.9, -1.9), TIMBER, SHADE2)  # shafts
    for side in (-1.0, 1.0):
        start = len(m.positions)
        cylinder_x(m, (side * 1.15, 0.7, 0.3), 0.7, 0.14, 8, TIMBER)
        recolour(m, start, TIMBER, SHADE3)
    rings_solid(m, (0.0, 1.05, 0.0), [(0.0, 1.3), (0.9, 1.1), (1.5, 0.0)], 6, CANVAS, TINT)  # hay load
    return m


def crates() -> Mesh:
    m = Mesh()
    shaded_box(m, (-1.6, 0.0, -0.6), (-0.4, 1.2, 0.6), TIMBER, TINT)
    shaded_box(m, (-0.3, 0.0, -0.7), (1.1, 1.4, 0.7), TIMBER, 0)
    shaded_box(m, (-1.1, 1.2, -0.5), (-0.1, 2.2, 0.5), TIMBER, SHADE)
    shaded_box(m, (1.3, 0.0, -0.5), (2.1, 0.9, 0.3), METAL_DARK, 0)  # oil drum stand-in
    return m


# (kind, file stem, builder); one PropScatter (MultiMesh, one draw call) per kind. Only the tall kinds
# cast shadows: every caster is drawn again into each shadow split (measured with
# tools/probe_map_render.tscn, shadows were three quarters of the map's draw calls and triangles).
SHADOW_KINDS = {"poplars", "oaks", "farmhouses", "barns", "windmills", "silos"}
PROPS: list[tuple[str, str, object]] = [
    ("poplars", "env_neu_border_poplar", tm.poplar),
    ("oaks", "env_neu_border_oak", oak),
    ("bushes", "env_neu_border_bush", bush),
    ("orchard", "env_neu_border_orchard_tree", orchard_tree),
    ("rocks", "env_neu_border_rock", tm.rock),
    ("farmhouses", "env_neu_border_farmhouse", tm.farmhouse),
    ("barns", "env_neu_border_barn", barn),
    ("windmills", "env_neu_border_windmill", windmill),
    ("silos", "env_neu_border_silo", silo),
    ("wells", "env_neu_border_well", well),
    ("carts", "env_neu_border_cart", cart),
    ("crates", "env_neu_border_crates", crates),
    ("fences", "env_neu_border_fence", fence),
    ("poles", "env_neu_border_pole", telegraph_pole),
    ("bales", "env_neu_border_hay_bale", hay_bale),
    ("haystacks", "env_neu_border_haystack", haystack),
]


# ---------------------------------------------------------------------------------------------------
# Landmarks (<= 8,000 triangles; heights in metres above their origin)


def castle_hill() -> Mesh:
    """Earth mound with a square castle: curtain wall, four corner towers and a keep (top ~66 m).
    The mound avoids the palette slots the surface shader treats as valley terrain (grass, field, rock),
    because that shader places its river by model-space coordinates."""
    m = Mesh()
    rings_solid(m, (0.0, -14.0, 0.0), [(0.0, 150.0), (16.0, 118.0), (28.0, 84.0), (38.0, 56.0), (42.0, 47.0)],
                14, GRASS, SHADE2, 0.1)
    top = 28.0
    rings_solid(m, (0.0, top - 2.0, 0.0), [(0.0, 46.0), (4.0, 31.0)], 14, STONE, SHADE, 0.1)  # rocky crown
    half, wall_h, thick = 20.0, 9.0, 2.4
    for sx, sz, ex, ez in ((-half, -half, half, -half + thick), (-half, half - thick, half, half),
                           (-half, -half, -half + thick, half), (half - thick, -half, half, half)):
        shaded_box(m, (sx, top, sz), (ex, top + wall_h, ez), STONE, 0)
    for k in range(8):  # merlons along north and south walls
        x = -half + 2.5 + k * 5.0
        for z in (-half, half - thick):
            shaded_box(m, (x - 1.0, top + wall_h, z), (x + 1.0, top + wall_h + 1.4, z + thick), STONE, TINT)
    for z in (-half + 7.5, 0.0, half - 7.5):  # and east / west
        for x in (-half, half - thick):
            shaded_box(m, (x, top + wall_h, z - 1.0), (x + thick, top + wall_h + 1.4, z + 1.0), STONE, TINT)
    for cx in (-half, half):
        for cz in (-half, half):
            rings_solid(m, (cx, top - 1.0, cz), [(0.0, 4.4), (16.0, 4.0)], 8, STONE, SHADE)
            rings_solid(m, (cx, top + 15.0, cz), [(0.0, 5.0), (7.0, 0.0)], 8, TILE, 0)
    shaded_box(m, (-7.0, top, -7.0), (7.0, top + 30.0, 7.0), STONE, TINT)  # keep
    for k in range(4):
        x = -6.0 + k * 4.0
        for z in (-7.0, 5.6):
            shaded_box(m, (x - 0.8, top + 30.0, z), (x + 0.8, top + 31.6, z + 1.4), STONE, TINT2)
    pyramid(m, 0.0, 0.0, 6.0, top + 30.0, 8.0, TILE, SHADE)
    for k in range(3):  # keep windows facing every side
        y = top + 9.0 + 7.0 * k
        shaded_box(m, (-0.8, y, -7.15), (0.8, y + 2.6, -6.95), SLATE, SHADE3)
        shaded_box(m, (-0.8, y, 6.95), (0.8, y + 2.6, 7.15), SLATE, SHADE3)
        shaded_box(m, (-7.15, y, -0.8), (-6.95, y + 2.6, 0.8), SLATE, SHADE3)
        shaded_box(m, (6.95, y, -0.8), (7.15, y + 2.6, 0.8), SLATE, SHADE3)
    shaded_box(m, (-2.5, top, half - 0.2), (2.5, top + 5.5, half + 0.4), TIMBER, SHADE3)  # gate
    shaded_box(m, (-0.15, top + 38.0, -0.15), (0.15, top + 46.0, 0.15), TIMBER, SHADE2)  # flag pole
    shaded_box(m, (0.15, top + 43.5, -0.05), (4.2, top + 46.0, 0.05), BRASS, 0)  # pennant
    return m


def church() -> Mesh:
    """Village church: nave with a tiled roof and a west tower with a spire (top ~48 m)."""
    m = Mesh()
    shaded_box(m, (-6.0, -1.5, -10.0), (6.0, 11.0, 14.0), STONE, TINT)  # nave
    gable_roof(m, -6.0, 6.0, -10.0, 14.0, 11.0, 6.0, TILE, 0, STONE, TINT, 0.6, along_z=True)
    rings_solid(m, (0.0, -1.5, 14.0), [(0.0, 5.0), (12.5, 5.0)], 8, STONE, TINT)  # apse
    rings_solid(m, (0.0, 11.0, 14.0), [(0.0, 5.5), (4.0, 0.0)], 8, TILE, 0)
    shaded_box(m, (-4.0, -1.5, -18.0), (4.0, 32.0, -10.0), STONE, 0)  # tower
    for y in (6.0, 14.0):
        shaded_box(m, (-0.7, y, -18.15), (0.7, y + 3.0, -17.95), GLASS, SHADE2)
    for side in (-1.0, 1.0):  # belfry openings
        shaded_box(m, (side * 4.0 - 0.15, 25.0, -15.5), (side * 4.0 + 0.15, 29.5, -12.5), SLATE, SHADE3)
        shaded_box(m, (-1.5, 25.0, -14.0 + side * 4.0 - 0.15), (1.5, 29.5, -14.0 + side * 4.0 + 0.15), SLATE, SHADE3)
        for z in (-6.0, -1.0, 4.0, 9.0):  # nave windows
            shaded_box(m, (side * 6.0 - 0.15, 3.5, z - 0.8), (side * 6.0 + 0.15, 8.5, z + 0.8), GLASS, SHADE)
    shaded_box(m, (-4.4, 32.0, -18.4), (4.4, 33.0, -9.6), STONE, TINT)  # cornice
    pyramid(m, 0.0, -14.0, 4.4, 33.0, 14.0, TILE, SHADE2)  # spire
    shaded_box(m, (-0.12, 47.0, -14.12), (0.12, 49.6, -13.88), BRASS, 0)
    shaded_box(m, (-0.9, 48.4, -14.1), (0.9, 48.65, -13.9), BRASS, 0)
    shaded_box(m, (-1.5, -1.5, -18.25), (1.5, 3.8, -17.95), TIMBER, SHADE3)  # door
    return m


def gate_bridge(deck_y: float, ruined: bool) -> Mesh:
    """Stone bridge along X (150 m) with a gate tower at each end. `deck_y` is the deck top above the
    origin (placed on the water surface). The ruined variant lost its middle span, a pier, and the roof
    and upper floors of the east tower."""
    m = Mesh()
    half, width = 75.0, 9.0
    spans = [(-half, -8.0), (22.0, half)] if ruined else [(-half, half)]
    for x0, x1 in spans:
        shaded_box(m, (x0, deck_y - 1.4, -width / 2), (x1, deck_y, width / 2), STONE, SHADE)
        for side in (-1.0, 1.0):
            z = side * (width / 2 - 0.25)
            shaded_box(m, (x0, deck_y, z - 0.25), (x1, deck_y + 1.1, z + 0.25), STONE, 0)
    for k, x in enumerate((-45.0, -15.0, 15.0, 45.0)):
        top = deck_y - 1.4 if not (ruined and k == 2) else deck_y - 8.0
        shaded_box(m, (x - 3.0, -10.0, -width / 2 - 0.5), (x + 3.0, top, width / 2 + 0.5), STONE, SHADE2)
        rings_solid(m, (x, -10.0, -width / 2 - 0.5), [(0.0, 3.0), (top + 10.0 - 1.0, 3.0)], 4, STONE, SHADE2,
                    math.pi / 4)  # cutwater
    for side in (-1.0, 1.0):
        x = side * half
        broken = ruined and side > 0
        height = deck_y + (17.0 if broken else 30.0)
        shaded_box(m, (x - 6.0, -10.0, -7.0), (x + 6.0, height, 7.0), STONE, 0)
        for face in (-1.0, 1.0):  # gate arch on both faces
            fx = x + face * 6.0
            shaded_box(m, (fx - 0.2, deck_y, -2.8), (fx + 0.2, deck_y + 6.5, 2.8), SLATE, SHADE3)
        for k in range(2):  # windows above the gate
            y = deck_y + 10.0 + 7.0 * k
            if y + 2.5 < height:
                shaded_box(m, (x - 0.9, y, -7.2), (x + 0.9, y + 2.5, -6.9), SLATE, SHADE3)
                shaded_box(m, (x - 0.9, y, 6.9), (x + 0.9, y + 2.5, 7.2), SLATE, SHADE3)
        if broken:
            for k, (dx, dz, h) in enumerate(((-4.0, -5.0, 3.0), (3.5, -4.0, 1.6), (4.0, 4.5, 2.6), (-3.0, 4.0, 1.2))):
                shaded_box(m, (x + dx - 1.6, height, dz - 1.6), (x + dx + 1.6, height + h, dz + 1.6), STONE,
                           CHAR if k % 2 else 0)
        else:
            shaded_box(m, (x - 6.6, height, -7.6), (x + 6.6, height + 1.0, 7.6), STONE, TINT)
            pyramid(m, x, 0.0, 6.6, height + 1.0, 9.0, TILE, 0)
    if ruined:  # fallen masonry in the river
        for k, (x, z, size) in enumerate(((2.0, -2.0, 4.0), (9.0, 3.0, 3.0), (16.0, -1.0, 3.6), (-4.0, 2.5, 2.4))):
            start = len(m.positions)
            shaded_box(m, (x - size, -2.5, z - size * 0.7), (x + size, size * 0.5, z + size * 0.7), STONE, SHADE2)
            rotated_y(m, start, 0.4 * k + 0.2, (x, 0.0, z))
    return m


def pontoon_bridge() -> list[Part]:
    """Military pontoon bridge along X: boat-shaped floats, a deck of planks with two steel treadways and kerbs.
    The origin lies on the water in the middle of the river."""
    west, east = pontoon_ends()
    middle = tm.river_x(PONTOON_Z)
    half = PONTOON_WIDTH / 2
    deck, floats = Mesh(), Mesh()
    count = math.ceil((east - west) / 3.0)
    stations = [(west + (east - west) * k / count) for k in range(count + 1)]
    points = [(x - middle, pontoon_y(x) - tm.WATER_Y) for x in stations]
    up = (0.0, 1.0, 0.0)
    for k, ((x0, y0), (x1, y1)) in enumerate(zip(points, points[1:])):
        planks = (TIMBER, SHADE if k % 2 else 0)
        for z0, z1, colour, lift in (
            (-half, -2.1, planks, 0.0), (-2.1, -0.9, (METAL_DARK, 0), 0.05), (-0.9, 0.9, planks, 0.0),
            (0.9, 2.1, (METAL_DARK, 0), 0.05), (2.1, half, planks, 0.0),
        ):
            start = len(deck.positions)
            deck.quad((x0, y0 + lift, z0), (x0, y0 + lift, z1), (x1, y1 + lift, z1), (x1, y1 + lift, z0),
                      colour[0], None, up)
            recolour(deck, start, *colour)
        for side in (-1.0, 1.0):
            z = side * half
            start = len(floats.positions)
            floats.quad((x0, y0 - 0.45, z), (x0, y0 + 0.3, z), (x1, y1 + 0.3, z), (x1, y1 - 0.45, z), METAL_DARK, None,
                        (0.0, 0.0, side))
            floats.quad((x0, y0, z - side * 0.25), (x0, y0 + 0.3, z - side * 0.25), (x1, y1 + 0.3, z - side * 0.25),
                        (x1, y1, z - side * 0.25), METAL_DARK, None, (0.0, 0.0, -side))
            floats.quad((x0, y0 + 0.3, z), (x0, y0 + 0.3, z - side * 0.25), (x1, y1 + 0.3, z - side * 0.25),
                        (x1, y1 + 0.3, z), METAL_DARK, None, up)
            recolour(floats, start, METAL_DARK, SHADE2)
    afloat = [x for x in stations if terrain_y(x, PONTOON_Z) < tm.WATER_Y - 0.4]
    number = int((afloat[-1] - afloat[0]) / PONTOON_STEP)
    for k in range(number + 1):
        x = afloat[0] + (afloat[-1] - afloat[0]) * k / number - middle
        outline = [(-1.3, -4.2), (1.3, -4.2), (1.3, 4.2), (-1.3, 4.2)]
        top, keel = 0.5, -0.6
        shaded_box(floats, (x - 1.3, keel, outline[0][1]), (x + 1.3, top, outline[2][1]), METAL_DARK, SHADE)
        for side in (-1.0, 1.0):  # raked bow and stern
            root = side * 4.2
            tip = (x, top + 0.15, side * 6.0)
            start = len(floats.positions)
            a, b = (x - 1.3, top, root), (x + 1.3, top, root)
            c, d = (x - 1.3, keel, root), (x + 1.3, keel, root)
            for tri, normal in (((a, b, tip), up), ((c, a, tip), (-0.8, 0.0, 0.6 * side)),
                                ((b, d, tip), (0.8, 0.0, 0.6 * side)), ((d, c, tip), (0.0, -0.8, 0.6 * side))):
                floats.tri(*tri, METAL_DARK, None, normal)
            recolour(floats, start, METAL_DARK, SHADE)
    return [Part("Deck", deck), Part("Floats", floats)]


def gas_holder() -> Mesh:
    """Telescopic gas holder of the Red depot: drum, red bands, guide frame (top ~38 m)."""
    m = Mesh()
    rings_solid(m, (0.0, -1.0, 0.0), [(0.0, 15.0), (31.0, 15.0)], 16, SLATE, TINT)
    for y in (9.0, 19.0):
        rings_solid(m, (0.0, y, 0.0), [(0.0, 15.25), (1.4, 15.25)], 16, WINE, 0)
    rings_solid(m, (0.0, 30.0, 0.0), [(0.0, 15.0), (3.4, 0.0)], 16, SLATE, SHADE)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        x, z = 16.4 * math.cos(a), 16.4 * math.sin(a)
        start = len(m.positions)
        shaded_box(m, (x - 0.45, -1.0, z - 0.45), (x + 0.45, 37.0, z + 0.45), WINE, SHADE)
        rotated_y(m, start, -a, (x, 0.0, z))
        b = math.tau * (k + 1) / 8 + math.pi / 8
        nx, nz = 16.4 * math.cos(b), 16.4 * math.sin(b)
        length = math.hypot(nx - x, nz - z)
        start = len(m.positions)
        shaded_box(m, (-length / 2, 35.6, -0.3), (length / 2, 36.4, 0.3), WINE, SHADE)
        mid = ((x + nx) / 2, (z + nz) / 2)
        angle = math.atan2(-(nz - z), nx - x)
        rotated_y(m, start, angle)
        for i in range(start, len(m.positions)):
            px, py, pz = m.positions[i]
            m.positions[i] = (px + mid[0], py, pz + mid[1])
    return m


# ---------------------------------------------------------------------------------------------------
# Structures GU-*-DEPOT / FACTORY / AIRFIELD (art bible §6; Blue rounded, Red angular)


@dataclass
class Faction:
    key: str
    wall: int
    wall_variant: int
    roof: int
    trim: int

    @property
    def red(self) -> bool:
        return self.key == "red"


FACTIONS = {
    "blue": Faction("blue", IVORY, 0, NAVY, BLUE_DARK),
    "red": Faction("red", SLATE, TINT, WINE, 5),
}


def roof_for(m: Mesh, f: Faction, x0: float, x1: float, z0: float, z1: float, y: float) -> None:
    """Blue: rounded vault along X; Red: angular hip with a chevron."""
    if f.red:
        start = len(m.positions)
        zm, xm = (z0 + z1) / 2, (x0 + x1) / 2
        inset = min(x1 - x0, z1 - z0) * 0.3
        r0, r1 = (x0 + inset, y + inset * 0.7, zm), (x1 - inset, y + inset * 0.7, zm)
        m.quad((x0, y, z0), r0, r1, (x1, y, z0), f.roof, None, (0.0, 1.0, -1.0))
        m.quad((x0, y, z1), (x1, y, z1), r1, r0, f.roof, None, (0.0, 1.0, 1.0))
        m.tri((x0, y, z0), (x0, y, z1), r0, f.roof, None, (-1.0, 1.0, 0.0))
        m.tri((x1, y, z0), r1, (x1, y, z1), f.roof, None, (1.0, 1.0, 0.0))
        recolour(m, start, f.roof, 0)
        chevron(m, xm, y + inset * 0.7 + 0.05, zm - 1.0, min(2.5, inset), 4)
    else:
        radius = (z1 - z0) / 2
        zm = (z0 + z1) / 2
        sides = 6
        start = len(m.positions)
        pts = [(zm - radius * math.cos(math.pi * k / sides), y + radius * 0.55 * math.sin(math.pi * k / sides))
               for k in range(sides + 1)]
        for (za, ya), (zb, yb) in zip(pts, pts[1:]):
            m.quad((x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb), f.roof, None,
                   (0.0, (ya + yb) / 2 - y + 0.1, (za + zb) / 2 - zm))
        for x, nx in ((x0, -1.0), (x1, 1.0)):
            for (za, ya), (zb, yb) in zip(pts, pts[1:]):
                m.tri((x, y, zm), (x, ya, za), (x, yb, zb), f.roof, None, (nx, 0.0, 0.0))
        recolour(m, start, f.roof, 0)


def depot(f: Faction, destroyed: bool) -> Mesh:
    """Depot yard (the fuel tanks are separate destructible parts placed around it): concrete pad,
    pump house, manifold pipes towards the tank ring, two service tanks, perimeter fence posts."""
    m = Mesh()
    shaded_box(m, (-24.0, -0.6, -18.0), (24.0, 0.25, 18.0), METAL_LIGHT, SHADE if not destroyed else CHAR)
    if destroyed:
        for k, (x, z, w, h) in enumerate(((-4.0, -2.0, 9.0, 1.6), (5.0, 3.0, 6.0, 1.1), (-9.0, 6.0, 4.0, 2.2),
                                          (10.0, -7.0, 5.0, 0.9), (0.0, 9.0, 7.0, 1.3))):
            start = len(m.positions)
            shaded_box(m, (x - w / 2, 0.2, z - w / 3), (x + w / 2, 0.2 + h, z + w / 3),
                       f.wall if k % 2 else f.roof, CHAR if k % 2 else CHAR2)
            rotated_y(m, start, 0.5 * k, (x, 0.0, z))
        for a in (0.3, 2.2, 4.1):
            shaded_box(m, (12.0 * math.cos(a) - 0.4, 0.2, 12.0 * math.sin(a) - 0.4),
                       (12.0 * math.cos(a) + 0.4, 0.9, 12.0 * math.sin(a) + 0.4), METAL_DARK, CHAR)
        return m
    shaded_box(m, (-6.0, 0.2, -4.5), (6.0, 5.2, 4.5), f.wall, f.wall_variant)
    roof_for(m, f, -6.4, 6.4, -4.9, 4.9, 5.2)
    shaded_box(m, (-1.2, 0.2, 4.45), (1.2, 3.0, 4.7), f.trim, 0)  # door
    for k in range(6):  # manifold pipes radiating to the tank ring
        a = math.tau * k / 6
        start = len(m.positions)
        shaded_box(m, (6.0, 0.3, -0.3), (22.0, 0.9, 0.3), METAL_DARK, 0)
        rotated_y(m, start, a)
    for x in (-15.0, 15.0):
        if f.red:
            shaded_box(m, (x - 2.0, 0.2, -11.0), (x + 2.0, 7.0, -7.0), f.roof, 0)
        else:
            rings_solid(m, (x, 0.2, -9.0), [(0.0, 2.2), (6.0, 2.2), (6.8, 0.0)], 10, f.roof, 0)
    for k in range(16):  # fence posts on the pad edge
        t = k / 16 * 4
        side, s = int(t), t - int(t)
        x, z = ((-24 + 48 * s, -18), (24, -18 + 36 * s), (24 - 48 * s, 18), (-24, 18 - 36 * s))[side]
        shaded_box(m, (x - 0.12, 0.2, z - 0.12), (x + 0.12, 2.2, z + 0.12), METAL_DARK, 0)
    for z in (-18.0, 18.0):
        shaded_box(m, (-24.0, 1.7, z - 0.05), (24.0, 1.85, z + 0.05), METAL_DARK, 0)
    for x in (-24.0, 24.0):
        shaded_box(m, (x - 0.05, 1.7, -18.0), (x + 0.05, 1.85, 18.0), METAL_DARK, 0)
    return m


def factory(f: Faction, destroyed: bool) -> tuple[Mesh, Mesh | None]:
    """Production hall with a saw-tooth roof, office annex and a separate chimney part."""
    m = Mesh()
    shaded_box(m, (-22.0, -0.8, -14.0), (22.0, 0.2, 14.0), METAL_LIGHT, SHADE2 if not destroyed else CHAR)
    if destroyed:
        for k in range(7):
            x = -18.0 + 6.0 * k
            h = 2.0 + (k * 37 % 5)
            shaded_box(m, (x - 2.6, 0.2, -12.5), (x + 2.6, 0.2 + h, -10.5), f.wall, CHAR)
            shaded_box(m, (x - 2.0, 0.2, 9.5), (x + 2.0, 0.2 + h * 0.6, 12.0), f.wall, CHAR2)
        for k, (x, z) in enumerate(((-10.0, 0.0), (2.0, -3.0), (12.0, 4.0))):
            start = len(m.positions)
            shaded_box(m, (x - 4.0, 0.2, z - 2.5), (x + 4.0, 1.8, z + 2.5), f.roof, CHAR2)
            rotated_y(m, start, 0.6 * k, (x, 0.0, z))
        rings_solid(m, (16.0, 0.2, 8.0), [(0.0, 2.2), (7.0, 1.8)], 8, TILE, CHAR)  # chimney stump
        return m, None
    shaded_box(m, (-20.0, 0.2, -12.0), (20.0, 10.0, 12.0), f.wall, f.wall_variant)
    for k in range(5):  # saw-tooth roof: glazed north faces
        z0 = -12.0 + 4.8 * k
        z1 = z0 + 4.8
        start = len(m.positions)
        m.quad((-20.0, 10.0, z0), (20.0, 10.0, z0), (20.0, 13.5, z1), (-20.0, 13.5, z1), f.roof, None, (0.0, 1.0, -0.6))
        recolour(m, start, f.roof, 0 if not f.red else SHADE)
        start = len(m.positions)
        m.quad((-20.0, 10.0, z1), (-20.0, 13.5, z1), (20.0, 13.5, z1), (20.0, 10.0, z1), GLASS, None, (0.0, 0.2, 1.0))
        for x, nx in ((-20.0, -1.0), (20.0, 1.0)):
            m.tri((x, 10.0, z0), (x, 10.0, z1), (x, 13.5, z1), f.wall, None, (nx, 0.0, 0.0))
        recolour(m, start, GLASS, SHADE)
    for k in range(6):  # tall windows on the long sides
        x = -16.0 + 6.4 * k
        for side in (-1.0, 1.0):
            shaded_box(m, (x - 1.6, 2.5, side * 12.0 - 0.15), (x + 1.6, 7.5, side * 12.0 + 0.15), GLASS, SHADE2)
    shaded_box(m, (-26.0, 0.2, -6.0), (-20.0, 7.0, 6.0), f.wall, f.wall_variant)  # office annex
    roof_for(m, f, -26.4, -20.0, -6.4, 6.4, 7.0)
    shaded_box(m, (-4.0, 0.2, 11.9), (4.0, 7.0, 12.3), f.trim, 0)  # loading door
    chimney = Mesh()
    rings_solid(chimney, (0.0, 0.0, 0.0), [(0.0, 2.2), (30.0, 1.5)], 10, TILE, SHADE)
    rings_solid(chimney, (0.0, 26.0, 0.0), [(0.0, 1.62), (1.4, 1.62)], 10, f.roof, 0)
    return m, chimney


def airfield(f: Faction, destroyed: bool) -> Mesh:
    """Airfield set without the runway (the map draws the runway as part of its road network): apron,
    hangar (Blue arched, Red gabled), control tower, fuel bowser, windsock."""
    m = Mesh()
    shaded_box(m, (-40.0, -0.8, -30.0), (40.0, 0.2, 30.0), SLATE, SHADE if not destroyed else CHAR)
    if destroyed:
        for k in range(6):
            x = -30.0 + 6.0 * k
            shaded_box(m, (x - 2.2, 0.2, 4.0), (x + 2.2, 0.2 + 1.0 + k % 3, 26.0), f.roof if k % 2 else f.wall,
                       CHAR if k % 2 else CHAR2)
        shaded_box(m, (22.0, 0.2, -20.0), (30.0, 4.5, -12.0), f.wall, CHAR)
        for k, (x, z) in enumerate(((10.0, 0.0), (0.0, -14.0), (-20.0, -18.0))):
            start = len(m.positions)
            shaded_box(m, (x - 3.0, 0.2, z - 2.0), (x + 3.0, 1.4, z + 2.0), METAL_DARK, CHAR2)
            rotated_y(m, start, 0.7 * k, (x, 0.0, z))
        return m
    # Hangar: 36 m wide (X), 24 m deep, opening towards -Z.
    if f.red:
        shaded_box(m, (-34.0, 0.2, 2.0), (2.0, 9.0, 26.0), f.wall, f.wall_variant)
        roof_for(m, f, -34.4, 2.4, 1.6, 26.4, 9.0)
    else:
        sides = 8
        start = len(m.positions)
        arch = [(-16.0 * math.cos(math.pi * k / sides) - 16.0, 0.2 + 12.0 * math.sin(math.pi * k / sides))
                for k in range(sides + 1)]
        for (xa, ya), (xb, yb) in zip(arch, arch[1:]):
            m.quad((xa, ya, 2.0), (xa, ya, 26.0), (xb, yb, 26.0), (xb, yb, 2.0), f.roof, None,
                   ((xa + xb) / 2 + 16.0, (ya + yb) / 2, 0.0))
        for (xa, ya), (xb, yb) in zip(arch, arch[1:]):
            m.tri((-16.0, 0.2, 26.0), (xa, ya, 26.0), (xb, yb, 26.0), f.roof, None, (0.0, 0.0, 1.0))
        recolour(m, start, f.roof, 0)
    shaded_box(m, (-30.0, 0.2, 1.8), (-2.0, 7.5, 2.2), METAL_DARK, SHADE)  # hangar doors
    shaded_box(m, (22.0, 0.2, -20.0), (30.0, 8.0, -12.0), f.wall, f.wall_variant)  # tower base
    shaded_box(m, (23.0, 8.0, -19.0), (29.0, 11.5, -13.0), GLASS, TINT)  # glazed cab
    if f.red:
        shaded_box(m, (22.5, 11.5, -19.5), (29.5, 12.3, -12.5), f.roof, 0)
    else:
        rings_solid(m, (26.0, 11.5, -16.0), [(0.0, 4.2), (1.4, 0.0)], 8, f.roof, 0)
    shaded_box(m, (25.85, 12.3, -16.15), (26.15, 16.0, -15.85), METAL_DARK, 0)  # mast
    # Fuel bowser and windsock.
    shaded_box(m, (8.0, 0.2, -12.0), (10.6, 2.6, -5.0), f.roof, 0)
    rings_solid(m, (9.3, 1.2, -9.5), [(0.0, 1.2), (1.2, 1.2)], 8, METAL_LIGHT, 0)
    shaded_box(m, (35.0, 0.2, 24.0), (35.2, 7.0, 24.2), METAL_DARK, 0)
    rings_solid(m, (35.1, 6.2, 25.6), [(0.0, 0.6), (2.6, 0.25)], 6, 4, 0)
    return m


STRUCTURE_KINDS = ("depot", "factory", "airfield")


def structure_outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for key, faction in FACTIONS.items():
        short = key[:3] if key == "red" else "blu"
        for kind in STRUCTURE_KINDS:
            for destroyed in (False, True):
                name = f"gu_{short}_{kind}" + ("_destroyed" if destroyed else "")
                path = f"assets/ground/{key}/{kind}/{name}.glb"
                if kind == "depot":
                    parts = [Part("Yard" if not destroyed else "Rubble", depot(faction, destroyed))]
                elif kind == "factory":
                    hall, chimney = factory(faction, destroyed)
                    parts = [Part("Hall" if not destroyed else "Rubble", hall)]
                    if chimney is not None:
                        parts.append(Part("Chimney", chimney, (16.0, 0.2, 8.0)))
                else:
                    parts = [Part("Field" if not destroyed else "Rubble", airfield(faction, destroyed))]
                out[path] = build_glb(name, parts, finish=False)
    return out


# ---------------------------------------------------------------------------------------------------
# World layout (shared by all Act I maps) and per-map scenery

Instance = tuple[float, float, float, float, float]


def on_land(x: float, z: float, river_clearance: float, road_clearance: float) -> bool:
    return (abs(x - tm.river_x(z)) > river_clearance and max(abs(x), abs(z)) < tm.HALF_WORLD - 60.0
            and road_distance(x, z) > road_clearance)


def place(out: dict[str, list[Instance]], kind: str, x: float, z: float, yaw: float, scale: float = 1.0) -> None:
    out[kind].append((x, terrain_y(x, z), z, yaw % 360.0, scale))


def local(hx: float, hz: float, yaw_deg: float, dx: float, dz: float) -> tuple[float, float]:
    a = math.radians(yaw_deg)
    return hx + dx * math.cos(a) + dz * math.sin(a), hz - dx * math.sin(a) + dz * math.cos(a)


def world_layout() -> dict[str, list[Instance]]:
    rng = random.Random(SEED)
    out: dict[str, list[Instance]] = {kind: [] for kind, _, _ in PROPS}
    # Farmsteads on both banks, facing a cardinal direction.
    farms: list[tuple[float, float, float]] = []
    attempts = 0
    while len(farms) < 28 and attempts < 4000:
        attempts += 1
        z = rng.uniform(-2600, 2600)
        x = tm.river_x(z) + rng.choice((-1.0, 1.0)) * rng.uniform(220, 1300)
        if not on_land(x, z, 200.0, 45.0) or any(math.hypot(x - fx, z - fz) < 260 for fx, fz, _ in farms):
            continue
        farms.append((x, z, rng.choice((0.0, 90.0, 180.0, 270.0)) + rng.uniform(-6, 6)))
    for hx, hz, yaw in farms:
        place(out, "farmhouses", hx, hz, yaw)
        bx, bz = local(hx, hz, yaw, 20.0, 4.0)
        place(out, "barns", bx, bz, yaw + 90.0)
        sx, sz = local(hx, hz, yaw, 30.0, -10.0)
        place(out, "silos", sx, sz, rng.uniform(0, 360))
        wx, wz = local(hx, hz, yaw, -4.0, 12.0)
        place(out, "wells", wx, wz, yaw)
        cx, cz = local(hx, hz, yaw, 9.0, 13.0)
        place(out, "carts", cx, cz, yaw + rng.uniform(-40, 40))
        kx, kz = local(hx, hz, yaw, 28.0, 12.0)
        place(out, "crates", kx, kz, yaw + rng.uniform(-20, 20))
        for k in range(2):
            tx, tz = local(hx, hz, yaw, 36.0 + 7.0 * k, 16.0)
            place(out, "haystacks", tx, tz, rng.uniform(0, 360), rng.uniform(0.85, 1.1))
        # Yard fence: a 60 x 44 m rectangle around the buildings with a gap for the gate.
        for side in range(4):
            for k in range(6 if side % 2 == 0 else 4):
                if side == 0 and k in (2, 3):
                    continue
                length = 60.0 if side % 2 == 0 else 44.0
                t = -length / 2 + 5.0 + 10.0 * k
                dx, dz, fyaw = ((t, -22.0, 0.0), (35.0, t, 90.0), (t, 22.0, 0.0), (-25.0, t, 90.0))[side]
                fx, fz = local(hx + 5.0 * math.cos(math.radians(yaw)), hz - 5.0 * math.sin(math.radians(yaw)),
                               yaw, dx, dz)
                if road_distance(fx, fz) > 6.0:
                    place(out, "fences", fx, fz, yaw + fyaw)
        for row in range(2):  # orchard behind the house
            for k in range(6):
                ox, oz = local(hx, hz, yaw, -18.0 + 7.0 * k, -32.0 - 8.0 * row)
                if on_land(ox, oz, 150.0, 8.0):
                    place(out, "orchard", ox, oz, rng.uniform(0, 360), rng.uniform(0.85, 1.15))
        fx0, fz0 = local(hx, hz, yaw, rng.choice((-1.0, 1.0)) * 95.0, 60.0)  # bales in a mown field
        for i in range(3):
            for k in range(4):
                bx2, bz2 = local(fx0, fz0, yaw, 14.0 * k, 16.0 * i)
                if on_land(bx2, bz2, 150.0, 8.0):
                    place(out, "bales", bx2, bz2, rng.uniform(0, 360))
    # Windmills on the highest of a few random samples, spread over the valley.
    mills: list[tuple[float, float]] = []
    for _ in range(9):
        best = None
        for _ in range(40):
            x, z = rng.uniform(-2300, 2300), rng.uniform(-2300, 2300)
            if not on_land(x, z, 300.0, 40.0) or any(math.hypot(x - a, z - b) < 700 for a, b in mills):
                continue
            if any(math.hypot(x - fx, z - fz) < 90 for fx, fz, _ in farms):
                continue
            if best is None or tm.height(x, z) > tm.height(*best):
                best = (x, z)
        if best is not None:
            mills.append(best)
            place(out, "windmills", best[0], best[1], rng.uniform(0, 360))
    # Telegraph poles beside the two long valley roads.
    for line in ROADS[:2]:
        pts = polyline_points(line, 60.0)
        for k in range(1, len(pts) - 1):
            (ax, az), (bx3, bz3) = pts[k - 1], pts[k + 1]
            n = math.hypot(bx3 - ax, bz3 - az) or 1.0
            x, z = pts[k][0] + 9.0 * (bz3 - az) / n, pts[k][1] - 9.0 * (bx3 - ax) / n
            if abs(x - tm.river_x(z)) > 70.0:
                place(out, "poles", x, z, math.degrees(math.atan2(bx3 - ax, bz3 - az)))
    # Oak groves and copses.
    for _ in range(26):
        cx, cz = rng.uniform(-2800, 2800), rng.uniform(-2800, 2800)
        for _ in range(rng.randint(8, 20)):
            x, z = cx + rng.gauss(0, 55), cz + rng.gauss(0, 55)
            if on_land(x, z, 110.0, 10.0) and not any(math.hypot(x - fx, z - fz) < 55 for fx, fz, _ in farms):
                place(out, "oaks", x, z, rng.uniform(0, 360), rng.uniform(0.8, 1.25))
    # Poplar rows along field edges and roads.
    for _ in range(16):
        x0, z0 = rng.uniform(-2200, 2200), rng.uniform(-2200, 2200)
        horizontal = rng.random() < 0.5
        for k in range(16):
            x, z = (x0 + k * 16, z0) if horizontal else (x0, z0 + k * 16)
            if on_land(x, z, 110.0, 8.0):
                place(out, "poplars", x, z, rng.uniform(0, 360), rng.uniform(0.9, 1.1))
    for line in ROADS[2:4]:
        for x, z in polyline_points(line, 14.0)[::2]:
            if abs(x - tm.river_x(z)) > 140.0 and rng.random() < 0.7:
                place(out, "poplars", x + 7.5, z + 7.5, rng.uniform(0, 360), rng.uniform(0.85, 1.05))
    # Bushes on the river banks, rocks on the hills of the decorative ring.
    for side in (-1.0, 1.0):
        for k in range(110):
            z = -2900 + k * 53 + rng.uniform(-15, 15)
            x = tm.river_x(z) + side * rng.uniform(80, 125)
            if on_land(x, z, 75.0, 8.0):
                place(out, "bushes", x, z, rng.uniform(0, 360), rng.uniform(0.7, 1.3))
    while len(out["rocks"]) < 110:
        x, z = rng.uniform(-2950, 2950), rng.uniform(-2950, 2950)
        if max(abs(x), abs(z)) > tm.HALF_PLAY - 200 and on_land(x, z, 80.0, 10.0):
            place(out, "rocks", x, z, rng.uniform(0, 360), rng.uniform(0.7, 2.4))
    return out


@dataclass
class Scenery:
    """One scene instance in the map's Scenery branch."""

    node: str
    path: str
    x: float
    z: float
    yaw_deg: float = 0.0
    scale: float = 1.0
    y: float | None = None
    clearance: float = 0.0


@dataclass
class Lighting:
    sky_top: str
    sky_horizon: str
    ground_bottom: str
    ambient: str
    ambient_energy: float
    sun_basis: str
    sun_color: str
    sun_energy: float
    fog_color: str
    fog_density: float
    fog_begin: float
    fog_end: float
    exposure: float


def _sun_basis(elevation_deg: float, azimuth_deg: float) -> str:
    """Basis of a DirectionalLight3D shining down at `elevation_deg`, from `azimuth_deg` (0 = from +Z)."""
    e, a = math.radians(elevation_deg), math.radians(azimuth_deg)
    # Light travels along -Z of its basis; point -Z at the ground.
    fwd = (-math.cos(e) * math.sin(a), -math.sin(e), -math.cos(e) * math.cos(a))
    z_axis = (-fwd[0], -fwd[1], -fwd[2])
    up = (0.0, 1.0, 0.0)
    x_axis = (up[1] * z_axis[2] - up[2] * z_axis[1], up[2] * z_axis[0] - up[0] * z_axis[2],
              up[0] * z_axis[1] - up[1] * z_axis[0])
    n = math.sqrt(sum(c * c for c in x_axis))
    x_axis = tuple(c / n for c in x_axis)
    y_axis = (z_axis[1] * x_axis[2] - z_axis[2] * x_axis[1], z_axis[2] * x_axis[0] - z_axis[0] * x_axis[2],
              z_axis[0] * x_axis[1] - z_axis[1] * x_axis[0])
    vals = [x_axis[0], y_axis[0], z_axis[0], x_axis[1], y_axis[1], z_axis[1], x_axis[2], y_axis[2], z_axis[2]]
    return ", ".join(f"{v + 0.0:.6f}" for v in vals)


# Art bible §9 presets used by Act I. `day_clear` keeps the test map's daylight (M4-10 art pass) and only
# pushes the fog end out from 4.2 to 4.9 km so each landmark stays readable from the far corners.
LIGHTING: dict[str, Lighting] = {
    "day_clear": Lighting("Color(0.225, 0.43, 0.731, 1)", "Color(0.84, 0.825, 0.775, 1)", "Color(0.42, 0.47, 0.38, 1)",
                          "Color(0.57, 0.66, 0.81, 1)", 0.63, _sun_basis(50.0, 210.0), "Color(1, 0.904, 0.755, 1)",
                          1.42, "Color(0.84, 0.825, 0.775, 1)", 0.58, 640.0, 4900.0, 1.08),
    "day_overcast": Lighting("Color(0.47, 0.51, 0.56, 1)", "Color(0.71, 0.72, 0.72, 1)",
                             "Color(0.38, 0.41, 0.36, 1)", "Color(0.62, 0.64, 0.67, 1)", 0.82,
                             _sun_basis(40.0, 200.0), "Color(0.86, 0.87, 0.88, 1)", 0.78,
                             "Color(0.69, 0.7, 0.71, 1)", 0.62, 500.0, 4700.0, 1.12),
    "dusk": Lighting("Color(0.2, 0.22, 0.42, 1)", "Color(0.93, 0.6, 0.39, 1)", "Color(0.3, 0.27, 0.3, 1)",
                     "Color(0.52, 0.45, 0.62, 1)", 0.58, _sun_basis(15.0, 250.0), "Color(1, 0.66, 0.4, 1)",
                     1.18, "Color(0.78, 0.55, 0.45, 1)", 0.6, 600.0, 4700.0, 1.05),
}


@dataclass
class MapSpec:
    mission: str
    root: str
    markers: list
    lighting: str
    landmark: Scenery
    landmark_height_m: float
    scenery: list[Scenery] = field(default_factory=list)
    lanes: list | None = None


def landmark_dir(name: str) -> str:
    return f"{LANDMARK_DIR}/{name}.glb"


def bridge_site(z: float) -> tuple[float, float, float, float]:
    """(x, z, yaw_deg, deck_y) of a bridge across the river at `z`: perpendicular to the river, deck 1 m
    above the higher bank, measured 75 m out along its axis; origin on the water surface."""
    x = tm.river_x(z)
    yaw = math.atan(river_slope(z))
    ends = [terrain_y(x + s * 75.0 * math.cos(yaw), z - s * 75.0 * math.sin(yaw)) for s in (-1.0, 1.0)]
    return x, z, math.degrees(yaw), round(max(ends) - tm.WATER_Y + 1.0, 1)


DAM_Z = -1500.0
FORD_BRIDGE = bridge_site(-60.0)
BRIDGEHEAD_BRIDGE = bridge_site(-1500.0)


def _bridge_ends(site: tuple[float, float, float, float]) -> list[tuple[float, float]]:
    x, z, yaw_deg, _ = site
    yaw = math.radians(yaw_deg)
    return [(x + s * 90.0 * math.cos(yaw), z - s * 90.0 * math.sin(yaw)) for s in (-1.0, 1.0)]


# The northern crossing road runs over the bridgehead bridge (M05), along the bridge's own axis.
ROADS[3] = [(-820.0, -1500.0), *_bridge_ends(BRIDGEHEAD_BRIDGE), (300.0, -1560.0), (900.0, -1600.0)]
CASTLE = (-1150.0, -150.0)
CHURCH = (-150.0, 650.0)
GAS_HOLDER = (-700.0, -910.0)


def dam_scenery() -> Scenery:
    x = tm.river_x(DAM_Z)
    yaw = math.degrees(math.atan(river_slope(DAM_Z)))
    return Scenery("Landmark", SKY_ART_DAM, x, DAM_Z, yaw, 1.8, tm.WATER_Y - 3.0, 110.0)


def airfield_south(faction: str = "blue") -> Scenery:
    short = "blu" if faction == "blue" else "red"
    return Scenery("Airfield", f"assets/ground/{faction}/airfield/gu_{short}_airfield.glb", AIRFIELD_SOUTH[0],
                   AIRFIELD_SOUTH[1], 90.0, 1.0, None, 60.0)


def pontoon_scenery() -> Scenery:
    return Scenery("PontoonBridge", landmark_dir("env_neu_pontoon_bridge"), tm.river_x(PONTOON_Z), PONTOON_Z, 0.0, 1.0,
                   tm.WATER_Y, 0.0)


def map_specs() -> list[MapSpec]:
    specs = act_one_specs()
    for spec in specs:
        spec.scenery.append(pontoon_scenery())
    return specs


def act_one_specs() -> list[MapSpec]:
    fx, fz, fyaw, _ = FORD_BRIDGE
    bx, bz, byaw, _ = BRIDGEHEAD_BRIDGE
    village = [(-260.0, 560.0, 20.0), (-20.0, 760.0, 200.0), (-330.0, 760.0, 95.0), (40.0, 540.0, 300.0)]
    return [
        MapSpec("m00", "M00FirstFlightMap", tm.M00_MARKERS, "day_clear", dam_scenery(), 25.0 * 1.8 - 3.0,
                [airfield_south()]),
        MapSpec("m01", "M01RiverMap", tm.M01_MARKERS, "day_clear",
                Scenery("Landmark", landmark_dir("env_neu_castle_hill"), CASTLE[0], CASTLE[1], 15.0, 1.0, None, 160.0),
                66.0),
        MapSpec("m02", "M02RaidMap", tm.M02_MARKERS, "day_clear",
                Scenery("Landmark", landmark_dir("env_neu_church"), CHURCH[0], CHURCH[1], 10.0, 1.0, None, 40.0),
                48.0,
                [Scenery(f"Village{k}", SKY_ART_VILLAGE, x, z, yaw, 1.0, None, 28.0) for k, (x, z, yaw) in
                 enumerate(village)]
                + [Scenery("Factory", "assets/ground/blue/factory/gu_blu_factory.glb", 420.0, 1050.0, 75.0, 1.0,
                           None, 40.0)]),
        MapSpec("m03", "M03FordMap", tm.M03_MARKERS, "day_clear",
                Scenery("Landmark", landmark_dir("env_neu_gate_bridge_ruined"), fx, fz, fyaw, 1.0, tm.WATER_Y, 90.0),
                FORD_BRIDGE[3] + 17.0,
                [Scenery("RedAirfield", "assets/ground/red/airfield/gu_red_airfield.glb", -1500.0, -1750.0, 180.0,
                         1.0, None, 60.0)],
                tm.M03_LANES),
        MapSpec("m04", "M04DepotMap", tm.M04_MARKERS, "day_overcast",
                Scenery("Landmark", landmark_dir("env_neu_gas_holder"), GAS_HOLDER[0], GAS_HOLDER[1], 0.0, 1.0,
                        None, 30.0),
                37.0,
                [Scenery("DepotYard", "assets/ground/red/depot/gu_red_depot.glb", -850.0, -950.0, 0.0, 1.0, None,
                         90.0)]),
        MapSpec("m05", "M05BridgeheadMap", tm.M05_MARKERS, "dusk",
                Scenery("Landmark", landmark_dir("env_neu_gate_bridge"), bx, bz, byaw, 1.0, tm.WATER_Y, 90.0),
                BRIDGEHEAD_BRIDGE[3] + 30.0 + 10.0,
                [airfield_south()]),
    ]


def marker_clearances(markers: list) -> list[tuple[float, float, float]]:
    """Keep props off ground objective clusters (spawn markers with a spread and every area marker
    small enough to be a site), so placed units do not stand inside farm buildings."""
    out = []
    for _name, kind, marker_id, _team, x, z, _yaw, extra in markers:
        if kind == "spawn" and "spread_radius" in extra and not marker_id.startswith("spawn_"):
            out.append((x, z, float(extra["spread_radius"]) + 40.0))
        elif kind == "capture":
            out.append((x, z, float(extra.get("radius", "90.0")) + 20.0))
    return out


def map_instances(spec: MapSpec, world: dict[str, list[Instance]]) -> dict[str, list[Instance]]:
    keep_out = [(s.x, s.z, s.clearance) for s in [spec.landmark, *spec.scenery]] + marker_clearances(spec.markers)
    # Vehicles drive here: the new ends of the crossing road, and the lanes of this map (M8-65).
    tracks = crossing_roads() + [points for *_, points in spec.lanes or []]

    def free(x: float, z: float) -> bool:
        return (all(math.hypot(x - cx, z - cz) > r for cx, cz, r in keep_out)
                and all(segment_distance(x, z, a, b) > TRACK_CLEARANCE for t in tracks for a, b in zip(t, t[1:])))

    return {kind: [inst for inst in items if free(inst[0], inst[2])]
            for kind, items in world.items()}


def _transform(x: float, y: float, z: float, yaw_deg: float, scale: float) -> str:
    c = math.cos(math.radians(yaw_deg)) * scale + 0.0
    s = math.sin(math.radians(yaw_deg)) * scale + 0.0
    return (f"Transform3D({c:.6f}, 0, {-s + 0.0:.6f}, 0, {scale:g}, 0, {s:.6f}, 0, {c:.6f}, "
            f"{x:.2f}, {y:.2f}, {z:.2f})")


def map_scene(spec: MapSpec, instances: dict[str, list[Instance]]) -> str:
    ext: list[str] = []
    ids: dict[str, str] = {}

    def ext_res(kind: str, path: str) -> str:
        if path in ids:
            return ids[path]
        rid = f"{len(ext) + 1}_r"
        ext.append(f'[ext_resource type="{kind}" path="{path}" id="{rid}"]')
        ids[path] = rid
        return rid

    scatter_script = ext_res("Script", "res://src/mission/prop_scatter.gd")
    lighting_script = ext_res("Script", "res://src/mission/river_light.gd")
    bounds = ext_res("Resource", f"res://{BOUNDS_TRES}")
    terrain_nodes = []
    for ci in range(tm.CHUNKS):
        for cj in range(tm.CHUNKS):
            rid = ext_res("PackedScene", f"res://{tm.TERRAIN_DIR}/env_neu_testmap_terrain_{ci}{cj}.glb")
            terrain_nodes.append(f'[node name="Terrain{ci}{cj}" parent="Terrain" instance=ExtResource("{rid}")]\n')
    water = ext_res("PackedScene", f"res://{WATER_GLB}")
    terrain_nodes.append(f'[node name="Water" parent="Terrain" instance=ExtResource("{water}")]\n')
    roads = ext_res("PackedScene", f"res://{TERRAIN_DIR}/env_neu_border_roads.glb")
    terrain_nodes.append(f'[node name="Roads" parent="Terrain" instance=ExtResource("{roads}")]\n')
    prop_nodes = []
    for kind, stem, _builder in PROPS:
        rid = ext_res("PackedScene", f"res://{PROPS_DIR}/{stem}.glb")
        node = "".join(part.capitalize() for part in kind.split("_"))
        prop_nodes.append(
            f'[node name="{node}" type="MultiMeshInstance3D" parent="Props"]\n'
            f'script = ExtResource("{scatter_script}")\n'
            f'prop_scene = ExtResource("{rid}")\n'
            f"instances = {tm.packed(instances[kind])}\n"
            + ("" if kind in SHADOW_KINDS else "cast_shadow = 0\n")
        )
    scenery_nodes = []
    for item in [spec.landmark, *spec.scenery]:
        rid = ext_res("PackedScene", f"res://{item.path}")
        y = terrain_y(item.x, item.z) if item.y is None else item.y
        scenery_nodes.append(
            f'[node name="{item.node}" parent="Scenery" instance=ExtResource("{rid}")]\n'
            f"transform = {_transform(item.x, y, item.z, item.yaw_deg, item.scale)}\n"
        )
    marker_sub, marker_nodes = tm.markers_block(ext_res, spec.markers, False, spec.lanes)
    light = LIGHTING[spec.lighting]
    header = f"[gd_scene load_steps={len(ext) + 5} format=3]\n\n" + "\n".join(ext) + "\n\n"
    sub = (
        '[sub_resource type="ProceduralSkyMaterial" id="sky_mat"]\n'
        f"sky_top_color = {light.sky_top}\n"
        f"sky_horizon_color = {light.sky_horizon}\n"
        f"ground_horizon_color = {light.sky_horizon}\n"
        f"ground_bottom_color = {light.ground_bottom}\n"
        "sun_angle_max = 7.0\n\n"
        '[sub_resource type="Sky" id="sky"]\nsky_material = SubResource("sky_mat")\n\n'
        '[sub_resource type="Environment" id="env"]\n'
        "background_mode = 2\n"
        'sky = SubResource("sky")\n'
        "ambient_light_source = 2\n"
        f"ambient_light_color = {light.ambient}\n"
        f"ambient_light_energy = {light.ambient_energy}\n"
        f"tonemap_mode = 3\ntonemap_exposure = {light.exposure}\ntonemap_white = 4.0\n"
        "fog_enabled = true\n"
        "fog_mode = 1\n"
        f"fog_light_color = {light.fog_color}\n"
        f"fog_density = {light.fog_density}\n"
        f"fog_depth_begin = {light.fog_begin}\n"
        f"fog_depth_end = {light.fog_end}\n"
        "fog_sky_affect = 0.0\n\n"
        + marker_sub
    )
    body = (
        f'[node name="{spec.root}" type="Node3D"]\n'
        f'metadata/bounds = ExtResource("{bounds}")\n'
        'metadata/biome = "border_skies"\n'
        f'metadata/lighting = "{spec.lighting}"\n'
        f"metadata/landmark_height_m = {spec.landmark_height_m:.1f}\n\n"
        '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]\n'
        'environment = SubResource("env")\n\n'
        '[node name="Sun" type="DirectionalLight3D" parent="."]\n'
        f"transform = Transform3D({light.sun_basis}, 0, 400, 0)\n"
        f"light_color = {light.sun_color}\nlight_energy = {light.sun_energy}\n"
        "shadow_bias = 0.047\nshadow_normal_bias = 1.25\n"
        "shadow_enabled = true\n"
        "directional_shadow_mode = 1\n"
        "directional_shadow_max_distance = 600.0\n\n"
        '[node name="Terrain" type="Node3D" parent="."]\n'
        f'script = ExtResource("{lighting_script}")\n'
        "terrain_casts_shadows = false\n\n"
        + "\n".join(terrain_nodes)
        + '\n[node name="Props" type="Node3D" parent="."]\n\n'
        + "\n".join(prop_nodes)
        + '\n[node name="Scenery" type="Node3D" parent="."]\n\n'
        + "\n".join(scenery_nodes)
        + "\n"
        + marker_nodes
    )
    return header + sub + body


# ---------------------------------------------------------------------------------------------------
# Landmark visibility (docs/assets/15-mission-maps.md §5)


def landmark_report(spec: MapSpec) -> dict[str, float]:
    """Worst case over the playable area at the HIGH band: distance to the landmark top and its height
    in pixels at the reference resolution with the game camera's vertical field of view."""
    lx, lz = spec.landmark.x, spec.landmark.z
    worst = 0.0
    for x in (-tm.HALF_PLAY, tm.HALF_PLAY):
        for z in (-tm.HALF_PLAY, tm.HALF_PLAY):
            worst = max(worst, math.hypot(math.hypot(x - lx, z - lz), HIGH_BAND_M))
    px_per_rad = REFERENCE_HEIGHT_PX / math.radians(CAMERA_FOV_DEG)
    return {
        "distance_m": worst,
        "fog_end_m": LIGHTING[spec.lighting].fog_end,
        "height_px": spec.landmark_height_m / worst * px_per_rad,
    }


# ---------------------------------------------------------------------------------------------------


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    world = world_layout()
    out[f"{TERRAIN_DIR}/env_neu_border_roads.glb"] = build_glb("env_neu_border_roads", [Part("Roads", road_mesh())])
    for _kind, stem, builder in PROPS:
        out[f"{PROPS_DIR}/{stem}.glb"] = build_glb(stem, [Part("Mesh", builder())])  # type: ignore[operator]
    landmarks = {
        "env_neu_castle_hill": castle_hill(),
        "env_neu_church": church(),
        "env_neu_gate_bridge": gate_bridge(BRIDGEHEAD_BRIDGE[3], False),
        "env_neu_gate_bridge_ruined": gate_bridge(FORD_BRIDGE[3], True),
        "env_neu_gas_holder": gas_holder(),
    }
    for name, mesh in landmarks.items():
        out[landmark_dir(name)] = build_glb(name, [Part("Mesh", mesh)])
    out[landmark_dir("env_neu_pontoon_bridge")] = build_glb("env_neu_pontoon_bridge", pontoon_bridge())
    out.update(structure_outputs())
    for spec in map_specs():
        out[f"content/missions/{spec.mission}/map.tscn"] = map_scene(spec, map_instances(spec, world)).encode("utf-8")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
