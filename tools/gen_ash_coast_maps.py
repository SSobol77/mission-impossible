#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the Ash Coast terrain and the Act III mission maps M11-M15 (M7-04).

One 6 x 6 km terrain (4 x 4 km playable, the same bounds as Acts I and II) built from the Ash Coast
kit (tools/gen_biome_kits.py, M7-01): the sea in the west, a coastline of chalk-grey cliffs broken
by a landing beach in the middle and a harbour cove in the north, the lighthouse cape in the south,
a plateau that rises to highlands in the east, a coast road, the harbour road and a road inland.

Outputs:
  * terrain: 3 x 3 chunks drawn with the biome ground material (sea below 0 m; grid columns bent to
    follow the coastline, finer along it, so the cliffs stay sharp) and the road ribbon (`assets/env/ash_coast/terrain/`);
  * ground unit models (`assets/ground/red/`): cargo ship, patrol boat, harbour crane and bunker,
    each with a destroyed variant (art bible §6: placeholder style, palette material);
  * five map scenes `content/missions/m11..m15/map.tscn` with props, landmarks (lighthouse cape,
    port mole, Red coastal fortress), lighting and markers (docs/assets/15-mission-maps.md §3).

The scene writer, markers and lanes are shared with the Act II tool (gen_iron_valley_maps.Site).
Ships and boats sit on the sea surface (y = 0); the sea floor is clamped at -2.5 m so hulls hide
their draft in it.

Usage:
  gen_ash_coast_maps.py            write all files
  gen_ash_coast_maps.py --check    exit 1 if a committed file differs from the generator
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
from gen_border_kit import CHAR, SHADE, SHADE2, SHADE3, SLATE, STONE, TILE, rings_solid, shaded_box  # noqa: E402
from gen_placeholder_models import (  # noqa: E402
    METAL_DARK,
    METAL_LIGHT,
    RED_DARK,
    RED_PRIMARY,
    Mesh,
    Part,
    Vec3,
    build_glb,
    palette_uv,
    write_outputs,
)

SEED = 20261230
HALF_WORLD = tm.HALF_WORLD  # 3 km: terrain incl. decorative ring
HALF_PLAY = tm.HALF_PLAY  # 2 km: playable
CHUNKS = 3
CELL = 50.0
FINE_CELL = 12.5
FINE_HALF = 100.0  # finer columns within this distance of the coastline (coast-relative)
WARP_FULL, WARP_ZERO = 300.0, 1500.0  # columns follow the coast fully / not at all (coast-relative)
KIT = "assets/env/ash_coast"
TERRAIN_DIR = f"{KIT}/terrain"
LANDMARK_DIR = f"{KIT}/landmarks"
GROUND_MATERIAL = f"{TERRAIN_DIR}/env_neu_ash_coast_ground.tres"
ROADS_GLB = f"{TERRAIN_DIR}/env_neu_ash_coast_roads.glb"
LIGHTHOUSE_GLB = f"{LANDMARK_DIR}/env_neu_lighthouse_cape.glb"  # M7-01 kit
MOLE_GLB = f"{LANDMARK_DIR}/env_neu_port_mole.glb"  # M7-01 kit
RED_DEPOT_GLB = "assets/ground/red/depot/gu_red_depot.glb"

# Layout (metres, X east, Z south; the sea lies west of the coastline).
COAST_X0 = -950.0
HARBOUR_Z = -900.0  # harbour cove (north)
CAPE_Z = 1250.0  # lighthouse cape (south)
BEACH_Z = 150.0  # landing beach centre (no cliffs within BEACH_HALF)
BEACH_HALF = 420.0
SEA_FLOOR = -2.5  # clamp: ship hulls hide their draft in the sea floor
SEA_LEVEL = 0.0
ROAD_WIDTH = 7.0


def smoothstep(e0: float, e1: float, x: float) -> float:
    return bk.smoothstep(e0, e1, x)


def coast_x(z: float) -> float:
    """X of the waterline at `z`: a wavy coast, the harbour cove bites inland, the cape juts out."""
    cove = 330.0 * math.exp(-(((z - HARBOUR_Z) / 230.0) ** 2))
    cape = 360.0 * math.exp(-(((z - CAPE_Z) / 170.0) ** 2))
    return COAST_X0 + 110.0 * math.sin(z / 650.0 + 0.7) + 45.0 * math.sin(z / 230.0) + cove - cape


def cliffness(z: float) -> float:
    """1 on the cliff coast, 0 on the landing beach and inside the harbour cove."""
    return smoothstep(BEACH_HALF - 60.0, BEACH_HALF + 80.0, abs(z - BEACH_Z)) * smoothstep(
        180.0, 300.0, abs(z - HARBOUR_Z))


def plateau(x: float, z: float) -> float:
    """Height of the land behind the coast: a plateau rising to highlands in the east."""
    return (30.0 + 5.0 * bk.ripple(x / 3.0, z / 3.0) + 60.0 * smoothstep(1300.0, 2800.0, x)
            + 25.0 * smoothstep(2300.0, 2950.0, abs(z)))


