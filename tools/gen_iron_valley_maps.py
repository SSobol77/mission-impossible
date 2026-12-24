#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the Iron Valley terrain and the Act II mission maps M06-M10 (M7-03).

One 6 x 6 km terrain (4 x 4 km playable, the same bounds as Act I) built from the Iron Valley kit
(tools/gen_biome_kits.py, M7-01): an industrial valley running east-west with hills to the north and
south, the main rail line and a road along the valley floor, a rail branch north across the canal
ravine (iron rail bridge) to a Red supply depot, a siding and a road into the steel works (the
sky_art factory, placed, never rewritten) and the Blue airfield in the south-east.

Outputs:
  * terrain: 3 x 3 chunks drawn with the biome ground material (finer rows across the ravine), the
    road/runway ribbon (`assets/env/iron_valley/terrain/`);
  * landmark: bare bridge piers and abutments for M10, whose three truss spans are mission targets;
  * ground unit models (`assets/ground/red/`): supply wagon, bridge span, cooling tower, each with a
    destroyed variant (art bible §6: placeholder style, palette material);
  * five map scenes `content/missions/m06..m10/map.tscn` with props, landmarks, lighting and
    markers (docs/assets/15-mission-maps.md §3).

Placement rules follow the Act I maps: props avoid objective clusters, rails sit on a flattened
corridor, and ground unit markers sit on flat ground (spread slots take the marker height).

Usage:
  gen_iron_valley_maps.py            write all files
  gen_iron_valley_maps.py --check    exit 1 if a committed file differs from the generator
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_biome_kits as bk  # noqa: E402  (path set up above)
import gen_border_kit as gb  # noqa: E402
import gen_test_map as tm  # noqa: E402
from gen_border_kit import CHAR, EARTH, SHADE, SHADE2, SHADE3, SLATE, STONE, TILE, rings_solid, shaded_box  # noqa: E402
from gen_placeholder_models import (  # noqa: E402
    METAL_DARK,
    RED_DARK,
    RED_PRIMARY,
    Mesh,
    Part,
    Vec3,
    build_glb,
    palette_uv,
    write_outputs,
)

SEED = 20261220
HALF_WORLD = tm.HALF_WORLD  # 3 km: terrain incl. decorative ring
HALF_PLAY = tm.HALF_PLAY  # 2 km: playable (bounds shared with Act I)
CHUNKS = 3
CELL = 50.0
FINE_CELL = 10.0
KIT = "assets/env/iron_valley"
TERRAIN_DIR = f"{KIT}/terrain"
LANDMARK_DIR = f"{KIT}/landmarks"
GROUND_MATERIAL = f"{TERRAIN_DIR}/env_neu_iron_valley_ground.tres"
STEEL_WORKS_GLB = "assets/env/iron/landmarks/env_neu_factory.glb"  # sky_art, placed only
RAIL_BRIDGE_GLB = f"{LANDMARK_DIR}/env_neu_iron_rail_bridge.glb"  # M7-01 kit
PIERS_GLB = f"{LANDMARK_DIR}/env_neu_iron_bridge_piers.glb"
ROADS_GLB = f"{TERRAIN_DIR}/env_neu_iron_valley_roads.glb"
BLUE_AIRFIELD_GLB = "assets/ground/blue/airfield/gu_blu_airfield.glb"
RED_DEPOT_GLB = "assets/ground/red/depot/gu_red_depot.glb"

# --- Layout (x east, z south; metres) --------------------------------------------------------------

RAVINE_Z = -1250.0
RAVINE_DEPTH = 17.0
RAVINE_FLOOR_HALF = 45.0  # flat canal floor half width
RAVINE_TOP_HALF = 75.0  # rim half width (bridge abutments)
RAVINE_WEST_END = -650.0
STEEL = (-650.0, -650.0)  # steel works centre (sky_art factory)
STEEL_YARD = 260.0
AIRFIELD = (650.0, 1450.0)
RUNWAY = [(580.0, 1050.0), (580.0, 1850.0)]
DEPOT_NORTH = (150.0, -1820.0)
RAIL_N_X = 170.0  # the northern branch runs straight north-south across the ravine
RAIL_MAIN = [(2950.0, 380.0), (2000.0, 330.0), (1200.0, 260.0), (500.0, 120.0), (0.0, 80.0), (-700.0, 110.0),
             (-1500.0, 230.0), (-2300.0, 330.0), (-2950.0, 380.0)]
RAIL_NORTH = [(0.0, 80.0), (120.0, -250.0), (RAIL_N_X, -700.0), (RAIL_N_X, -1800.0), (140.0, -2050.0)]
RAIL_SIDING = [(-300.0, 95.0), (-480.0, -150.0), (-560.0, -420.0)]
RAILS = [RAIL_MAIN, RAIL_NORTH, RAIL_SIDING]
ROAD = [(2950.0, 900.0), (2000.0, 820.0), (1300.0, 700.0), (600.0, 640.0), (0.0, 700.0), (-800.0, 640.0),
        (-1600.0, 760.0), (-2400.0, 820.0), (-2950.0, 860.0)]
ROAD_WORKS = [(-800.0, 640.0), (-770.0, 200.0), (-720.0, -150.0), (-680.0, -400.0)]
ROAD_AIRFIELD = [(600.0, 640.0), (630.0, 1060.0)]
ROADS = [ROAD, ROAD_WORKS, ROAD_AIRFIELD]
ROAD_WIDTH = 7.0
RUNWAY_WIDTH = 30.0
VILLAGES = [(1300.0, 780.0), (-1600.0, 840.0), (60.0, 790.0), (-1150.0, 560.0)]

