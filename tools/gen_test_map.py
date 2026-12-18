#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the M1 flight test map: terrain chunks, river water, prop meshes and the map scene.

Everything is deterministic (fixed seed), so `--check` can verify in CI that the committed files
match the generator. Layout (docs/assets/15-mission-maps.md §1):
  * playable area 4 x 4 km centred on the origin, plus a 1 km decorative ring fading into fog;
  * terrain in 3 x 3 chunks of 2 x 2 km (40 x 40 cells of 50 m, 3,200 triangles each);
  * gentle relief inside the playable area (<= ~18 m, below the LOW band at 30 m), higher hills in
    the decorative ring; a meandering river running north-south with a water strip;
  * props (poplars, rocks, farmhouses) and boundary pylons placed through `PropScatter` nodes
    (one MultiMesh, i.e. one draw call, per prop type).

Usage:
  gen_test_map.py            write all files
  gen_test_map.py --check    exit 1 if a committed file differs from the generator
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_placeholder_models import (  # noqa: E402  (path set up above)
    METAL_DARK,
    Mesh,
    Part,
    Vec3,
    box,
    build_glb,
    loft,
    palette_uv,
    ring,
    write_outputs,
)

SEED = 20261213
HALF_PLAY = 2000.0  # playable half-extent (m)
HALF_WORLD = 3000.0  # terrain half-extent incl. decorative ring (m)
CHUNKS = 3
CELLS = 40
CELL = 2 * HALF_WORLD / (CHUNKS * CELLS)  # 50 m
WATER_Y = -1.0
PYLON_SPACING = 250.0

GRASS, FIELD, EARTH, ROCK, WATER, OBJECTIVE = 8, 9, 10, 11, 12, 17

TERRAIN_DIR = "assets/env/test/terrain"
PROPS_DIR = "assets/env/test/props"
MAP_DIR = "content/missions/test_flight"


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def river_x(z: float) -> float:
    return 350.0 * math.sin(z / 800.0) + 150.0 * math.sin(z / 310.0 + 1.3)


def height(x: float, z: float) -> float:
    h = 8.0 * math.sin(x / 530.0 + 0.7) * math.cos(z / 610.0 - 0.3)
    h += 5.0 * math.sin(x / 230.0 + z / 310.0) + 3.0 * math.cos(x / 150.0 - z / 190.0)
    h += 6.0  # keep the land comfortably above the river
    outside = max(abs(x), abs(z)) - HALF_PLAY
    if outside > 0.0:
        h += 70.0 * smoothstep(0.0, HALF_WORLD - HALF_PLAY, outside) * (0.6 + 0.4 * math.sin(x / 400.0 + z / 500.0))
    d = abs(x - river_x(z))
    return -4.0 + (h + 4.0) * smoothstep(35.0, 110.0, d)


def cell_colour(i: int, j: int, cx: float, cz: float, normal_y: float, h: float) -> tuple[int, int]:
    """Palette colour and variant of a terrain face."""
    if h < WATER_Y + 1.5:
        return EARTH, 1
    if normal_y < 0.9:
        return ROCK, 0
    if abs(cx - river_x(cz)) < 140.0:
        return GRASS, 4  # lush, lighter bank
    patch = (math.floor(i / 4) * 73 + math.floor(j / 4) * 151 + SEED) % 5
    return (FIELD, 0) if patch == 0 else ((FIELD, 1) if patch == 1 else (GRASS, 0))