def base_height(x: float, z: float) -> float:
    """Smooth terrain without the small relief: roads, yards and markers sit on it."""
    d = x - coast_x(z)
    cliff = cliffness(z)
    top = plateau(x, z)
    if d >= 0.0:
        gentle = 1.6 + (top - 1.6) * smoothstep(60.0, 750.0, d)
        steep = 1.6 + (top - 1.6) * smoothstep(6.0, 42.0, d)
        return gentle + (steep - gentle) * cliff
    return max(SEA_FLOOR, 1.6 + (0.035 + 0.5 * cliff) * d)


ROAD_COAST = [(coast_x(z) + 430.0, z) for z in range(-2950, 2951, 250)]
ROAD_HARBOUR = [(coast_x(-1150.0) + 430.0, -1150.0), (coast_x(HARBOUR_Z) + 260.0, HARBOUR_Z - 40.0),
                (coast_x(HARBOUR_Z) + 70.0, HARBOUR_Z)]
ROAD_EAST = [(coast_x(BEACH_Z) + 430.0, BEACH_Z), (800.0, 60.0), (1700.0, -80.0), (2950.0, -40.0)]
ROADS = [ROAD_COAST, ROAD_HARBOUR, ROAD_EAST]

QUAY = (coast_x(HARBOUR_Z) + 45.0, HARBOUR_Z)  # harbour quay apron (land)
FORT = (coast_x(-1700.0) + 330.0, -1700.0)  # Red coastal fortress on the northern cliffs
LIGHTHOUSE = (coast_x(CAPE_Z) + 60.0, CAPE_Z)
RADAR_CAPE = (coast_x(CAPE_Z - 200.0) + 260.0, CAPE_Z - 200.0)
RADAR_SOUTH = (coast_x(1800.0) + 160.0, 1800.0)
RADAR_HARBOUR = (coast_x(-1350.0) + 200.0, -1350.0)
RADAR_NORTH = (FORT[0] + 260.0, FORT[1] - 130.0)
BEACHHEAD = (coast_x(BEACH_Z) + 280.0, BEACH_Z)
YARDS = [(QUAY[0] + 60.0, QUAY[1], 170.0), (FORT[0], FORT[1], 150.0), (RADAR_CAPE[0], RADAR_CAPE[1], 70.0),
         (RADAR_SOUTH[0], RADAR_SOUTH[1], 60.0), (RADAR_HARBOUR[0], RADAR_HARBOUR[1], 70.0),
         (RADAR_NORTH[0], RADAR_NORTH[1], 60.0), (BEACHHEAD[0], BEACHHEAD[1], 120.0)]


def line_distance(x: float, z: float, lines: list[list[tuple[float, float]]]) -> float:
    return min(gb.segment_distance(x, z, a, b) for line in lines for a, b in zip(line, line[1:]))


def height(x: float, z: float) -> float:
    h0 = base_height(x, z)
    if h0 <= 0.0:
        return h0
    detail = 1.4 * bk.ripple(x / 1.3, z / 1.3) + 0.5 * bk.ripple(x, z)
    detail *= smoothstep(0.0, 6.0, h0 - 1.6) if x - coast_x(z) < 100.0 else 1.0  # keep the beach smooth
    w = 1.0 - smoothstep(25.0, 70.0, line_distance(x, z, ROADS))
    for cx, cz, r in YARDS:
        w = max(w, 1.0 - smoothstep(r, r + 70.0, math.hypot(x - cx, z - cz)))
    return h0 + detail * (1.0 - w)


def bed(x: float, z: float) -> float:
    """Surface lane units travel on: the road bed on land, the sea surface on water."""
    return max(base_height(x, z), SEA_LEVEL)


# --- Terrain ---------------------------------------------------------------------------------------


def u_axis() -> list[float]:
    """Grid columns in coast-relative coordinates: 50 m, 12.5 m within 100 m of the coastline."""
    out = [-HALF_WORLD + CELL * k for k in range(int(2 * HALF_WORLD / CELL) + 1)]
    lo, hi = COAST_X0 - FINE_HALF, COAST_X0 + FINE_HALF
    out = [v for v in out if not lo < v < hi]
    out += [lo + FINE_CELL * k for k in range(int((hi - lo) / FINE_CELL) + 1)]
    return sorted(set(round(v, 3) for v in out))


def z_axis() -> list[float]:
    return [-HALF_WORLD + CELL * k for k in range(int(2 * HALF_WORLD / CELL) + 1)]


def warp_x(u: float, z: float) -> float:
    """World X of grid column `u` in row `z`: columns near the coast follow the coastline, so the
    cliff edge runs along grid lines instead of cutting cells diagonally (no saw-tooth cliffs). The
    shift fades out by 1.5 km from the coast, slowly enough that columns never fold."""
    w = 1.0 - smoothstep(WARP_FULL, WARP_ZERO, abs(u - COAST_X0))
    return u + (coast_x(z) - COAST_X0) * w


