#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the Red Citadel terrain and the Act IV mission maps M16-M20 (M7-05).

One 6 x 6 km terrain (4 x 4 km playable, the same bounds as Acts I-III) built from the Red Citadel
kit (tools/gen_biome_kits.py, M7-01): a valley that runs from the last Blue airfield in the south
to the citadel hill in the north, between a western and an eastern ridge. Each ridge is cut by a
pass (the convoy road comes in through the eastern pass, a side road through the western one); a
massif closes the valley behind the citadel and snow-capped mountains ring the play area.

The play area stays low (valley floor 4-12 m, ridges up to ~75 m, citadel plateau 26 m) because the
altitude bands are absolute heights (LOW 30 m, MID 120 m, HIGH 300 m, content/flight/altitude_bands.tres);
the high mountains stand outside the 2 km play edge.

Outputs:
  * terrain: 3 x 3 chunks drawn with the biome ground material and the road ribbon
    (`assets/env/red_citadel/terrain/`);
  * ground unit models: the three Red HQ parts of the finale (command block, comms mast, power
    hall, `assets/ground/red/hq/`) and the tunnel gate (`assets/ground/red/tunnel_gate/`), each with a
    destroyed variant (art bible §6: placeholder style, palette material);
  * five map scenes `content/missions/m16..m20/map.tscn` with props, landmarks (the user's citadel
    model from tools/sky_art.py, never rewritten here; the M7-01 radar station; the Blue airfield),
    lighting and markers (docs/assets/15-mission-maps.md §3).

The scene writer, markers and lanes are shared with the Act II tool (gen_iron_valley_maps.Site).

Usage:
  gen_red_citadel_maps.py            write all files
  gen_red_citadel_maps.py --check    exit 1 if a committed file differs from the generator
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_biome_kits as bk  # noqa: E402  (path set up above)
import gen_border_kit as gb  # noqa: E402
import gen_iron_valley_maps as iv  # noqa: E402
import gen_test_map as tm  # noqa: E402
from gen_border_kit import CHAR, EARTH, SHADE, SHADE2, SLATE, STONE, TINT, TYRE, shaded_box  # noqa: E402
from gen_placeholder_models import (  # noqa: E402
    METAL_DARK,
    METAL_LIGHT,
    RED_DARK,
    RED_PRIMARY,
    Mesh,
    Part,
    build_glb,
    palette_uv,
    write_outputs,
)

SEED = 20261240
HALF_WORLD = tm.HALF_WORLD  # 3 km: terrain incl. decorative ring
HALF_PLAY = tm.HALF_PLAY  # 2 km: playable
CHUNKS = 3
CELL = 50.0
KIT = "assets/env/red_citadel"
TERRAIN_DIR = f"{KIT}/terrain"
GROUND_MATERIAL = f"{TERRAIN_DIR}/env_neu_red_citadel_ground.tres"
ROADS_GLB = f"{TERRAIN_DIR}/env_neu_red_citadel_roads.glb"
CITADEL_GLB = "assets/env/citadel/landmarks/env_neu_citadel.glb"  # sky_art (user's art pass): read only
RADAR_STATION_GLB = f"{KIT}/landmarks/env_neu_radar_station.glb"  # M7-01 kit
BLUE_AIRFIELD_GLB = iv.BLUE_AIRFIELD_GLB
ROAD_WIDTH = 7.0

# Layout (metres, X east, Z south; Blue holds the south, the citadel stands in the north).
VALLEY_FLOOR = 6.0
CITADEL = (0.0, -1450.0)  # citadel plateau centre
CITADEL_TOP = 26.0  # plateau height: a bomber at LOW (30 m) still clears it
CITADEL_FLAT = 260.0  # flat plateau radius
GATE = (40.0, -1180.0)  # citadel gate at the foot of the plateau (convoy destination)
AIRFIELD = (250.0, 1450.0)  # last Blue airfield (runway east-west)
RIDGE_X = 1250.0  # western ridge at -RIDGE_X, eastern at +RIDGE_X
RIDGE_TOP = 70.0
PASS_EAST_Z = -350.0
PASS_WEST_Z = -150.0
MASSIF_Z = -1900.0  # massif rises north of this

ROAD_PASS = [(2950.0, -300.0), (1950.0, -360.0), (RIDGE_X + 150.0, PASS_EAST_Z), (RIDGE_X - 200.0, PASS_EAST_Z - 20.0),
             (700.0, -700.0), (300.0, -1050.0), GATE]