def terrain_chunk(ci: int, cj: int) -> Mesh:
    mesh = Mesh()
    x0 = -HALF_WORLD + ci * CELLS * CELL
    z0 = -HALF_WORLD + cj * CELLS * CELL
    for j in range(CELLS):
        for i in range(CELLS):
            xa, xb = x0 + i * CELL, x0 + (i + 1) * CELL
            za, zb = z0 + j * CELL, z0 + (j + 1) * CELL
            p00 = (xa, height(xa, za), za)
            p10 = (xb, height(xb, za), za)
            p01 = (xa, height(xa, zb), zb)
            p11 = (xb, height(xb, zb), zb)
            # Alternate the diagonal for a less regular low-poly look.
            tris = [(p00, p01, p11), (p00, p11, p10)] if (i + j) % 2 == 0 else [(p00, p01, p10), (p10, p01, p11)]
            for a, b, c in tris:
                before = len(mesh.positions)
                mesh.tri(a, b, c, 0, None, (0.0, 1.0, 0.0))
                n_y = mesh.normals[-1][1]
                cx, cz = (a[0] + b[0] + c[0]) / 3, (a[2] + b[2] + c[2]) / 3
                h = (a[1] + b[1] + c[1]) / 3
                colour, variant = cell_colour(ci * CELLS + i, cj * CELLS + j, cx, cz, n_y, h)
                uv = palette_uv(colour, variant)
                for k in range(before, len(mesh.positions)):
                    mesh.uvs[k] = uv
    return mesh


def water_strip() -> Mesh:
    mesh = Mesh()
    step = 50.0
    z = -HALF_WORLD
    while z < HALF_WORLD - 1e-6:
        za, zb = z, z + step
        a0, a1 = river_x(za) - 55.0, river_x(za) + 55.0
        b0, b1 = river_x(zb) - 55.0, river_x(zb) + 55.0
        mesh.quad((a0, WATER_Y, za), (b0, WATER_Y, zb), (b1, WATER_Y, zb), (a1, WATER_Y, za), WATER, None,
                  (0.0, 1.0, 0.0))
        z = zb
    return mesh


def poplar() -> Mesh:
    mesh = Mesh()
    # A tapered open trunk and three offset foliage lobes. The shared mesh
    # stays below 50 triangles even when every instance is in the frustum.
    def point(x, y, z, r, angle):
        return (x + r * math.cos(angle), y, z + r * math.sin(angle))

    for i in range(4):
        a, b = i * math.pi / 2, (i + 1) * math.pi / 2
        mesh.quad(point(0, -.45, 0, .48, a), point(.18, 5, 0, .21, a),
                  point(.18, 5, 0, .21, b), point(0, -.45, 0, .48, b),
                  29, None, (math.cos(a+.78), 0, math.sin(a+.78)))

    def crown(x, y, z, radius, height_m, angle, tall):
        top = (x + .21, y + height_m, z - .3)
        foot = (x - .1, y - .59 * height_m, z)
        for j in range(5):
            def rim(k, upper):
                t = angle + k * math.tau / 5
                r = radius * (1.0 + .11 * math.sin(3*t)) * (.76 if upper else 1)
                return point(x, y + (.59 * height_m if upper else 0) + .43 * math.sin(t*2), z, r, t)
            a, b = rim(j, False), rim(j+1, False)
            c, d = (rim(j, True), rim(j+1, True)) if tall else (a, b)
            mid = angle + (j + .5) * math.tau / 5
            out = (math.cos(mid), 0, math.sin(mid))
            mesh.tri(foot, b, a, 31, None, out)
            if tall:
                mesh.quad(a, b, d, c, 31, None, out)
            mesh.tri(c, d, top, 31, None, out)

    crown(0, 6.1, 0, 3.15, 7.3, .11, True)
    crown(-1.93, 5.2, .88, 2.45, 4.5, .61, False)
    crown(1.82, 5.55, -.62, 2.72, 4.95, 1.81, False)
    return mesh