def terrain_chunk(ci: int, cj: int) -> Mesh:
    """Flat-shaded chunk (ci along the warped X columns, cj along Z), drawn by the biome ground material."""
    size = 2.0 * HALF_WORLD / CHUNKS
    u0, z0 = -HALF_WORLD + ci * size, -HALF_WORLD + cj * size
    us = [v for v in u_axis() if u0 - 1e-6 <= v <= u0 + size + 1e-6]
    zs = [v for v in z_axis() if z0 - 1e-6 <= v <= z0 + size + 1e-6]
    m = Mesh()
    grid = [[(warp_x(u, z), height(warp_x(u, z), z), z) for z in zs] for u in us]
    for i in range(len(us) - 1):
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

    def edge(k: int, side: float) -> Vec3:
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
        ribbon(m, line, ROAD_WIDTH, gb.EARTH, 0)
    return m


# --- Unit models -----------------------------------------------------------------------------------


def hull(m: Mesh, length: float, beam_w: float, deck_y: float, keel_y: float, colour: int, variant: int,
         deck_colour: int, deck_variant: int) -> None:
    """Ship hull along Z, bow toward -Z, waterline at y = 0: pointed bow, square stern, flat deck."""
    half, b = length / 2.0, beam_w / 2.0
    deck = [(0.0, deck_y + 0.6, -half), (b * 0.75, deck_y, -half * 0.6), (b, deck_y, -half * 0.1),
            (b, deck_y, half * 0.8), (b * 0.85, deck_y, half), (-b * 0.85, deck_y, half), (-b, deck_y, half * 0.8),
            (-b, deck_y, -half * 0.1), (-b * 0.75, deck_y, -half * 0.6)]
    keel = [(0.0, keel_y * 0.4, -half * 0.94), (b * 0.5, keel_y, -half * 0.55), (b * 0.8, keel_y, -half * 0.1),
            (b * 0.8, keel_y, half * 0.75), (b * 0.7, keel_y * 0.7, half * 0.97), (-b * 0.7, keel_y * 0.7, half * 0.97),
            (-b * 0.8, keel_y, half * 0.75), (-b * 0.8, keel_y, -half * 0.1), (-b * 0.5, keel_y, -half * 0.55)]
    n = len(deck)
    start = len(m.positions)
    for k in range(n):
        j = (k + 1) % n
        out = ((deck[k][0] + deck[j][0]) / 2.0, 0.0, (deck[k][2] + deck[j][2]) / 2.0)
        m.quad(deck[k], deck[j], keel[j], keel[k], colour, None, out)
    gb.recolour(m, start, colour, variant)
    start = len(m.positions)
    for k in range(1, n - 1):
        m.tri(deck[0], deck[k], deck[k + 1], deck_colour, None, (0.0, 1.0, 0.0))
    gb.recolour(m, start, deck_colour, deck_variant)
    shaded_box(m, (-b - 0.05, -0.3, -half * 0.5), (b + 0.05, 0.25, half * 0.95), RED_DARK, SHADE)  # boot top


def cargo_ship(destroyed: bool) -> Mesh:
    """Red coastal freighter, 66 m long (M14 target): holds forward, bridge and funnel aft."""
    m = Mesh()
    hull_colour, hull_variant = (CHAR, SHADE) if destroyed else (SLATE, SHADE2)
    hull(m, 66.0, 11.0, 4.0, -2.4, hull_colour, hull_variant, METAL_DARK, 0)
    if destroyed:
        for k in range(3):
            gb.blob(m, (0.0, 4.0, -20.0 + 12.0 * k), 3.6, 1.6, 6, CHAR, SHADE)
        shaded_box(m, (-4.5, 4.0, 18.0), (4.5, 7.0, 28.0), CHAR, SHADE2)  # gutted bridge
        iv.rotate_x(m, 0, math.radians(-4.0), (0.0, 0.0, 33.0))  # bow down, settling by the head
        for k in range(len(m.positions)):
            x, y, z = m.positions[k]
            m.positions[k] = (x, y - 1.6 + 0.04 * x, z)  # sunk and listing to starboard
        return m
    for k in range(3):  # cargo hatches with tarpaulins
        z = -21.0 + 12.0 * k
        shaded_box(m, (-3.8, 4.0, z - 4.5), (3.8, 5.4, z + 4.5), RED_DARK, SHADE3)
        shaded_box(m, (-3.4, 5.4, z - 4.1), (3.4, 5.7, z + 4.1), RED_PRIMARY, SHADE)
    for z in (-27.0, -9.0, 9.0):  # derrick posts
        bk.beam(m, (0.0, 4.0, z), (0.0, 13.0, z), 0.3, METAL_LIGHT, SHADE)
        bk.beam(m, (0.0, 5.0, z), (0.0, 11.0, z + 7.0), 0.15, METAL_LIGHT, 0)
    shaded_box(m, (-4.8, 4.0, 17.0), (4.8, 9.0, 29.0), bk.IVORY, 0)  # bridge house
    shaded_box(m, (-5.2, 9.0, 17.0), (5.2, 11.5, 22.0), bk.IVORY, bk.TINT)
    shaded_box(m, (-5.0, 10.3, 16.9), (5.0, 11.0, 17.0), bk.GLASS, 0)
    bk.cyl(m, (0.0, 9.0, 25.5), 1.7, 6.0, 8, RED_PRIMARY, 0, 1.5)  # funnel
    shaded_box(m, (-0.1, 11.5, 19.0), (0.1, 16.0, 19.2), METAL_DARK, 0)  # radar mast
    return m