# Convoy lanes of M06: from the eastern edge of the playable area to its western edge (E -> W).
CONVOY_ROAD = [(1950.0, 815.0), (1300.0, 700.0), (600.0, 640.0), (0.0, 700.0), (-800.0, 640.0), (-1600.0, 760.0),
               (-1950.0, 790.0)]
CONVOY_RAIL = [(1950.0, 326.0), (1200.0, 260.0), (500.0, 120.0), (0.0, 80.0), (-700.0, 110.0), (-1500.0, 230.0),
               (-1950.0, 287.0)]


def smoothstep(e0: float, e1: float, x: float) -> float:
    return bk.smoothstep(e0, e1, x)


def low(x: float, z: float) -> float:
    """Valley floor: broad, gentle relief (wavelength of kilometres)."""
    return 2.5 + 7.0 * bk.ripple(x / 6.0, z / 6.0) + 3.0 * bk.ripple(z / 3.5 + 3.0, x / 3.5)


def hills(x: float, z: float) -> float:
    north = 70.0 * smoothstep(1650.0, 2800.0, -z) * (0.75 + 0.25 * bk.ripple(x / 3.0, 7.0))
    south = 50.0 * smoothstep(1900.0, 2850.0, z) * (0.75 + 0.25 * bk.ripple(x / 3.0, -11.0))
    sides = 30.0 * smoothstep(2300.0, 2950.0, abs(x))
    return north + south + sides


def corridor(x: float, z: float) -> float:
    """Height of the rail and road beds: the smooth part of the terrain."""
    return low(x, z) + hills(x, z)


def line_distance(x: float, z: float, lines: list[list[tuple[float, float]]]) -> float:
    return min(gb.segment_distance(x, z, a, b) for line in lines for a, b in zip(line, line[1:]))


def ravine_centre(x: float) -> float:
    """The canal meanders gently; it crosses the rail branch at right angles (the bridge)."""
    return RAVINE_Z + 25.0 * math.sin((x - RAIL_N_X) / 380.0)


def ravine_depth(x: float, z: float) -> float:
    d = abs(z - ravine_centre(x))
    return RAVINE_DEPTH * (1.0 - smoothstep(RAVINE_FLOOR_HALF, RAVINE_TOP_HALF, d)) * smoothstep(
        RAVINE_WEST_END - 250.0, RAVINE_WEST_END, x)


def height(x: float, z: float) -> float:
    h = corridor(x, z) + 1.6 * bk.ripple(x / 1.5, z / 1.5) + 0.6 * bk.ripple(x, z)
    w = 1.0 - smoothstep(40.0, 95.0, line_distance(x, z, RAILS + ROADS + [RUNWAY]))
    for (cx, cz), r in ((STEEL, STEEL_YARD), (AIRFIELD, 260.0), (DEPOT_NORTH, 140.0)):
        w = max(w, 1.0 - smoothstep(r, r + 90.0, math.hypot(x - cx, z - cz)))
    h += (corridor(x, z) - h) * w
    return h - ravine_depth(x, z)


RAIL_Y = round(corridor(RAIL_N_X, RAVINE_Z), 2)  # rail level over the bridge (deck top)

# --- Terrain ---------------------------------------------------------------------------------------


def axis(fine_around: float | None) -> list[float]:
    """Grid lines from -HALF_WORLD to HALF_WORLD every CELL, FINE_CELL within 120 m of `fine_around`."""
    out = [-HALF_WORLD + CELL * k for k in range(int(2 * HALF_WORLD / CELL) + 1)]
    if fine_around is not None:
        out = [v for v in out if abs(v - fine_around) > 120.0]
        out += [fine_around - 120.0 + FINE_CELL * k for k in range(int(240.0 / FINE_CELL) + 1)]
    return sorted(set(round(v, 3) for v in out))