ROAD_VALLEY = [(AIRFIELD[0] - 60.0, AIRFIELD[1] - 160.0), (120.0, 650.0), (-150.0, -100.0), (-120.0, -800.0), GATE]
ROAD_WEST = [(-2950.0, -120.0), (-RIDGE_X - 150.0, PASS_WEST_Z), (-RIDGE_X + 200.0, PASS_WEST_Z + 10.0),
             (-150.0, -100.0)]
ROADS = [ROAD_PASS, ROAD_VALLEY, ROAD_WEST]

RADAR_WEST = (-RIDGE_X, -950.0)
RADAR_EAST = (RIDGE_X, -1050.0)
RADAR_NORTH = (-650.0, -1750.0)
RADAR_CITADEL = (650.0, -1600.0)
CAMP = (-700.0, -550.0)  # barracks camp west of the valley road
FUEL = (650.0, -250.0)  # fuel depot east of the valley road
PASS_EAST = (RIDGE_X, PASS_EAST_Z)
HQ_COMMAND = (-90.0, -1500.0)
HQ_COMMS = (110.0, -1530.0)
HQ_POWER = (20.0, -1360.0)
YARDS = [(CITADEL[0], CITADEL[1], CITADEL_FLAT), (AIRFIELD[0], AIRFIELD[1], 420.0), (GATE[0], GATE[1], 90.0),
         (*RADAR_WEST, 70.0), (*RADAR_EAST, 70.0), (*RADAR_NORTH, 70.0), (*RADAR_CITADEL, 70.0), (*CAMP, 130.0),
         (*FUEL, 110.0), (*PASS_EAST, 90.0)]


def smoothstep(e0: float, e1: float, x: float) -> float:
    return bk.smoothstep(e0, e1, x)


def line_distance(x: float, z: float, lines: list[list[tuple[float, float]]]) -> float:
    return min(gb.segment_distance(x, z, a, b) for line in lines for a, b in zip(line, line[1:]))


def ridge(x: float, z: float) -> float:
    """Both valley ridges with their passes, fading out south of the airfield latitude."""
    out = 0.0
    for side, pass_z in ((-1.0, PASS_WEST_Z), (1.0, PASS_EAST_Z)):
        cx = side * (RIDGE_X + 60.0 * math.sin(z / 420.0))
        across = smoothstep(260.0, 60.0, abs(x - cx))
        notch = 1.0 - 0.9 * smoothstep(220.0, 70.0, abs(z - pass_z))
        along = smoothstep(1300.0, 700.0, z)  # the ridges end before the airfield valley
        rough = 0.8 + 0.12 * math.sin(z / 230.0 + side) + 0.12 * bk.ripple(x / 2.0, z / 2.0)  # uneven crest line
        out = max(out, RIDGE_TOP * across * notch * along * rough)
    return out


def base_height(x: float, z: float) -> float:
    """Smooth terrain without the small relief: roads, yards and markers sit on it."""
    h = VALLEY_FLOOR + 4.0 * smoothstep(-400.0, -1600.0, z) + ridge(x, z)
    h += 70.0 * smoothstep(MASSIF_Z, MASSIF_Z - 600.0, z) * smoothstep(900.0, 0.0, abs(x) - 600.0)
    edge = max(abs(x), abs(z))
    h += 230.0 * smoothstep(HALF_PLAY + 80.0, HALF_WORLD - 150.0, edge) * (0.75 + 0.25 * math.sin(x / 310.0 + z / 270.0))
    hill = smoothstep(CITADEL_FLAT + 260.0, CITADEL_FLAT, math.hypot(x - CITADEL[0], z - CITADEL[1]))
    h = h + (CITADEL_TOP - h) * hill if h < CITADEL_TOP else h
    return h


def height(x: float, z: float) -> float:
    h0 = base_height(x, z)
    detail = 2.2 * bk.ripple(x / 1.6, z / 1.6) + 0.8 * bk.ripple(x, z)
    detail *= 0.5 + 0.5 * smoothstep(VALLEY_FLOOR + 8.0, VALLEY_FLOOR + 40.0, h0)  # rougher on the slopes
    w = 1.0 - smoothstep(25.0, 70.0, line_distance(x, z, ROADS))
    for cx, cz, r in YARDS:
        w = max(w, 1.0 - smoothstep(r, r + 70.0, math.hypot(x - cx, z - cz)))
    return h0 + detail * (1.0 - w)


def bed(x: float, z: float) -> float:
    """Surface lane units drive on: the road bed."""
    return base_height(x, z)


# --- Terrain ---------------------------------------------------------------------------------------


def axis() -> list[float]:
    return [-HALF_WORLD + CELL * k for k in range(int(2 * HALF_WORLD / CELL) + 1)]