def patrol_boat(destroyed: bool) -> Mesh:
    """Red patrol boat, 22 m (M14 bonus target), bow toward -Z, with a bow gun and a wheelhouse."""
    m = Mesh()
    hull_colour, hull_variant = (CHAR, SHADE) if destroyed else (SLATE, 0)
    hull(m, 22.0, 4.6, 1.8, -1.2, hull_colour, hull_variant, METAL_DARK, SHADE)
    if destroyed:
        gb.blob(m, (0.0, 1.8, 1.0), 2.2, 1.2, 6, CHAR, SHADE)
        for k in range(len(m.positions)):
            x, y, z = m.positions[k]
            m.positions[k] = (x, y - 1.0 - 0.06 * z, z)  # stern down
        return m
    shaded_box(m, (-1.6, 1.8, -1.0), (1.6, 4.2, 4.0), SLATE, SHADE2)  # wheelhouse
    shaded_box(m, (-1.7, 4.2, -1.2), (1.7, 4.5, 4.2), RED_PRIMARY, 0)
    shaded_box(m, (-1.5, 3.3, -1.05), (1.5, 3.9, -0.95), bk.GLASS, 0)
    bk.cyl(m, (0.0, 1.8, -6.0), 0.9, 0.8, 6, METAL_DARK, 0)  # bow gun mount
    bk.beam(m, (0.0, 2.4, -6.0), (0.0, 2.5, -9.0), 0.1, METAL_DARK, 0)
    shaded_box(m, (-0.08, 4.5, 1.0), (0.08, 8.0, 1.2), METAL_DARK, 0)  # mast
    return m


def harbour_crane(destroyed: bool) -> Mesh:
    """Red portal crane on the quay, 30 m tall, jib toward -Z (the water side) (M14 target)."""
    m = Mesh()
    colour, variant = (CHAR, SHADE) if destroyed else (RED_PRIMARY, SHADE)
    for x in (-4.5, 4.5):
        for z in (-4.5, 4.5):
            shaded_box(m, (x - 0.5, 0.0, z - 0.5), (x + 0.5, 11.0, z + 0.5), colour, variant)
    shaded_box(m, (-5.2, 11.0, -5.2), (5.2, 12.4, 5.2), colour, variant)  # portal
    if destroyed:
        bk.beam(m, (0.0, 12.4, 0.0), (2.0, 1.0, -26.0), 0.6, CHAR, SHADE2)  # jib down on the quay
        gb.blob(m, (1.0, 0.0, -24.0), 3.5, 1.8, 6, STONE, SHADE2)
        return m
    bk.cyl(m, (0.0, 12.4, 0.0), 2.2, 7.0, 8, RED_DARK, 0)  # slewing tower
    shaded_box(m, (-2.4, 19.4, -2.2), (2.4, 23.5, 3.0), RED_PRIMARY, 0)  # machine house
    shaded_box(m, (-1.4, 20.0, 3.0), (1.4, 22.6, 6.0), METAL_DARK, 0)  # counterweight
    shaded_box(m, (-1.2, 21.2, -2.25), (1.2, 22.4, -2.15), bk.GLASS, 0)
    bk.beam(m, (0.0, 21.5, -2.2), (0.0, 31.0, -28.0), 0.6, RED_PRIMARY, bk.TINT)  # jib
    shaded_box(m, (-0.07, 14.0, -27.9), (0.07, 30.8, -27.7), METAL_DARK, SHADE2)  # rope
    shaded_box(m, (-0.6, 13.2, -28.3), (0.6, 14.0, -27.3), METAL_DARK, 0)  # hook block
    return m


def coastal_bunker(destroyed: bool) -> Mesh:
    """Red beach bunker, 14 x 10 m casemate with a gun slit toward -Z (M12 bonus target)."""
    if destroyed:
        m = Mesh()
        shaded_box(m, (-7.0, 0.0, -5.0), (7.0, 1.6, 5.0), CHAR, SHADE)
        for k in range(5):
            a = math.tau * k / 5.0 + 0.3
            gb.blob(m, (6.0 * math.cos(a), 1.2, 4.0 * math.sin(a)), 2.4, 1.4, 6, STONE, SHADE2)
        return m
    m = bk.ash_bunker()
    for k in range(len(m.positions)):
        x, y, z = m.positions[k]
        m.positions[k] = (x * 1.4, y * 1.3, z * 1.25)
    shaded_box(m, (-1.2, 3.9, 1.0), (1.2, 4.4, 3.4), RED_DARK, SHADE)  # Red marking plate on the roof
    bk.beam(m, (0.0, 2.3, -4.5), (0.0, 2.4, -8.0), 0.16, METAL_DARK, 0)  # gun barrel
    return m


UNIT_MODELS = {
    "cargo_ship": cargo_ship,
    "patrol_boat": patrol_boat,
    "harbour_crane": harbour_crane,
    "coastal_bunker": coastal_bunker,
}