def rock() -> Mesh:
    mesh = Mesh()
    top = (0.3, 3.2, -0.2)
    bottom = (0.0, -0.6, 0.0)
    rim = [(2.6, 0.6, 0.0), (0.9, 1.1, 2.2), (-1.9, 0.7, 1.6), (-2.3, 0.9, -1.2), (0.4, 0.5, -2.5)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        mesh.tri(top, a, b, ROCK, None, ((a[0] + b[0]) / 2, 1.0, (a[2] + b[2]) / 2))
        mesh.tri(bottom, b, a, ROCK, None, ((a[0] + b[0]) / 2, -1.0, (a[2] + b[2]) / 2))
    return mesh


def farmhouse() -> Mesh:
    mesh = Mesh()
    box(mesh, (-5.0, 0.0, -3.5), (5.0, 4.0, 3.5), 19)  # warm ivory walls
    # Gable roof: two slopes + two gable triangles.
    a, b = (-5.6, 4.0, -4.1), (5.6, 4.0, -4.1)
    c, d = (5.6, 4.0, 4.1), (-5.6, 4.0, 4.1)
    r0, r1 = (-5.6, 7.0, 0.0), (5.6, 7.0, 0.0)
    mesh.quad(a, r0, r1, b, 27, None, (0.0, 1.0, -1.0))
    mesh.quad(d, c, r1, r0, 27, None, (0.0, 1.0, 1.0))
    mesh.tri((-5.0, 4.0, -3.5), (-5.0, 4.0, 3.5), (-5.0, 7.0, 0.0), 19, None, (-1.0, 0.0, 0.0))
    mesh.tri((5.0, 4.0, -3.5), (5.0, 4.0, 3.5), (5.0, 7.0, 0.0), 19, None, (1.0, 0.0, 0.0))
    for side in (-1, 1):
        for x in (-3.6, -1.9, 1.9, 3.6):
            box(mesh, (x-.52, 1.5, side*3.5-.06), (x+.52, 2.8, side*3.5+.06), 21)
            for w,h in ((.065,1.32),(1.06,.07)):
                face = side * 3.58
                mesh.quad((x-w/2,2.15-h/2,face),(x+w/2,2.15-h/2,face),
                          (x+w/2,2.15+h/2,face),(x-w/2,2.15+h/2,face),28,None,(0,0,side))
        box(mesh, (-5.7,3.83,side*4.1-.08),(5.7,4.03,side*4.1+.08),29)
        box(mesh, (-1.12,2.73,side*3.8-.45),(1.12,2.87,side*3.8+.45),26)
        box(mesh, (-1.1,0,side*3.8-.45),(1.1,.22,side*3.8+.45),28)
        box(mesh, (-.7, 0, side*3.5-.09), (.7, 2.72, side*3.5+.09), 29)
    box(mesh, (2.6, 4.7, -.36), (3.4, 8.2, .45), 27)
    box(mesh, (2.45, 8.2, -.51), (3.55, 8.5, .6), 28)
    return mesh


def pylon() -> Mesh:
    mesh = Mesh()
    box(mesh, (-1.0, -2.0, -1.0), (1.0, 22.0, 1.0), METAL_DARK)
    box(mesh, (-1.3, 22.0, -1.3), (1.3, 26.0, 1.3), OBJECTIVE)
    return mesh


def scatter(rng: random.Random) -> dict[str, list[tuple[float, float, float, float, float]]]:
    """Instances as (x, y, z, yaw_deg, scale), avoiding the river."""

    def ok(x: float, z: float, clearance: float) -> bool:
        return abs(x - river_x(z)) > clearance and max(abs(x), abs(z)) < HALF_WORLD - 50.0

    out: dict[str, list[tuple[float, float, float, float, float]]] = {"trees": [], "rocks": [], "houses": []}
    for _ in range(34):  # tree clusters
        cx, cz = rng.uniform(-2800, 2800), rng.uniform(-2800, 2800)
        for _ in range(rng.randint(15, 40)):
            x, z = cx + rng.gauss(0, 90), cz + rng.gauss(0, 90)
            if ok(x, z, 90.0):
                out["trees"].append((x, height(x, z), z, rng.uniform(0, 360), rng.uniform(0.8, 1.3)))
    for _ in range(12):  # poplar rows along field edges
        x0, z0 = rng.uniform(-1900, 1900), rng.uniform(-1900, 1900)
        horizontal = rng.random() < 0.5
        for k in range(14):
            x, z = (x0 + k * 18, z0) if horizontal else (x0, z0 + k * 18)
            if ok(x, z, 90.0):
                out["trees"].append((x, height(x, z), z, rng.uniform(0, 360), rng.uniform(0.9, 1.1)))
    while len(out["rocks"]) < 160:
        x, z = rng.uniform(-2950, 2950), rng.uniform(-2950, 2950)
        if ok(x, z, 70.0):
            out["rocks"].append((x, height(x, z), z, rng.uniform(0, 360), rng.uniform(0.6, 2.2)))
    while len(out["houses"]) < 32:
        z = rng.uniform(-1900, 1900)
        side = rng.choice((-1.0, 1.0))
        x = river_x(z) + side * rng.uniform(160, 600)
        if ok(x, z, 150.0) and abs(x) < 1950:
            out["houses"].append((x, height(x, z), z, rng.choice((0.0, 90.0, 180.0, 270.0)) + rng.uniform(-8, 8),
                                  1.0))
    # Preserve the mission seed sequence above. Add groves on the two banks
    # and a few small orchard rows beside the existing farmhouses.
    for side in (-1, 1):
        for run in range(32):
            start = -2800 + run * 175 + rng.uniform(-18, 18)
            if rng.random() < 0.21:
                continue
            for index in range(12):
                z = start + 8.5 * index + rng.uniform(-2, 2)
                x = river_x(z) + side * rng.uniform(86, 116)
                if ok(x, z, 82.0):
                    out["trees"].append((x, height(x, z), z, rng.uniform(0, 360), rng.uniform(0.7, 1.26)))
    for hx, _, hz, yaw, _ in out["houses"]:
        angle = math.radians(yaw)
        for j in range(6):
            dx = 7.5 * j - 18.75
            x = hx + dx * math.cos(angle) + 17 * math.sin(angle)
            z = hz - dx * math.sin(angle) + 17 * math.cos(angle)
            if ok(x, z, 115.0):
                out["trees"].append((x, height(x, z), z, rng.uniform(0, 360), rng.uniform(0.55, 0.91)))
    pylons: list[tuple[float, float, float, float, float]] = []
    steps = int(2 * HALF_PLAY / PYLON_SPACING)
    for k in range(steps):
        t = -HALF_PLAY + k * PYLON_SPACING
        for x, z in ((t, -HALF_PLAY), (HALF_PLAY, t), (-t, HALF_PLAY), (-HALF_PLAY, -t)):
            pylons.append((x, height(x, z), z, 0.0, 1.0))
    out["pylons"] = pylons
    return out


def packed(values: list[tuple[float, float, float, float, float]]) -> str:
    flat = ", ".join(f"{v:.2f}" for inst in values for v in inst)
    return f"PackedFloat32Array({flat})"


# Map markers (M3-02): (node name, script, marker_id, team 0 Blue/1 Red/2 neutral, x, z, yaw degrees,
# extra properties). Yaw follows Godot's rotation.y; heading 180 (facing +Z) is yaw 180.
MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 0.0, 1200.0, 0.0, {"spread_radius": "0.0"}),
    ("SpawnRedNorth", "spawn", "spawn_red_north", 1, 0.0, -1200.0, 180.0, {}),
    ("SpawnRedEast", "spawn", "spawn_red_east", 1, 1200.0, 0.0, 90.0, {}),
    ("AaSiteNorth", "spawn", "aa_site_north", 1, 300.0, -700.0, 180.0, {"spread_radius": "60.0"}),
    ("AreaWaypoint", "area", "area_waypoint", 0, -800.0, 400.0, 0.0, {"radius": "200.0"}),
    ("AreaRedBase", "area", "area_red_base", 1, 0.0, -1500.0, 0.0, {"shape": "1", "size": "Vector2(600, 300)"}),
    ("CaptureBridge", "capture", "capture_bridge", 2, 0.0, 0.0, 0.0, {"radius": "90.0"}),
]
MARKER_SCRIPTS = {
    "spawn": "res://src/mission/markers/spawn_marker_3d.gd",
    "area": "res://src/mission/markers/area_marker_3d.gd",
    "capture": "res://src/mission/markers/capture_point_3d.gd",
    "lane": "res://src/mission/markers/lane_path_3d.gd",
}
# M00 "First Flight" (M3-08) reuses this terrain with its own markers (docs/assets/15-mission-maps.md
# §3; its own 3x3 km map with the dam landmark comes with the Act I map art).
M00_DIR = "content/missions/m00"
M00_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 0.0, 1200.0, 0.0, {"spread_radius": "0.0"}),
    ("SpawnTargetDrone", "spawn", "spawn_target_drone", 2, -250.0, 500.0, 90.0, {"spread_radius": "0.0"}),
    ("AaSiteEast", "spawn", "aa_site_east", 1, 450.0, -250.0, 180.0, {"spread_radius": "0.0"}),
    ("AreaLowPass", "area", "area_low_pass", 0, -700.0, -300.0, 0.0, {"radius": "200.0"}),
]
# M01 "Eyes on the River" (M3-09): four fords along the river, one AA gun next to fords 2-4, Watcher
# drone over the valley. Ford markers sit on the river line (river_x) so the photos follow the water.
M01_DIR = "content/missions/m01"
M01_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 100.0, 1500.0, 0.0, {"spread_radius": "0.0"}),
    ("Ford1", "area", "ford_1", 1, 208.0, 700.0, 0.0, {"radius": "250.0"}),
    ("Ford2", "area", "ford_2", 1, 237.0, 250.0, 0.0, {"radius": "250.0"}),
    ("Ford3", "area", "ford_3", 1, 5.0, -200.0, 0.0, {"radius": "250.0"}),
    ("Ford4", "area", "ford_4", 1, -361.0, -650.0, 0.0, {"radius": "250.0"}),
    ("AaFord2", "spawn", "aa_ford_2", 1, 330.0, 250.0, 180.0, {"spread_radius": "0.0"}),
    ("AaFord3", "spawn", "aa_ford_3", 1, 100.0, -200.0, 180.0, {"spread_radius": "0.0"}),
    ("AaFord4", "spawn", "aa_ford_4", 1, -270.0, -650.0, 180.0, {"spread_radius": "0.0"}),
    ("SpawnWatcher", "spawn", "spawn_watcher", 1, 0.0, 0.0, 180.0, {"spread_radius": "0.0"}),
]
# M02 "Morning Raid" (M3-10): player over the Blue town, Red bombers and escorts from the north edge.
M02_DIR = "content/missions/m02"
M02_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 0.0, 900.0, 0.0, {"spread_radius": "0.0"}),
    ("SpawnRedBombers", "spawn", "spawn_red_bombers", 1, -100.0, -1800.0, 180.0, {"spread_radius": "120.0"}),
    ("SpawnRedEscorts", "spawn", "spawn_red_escorts", 1, 200.0, -1850.0, 180.0, {"spread_radius": "80.0"}),
    ("AreaTown", "area", "area_town", 0, -150.0, 650.0, 0.0, {"radius": "300.0"}),
]
# M03 "Hold the Ford" (M4-09): one ground battle lane from the Blue staging area (south-east) across
# the river ford to the Red rear (west bank, north); the ford capture point starts Red-owned and is
# guarded by two AA guns on the west bank.
M03_DIR = "content/missions/m03"
M03_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 300.0, 1500.0, 0.0, {"spread_radius": "0.0"}),
    ("CaptureFord", "capture", "capture_ford", 1, 144.0, 0.0, 0.0, {"radius": "90.0"}),
    ("AaFord", "spawn", "aa_ford", 1, -250.0, -450.0, 180.0, {"spread_radius": "70.0"}),
    ("SpawnRedFighters", "spawn", "spawn_red_fighters", 1, -600.0, -1800.0, 180.0, {"spread_radius": "80.0"}),
    ("AreaFord", "area", "area_ford", 0, 144.0, 0.0, 0.0, {"radius": "500.0"}),
]
# M04 "Fuel Depot" (M5-07): Red fuel depot (5 tanks) in the north-west valley on the west bank, a ring
# of three AA guns 600 m out (beyond flak reach of the tanks, covering the approaches) and a flak line
# of two guns on the east bank covering the river route. A bomber crossing HIGH (out of flak reach)
# and descending for the run is the intended approach.
M04_DIR = "content/missions/m04"
M04_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 0.0, 1500.0, 0.0, {"spread_radius": "0.0"}),
    ("DepotTanks", "spawn", "depot_tanks", 1, -850.0, -950.0, 180.0, {"spread_radius": "55.0"}),
    ("AaRing", "spawn", "aa_ring", 1, -850.0, -950.0, 180.0, {"spread_radius": "600.0"}),
    ("FlakLine", "spawn", "flak_line", 1, 150.0, -350.0, 180.0, {"spread_radius": "140.0"}),
    ("AreaDepot", "area", "area_depot", 1, -850.0, -950.0, 0.0, {"radius": "450.0"}),
]
# M05 "Bridgehead" (M5-08, Act I finale): three Blue bombers fly from the southern airfield to the
# Red bridgehead in the north; two flak guns on the west bank of the river crossing sit about 370 m
# off their track; Red fighter waves come from the north-east and the west.
M05_DIR = "content/missions/m05"
M05_MARKERS: list[tuple[str, str, str, int, float, float, float, dict[str, str]]] = [
    ("SpawnBluePlayer", "spawn", "spawn_blue_player", 0, 100.0, 1650.0, 0.0, {"spread_radius": "0.0"}),
    ("SpawnBlueBombers", "spawn", "spawn_blue_bombers", 0, 300.0, 1800.0, 0.0, {"spread_radius": "60.0"}),
    ("AreaBridgehead", "area", "area_bridgehead", 0, -300.0, -1500.0, 0.0, {"radius": "350.0"}),
    ("AaCrossing", "spawn", "aa_crossing", 1, -450.0, -350.0, 180.0, {"spread_radius": "60.0"}),
    ("SpawnRedWave1", "spawn", "spawn_red_wave_1", 1, 1600.0, -1400.0, 225.0, {"spread_radius": "80.0"}),
    ("SpawnRedWave2", "spawn", "spawn_red_wave_2", 1, -1700.0, -200.0, 90.0, {"spread_radius": "80.0"}),
]
# Blue start first (GroundBattle lanes run from Blue to Red).
LANE_FORD = [(650.0, 1000.0), (420.0, 300.0), (144.0, 0.0), (-160.0, -120.0), (-480.0, -500.0)]
M03_LANES = [("LaneFord", "lane_ford_curve", "lane_ford", 2, LANE_FORD)]
# Red convoy road along the east bank (x, z) points.
LANE_ROAD = [(900.0, -1600.0), (700.0, -800.0), (650.0, 0.0), (800.0, 900.0)]