def terrain_chunk(ci: int, cj: int) -> Mesh:
    """Flat-shaded chunk (ci along X, cj along Z), drawn by the biome ground material."""
    size = 2.0 * HALF_WORLD / CHUNKS
    x0, z0 = -HALF_WORLD + ci * size, -HALF_WORLD + cj * size
    xs = [v for v in axis() if x0 - 1e-6 <= v <= x0 + size + 1e-6]
    zs = [v for v in axis() if z0 - 1e-6 <= v <= z0 + size + 1e-6]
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
    pts = gb.polyline_points(line, gb.ROAD_STEP)
    uv = palette_uv(colour, variant)

    def edge(k: int, side: float) -> tuple[float, float, float]:
        x, z = pts[k]
        a, b = pts[max(k - 1, 0)], pts[min(k + 1, len(pts) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dz) or 1.0
        ex, ez = x + side * width / 2 * dz / n, z - side * width / 2 * dx / n
        return (ex, max(height(ex, ez), base_height(ex, ez)) + gb.ROAD_LIFT, ez)

    for k in range(len(pts) - 1):
        start = len(mesh.positions)
        mesh.quad(edge(k, -1.0), edge(k, 1.0), edge(k + 1, 1.0), edge(k + 1, -1.0), colour, None, (0.0, 1.0, 0.0))
        for i in range(start, len(mesh.uvs)):
            mesh.uvs[i] = uv


def roads_mesh() -> Mesh:
    m = Mesh()
    for line in ROADS:
        ribbon(m, line, ROAD_WIDTH, EARTH, SHADE)
    return m


# --- Unit models -----------------------------------------------------------------------------------


def rubble(m: Mesh, half_x: float, half_z: float, pieces: int, seed: int) -> None:
    """Collapsed footprint: a scorched slab with broken blocks on it."""
    rng = random.Random(seed)
    shaded_box(m, (-half_x, 0.0, -half_z), (half_x, 1.4, half_z), CHAR, SHADE)
    for _ in range(pieces):
        x, z = rng.uniform(-half_x * 0.8, half_x * 0.8), rng.uniform(-half_z * 0.8, half_z * 0.8)
        gb.blob(m, (x, 1.0, z), rng.uniform(1.6, 3.2), rng.uniform(1.0, 2.2), 6, STONE, SHADE2)


def hq_command(destroyed: bool) -> Mesh:
    """Red command block, 36 x 22 m, two storeys of concrete with a red roof plate and masts (M20 HQ part)."""
    m = Mesh()
    if destroyed:
        rubble(m, 18.0, 11.0, 9, 161)
        shaded_box(m, (-18.0, 1.4, -11.0), (-12.0, 7.0, -5.0), CHAR, SHADE2)  # a standing corner
        return m
    shaded_box(m, (-18.0, 0.0, -11.0), (18.0, 9.0, 11.0), STONE, 0)
    shaded_box(m, (-12.0, 9.0, -7.0), (12.0, 14.0, 7.0), STONE, TINT)
    shaded_box(m, (-12.5, 14.0, -7.5), (12.5, 14.6, 7.5), RED_PRIMARY, 0)
    for z in (-11.05, 11.0):  # slit windows on both long faces
        shaded_box(m, (-15.0, 5.5, z), (15.0, 6.6, z + 0.05), TYRE, 0)
    shaded_box(m, (-3.0, 0.0, 11.0), (3.0, 4.5, 13.5), STONE, SHADE)  # armoured entrance
    shaded_box(m, (-2.2, 0.0, 13.5), (2.2, 3.6, 13.6), RED_DARK, 0)
    for x in (-8.0, 8.0):
        bk.beam(m, (x, 14.6, 0.0), (x, 24.0, 0.0), 0.15, METAL_DARK, 0)
    bk.cyl(m, (0.0, 14.6, 0.0), 1.6, 1.2, 8, METAL_LIGHT, 0)  # roof periscope dome
    return m


def hq_comms(destroyed: bool) -> Mesh:
    """Red communications mast, 34 m lattice tower with a dish and an equipment hut (M20 HQ part)."""
    m = Mesh()
    if destroyed:
        rubble(m, 7.0, 7.0, 4, 162)
        bk.beam(m, (0.0, 1.0, 0.0), (6.0, 2.5, 26.0), 0.5, CHAR, SHADE2)  # toppled mast
        return m
    shaded_box(m, (-7.0, 0.0, -5.0), (7.0, 4.0, 5.0), STONE, SHADE)  # equipment hut
    shaded_box(m, (-7.2, 4.0, -5.2), (7.2, 4.4, 5.2), RED_DARK, 0)
    base = 3.2
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            bk.beam(m, (sx * base, 4.4, sz * base), (sx * 0.6, 34.0, sz * 0.6), 0.22, RED_PRIMARY, SHADE)
    for y in (10.0, 17.0, 24.0, 30.0):
        r = base - (base - 0.6) * (y - 4.4) / 29.6
        shaded_box(m, (-r, y, -r), (r, y + 0.35, r), METAL_DARK, 0)
    bk.cyl(m, (0.0, 26.0, 1.5), 2.4, 0.6, 10, METAL_LIGHT, 0)  # dish (seen edge-on from above)
    bk.beam(m, (0.0, 34.0, 0.0), (0.0, 38.0, 0.0), 0.1, METAL_DARK, 0)
    return m


def hq_power(destroyed: bool) -> Mesh:
    """Red power hall, 30 x 16 m with a turbine roof and two exhaust stacks (M20 HQ part)."""
    m = Mesh()
    if destroyed:
        rubble(m, 15.0, 8.0, 7, 163)
        bk.cyl(m, (10.0, 1.4, -3.0), 1.4, 6.0, 8, CHAR, SHADE)
        return m
    shaded_box(m, (-15.0, 0.0, -8.0), (15.0, 8.0, 8.0), SLATE, SHADE2)
    shaded_box(m, (-14.0, 8.0, -5.0), (14.0, 10.5, 5.0), SLATE, 0)  # turbine roof
    shaded_box(m, (-14.2, 10.5, -5.2), (14.2, 10.9, 5.2), RED_PRIMARY, SHADE)
    for x in (-9.0, 9.0):
        bk.cyl(m, (x, 8.0, -6.0), 1.3, 12.0, 8, STONE, TINT)
        bk.cyl(m, (x, 19.5, -6.0), 1.45, 0.8, 8, RED_DARK, 0)
    for x in (-12.0, -6.0, 0.0, 6.0, 12.0):  # transformer boxes along the front
        shaded_box(m, (x - 1.5, 0.0, 8.0), (x + 1.5, 3.0, 10.5), METAL_DARK, 0)
    return m


def tunnel_gate(destroyed: bool) -> Mesh:
    """Red tunnel gate, 22 m wide portal with a steel blast door facing +Z (M17 bonus target)."""
    m = Mesh()
    if destroyed:
        rubble(m, 11.0, 5.0, 6, 164)
        shaded_box(m, (-11.0, 1.4, -5.0), (-7.0, 8.0, -1.0), CHAR, SHADE2)
        shaded_box(m, (7.0, 1.4, -5.0), (11.0, 8.0, -1.0), CHAR, SHADE2)
        return m
    shaded_box(m, (-11.0, 0.0, -2.0), (-6.5, 11.0, 2.0), STONE, TINT)
    shaded_box(m, (6.5, 0.0, -2.0), (11.0, 11.0, 2.0), STONE, TINT)
    shaded_box(m, (-11.0, 8.5, -2.0), (11.0, 11.0, 2.0), STONE, TINT)
    shaded_box(m, (-6.5, 0.0, 0.6), (6.5, 8.5, 1.4), METAL_DARK, SHADE)  # blast door
    for x in (-4.0, 0.0, 4.0):
        shaded_box(m, (x - 0.25, 0.0, 1.4), (x + 0.25, 8.5, 1.6), RED_DARK, 0)
    shaded_box(m, (-11.5, 11.0, -2.3), (11.5, 11.8, 2.5), STONE, SHADE)
    shaded_box(m, (-4.0, 9.2, 2.0), (4.0, 10.4, 2.1), RED_PRIMARY, 0)  # Red marking
    start = len(m.positions)  # rock fill behind the portal
    m.quad((-11.0, 11.0, -2.0), (11.0, 11.0, -2.0), (14.0, 0.0, -16.0), (-14.0, 0.0, -16.0), gb.ROCK, None,
           (0.0, 1.0, -0.5))
    gb.recolour(m, start, gb.ROCK, SHADE2)
    return m


UNIT_MODELS = {
    "hq/gu_red_hq_command": hq_command,
    "hq/gu_red_hq_comms": hq_comms,
    "hq/gu_red_hq_power": hq_power,
    "tunnel_gate/gu_red_tunnel_gate": tunnel_gate,
}

# --- Lighting --------------------------------------------------------------------------------------

LIGHTING: dict[str, gb.Lighting] = {
    # Red Citadel kit sky (M7-01): cold alpine air, high sun.
    "day_clear": gb.Lighting("Color(0.2, 0.36, 0.66, 1)", "Color(0.78, 0.83, 0.88, 1)", "Color(0.36, 0.38, 0.4, 1)",
                             "Color(0.62, 0.7, 0.82, 1)", 0.7, gb._sun_basis(45.0, 215.0), "Color(1, 0.95, 0.88, 1)",
                             1.35, "Color(0.8, 0.85, 0.9, 1)", 0.55, 700.0, 5200.0, 1.05),
    "dusk": gb.LIGHTING["dusk"],
    "night": iv.LIGHTING["night"],
}

# --- Maps ------------------------------------------------------------------------------------------

Marker = iv.Marker
player, ground, air, area = iv.player, iv.ground, iv.air, iv.area


def citadel() -> gb.Scenery:
    return gb.Scenery("Citadel", CITADEL_GLB, CITADEL[0], CITADEL[1] - 60.0, 0.0, 2.0, CITADEL_TOP, 150.0)


def radar_station() -> gb.Scenery:
    return gb.Scenery("RadarStation", RADAR_STATION_GLB, RADAR_NORTH[0] - 60.0, RADAR_NORTH[1] - 40.0, 30.0, 1.0,
                      None, 50.0)


def blue_airfield() -> gb.Scenery:
    return gb.Scenery("Airfield", BLUE_AIRFIELD_GLB, AIRFIELD[0], AIRFIELD[1], 90.0, 1.0, None, 90.0)


SCENERY = [citadel(), radar_station(), blue_airfield()]
RADARS = [("West", RADAR_WEST), ("East", RADAR_EAST), ("North", RADAR_NORTH), ("Citadel", RADAR_CITADEL)]
# SAMs stand beside their radars; two more guard the citadel gate. Since M7-10 the M19 mission spawns
# only the four radar SAMs; the gate markers stay in the map.
SAMS = [("West", (RADAR_WEST[0] + 120.0, RADAR_WEST[1] + 60.0)), ("East", (RADAR_EAST[0] - 120.0, RADAR_EAST[1] + 60.0)),
        ("North", (RADAR_NORTH[0] + 110.0, RADAR_NORTH[1] + 80.0)),
        ("Citadel", (RADAR_CITADEL[0] - 110.0, RADAR_CITADEL[1] + 80.0)),
        ("GateWest", (CITADEL[0] - 330.0, CITADEL[1] + 220.0)), ("GateEast", (CITADEL[0] + 330.0, CITADEL[1] + 220.0))]
# M16 photo sites, from the south: valley road, camp, fuel depot, east pass, west radar, citadel gate.
RECON_SITES = [("Road", (-150.0, -100.0)), ("Camp", CAMP), ("Fuel", FUEL), ("Pass", PASS_EAST),
               ("RadarWest", RADAR_WEST), ("Gate", GATE)]
M16_SAM_WEST = (-1700.0, -1900.0)
M16_SAM_EAST = (1750.0, -1450.0)
M20_SAM_WEST = (-1150.0, -1250.0)
M20_SAM_EAST = (1150.0, -1300.0)
CONVOY_LANE = [(1950.0, -360.0), *ROAD_PASS[2:]]
TUNNEL_GATES = [(RIDGE_X + 90.0, PASS_EAST_Z - 40.0), (RIDGE_X - 120.0, PASS_EAST_Z - 45.0)]
HQ_TARGETS = [("Command", HQ_COMMAND), ("Comms", HQ_COMMS), ("Power", HQ_POWER)]


def map_specs() -> list[iv.MapSpec]:
    ax, az = AIRFIELD
    return [
        iv.MapSpec("m16", "M16CitadelApproachMap", "day_clear", [
            player(0.0, 1850.0, 0.0),
            *[area(f"Target{name}", f"target_{name.lower()}", x, z, 250.0) for name, (x, z) in RECON_SITES],
            ground("RadarWest", "radar_west", *RADAR_WEST, 0.0),
            # Like M11: the SAMs (1 km missiles) stand > 1 km behind the photo sites, so a scout that
            # photographs and turns back stays out of reach; the radar (secondary) brings it inside.
            ground("SamWest", "sam_west", *M16_SAM_WEST, 0.0),
            ground("SamEast", "sam_east", *M16_SAM_EAST, 0.0),
            ground("AaCamp", "aa_camp", CAMP[0] + 60.0, CAMP[1] + 90.0, 40.0),
            ground("AaFuel", "aa_fuel", FUEL[0] - 60.0, FUEL[1] + 90.0, 40.0),
            ground("AaGate", "aa_gate", GATE[0] + 140.0, GATE[1] + 140.0, 40.0),
            air("SpawnWatcher", "spawn_watcher", 0.0, -900.0, 180.0),
            air("SpawnRedFighters", "spawn_red_fighters", -1500.0, -1800.0, 150.0),
        ], [], SCENERY, landmark_height_m=CITADEL_TOP + 80.0),
        iv.MapSpec("m17", "M17MountainPassMap", "day_clear", [
            player(900.0, 1500.0, 330.0),
            ground("ConvoyStart", "convoy_start", *CONVOY_LANE[0], 0.0, 1, 270.0),
            area("AreaGate", "area_gate", *GATE, 200.0),
            area("AreaPass", "area_pass", 900.0, -500.0, 900.0),
            ground("TunnelGateEast", "tunnel_gate_east", *TUNNEL_GATES[0], 0.0, 1, 0.0),
            ground("TunnelGateWest", "tunnel_gate_west", *TUNNEL_GATES[1], 0.0, 1, 0.0),
            ground("AaPassEast", "aa_pass_east", RIDGE_X + 300.0, PASS_EAST_Z + 200.0, 40.0),
            ground("AaPassWest", "aa_pass_west", RIDGE_X - 350.0, PASS_EAST_Z + 180.0, 40.0),
            ground("AaRoad", "aa_road", 700.0, -950.0, 40.0),
            air("SpawnRedFighters", "spawn_red_fighters", -1600.0, -1800.0, 135.0),
        ], [("LaneConvoy", "lane_convoy_curve", "lane_convoy", 1, CONVOY_LANE)], SCENERY,
            landmark_height_m=CITADEL_TOP + 80.0),
        iv.MapSpec("m18", "M18LastAirfieldMap", "dusk", [
            player(ax, az - 300.0, 0.0),
            ground("AirfieldAsset", "airfield_asset", ax, az, 0.0, 0, 90.0),
            area("AreaAirfield", "area_airfield", ax, az, 420.0, 0),
            air("SpawnWaveNorth", "spawn_wave_north", 0.0, -1950.0, 180.0),
            air("SpawnWaveEast", "spawn_wave_east", 1950.0, -300.0, 240.0),
            air("SpawnWaveWest", "spawn_wave_west", -1950.0, -200.0, 120.0),
            air("SpawnEscortNorth", "spawn_escort_north", 250.0, -1950.0, 180.0),
            air("SpawnEscortEast", "spawn_escort_east", 1950.0, -100.0, 240.0),
            air("SpawnEscortWest", "spawn_escort_west", -1950.0, 0.0, 120.0),
        ], [], SCENERY, landmark_height_m=CITADEL_TOP + 80.0),
        iv.MapSpec("m19", "M19AirDefenceGridMap", "night", [
            player(0.0, 1850.0, 0.0),
            *[ground(f"Radar{name}", f"radar_{name.lower()}", x, z, 0.0) for name, (x, z) in RADARS],
            *[ground(f"Sam{name}", f"sam_{name.lower()}", x, z, 0.0) for name, (x, z) in SAMS],
            ground("AaWest", "aa_west", RADAR_WEST[0] + 520.0, RADAR_WEST[1] + 420.0, 40.0),
            ground("AaEast", "aa_east", RADAR_EAST[0] - 520.0, RADAR_EAST[1] + 420.0, 40.0),
            air("SpawnJammer", "spawn_jammer", 0.0, -1200.0, 180.0),
            air("SpawnRedFighters", "spawn_red_fighters", 1700.0, -1800.0, 225.0),
        ], [], SCENERY,
            [iv.Light(f"Light{name}", x - 30.0, z + 30.0, "Color(1, 0.35, 0.25, 1)", 5.0, 120.0) for name, (x, z) in
             RADARS] + [iv.Light("LightAirfield", ax, az - 150.0, "Color(0.7, 0.8, 1, 1)", 3.0, 120.0)],
            landmark_height_m=CITADEL_TOP + 80.0),
        iv.MapSpec("m20", "M20RedCitadelMap", "dusk", [
            player(ax, az - 250.0, 0.0),
            iv.air("SpawnBlueWing", "spawn_blue_wing", ax - 200.0, az - 400.0, 0.0, 0),
            ground("AirfieldAsset", "airfield_asset", ax, az, 0.0, 0, 90.0),
            area("AreaAirfield", "area_airfield", ax, az, 420.0, 0),
            *[area(f"Target{name}", f"target_hq_{name.lower()}", x, z, 220.0) for name, (x, z) in HQ_TARGETS],
            *[ground(f"Hq{name}", f"hq_{name.lower()}", x, z, 0.0, 1, 180.0) for name, (x, z) in HQ_TARGETS],
            area("AreaCitadel", "area_citadel", *CITADEL, 450.0),
            # The SAMs guard the citadel flanks > 1 km from the HQ: a run straight up the valley stays
            # outside their missiles, a detour over the ridges does not.
            ground("SamGateWest", "sam_gate_west", *M20_SAM_WEST, 0.0),
            ground("SamGateEast", "sam_gate_east", *M20_SAM_EAST, 0.0),
            # No radar: the grid fell in M19, so the citadel SAMs lock slowly (lock_time_without_radar_s).
            # Flak stays > 500 m from the HQ parts (bombers cross HIGH and descend only for the run).
            ground("AaWest", "aa_west", CITADEL[0] - 620.0, CITADEL[1] + 380.0, 40.0),
            ground("AaEast", "aa_east", CITADEL[0] + 620.0, CITADEL[1] + 380.0, 40.0),
            air("SpawnRedPatrol", "spawn_red_patrol", -900.0, -1850.0, 150.0),
            air("SpawnCounterNorth", "spawn_counter_north", 0.0, -1950.0, 180.0),
            air("SpawnCounterEast", "spawn_counter_east", 1950.0, -200.0, 240.0),
            air("SpawnCounterWest", "spawn_counter_west", -1950.0, -100.0, 120.0),
        ], [], SCENERY, landmark_height_m=CITADEL_TOP + 80.0),
    ]


# --- Props -----------------------------------------------------------------------------------------


def citadel_biome() -> bk.Biome:
    base = next(b for b in bk.BIOMES if b.key == "red_citadel")
    return bk.Biome(base.key, base.title, height, base.material, base.sky, base.sun, base.sun_color, base.sun_energy,
                    base.props, base.landmarks)


def world_layout() -> dict[str, list[bk.Instance]]:
    lay = bk.Layout(citadel_biome(), random.Random(SEED))
    for line in ROADS:
        for x, z in gb.polyline_points(line, 40.0):
            lay.keepout.append((x, z, 12.0))
    ax, az = AIRFIELD
    lay.keepout += [(CITADEL[0], CITADEL[1], CITADEL_FLAT + 20.0), (ax, az, 440.0),
                    (radar_station().x, radar_station().z, 50.0)]
    lay.keepout += [(x, z, 80.0) for _name, (x, z) in RADARS + SAMS]
    lay.keepout += [(x, z, 40.0) for x, z in TUNNEL_GATES]
    cx, cz = CITADEL
    for k in range(14):  # curtain wall around the plateau, open toward the gate (south-east)
        a = math.tau * k / 16.0 + math.radians(80.0)
        lay.add("fort_wall", cx + 285.0 * math.cos(a), cz + 285.0 * math.sin(a), -math.degrees(a), 1.6, 0.0)
    for k in range(6):
        a = math.tau * k / 6.0 + 0.3
        lay.add("watchtower", cx + 300.0 * math.cos(a), cz + 300.0 * math.sin(a), 0.0, 1.2, 0.0)
    for k in range(9):  # dragon's teeth across the valley in front of the citadel
        x = -400.0 + 100.0 * k
        if abs(x - (-120.0)) > 40.0:
            lay.add("dragons_teeth", x, -950.0, 0.0, 1.4, 7.0)
    for k, (dx, dz) in enumerate(((-60.0, 0.0), (0.0, 0.0), (60.0, 0.0), (-30.0, 50.0), (30.0, 50.0))):
        lay.add("barracks", CAMP[0] + dx, CAMP[1] + dz, 0.0, 1.0, 10.0)
    lay.add("antenna_mast", CAMP[0] - 90.0, CAMP[1] + 20.0, 0.0, 1.0, 2.0)
    lay.add("flag_pole", CAMP[0], CAMP[1] + 90.0, 0.0, 1.0, 0.6)
    for k in range(8):
        lay.add("fuel_drums", FUEL[0] - 45.0 + 13.0 * k, FUEL[1] + (k % 2) * 16.0, k * 30.0, 1.0, 2.0)
    for k in range(3):
        lay.add("ammo_bunker", FUEL[0] - 40.0 + 40.0 * k, FUEL[1] - 50.0, 0.0, 1.0, 6.0)
    lay.keepout += [(CAMP[0], CAMP[1], 140.0), (FUEL[0], FUEL[1], 110.0)]
    for name, (x, z) in RADARS:
        lay.add("radar_dome", x - 40.0, z - 30.0, 0.0, 1.2, 4.0)
        lay.add("antenna_mast", x + 30.0, z - 40.0, 0.0, 1.0, 2.0)
    for _name, (x, z) in SAMS:
        lay.add("sam_pit", x + 35.0, z + 20.0, 0.0, 1.0, 10.0)
    px, pz = PASS_EAST
    lay.add("pillbox", px + 60.0, pz + 60.0, 0.0, 1.0, 3.5)
    lay.add("pillbox", px - 60.0, pz + 60.0, 30.0, 1.0, 3.5)
    lay.add("watchtower", px, pz - 90.0, 0.0, 1.0, 3.0)
    lay.add("tunnel_portal", -RIDGE_X + 60.0, PASS_WEST_Z - 60.0, 0.0, 1.4, 6.0)
    lay.add("tunnel_portal", cx + 160.0, cz + 220.0, 0.0, 1.4, 6.0)
    edge = HALF_WORLD - 40.0
    play = (-HALF_PLAY, -HALF_PLAY, HALF_PLAY, HALF_PLAY)
    lay.scatter("pillbox", 10, lambda x, z, hh, s: 20.0 < hh < 70.0 and s < 0.35, 3.5, play, spacing=200.0)
    woods = 0
    tries = 0
    while woods < 26 and tries < 4000:  # pine woods on the ridges and the valley sides
        tries += 1
        wx, wz = lay.rng.uniform(-edge + 150.0, edge - 150.0), lay.rng.uniform(-edge + 150.0, edge - 150.0)
        if not 14.0 < base_height(wx, wz) < 140.0 or not lay.free(wx, wz, 140.0):
            continue
        lay.scatter("pine", 16, lambda x, z, hh, s: 12.0 < hh < 150.0 and s < 0.6, 3.0,
                    (wx - 130.0, wz - 130.0, wx + 130.0, wz + 130.0), spacing=12.0, scale=(0.8, 1.3))
        woods += 1
    groves = 0
    while groves < 30 and tries < 8000:  # pine groves on the valley floor
        tries += 1
        wx, wz = lay.rng.uniform(-RIDGE_X + 150.0, RIDGE_X - 150.0), lay.rng.uniform(-1700.0, 1900.0)
        if base_height(wx, wz) > 16.0 or not lay.free(wx, wz, 90.0):
            continue
        lay.scatter("pine", 12, lambda x, z, hh, s: hh < 30.0 and s < 0.3, 3.0, (wx - 80.0, wz - 80.0, wx + 80.0, wz + 80.0),
                    spacing=11.0, scale=(0.8, 1.25))
        groves += 1
    lay.scatter("pine", 260, lambda x, z, hh, s: 9.0 < hh < 150.0 and s < 0.6, 3.0, (-edge, -edge, edge, edge),
                spacing=18.0, scale=(0.8, 1.3))
    lay.scatter("snow_pine", 160, lambda x, z, hh, s: 150.0 < hh < 210.0 and s < 0.7, 3.0, (-edge, -edge, edge, edge),
                spacing=20.0, scale=(0.8, 1.2))
    lay.scatter("boulder", 90, lambda x, z, hh, s: 0.35 < s < 1.2, 2.5, (-edge, -edge, edge, edge), scale=(0.8, 1.8))
    lay.scatter("scree", 70, lambda x, z, hh, s: s > 0.5, 4.0, (-edge, -edge, edge, edge), keep=False)
    return lay.placed


def map_instances(spec: iv.MapSpec, world: dict[str, list[bk.Instance]]) -> dict[str, list[bk.Instance]]:
    keep_out = iv.marker_clearances(spec.markers)
    return {kind: [inst for inst in items if all(math.hypot(inst[0] - x, inst[2] - z) > r for x, z, r in keep_out)]
            for kind, items in world.items()}


PROP_KEYS = [key for key, _builder, _shadow in next(b for b in bk.BIOMES if b.key == "red_citadel").props]
SHADOW_KEYS = {key for key, _builder, shadow in next(b for b in bk.BIOMES if b.key == "red_citadel").props if shadow}


def chunk_path(ci: int, cj: int) -> str:
    return f"{TERRAIN_DIR}/env_neu_red_citadel_terrain_{ci}{cj}.glb"


def citadel_site() -> iv.Site:
    return iv.Site("red_citadel", "citadel", KIT, chunk_path, [("Roads", ROADS_GLB)], GROUND_MATERIAL, LIGHTING,
                   height, bed, PROP_KEYS, SHADOW_KEYS)


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            stem = Path(chunk_path(ci, cj)).stem
            out[chunk_path(ci, cj)] = build_glb(stem, [Part("Ground", terrain_chunk(ci, cj))])
    out[ROADS_GLB] = build_glb(Path(ROADS_GLB).stem, [Part("Roads", roads_mesh())])
    for name, builder in UNIT_MODELS.items():
        stem = name.rsplit("/", 1)[1]
        out[f"assets/ground/red/{name}.glb"] = build_glb(stem, [Part("Mesh", builder(False))])
        out[f"assets/ground/red/{name}_destroyed.glb"] = build_glb(f"{stem}_destroyed", [Part("Mesh", builder(True))])
    world = world_layout()
    site = citadel_site()
    for spec in map_specs():
        text = iv.map_scene(spec, map_instances(spec, world), site)
        out[f"content/missions/{spec.mission}/map.tscn"] = text.encode("utf-8")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