# --- Lighting --------------------------------------------------------------------------------------

LIGHTING: dict[str, gb.Lighting] = {
    # Ash Coast kit sky (M7-01): sea haze, sun from the sea.
    "day_clear": gb.Lighting("Color(0.3, 0.42, 0.58, 1)", "Color(0.74, 0.78, 0.8, 1)", "Color(0.3, 0.33, 0.35, 1)",
                             "Color(0.6, 0.66, 0.72, 1)", 0.75, gb._sun_basis(32.0, 240.0), "Color(1, 0.9, 0.8, 1)", 1.2,
                             "Color(0.7, 0.75, 0.78, 1)", 0.6, 550.0, 4600.0, 1.0),
    "day_overcast": gb.Lighting("Color(0.4, 0.45, 0.5, 1)", "Color(0.66, 0.69, 0.71, 1)", "Color(0.3, 0.32, 0.33, 1)",
                                "Color(0.6, 0.63, 0.66, 1)", 0.8, gb._sun_basis(36.0, 230.0),
                                "Color(0.85, 0.86, 0.88, 1)", 0.8, "Color(0.62, 0.65, 0.67, 1)", 0.64, 480.0, 4300.0,
                                1.0),
    "dusk": gb.LIGHTING["dusk"],
}

# --- Maps ------------------------------------------------------------------------------------------

Marker = iv.Marker
player, ground, air, area = iv.player, iv.ground, iv.air, iv.area


def sea(name: str, marker_id: str, x: float, z: float, yaw: float, spread: float = 0.0) -> Marker:
    """Ground spawn on the sea surface (ships, boats)."""
    return (name, "spawn", marker_id, 1, x, z, yaw, {"spread_radius": f"{spread:.1f}", "_y": f"{SEA_LEVEL:.2f}"})


def capture(name: str, marker_id: str, x: float, z: float, radius: float, team: int = 1) -> Marker:
    return (name, "capture", marker_id, team, x, z, 0.0, {"radius": f"{radius:.1f}"})


def lighthouse() -> gb.Scenery:
    return gb.Scenery("LighthouseCape", LIGHTHOUSE_GLB, LIGHTHOUSE[0], LIGHTHOUSE[1], 0.0, 1.0, None, 60.0)


def port_mole() -> gb.Scenery:
    # Local -Z points out to sea: yaw -90 turns it west; the arm then runs north across the cove mouth.
    z = HARBOUR_Z + 200.0
    return gb.Scenery("PortMole", MOLE_GLB, coast_x(z) - 6.0, z, -90.0, 1.0, 0.0, 140.0)


def red_fortress() -> gb.Scenery:
    return gb.Scenery("RedFortress", RED_DEPOT_GLB, FORT[0] + 60.0, FORT[1] - 20.0, 90.0, 1.2, None, 110.0)



SCENERY = [lighthouse(), port_mole(), red_fortress()]
SHIP_BERTHS = [(coast_x(HARBOUR_Z + dz) - off, HARBOUR_Z + dz) for dz, off in
               ((-140.0, 70.0), (-40.0, 85.0), (60.0, 80.0), (150.0, 130.0))]
LANE_PATROL = [(coast_x(HARBOUR_Z - 60.0) - 90.0, HARBOUR_Z - 60.0), (coast_x(HARBOUR_Z) - 200.0, HARBOUR_Z + 60.0),
               (coast_x(HARBOUR_Z + 200.0) - 220.0, HARBOUR_Z + 300.0), (-1700.0, -300.0), (-1950.0, 150.0)]
BEACH_NORTH_Z, BEACH_SOUTH_Z = -60.0, 380.0
LANE_BEACH_NORTH = [(coast_x(BEACH_NORTH_Z) + 15.0, BEACH_NORTH_Z), (coast_x(BEACH_NORTH_Z) + 330.0, -80.0),
                    (coast_x(BEACH_NORTH_Z) + 650.0, -130.0), (500.0, -170.0), (900.0, -150.0)]
LANE_BEACH_SOUTH = [(coast_x(BEACH_SOUTH_Z) + 15.0, BEACH_SOUTH_Z), (coast_x(BEACH_SOUTH_Z) + 310.0, 400.0),
                    (coast_x(BEACH_SOUTH_Z) + 650.0, 430.0), (500.0, 470.0), (900.0, 480.0)]
# The exits lie mid-lane on the plateau (beach x ~-935, Red rear x 900): heavy Red tanks win there
# without the player, so the lanes only hold them with air support.
CAPTURE_EXIT = (0.0, -167.0)
CAPTURE_DUNES = (0.0, 462.0)


# M11: each photo target sits on the cliff edge in front of its radar site; the SAMs stand far enough
# inland that a scout photographing from the sea side stays outside their 1 km missile range, while
# an attack on the radars themselves (secondary) or an inland shortcut brings it inside.
RECON_SITES = [("Cape", RADAR_CAPE), ("South", RADAR_SOUTH), ("Harbour", RADAR_HARBOUR), ("North", RADAR_NORTH)]
TARGET_SEAWARD = 150.0
SAM_INLAND = 1060.0