def _yaw_transform(x: float, y: float, z: float, yaw_deg: float) -> str:
    c = round(math.cos(math.radians(yaw_deg)), 6) + 0.0
    sn = round(math.sin(math.radians(yaw_deg)), 6) + 0.0
    return f"Transform3D({c:g}, 0, {-sn + 0.0:g}, 0, 1, 0, {sn:g}, 0, {c:g}, {x:g}, {y:.2f}, {z:g})"


def markers_block(ext_res, markers=None, lane: bool = True, lanes=None) -> tuple[str, str]:  # type: ignore[no-untyped-def]
    """Returns (sub_resources, nodes) of the Markers branch (default: the test map's markers).

    `lanes`: (node name, curve id, marker_id, team, points) of LanePath3D markers; default (with
    `lane`) the test map's Red road."""
    markers = MARKERS if markers is None else markers
    if lanes is None:
        lanes = [("LaneRedRoad", "lane_road", "lane_red_road", 1, LANE_ROAD)] if lane else []
    kinds = {m[1] for m in markers} | ({"lane"} if lanes else set())
    scripts = {kind: ext_res("Script", path) for kind, path in MARKER_SCRIPTS.items() if kind in kinds}
    nodes = ['[node name="Markers" type="Node3D" parent="."]\n']
    for name, kind, marker_id, team, x, z, yaw, extra in markers:
        lines = [
            f'[node name="{name}" type="Node3D" parent="Markers"]',
            f"transform = {_yaw_transform(x, height(x, z), z, yaw)}",
            f'script = ExtResource("{scripts[kind]}")',
            f'marker_id = &"{marker_id}"',
            f"team = {team}",
        ]
        lines += [f"{k} = {v}" for k, v in extra.items()]
        nodes.append("\n".join(lines) + "\n")
    subs = []
    for node_name, curve_id, marker_id, team, lane_points in lanes:
        points = []
        for x, z in lane_points:
            points += ["0, 0, 0", "0, 0, 0", f"{x:g}, {height(x, z):.2f}, {z:g}"]
        subs.append(
            f'[sub_resource type="Curve3D" id="{curve_id}"]\n'
            "_data = {\n"
            f'"points": PackedVector3Array({", ".join(points)}),\n'
            f'"tilts": PackedFloat32Array({", ".join("0" for _ in lane_points)})\n'
            "}\n"
            f"point_count = {len(lane_points)}\n\n"
        )
        nodes.append(
            f'[node name="{node_name}" type="Path3D" parent="Markers"]\n'
            f'curve = SubResource("{curve_id}")\n'
            f'script = ExtResource("{scripts["lane"]}")\n'
            f'marker_id = &"{marker_id}"\n'
            f"team = {team}\n"
        )
    return "".join(subs), "\n".join(nodes)