def terrain_chunk(ci: int, cj: int) -> Mesh:
    """Flat-shaded chunk (ci along X, cj along Z). UVs point at the industry-dark palette cell: the
    biome ground material replaces the palette material on Terrain* sections (river_light.gd)."""
    size = 2.0 * HALF_WORLD / CHUNKS
    x0, z0 = -HALF_WORLD + ci * size, -HALF_WORLD + cj * size
    xs = [v for v in axis(None) if x0 - 1e-6 <= v <= x0 + size + 1e-6]
    zs = [v for v in axis(RAVINE_Z) if z0 - 1e-6 <= v <= z0 + size + 1e-6]
    m = Mesh()
    grid = [[(x, height(x, z), z) for z in zs] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
            if (i + j) % 2 == 0:
                m.tri(a, d, c, bk.INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
                m.tri(a, c, b, bk.INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
            else:
                m.tri(a, d, b, bk.INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
                m.tri(b, d, c, bk.INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
    return m


def ribbon(mesh: Mesh, line: list[tuple[float, float]], width: float, colour: int, variant: int) -> None:
    """Strip along `line` on the corridor bed, lifted clear of the terrain."""
    pts = gb.polyline_points(line, gb.ROAD_STEP)
    uv = palette_uv(colour, variant)

    def edge(k: int, side: float) -> Vec3:
        x, z = pts[k]
        a, b = pts[max(k - 1, 0)], pts[min(k + 1, len(pts) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dz) or 1.0
        ex, ez = x + side * width / 2 * dz / n, z - side * width / 2 * dx / n
        return (ex, max(height(ex, ez), corridor(ex, ez)) + gb.ROAD_LIFT, ez)

    for k in range(len(pts) - 1):
        start = len(mesh.positions)
        mesh.quad(edge(k, -1.0), edge(k, 1.0), edge(k + 1, 1.0), edge(k + 1, -1.0), colour, None, (0.0, 1.0, 0.0))
        for i in range(start, len(mesh.uvs)):
            mesh.uvs[i] = uv


def roads_mesh() -> Mesh:
    m = Mesh()
    for line in ROADS:
        ribbon(m, line, ROAD_WIDTH, EARTH, 0)
    ribbon(m, RUNWAY, RUNWAY_WIDTH, SLATE, SHADE)
    return m


# --- Models ----------------------------------------------------------------------------------------


def rotate_x(m: Mesh, start: int, angle: float, pivot: Vec3) -> None:
    """Rotates vertices (and normals) from `start` about the X axis through `pivot`."""
    c, s = math.cos(angle), math.sin(angle)
    py, pz = pivot[1], pivot[2]
    for k in range(start, len(m.positions)):
        x, y, z = m.positions[k]
        dy, dz = y - py, z - pz
        m.positions[k] = (x, py + dy * c - dz * s, pz + dy * s + dz * c)
        nx, ny, nz = m.normals[k]
        m.normals[k] = (nx, ny * c - nz * s, ny * s + nz * c)


def truss_span(m: Mesh, z0: float, z1: float, colour: int, variant: int) -> None:
    """One through-truss span from z0 to z1 along Z, deck top at y = 0 (same style as the M7-01 bridge)."""
    panels, top, half_w = 8, 9.0, 3.4
    step = (z1 - z0) / panels
    for side in (-half_w, half_w):
        bk.beam(m, (side, 0.0, z0), (side, 0.0, z1), 0.3, colour, variant)
        bk.beam(m, (side, top, z0 + step), (side, top, z1 - step), 0.3, colour, variant)
        bk.beam(m, (side, 0.0, z0), (side, top, z0 + step), 0.28, colour, variant)
        bk.beam(m, (side, 0.0, z1), (side, top, z1 - step), 0.28, colour, variant)
        for p in range(1, panels):
            z = z0 + step * p
            bk.beam(m, (side, 0.0, z), (side, top, z), 0.18, colour, variant)
            if p < panels - 1:
                zz = z + step if p >= panels // 2 else z
                za = z if p >= panels // 2 else z + step
                bk.beam(m, (side, 0.0, za), (side, top, zz), 0.14, colour, variant)
    for p in range(1, panels):
        z = z0 + step * p
        shaded_box(m, (-half_w, top - 0.2, z - 0.15), (half_w, top + 0.1, z + 0.15), colour, variant)
    shaded_box(m, (-half_w - 0.3, -1.0, z0), (half_w + 0.3, -0.25, z1), bk.INDUSTRY_DARK, SHADE)
    for x in (-0.72, 0.72):
        shaded_box(m, (x - 0.05, -0.25, z0), (x + 0.05, 0.0, z1), METAL_DARK, 0)


def bridge_span() -> Mesh:
    """One 50 m span of the Iron Bridge (M10 target), centred on its origin, deck top at y = 0."""
    m = Mesh()
    truss_span(m, -25.0, 25.0, RED_DARK, SHADE3)
    return m


def bridge_span_destroyed() -> Mesh:
    """The span broken in the middle: both halves hang from the piers into the canal."""
    m = Mesh()
    start = len(m.positions)
    truss_span(m, -25.0, -2.0, CHAR, SHADE)
    rotate_x(m, start, math.radians(-38.0), (0.0, 0.0, -25.0))
    start = len(m.positions)
    truss_span(m, 4.0, 25.0, CHAR, SHADE)
    rotate_x(m, start, math.radians(42.0), (0.0, 0.0, 25.0))
    return m


def bridge_piers() -> Mesh:
    """Masonry piers and abutments of the Iron Bridge without its spans (M10 map landmark)."""
    m = Mesh()
    for z in (-25.0, 25.0):
        rings_solid(m, (0.0, -24.0, z), [(0.0, 6.0), (22.0, 4.6), (23.0, 5.0)], 8, STONE, SHADE, math.pi / 8)
    for z in (-75.0, 75.0):
        shaded_box(m, (-6.0, -12.0, z - 4.0 if z < 0 else z), (6.0, -0.9, z if z < 0 else z + 4.0), STONE, SHADE)
    return m


def supply_wagon(destroyed: bool) -> Mesh:
    """Red supply train wagon: the kit hopper wagon with a Red tarpaulin load (14 m between buffers)."""
    m = bk.iron_hopper_wagon()
    if destroyed:
        gb.recolour(m, 0, CHAR, SHADE)
        rotate_x(m, 0, math.radians(8.0), (0.0, 0.0, 5.0))
        for k in range(len(m.positions)):
            x, y, z = m.positions[k]
            m.positions[k] = (x + 0.12 * y, max(y - 0.5, 0.0), z)
        return m
    gb.blob(m, (0.0, 2.6, -2.4), 1.2, 0.9, 6, RED_PRIMARY, SHADE)
    gb.blob(m, (0.0, 2.6, 2.4), 1.2, 0.9, 6, RED_PRIMARY, SHADE)
    return m


def cooling_tower(destroyed: bool) -> Mesh:
    """Hyperboloid cooling tower of the steel works (M08 target), 44 m tall."""
    m = Mesh()
    if destroyed:
        rings_solid(m, (0.0, 0.0, 0.0), [(0.0, 17.0), (9.0, 14.8), (12.0, 14.2)], 14, CHAR, SHADE)
        for k in range(6):
            a = math.tau * k / 6.0 + 0.4
            gb.blob(m, (19.0 * math.cos(a), 0.0, 19.0 * math.sin(a)), 4.0, 2.4, 6, STONE, SHADE2)
        return m
    profile = [(0.0, 17.0), (8.0, 14.5), (18.0, 12.0), (28.0, 10.6), (36.0, 10.8), (44.0, 11.8)]
    rings_solid(m, (0.0, 0.0, 0.0), profile, 16, STONE, SHADE2)
    rings_solid(m, (0.0, 0.0, 0.0), [(0.0, 18.0), (1.2, 18.0), (1.4, 0.0)], 16, TILE, SHADE3)
    gb.blob(m, (0.0, 44.0, 0.0), 9.5, 6.0, 8, bk.INDUSTRY, SHADE)  # steam plume
    return m


# --- Lighting --------------------------------------------------------------------------------------

LIGHTING: dict[str, gb.Lighting] = {
    "day_clear": gb.LIGHTING["day_clear"],
    "dusk": gb.LIGHTING["dusk"],
    # Industrial overcast: the Iron Valley kit sky (M7-01).
    "day_overcast": gb.Lighting("Color(0.42, 0.45, 0.5, 1)", "Color(0.73, 0.69, 0.62, 1)",
                                "Color(0.33, 0.3, 0.27, 1)", "Color(0.62, 0.6, 0.58, 1)", 0.8,
                                gb._sun_basis(38.0, 200.0), "Color(0.95, 0.88, 0.78, 1)", 0.95,
                                "Color(0.7, 0.65, 0.58, 1)", 0.66, 450.0, 4500.0, 1.0),
    # Art bible §9 `night`: moon blue, low intensity; dense fog near. Lights at the targets carry M07.
    "night": gb.Lighting("Color(0.03, 0.05, 0.12, 1)", "Color(0.12, 0.15, 0.24, 1)", "Color(0.05, 0.06, 0.08, 1)",
                         "Color(0.28, 0.34, 0.52, 1)", 0.5, gb._sun_basis(35.0, 160.0), "Color(0.55, 0.65, 0.9, 1)",
                         0.38, "Color(0.1, 0.12, 0.19, 1)", 0.62, 350.0, 3600.0, 1.15),
}

# --- Maps ------------------------------------------------------------------------------------------

Marker = tuple[str, str, str, int, float, float, float, dict[str, str]]
Lane = tuple[str, str, str, int, list[tuple[float, float]]]


@dataclass
class Light:
    node: str
    x: float
    z: float
    color: str
    energy: float
    range_m: float
    lift: float = 14.0


@dataclass
class MapSpec:
    mission: str
    root: str
    lighting: str
    markers: list[Marker]
    lanes: list[Lane] = field(default_factory=list)
    scenery: list[gb.Scenery] = field(default_factory=list)
    lights: list[Light] = field(default_factory=list)
    landmark_height_m: float = 62.0


@dataclass
class Site:
    """What a map scene needs from its terrain generator (shared by the Act II-IV map tools)."""
    biome: str  # kit key, e.g. "iron_valley"
    prop_prefix: str  # props are `<kit>/props/env_neu_<prefix>_<key>.glb`
    kit: str
    chunk_path: Callable[[int, int], str]
    extra_terrain: list[tuple[str, str]]  # (node name, glb path) drawn with the ground, e.g. roads
    ground_material: str
    lighting: dict[str, gb.Lighting]
    height: Callable[[float, float], float]  # terrain surface
    bed: Callable[[float, float], float]  # surface lane vehicles drive on (road bed, sea level)
    prop_keys: list[str]
    shadow_keys: set[str]


def steel_works() -> gb.Scenery:
    return gb.Scenery("SteelWorks", STEEL_WORKS_GLB, STEEL[0], STEEL[1], 200.0, 1.4, None, 170.0)


def rail_bridge() -> gb.Scenery:
    return gb.Scenery("RailBridge", RAIL_BRIDGE_GLB, RAIL_N_X, RAVINE_Z, 0.0, 1.0, RAIL_Y, 90.0)


def bridge_piers_scenery() -> gb.Scenery:
    return gb.Scenery("BridgePiers", PIERS_GLB, RAIL_N_X, RAVINE_Z, 0.0, 1.0, RAIL_Y, 90.0)


def blue_airfield() -> gb.Scenery:
    return gb.Scenery("Airfield", BLUE_AIRFIELD_GLB, AIRFIELD[0], AIRFIELD[1], 90.0, 1.0, None, 90.0)


def red_depot() -> gb.Scenery:
    return gb.Scenery("RedDepot", RED_DEPOT_GLB, DEPOT_NORTH[0] + 70.0, DEPOT_NORTH[1], 0.0, 1.0, None, 90.0)


def player(x: float, z: float, yaw: float) -> Marker:
    return ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, x, z, yaw, {"spread_radius": "0.0"})


def ground(name: str, marker_id: str, x: float, z: float, spread: float, team: int = 1, yaw: float = 180.0) -> Marker:
    return (name, "spawn", marker_id, team, x, z, yaw, {"spread_radius": f"{spread:.1f}"})


def air(name: str, marker_id: str, x: float, z: float, yaw: float, team: int = 1) -> Marker:
    return (name, "spawn", marker_id, team, x, z, yaw, {"spread_radius": "80.0"})


def area(name: str, marker_id: str, x: float, z: float, radius: float, team: int = 1) -> Marker:
    return (name, "area", marker_id, team, x, z, 0.0, {"radius": f"{radius:.1f}"})


def work_light(node: str, x: float, z: float) -> Light:
    return Light(node, x, z, "Color(1, 0.62, 0.3, 1)", 6.0, 140.0)


def map_specs() -> list[MapSpec]:
    sx, sz = STEEL
    span_markers: list[Marker] = [
        (f"BridgeSpan{k + 1}", "spawn", f"bridge_span_{k + 1}", 1, RAIL_N_X, RAVINE_Z + 50.0 * (k - 1), 0.0,
         {"spread_radius": "0.0", "_y": f"{RAIL_Y:.2f}"}) for k in range(3)
    ]
    recon = [("TargetFurnace", "target_furnace", sx - 40.0, sz - 60.0), ("TargetMill", "target_mill", -420.0, -470.0),
             ("TargetSidings", "target_sidings", -560.0, -300.0), ("TargetBridge", "target_bridge", RAIL_N_X, RAVINE_Z),
             ("TargetDepot", "target_depot", DEPOT_NORTH[0], DEPOT_NORTH[1])]
    return [
        MapSpec("m06", "M06RailRoadMap", "day_overcast", [
            player(1850.0, 560.0, 270.0),
            ground("ConvoyRoadStart", "convoy_road_start", *CONVOY_ROAD[0], 0.0, 1, 270.0),
            ground("ConvoyRailStart", "convoy_rail_start", *CONVOY_RAIL[0], 0.0, 1, 270.0),
            ("AreaExitWest", "area", "area_exit_west", 1, -1950.0, 540.0, 0.0, {"shape": "1", "size": "Vector2(160, 900)"}),
            area("AreaConvoy", "area_convoy", 0.0, 450.0, 900.0),
            ground("AaCentre", "aa_centre", 250.0, 420.0, 50.0),
            ground("AaWest", "aa_west", -1150.0, 430.0, 50.0),
            air("SpawnRedFighters", "spawn_red_fighters", -1700.0, -1600.0, 135.0),
        ], [("LaneConvoyRoad", "lane_convoy_road_curve", "lane_convoy_road", 1, CONVOY_ROAD),
            ("LaneConvoyRail", "lane_convoy_rail_curve", "lane_convoy_rail", 1, CONVOY_RAIL)],
            [steel_works(), rail_bridge(), blue_airfield(), red_depot()]),
        MapSpec("m07", "M07FactoryLightsMap", "night", [
            player(0.0, 1700.0, 0.0),
            *[area(node, mid, x, z, 250.0) for node, mid, x, z in recon],
            ground("AaWorks", "aa_works", sx + 40.0, sz + 300.0, 60.0),
            ground("AaYard", "aa_yard", -300.0, -760.0, 60.0),
            ground("AaBridge", "aa_bridge", RAIL_N_X + 260.0, RAVINE_Z + 160.0, 40.0),
            air("SpawnWatcher", "spawn_watcher", -500.0, -900.0, 180.0),
        ], [], [steel_works(), rail_bridge(), blue_airfield(), red_depot()],
            [work_light(f"Light{node[6:]}", x, z) for node, _mid, x, z in recon]
            + [Light("LightAirfield", AIRFIELD[0], AIRFIELD[1] - 150.0, "Color(0.7, 0.8, 1, 1)", 3.0, 120.0)]),
        MapSpec("m08", "M08SteelWorksMap", "day_overcast", [
            player(-300.0, 1700.0, 0.0),
            ground("Halls", "halls", sx, sz, 230.0),
            ground("CoolingTower", "cooling_tower", sx + 330.0, sz - 120.0, 0.0),
            ground("AaRingNorth", "aa_ring_north", sx, sz - 760.0 + 120.0, 50.0),
            ground("AaRingSouth", "aa_ring_south", sx + 120.0, sz + 760.0, 50.0),
            ground("AaRingEast", "aa_ring_east", sx + 760.0, sz + 80.0, 50.0),
            ground("SamSite", "sam_site", -300.0, -1560.0, 0.0),
            ground("RadarNorth", "radar_north", -620.0, -1640.0, 0.0),
            area("AreaWorks", "area_works", sx, sz, 450.0),
        ], [], [steel_works(), rail_bridge(), blue_airfield(), red_depot()]),
        MapSpec("m09", "M09AirfieldMap", "day_clear", [
            player(AIRFIELD[0] - 70.0, AIRFIELD[1] - 300.0, 0.0),
            ground("AirfieldAsset", "airfield_asset", AIRFIELD[0], AIRFIELD[1], 0.0, 0, 90.0),
            area("AreaAirfield", "area_airfield", AIRFIELD[0] - 40.0, AIRFIELD[1], 380.0, 0),
            air("SpawnWaveNorth", "spawn_wave_north", 200.0, -1900.0, 170.0),
            air("SpawnWaveEast", "spawn_wave_east", 1950.0, 300.0, 235.0),
            air("SpawnWaveWest", "spawn_wave_west", -1950.0, 1100.0, 95.0),
            air("SpawnEscortNorth", "spawn_escort_north", 420.0, -1950.0, 170.0),
            air("SpawnEscortEast", "spawn_escort_east", 1950.0, 520.0, 235.0),
            air("SpawnEscortWest", "spawn_escort_west", -1950.0, 1320.0, 95.0),
        ], [], [steel_works(), rail_bridge(), red_depot()]),
        MapSpec("m10", "M10IronBridgeMap", "dusk", [
            player(RAIL_N_X, 1700.0, 0.0),
            *span_markers,
            ground("AaApproach", "aa_approach", RAIL_N_X + 80.0, RAVINE_Z + 560.0, 50.0),
            ground("AaWestBank", "aa_west_bank", RAIL_N_X - 620.0, RAVINE_Z - 160.0, 50.0),
            ground("AaEastBank", "aa_east_bank", RAIL_N_X + 640.0, RAVINE_Z + 150.0, 50.0),
            ground("AaDepot", "aa_depot", DEPOT_NORTH[0] - 80.0, DEPOT_NORTH[1] - 30.0, 50.0),
            air("SpawnRedWave1", "spawn_red_wave_1", -1800.0, -1700.0, 135.0),
            air("SpawnRedWave2", "spawn_red_wave_2", 1800.0, -1700.0, 225.0),
            area("AreaBridge", "area_bridge", RAIL_N_X, RAVINE_Z, 400.0),
        ], [], [steel_works(), bridge_piers_scenery(), blue_airfield(), red_depot()]),
    ]


# --- Props -----------------------------------------------------------------------------------------


def iron_biome() -> bk.Biome:
    base = next(b for b in bk.BIOMES if b.key == "iron_valley")
    return bk.Biome(base.key, base.title, height, base.material, base.sky, base.sun, base.sun_color, base.sun_energy,
                    base.props, base.landmarks)


def place_along(lay: bk.Layout, key: str, line: list[tuple[float, float]], step: float, lift: float,
                skip: list[tuple[float, float, float]] | None = None) -> None:
    """Instances every `step` metres along `line`, local Z along the line, on the corridor bed."""
    pts = gb.polyline_points(line, step)
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        x, z = (x0 + x1) / 2.0, (z0 + z1) / 2.0
        if any(math.hypot(x - sx, z - sz) < r for sx, sz, r in (skip or [])):
            continue
        if max(abs(x), abs(z)) > HALF_WORLD - 30.0:
            continue
        yaw = math.degrees(math.atan2(x1 - x0, z1 - z0))
        lay.add(key, x, z, yaw, 1.0, 0.0, max(height(x, z), corridor(x, z)) + lift)


def world_layout() -> dict[str, list[bk.Instance]]:
    lay = bk.Layout(iron_biome(), random.Random(SEED))
    sx, sz = STEEL
    bridge_gap = [(RAIL_N_X, RAVINE_Z, 90.0)]
    for line in RAILS:
        place_along(lay, "rail_track", line, 20.0, 0.0, bridge_gap)
    for line in RAILS + ROADS + [RUNWAY]:
        for x, z in gb.polyline_points(line, 40.0):
            lay.keepout.append((x, z, 22.0 if line is RUNWAY else 12.0))
    lay.keepout += [(sx, sz, 300.0), (AIRFIELD[0], AIRFIELD[1], 300.0), (RAIL_N_X, RAVINE_Z, 120.0),
                    (DEPOT_NORTH[0] + 70.0, DEPOT_NORTH[1], 150.0)]
    # Works furniture around the yard (outside the sky_art factory footprint and the hall ring).
    for k in range(7):
        a = math.tau * k / 7.0 + 0.3
        lay.add("chimney", sx + 330.0 * math.cos(a), sz + 330.0 * math.sin(a), 0.0, 1.0, 3.0)
    for k in range(5):
        lay.add("storage_tank", sx - 380.0, sz - 120.0 + 32.0 * k, 0.0, 1.0, 7.0)
    for k in range(4):
        lay.add("pipe_rack", sx - 330.0, sz + 60.0 + 30.0 * k, 90.0, 1.0, 10.0)
    for k in range(6):
        lay.add("work_shed", sx + 120.0 + 34.0 * (k % 3), sz + 330.0 + 40.0 * (k // 3), 0.0, 1.0, 10.0)
    lay.add("gantry_crane", -540.0, -360.0, 30.0, 1.0, 8.0)
    lay.add("gantry_crane", DEPOT_NORTH[0] - 40.0, DEPOT_NORTH[1] + 40.0, 90.0, 1.0, 8.0)
    lay.add("water_tower", 60.0, 40.0, 0.0, 1.0, 4.0)
    lay.add("water_tower", -1450.0, 300.0, 0.0, 1.0, 4.0)
    for k, z in enumerate((-1700.0, -1686.0, -1672.0, -1658.0, -1630.0, -1616.0)):  # wagons at the depot
        lay.add("hopper_wagon", RAIL_N_X, z, 0.0, 1.0, 0.0, corridor(RAIL_N_X, z) + 0.46)
    for vx, vz in VILLAGES:  # workers' quarters along the road
        for row in range(3):
            for col in range(3):
                x, z = vx - 40.0 + 40.0 * col, vz - 60.0 + 24.0 * row
                lay.add("row_houses", x, z, 0.0, 1.0, 12.0)
                lay.keepout.append((x, z, 16.0))
    for k in range(26):  # power line from the works to the east
        x, z = sx + 380.0 + 140.0 * k, sz - 160.0 + 30.0 * k
        if max(abs(x), abs(z)) < HALF_WORLD - 50.0 and lay.free(x, z, 6.0):
            lay.add("power_pylon", x, z, -78.0, 1.0, 3.0)
            lay.keepout.append((x, z, 6.0))
    flat = lambda x, z, hh, s: s < 0.08  # noqa: E731
    lay.scatter("slag_heap", 14, flat, 16.0, (sx - 650.0, sz - 600.0, sx + 650.0, sz + 500.0), spacing=60.0,
                scale=(0.8, 1.4))
    lay.scatter("coal_heap", 10, flat, 6.0, (DEPOT_NORTH[0] - 200.0, DEPOT_NORTH[1] - 150.0, DEPOT_NORTH[0] + 250.0,
                                             DEPOT_NORTH[1] + 150.0))
    lay.scatter("oil_drums", 14, flat, 2.0, (sx - 450.0, sz - 450.0, sx + 450.0, sz + 450.0))
    lay.scatter("pallets", 14, flat, 2.5, (sx - 450.0, sz - 450.0, sx + 450.0, sz + 450.0))
    lay.scatter("dead_tree", 90, lambda x, z, hh, s: s < 0.3, 2.0, (-1800.0, -1600.0, 1800.0, 1600.0), spacing=20.0)
    edge = HALF_WORLD - 40.0
    dry = lambda x, z, hh, s: s < 0.5 and ravine_depth(x, z) < 0.5  # noqa: E731
    woods = 0
    while woods < 34:  # birch woods on the valley sides and between the works
        cx, cz = lay.rng.uniform(-edge + 150.0, edge - 150.0), lay.rng.uniform(-edge + 150.0, edge - 150.0)
        if not lay.free(cx, cz, 150.0) or ravine_depth(cx, cz) > 0.0:
            continue
        lay.scatter("birch", 22, dry, 2.5, (cx - 150.0, cz - 150.0, cx + 150.0, cz + 150.0), spacing=10.0,
                    scale=(0.8, 1.35))
        woods += 1
    lay.scatter("birch", 260, dry, 2.5, (-edge, -edge, edge, edge), spacing=14.0, scale=(0.8, 1.3))
    return lay.placed


def marker_clearances(markers: list[Marker]) -> list[tuple[float, float, float]]:
    out = []
    for _name, kind, marker_id, _team, x, z, _yaw, extra in markers:
        if kind == "spawn" and not marker_id.startswith("spawn_"):
            out.append((x, z, float(extra.get("spread_radius", "0")) + 40.0))
    return out


def map_instances(spec: MapSpec, world: dict[str, list[bk.Instance]]) -> dict[str, list[bk.Instance]]:
    keep_out = marker_clearances(spec.markers)
    if any(s.path == BLUE_AIRFIELD_GLB for s in spec.scenery) is False:
        keep_out.append((AIRFIELD[0], AIRFIELD[1], 200.0))
    return {kind: [inst for inst in items if all(math.hypot(inst[0] - x, inst[2] - z) > r for x, z, r in keep_out)]
            for kind, items in world.items()}


# --- Scene writer ----------------------------------------------------------------------------------


def markers_block(ext_res, markers: list[Marker], lanes: list[Lane],  # type: ignore[no-untyped-def]
                  site: Site | None = None) -> tuple[str, str]:
    site = site or iron_site()
    kinds = {m[1] for m in markers} | ({"lane"} if lanes else set())
    scripts = {kind: ext_res("Script", path) for kind, path in tm.MARKER_SCRIPTS.items() if kind in kinds}
    nodes = ['[node name="Markers" type="Node3D" parent="."]\n']
    for name, kind, marker_id, team, x, z, yaw, extra in markers:
        props = dict(extra)
        y = float(props.pop("_y")) if "_y" in props else site.height(x, z)
        c = round(math.cos(math.radians(yaw)), 6) + 0.0
        s = round(math.sin(math.radians(yaw)), 6) + 0.0
        lines = [
            f'[node name="{name}" type="Node3D" parent="Markers"]',
            f"transform = Transform3D({c:g}, 0, {-s + 0.0:g}, 0, 1, 0, {s:g}, 0, {c:g}, {x:g}, {y:.2f}, {z:g})",
            f'script = ExtResource("{scripts[kind]}")',
            f'marker_id = &"{marker_id}"',
            f"team = {team}",
        ]
        lines += [f"{k} = {v}" for k, v in props.items()]
        nodes.append("\n".join(lines) + "\n")
    subs = []
    for node_name, curve_id, marker_id, team, points in lanes:
        dense = gb.polyline_points(points, 50.0)
        values = []
        for x, z in dense:
            values += ["0, 0, 0", "0, 0, 0", f"{x:.1f}, {site.bed(x, z):.2f}, {z:.1f}"]
        subs.append(
            f'[sub_resource type="Curve3D" id="{curve_id}"]\n'
            "_data = {\n"
            f'"points": PackedVector3Array({", ".join(values)}),\n'
            f'"tilts": PackedFloat32Array({", ".join("0" for _ in dense)})\n'
            "}\n"
            f"point_count = {len(dense)}\n\n"
        )
        nodes.append(
            f'[node name="{node_name}" type="Path3D" parent="Markers"]\n'
            f'curve = SubResource("{curve_id}")\n'
            f'script = ExtResource("{scripts["lane"]}")\n'
            f'marker_id = &"{marker_id}"\n'
            f"team = {team}\n"
        )
    return "".join(subs), "\n".join(nodes)


PROP_KEYS = [key for key, _builder, _shadow in next(b for b in bk.BIOMES if b.key == "iron_valley").props]
SHADOW_KEYS = {key for key, _builder, shadow in next(b for b in bk.BIOMES if b.key == "iron_valley").props if shadow}


def chunk_path(ci: int, cj: int) -> str:
    return f"{TERRAIN_DIR}/env_neu_iron_valley_terrain_{ci}{cj}.glb"


def iron_site() -> Site:
    return Site("iron_valley", "iron", KIT, chunk_path, [("Roads", ROADS_GLB)], GROUND_MATERIAL, LIGHTING, height,
                lambda x, z: max(height(x, z), corridor(x, z)), PROP_KEYS, SHADOW_KEYS)


def map_scene(spec: MapSpec, instances: dict[str, list[bk.Instance]], site: Site | None = None) -> str:
    site = site or iron_site()
    ext: list[str] = []
    ids: dict[str, str] = {}

    def ext_res(kind: str, path: str) -> str:
        if path not in ids:
            ids[path] = f"{len(ext) + 1}_r"
            ext.append(f'[ext_resource type="{kind}" path="{path}" id="{ids[path]}"]')
        return ids[path]

    scatter_script = ext_res("Script", "res://src/mission/prop_scatter.gd")
    terrain_script = ext_res("Script", "res://src/mission/river_light.gd")
    bounds = ext_res("Resource", f"res://{gb.BOUNDS_TRES}")
    ground_material = ext_res("Material", f"res://{site.ground_material}")
    terrain_nodes = []
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            rid = ext_res("PackedScene", f"res://{site.chunk_path(ci, cj)}")
            terrain_nodes.append(f'[node name="Terrain{ci}{cj}" parent="Terrain" instance=ExtResource("{rid}")]\n')
    for node_name, path in site.extra_terrain:
        rid = ext_res("PackedScene", f"res://{path}")
        terrain_nodes.append(f'[node name="{node_name}" parent="Terrain" instance=ExtResource("{rid}")]\n')
    prop_nodes = []
    for key in site.prop_keys:
        rid = ext_res("PackedScene", f"res://{site.kit}/props/env_neu_{site.prop_prefix}_{key}.glb")
        node = "".join(part.capitalize() for part in key.split("_"))
        prop_nodes.append(
            f'[node name="{node}" type="MultiMeshInstance3D" parent="Props"]\n'
            f'script = ExtResource("{scatter_script}")\n'
            f'prop_scene = ExtResource("{rid}")\n'
            f"instances = {bk.packed(instances.get(key, []))}\n" + ("" if key in site.shadow_keys else "cast_shadow = 0\n")
        )
    scenery_nodes = []
    for item in spec.scenery:
        rid = ext_res("PackedScene", f"res://{item.path}")
        y = site.height(item.x, item.z) if item.y is None else item.y
        scenery_nodes.append(
            f'[node name="{item.node}" parent="Scenery" instance=ExtResource("{rid}")]\n'
            f"transform = {gb._transform(item.x, y, item.z, item.yaw_deg, item.scale)}\n"
        )
    light_nodes = []
    for light in spec.lights:
        light_nodes.append(
            f'[node name="{light.node}" type="OmniLight3D" parent="Lights"]\n'
            f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {light.x:g}, "
            f"{site.height(light.x, light.z) + light.lift:.2f}, {light.z:g})\n"
            f"light_color = {light.color}\nlight_energy = {light.energy}\n"
            f"omni_range = {light.range_m}\nomni_attenuation = 1.4\n"
        )
    marker_sub, marker_nodes = markers_block(ext_res, spec.markers, spec.lanes, site)
    light = site.lighting[spec.lighting]
    header = f"[gd_scene load_steps={len(ext) + 5 + len(spec.lanes)} format=3]\n\n" + "\n".join(ext) + "\n\n"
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
        f'metadata/biome = "{site.biome}"\n'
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
        f'script = ExtResource("{terrain_script}")\n'
        "terrain_casts_shadows = false\n"
        f'ground_material = ExtResource("{ground_material}")\n\n'
        + "\n".join(terrain_nodes)
        + '\n[node name="Props" type="Node3D" parent="."]\n\n'
        + "\n".join(prop_nodes)
        + '\n[node name="Scenery" type="Node3D" parent="."]\n\n'
        + "\n".join(scenery_nodes)
        + ('\n[node name="Lights" type="Node3D" parent="."]\n\n' + "\n".join(light_nodes) if light_nodes else "")
        + "\n"
        + marker_nodes
    )
    return header + sub + body


# ---------------------------------------------------------------------------------------------------

UNIT_MODELS = {
    "wagon": supply_wagon,
    "cooling_tower": cooling_tower,
}


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            stem = Path(chunk_path(ci, cj)).stem
            out[chunk_path(ci, cj)] = build_glb(stem, [Part("Ground", terrain_chunk(ci, cj))])
    out[ROADS_GLB] = build_glb(Path(ROADS_GLB).stem, [Part("Roads", roads_mesh())])
    out[PIERS_GLB] = build_glb(Path(PIERS_GLB).stem, [Part("Mesh", bridge_piers())])
    for name, builder in UNIT_MODELS.items():
        base = f"assets/ground/red/{name}/gu_red_{name}"
        out[f"{base}.glb"] = build_glb(f"gu_red_{name}", [Part("Mesh", builder(False))])
        out[f"{base}_destroyed.glb"] = build_glb(f"gu_red_{name}_destroyed", [Part("Mesh", builder(True))])
    base = "assets/ground/red/bridge_span/gu_red_bridge_span"
    out[f"{base}.glb"] = build_glb("gu_red_bridge_span", [Part("Mesh", bridge_span())])
    out[f"{base}_destroyed.glb"] = build_glb("gu_red_bridge_span_destroyed", [Part("Mesh", bridge_span_destroyed())])
    world = world_layout()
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