def map_specs() -> list[iv.MapSpec]:
    hx, hz = QUAY
    return [
        iv.MapSpec("m11", "M11RadarCoastMap", "day_clear", [
            player(-1850.0, 300.0, 90.0),
            *[area(f"TargetRadar{name}", f"target_radar_{name.lower()}", x - TARGET_SEAWARD, z, 250.0)
              for name, (x, z) in RECON_SITES],
            ground("RadarCape", "radar_cape", *RADAR_CAPE, 0.0),
            ground("SamCape", "sam_cape", RADAR_CAPE[0] - TARGET_SEAWARD + SAM_INLAND, RADAR_CAPE[1], 0.0),
            ground("RadarHarbour", "radar_harbour", *RADAR_HARBOUR, 0.0),
            ground("SamHarbour", "sam_harbour", RADAR_HARBOUR[0] - TARGET_SEAWARD + SAM_INLAND, RADAR_HARBOUR[1], 0.0),
            ground("AaSouth", "aa_south", RADAR_SOUTH[0] + 40.0, RADAR_SOUTH[1], 40.0),
            ground("AaNorth", "aa_north", RADAR_NORTH[0] + 40.0, RADAR_NORTH[1], 40.0),
            air("SpawnWatcher", "spawn_watcher", 300.0, 200.0, 270.0),
        ], [], SCENERY),
        iv.MapSpec("m12", "M12BeachLandingMap", "day_clear", [
            player(-1750.0, 150.0, 90.0),
            capture("CaptureBeachExit", "capture_beach_exit", *CAPTURE_EXIT, 90.0),
            capture("CaptureDunes", "capture_dunes", *CAPTURE_DUNES, 90.0),
            ground("Bunkers", "bunkers", coast_x(BEACH_Z) + 190.0, BEACH_Z, 70.0),
            ground("AaInlandNorth", "aa_inland_north", 450.0, -520.0, 40.0),
            ground("AaInlandSouth", "aa_inland_south", 450.0, 820.0, 40.0),
            area("AreaBeach", "area_beach", *BEACHHEAD, 650.0),
            air("SpawnRedFighters", "spawn_red_fighters", 1800.0, -1500.0, 225.0),
        ], [("LaneBeachNorth", "lane_beach_north_curve", "lane_beach_north", 0, LANE_BEACH_NORTH),
            ("LaneBeachSouth", "lane_beach_south_curve", "lane_beach_south", 0, LANE_BEACH_SOUTH)], SCENERY),
        iv.MapSpec("m13", "M13StormFrontMap", "day_overcast", [
            player(-300.0, 350.0, 0.0),
            ground("BeachheadAsset", "beachhead_asset", *BEACHHEAD, 0.0, 0, 270.0),
            area("AreaBeachhead", "area_beachhead", *BEACHHEAD, 400.0, 0),
            air("SpawnWaveNorth", "spawn_wave_north", 1300.0, -1950.0, 200.0),
            air("SpawnWaveEast", "spawn_wave_east", 1950.0, 100.0, 270.0),
            air("SpawnWaveSouth", "spawn_wave_south", 1300.0, 1950.0, 330.0),
            air("SpawnEscortNorth", "spawn_escort_north", 1500.0, -1950.0, 200.0),
            air("SpawnEscortEast", "spawn_escort_east", 1950.0, 300.0, 270.0),
            air("SpawnEscortSouth", "spawn_escort_south", 1500.0, 1950.0, 330.0),
        ], [], SCENERY),
        iv.MapSpec("m14", "M14HarbourMap", "dusk", [
            player(-1900.0, -150.0, 60.0),
            *[sea(f"Ship{k + 1}", f"ship_{k + 1}", x, z, 0.0) for k, (x, z) in enumerate(SHIP_BERTHS)],
            ground("Cranes", "cranes", hx + 15.0, hz, 45.0, 1, 90.0),
            sea("PatrolStart", "patrol_start", *LANE_PATROL[0], 180.0),
            # Flak (500 m, LOW|MID) stands > 500 m from every berth, so a bomber crossing HIGH and
            # descending only for the run is out of its reach; the SAM (1000 m) covers the berths from
            # 800-900 m inland and is the strike's real threat.
            ground("SamHarbour", "sam_harbour", RADAR_HARBOUR[0] + 600.0, RADAR_HARBOUR[1] - 150.0, 0.0),
            ground("RadarHarbour", "radar_harbour", *RADAR_HARBOUR, 0.0),
            ground("AaQuay", "aa_quay", hx + 500.0, hz + 200.0, 40.0),
            ground("AaMole", "aa_mole", coast_x(HARBOUR_Z + 700.0) + 60.0, HARBOUR_Z + 700.0, 30.0),
            area("AreaHarbour", "area_harbour", hx - 100.0, hz, 450.0),
        ], [("LanePatrol", "lane_patrol_curve", "lane_patrol", 1, LANE_PATROL)], SCENERY),
        iv.MapSpec("m15", "M15CliffsMap", "day_overcast", [
            player(-1650.0, 1750.0, 0.0),
            iv.air("SpawnBlueBombers", "spawn_blue_bombers", -1800.0, 1900.0, 0.0, 0),
            area("AreaFortress", "area_fortress", *FORT, 350.0),
            # The Red fighters wait on the bomber track (M8-62): they only see what their own radar sees.
            area("AreaIntercept", "area_intercept", -1650.0, 700.0, 350.0),
            ground("SamCape", "sam_cape", LIGHTHOUSE[0] + 150.0, LIGHTHOUSE[1] - 180.0, 0.0),
            ground("RadarCape", "radar_cape", *RADAR_CAPE, 0.0),
            # The harbour SAM covers the end of the bomber track from inland; the cape SAM the start.
            ground("SamHarbour", "sam_harbour", RADAR_HARBOUR[0] + 700.0, RADAR_HARBOUR[1] + 60.0, 0.0),
            ground("RadarHarbour", "radar_harbour", *RADAR_HARBOUR, 0.0),
            ground("AaHarbour", "aa_harbour", hx + 120.0, hz - 150.0, 40.0),
            ground("AaFort", "aa_fort", FORT[0] - 60.0, FORT[1] + 40.0, 60.0),
            air("SpawnRedWave1", "spawn_red_wave_1", -1950.0, -300.0, 160.0),
            air("SpawnRedWave2", "spawn_red_wave_2", 300.0, -1950.0, 200.0),
        ], [], SCENERY),
    ]