def map_scene(instances: dict[str, list[tuple[float, float, float, float, float]]], markers=None,  # type: ignore[no-untyped-def]
              lane: bool = True, root: str = "TestFlightMap", lanes=None) -> str:
    ext: list[str] = []
    nodes: list[str] = []

    def ext_res(kind: str, path: str) -> str:
        rid = f"{len(ext) + 1}_r"
        ext.append(f'[ext_resource type="{kind}" path="{path}" id="{rid}"]')
        return rid

    scatter_script = ext_res("Script", "res://src/mission/prop_scatter.gd")
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            rid = ext_res("PackedScene", f"res://{TERRAIN_DIR}/env_neu_testmap_terrain_{ci}{cj}.glb")
            nodes.append(f'[node name="Terrain{ci}{cj}" parent="Terrain" instance=ExtResource("{rid}")]\n')
    water = ext_res("PackedScene", f"res://{TERRAIN_DIR}/env_neu_testmap_water.glb")
    nodes.append(f'[node name="Water" parent="Terrain" instance=ExtResource("{water}")]\n')
    for key, model in (("trees", "env_neu_tree_poplar"), ("rocks", "env_neu_rock_a"), ("houses", "env_neu_farmhouse_a"),
                       ("pylons", "env_neu_bounds_pylon")):
        rid = ext_res("PackedScene", f"res://{PROPS_DIR}/{model}.glb")
        name = key.capitalize()
        nodes.append(
            f'[node name="{name}" type="MultiMeshInstance3D" parent="Props"]\n'
            f'script = ExtResource("{scatter_script}")\n'
            f'prop_scene = ExtResource("{rid}")\n'
            f"instances = {packed(instances[key])}\n"
        )
    bounds = ext_res("Resource", f"res://{MAP_DIR}/bounds.tres")
    marker_sub, marker_nodes = markers_block(ext_res, markers, lane, lanes)
    lighting = ext_res("Script", "res://src/mission/river_light.gd")
    header = f"[gd_scene load_steps={len(ext) + 5} format=3]\n\n" + "\n".join(ext) + "\n\n"
    sub = (
        '[sub_resource type="ProceduralSkyMaterial" id="sky_mat"]\n'
        'sky_top_color = Color(0.225, 0.43, 0.731, 1)\n'
        'sky_horizon_color = Color(0.84, 0.825, 0.775, 1)\n'
        'ground_horizon_color = Color(0.84, 0.825, 0.775, 1)\n'
        'ground_bottom_color = Color(0.42, 0.47, 0.38, 1)\n'
        "sun_angle_max = 7.0\n\n"
        '[sub_resource type="Sky" id="sky"]\nsky_material = SubResource("sky_mat")\n\n'
        '[sub_resource type="Environment" id="env"]\n'
        "background_mode = 2\n"
        'sky = SubResource("sky")\n'
        "ambient_light_source = 2\n"
        'ambient_light_color = Color(0.57, 0.66, 0.81, 1)\n'
        "ambient_light_energy = 0.63\n"
        "tonemap_mode = 3\ntonemap_exposure = 1.08\ntonemap_white = 4.0\n"
        "fog_enabled = true\n"
        "fog_mode = 1\n"
        'fog_light_color = Color(0.84, 0.825, 0.775, 1)\n'
        "fog_density = 0.58\n"
        "fog_depth_begin = 640.0\n"
        "fog_depth_end = 4200.0\n"
        "fog_sky_affect = 0.0\n\n"
        + marker_sub
    )
    body = (
        f'[node name="{root}" type="Node3D"]\n'
        f'metadata/bounds = ExtResource("{bounds}")\n\n'
        '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]\n'
        'environment = SubResource("env")\n\n'
        '[node name="Sun" type="DirectionalLight3D" parent="."]\n'
        "transform = Transform3D(0.866025, -0.383022, 0.321394, 0, 0.642788, 0.766044, -0.5, -0.663414, "
        "0.556670, 0, 400, 0)\n"
        "light_color = Color(1, 0.904, 0.755, 1)\nlight_energy = 1.42\nshadow_bias = 0.047\nshadow_normal_bias = 1.25\n"
        "shadow_enabled = true\n"
        "directional_shadow_max_distance = 600.0\n\n"
        '[node name="Terrain" type="Node3D" parent="."]\n'
        f'script = ExtResource("{lighting}")\n\n'
        + "\n".join(nodes[: CHUNKS * CHUNKS + 1])
        + '\n[node name="Props" type="Node3D" parent="."]\n\n'
        + "\n".join(nodes[CHUNKS * CHUNKS + 1:])
        + "\n"
        + marker_nodes
    )
    return header + sub + body


BOUNDS_TRES = """[gd_resource type="Resource" script_class="MissionBoundsDef" format=3]

[ext_resource type="Script" path="res://src/data/mission_bounds_def.gd" id="1_bounds"]

[resource]
script = ExtResource("1_bounds")
center = Vector2(0, 0)
size = Vector2(4000, 4000)
soft_margin = 150.0
"""


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            name = f"env_neu_testmap_terrain_{ci}{cj}"
            out[f"{TERRAIN_DIR}/{name}.glb"] = build_glb(name, [Part("Ground", terrain_chunk(ci, cj))])
    out[f"{TERRAIN_DIR}/env_neu_testmap_water.glb"] = build_glb("env_neu_testmap_water", [Part("Water", water_strip())])
    for name, builder in (("env_neu_tree_poplar", poplar), ("env_neu_rock_a", rock), ("env_neu_farmhouse_a", farmhouse),
                          ("env_neu_bounds_pylon", pylon)):
        out[f"{PROPS_DIR}/{name}.glb"] = build_glb(name, [Part("Mesh", builder())])
    out[f"{MAP_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED))).encode("utf-8")
    out[f"{M01_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M01_MARKERS, False, "M01RiverMap").encode("utf-8")
    out[f"{M02_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M02_MARKERS, False, "M02RaidMap").encode("utf-8")
    out[f"{M03_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M03_MARKERS, False, "M03FordMap",
                                           M03_LANES).encode("utf-8")
    out[f"{M04_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M04_MARKERS, False, "M04DepotMap").encode("utf-8")
    out[f"{M05_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M05_MARKERS, False,
                                           "M05BridgeheadMap").encode("utf-8")
    out[f"{M00_DIR}/map.tscn"] = map_scene(scatter(random.Random(SEED)), M00_MARKERS, False, "M00FirstFlightMap").encode("utf-8")
    out[f"{MAP_DIR}/bounds.tres"] = BOUNDS_TRES.encode("utf-8")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