# --- Props -----------------------------------------------------------------------------------------


def ash_biome() -> bk.Biome:
    base = next(b for b in bk.BIOMES if b.key == "ash_coast")
    return bk.Biome(base.key, base.title, height, base.material, base.sky, base.sun, base.sun_color, base.sun_energy,
                    base.props, base.landmarks)


def world_layout() -> dict[str, list[bk.Instance]]:
    lay = bk.Layout(ash_biome(), random.Random(SEED))
    for line in ROADS:
        for x, z in gb.polyline_points(line, 40.0):
            lay.keepout.append((x, z, 12.0))
    lay.keepout += [(LIGHTHOUSE[0], LIGHTHOUSE[1], 60.0), (FORT[0], FORT[1], 170.0),
                    (port_mole().x, port_mole().z, 60.0)]
    lay.keepout += [(x, z, 50.0) for x, z in SHIP_BERTHS]
    hx, hz = QUAY
    for k, dz in enumerate((-150.0, -95.0, 95.0, 150.0)):  # quay furniture around the crane berth
        lay.add("containers", hx + 40.0, hz + dz, 90.0 if k % 2 else 0.0, 1.0, 7.0)
    for dz in (-70.0, 0.0, 70.0):
        lay.add("warehouse", hx + 110.0, hz + dz, 90.0, 1.0, 14.0)
    lay.add("harbour_crane", hx - 5.0, hz - 120.0, -90.0, 1.0, 5.0)
    lay.add("harbour_crane", hx - 5.0, hz + 125.0, -90.0, 1.0, 5.0)
    lay.keepout.append((hx + 60.0, hz, 190.0))
    for k, (dx, dz) in enumerate(((-150.0, -230.0), (-110.0, -260.0), (-200.0, 230.0), (-160.0, 260.0))):
        x, z = coast_x(hz + dz) + dx * 0.3, hz + dz
        if base_height(x, z) < 0.0:
            lay.add("fishing_boat", x, z, 40.0 * k + 15.0, 1.0, 0.0, 0.0)
    for k in range(12):  # fishing village on the cove's south shore
        x, z = coast_x(HARBOUR_Z + 290.0) + 140.0 + 30.0 * (k % 4), HARBOUR_Z + 300.0 + 26.0 * (k // 4)
        lay.add("fisher_hut", x, z, (k * 37.0) % 360.0, 1.0, 5.0)
        lay.keepout.append((x, z, 7.0))
    for k in range(10):  # jetties along the beach
        z = BEACH_Z - 380.0 + 85.0 * k
        lay.add("pier", coast_x(z) - 4.0, z, 90.0, 1.0, 0.0, 0.0)
    for k in range(24):  # buoys off the beach and the harbour mouth
        z = -1250.0 + 110.0 * k
        lay.add("buoy", coast_x(z) - 260.0 - 40.0 * math.sin(k * 1.3), z, 0.0, 1.0, 0.0, 0.0)
    for k in range(18):  # sea stacks off the cliff coast
        z = -2700.0 + 310.0 * k
        if cliffness(z) < 0.8:
            continue
        x = coast_x(z) - 60.0 - 50.0 * abs(math.sin(k * 2.1))
        lay.add("sea_stack", x, z, (k * 53.0) % 360.0, 1.0 + 0.3 * math.sin(k), 0.0, 0.0)
    fx, fz = FORT
    for k in range(8):  # fortress walls of bunkers and searchlights
        a = math.tau * k / 8.0
        lay.add("bunker", fx + 150.0 * math.cos(a), fz + 110.0 * math.sin(a), math.degrees(a) + 90.0, 1.2, 6.0)
    for k in range(4):
        a = math.tau * k / 4.0 + 0.4
        lay.add("searchlight", fx + 120.0 * math.cos(a), fz + 90.0 * math.sin(a), 0.0, 1.0, 2.0)
    for rx, rz in (RADAR_CAPE, RADAR_SOUTH, RADAR_HARBOUR, RADAR_NORTH):
        lay.keepout.append((rx, rz, 70.0))
    cliff_top: bk.Rule = lambda x, z, hh, s: hh > 14.0 and s < 0.25 and 25.0 < x - coast_x(z) < 90.0  # noqa: E731
    play = (-HALF_PLAY, -HALF_PLAY, HALF_PLAY, HALF_PLAY)
    lay.scatter("bunker", 14, cliff_top, 6.0, play, spacing=120.0)
    lay.scatter("searchlight", 8, cliff_top, 2.0, play, spacing=160.0)
    lay.scatter("sandbags", 30, lambda x, z, hh, s: hh > 3.0 and s < 0.2 and x - coast_x(z) < 160.0, 3.5, play)
    beach: bk.Rule = lambda x, z, hh, s: -0.4 < hh < 2.2 and s < 0.5 and abs(z - BEACH_Z) < BEACH_HALF  # noqa: E731
    lay.scatter("hedgehog", 110, beach, 1.6, (-1500.0, BEACH_Z - BEACH_HALF, -500.0, BEACH_Z + BEACH_HALF),
                spacing=12.0)
    lay.scatter("wire_fence", 40, lambda x, z, hh, s: 2.0 < hh < 8.0 and s < 0.4 and abs(z - BEACH_Z) < BEACH_HALF,
                5.0, (-1500.0, BEACH_Z - BEACH_HALF, -300.0, BEACH_Z + BEACH_HALF))
    edge = HALF_WORLD - 40.0
    lay.scatter("dune_grass", 260, lambda x, z, hh, s: 1.6 < hh < 20.0 and s < 0.35, 1.6, (-edge, -edge, 0.0, edge),
                scale=(0.8, 1.4), keep=False)
    lay.scatter("net_rack", 8, lambda x, z, hh, s: s < 0.2 and hh > 1.0, 3.0,
                (coast_x(HARBOUR_Z + 300.0) + 60.0, HARBOUR_Z + 260.0, coast_x(HARBOUR_Z + 300.0) + 260.0,
                 HARBOUR_Z + 420.0))
    inland: bk.Rule = lambda x, z, hh, s: hh > 16.0 and s < 0.3 and x - coast_x(z) > 90.0  # noqa: E731
    woods = 0
    while woods < 30:  # pine woods on the plateau
        cx, cz = lay.rng.uniform(-1200.0, edge - 150.0), lay.rng.uniform(-edge + 150.0, edge - 150.0)
        if cx - coast_x(cz) < 250.0 or not lay.free(cx, cz, 140.0):
            continue
        lay.scatter("coastal_pine", 20, inland, 3.0, (cx - 140.0, cz - 140.0, cx + 140.0, cz + 140.0), spacing=12.0,
                    scale=(0.8, 1.3))
        woods += 1
    lay.scatter("coastal_pine", 220, inland, 3.0, (-edge, -edge, edge, edge), spacing=16.0, scale=(0.8, 1.25))
    return lay.placed


def map_instances(spec: iv.MapSpec, world: dict[str, list[bk.Instance]]) -> dict[str, list[bk.Instance]]:
    keep_out = iv.marker_clearances(spec.markers)
    return {kind: [inst for inst in items if all(math.hypot(inst[0] - x, inst[2] - z) > r for x, z, r in keep_out)]
            for kind, items in world.items()}


PROP_KEYS = [key for key, _builder, _shadow in next(b for b in bk.BIOMES if b.key == "ash_coast").props]
SHADOW_KEYS = {key for key, _builder, shadow in next(b for b in bk.BIOMES if b.key == "ash_coast").props if shadow}


def chunk_path(ci: int, cj: int) -> str:
    return f"{TERRAIN_DIR}/env_neu_ash_coast_terrain_{ci}{cj}.glb"


def ash_site() -> iv.Site:
    return iv.Site("ash_coast", "ash", KIT, chunk_path, [("Roads", ROADS_GLB)], GROUND_MATERIAL, LIGHTING, height, bed,
                   PROP_KEYS, SHADOW_KEYS)


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for ci in range(CHUNKS):
        for cj in range(CHUNKS):
            stem = Path(chunk_path(ci, cj)).stem
            out[chunk_path(ci, cj)] = build_glb(stem, [Part("Ground", terrain_chunk(ci, cj))])
    out[ROADS_GLB] = build_glb(Path(ROADS_GLB).stem, [Part("Roads", roads_mesh())])
    for name, builder in UNIT_MODELS.items():
        base = f"assets/ground/red/{name}/gu_red_{name}"
        out[f"{base}.glb"] = build_glb(f"gu_red_{name}", [Part("Mesh", builder(False))])
        out[f"{base}_destroyed.glb"] = build_glb(f"gu_red_{name}_destroyed", [Part("Mesh", builder(True))])
    world = world_layout()
    site = ash_site()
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
