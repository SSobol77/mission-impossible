#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the Act II-IV biome kits: Iron Valley, Ash Coast and Red Citadel (M7-01).

Each kit follows docs/assets/11-art-bible.md §8 and docs/assets/15-mission-maps.md §2:
  * a terrain material set: the shared splat ground shader
    (`assets/env/shared/terrain/env_neu_biome_ground.gdshader`, four layers: base, patch, slope and
    cap, plus an optional sea below a water line) with one ShaderMaterial per biome, a sky and fog
    preset (Environment) and a 1 x 1 km sample terrain tile (<= 8,000 triangles);
  * 16 MultiMesh-friendly props (<= 300 triangles each, single palette material, origin on the
    ground) per biome;
  * landmarks (<= 8,000 triangles): iron rail bridge (Iron Valley), lighthouse cape and port mole
    (Ash Coast), mountain radar station (Red Citadel); the steel works and the citadel fortress come
    from `tools/sky_art.py` and are only placed, never rewritten;
  * one review scene per biome (`env_neu_<biome>_kit.tscn`): the sample tile with the biome
    material, every prop scattered by its placement rule (one `PropScatter` draw call per prop) and
    the landmarks, lit by the biome's sky preset. Act II-IV maps (M7-03..M7-05) reuse these pieces.

Props never use the palette cells that the shared palette shader treats as terrain or water (grass
except shade 2, field, earth shade 1, rock, both water slots, foam): that shader paints farmland and
the Act I river on those cells by model-space position (art bible §8).

Everything is deterministic, so `--check` verifies in CI that the committed files match the generator.

Usage:
  gen_biome_kits.py            write all files
  gen_biome_kits.py --check    exit 1 if a committed file differs from the generator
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

from gen_border_kit import (  # noqa: E402  (path set up above)
    CANVAS,
    GLASS,
    GRASS,
    IVORY,
    LEAF,
    NAVY,
    SHADE,
    SHADE2,
    SHADE3,
    SLATE,
    STONE,
    TILE,
    TIMBER,
    TINT,
    TINT2,
    TYRE,
    BRASS,
    CHAR,
    EARTH,
    WINE,
    _sun_basis,
    blob,
    gable_roof,
    pyramid,
    recolour,
    rings_solid,
    rotated_y,
    rotated_z,
    shaded_box,
)
from gen_placeholder_models import (  # noqa: E402
    METAL_DARK,
    METAL_LIGHT,
    RED_ACCENT,
    RED_DARK,
    RED_PRIMARY,
    Mesh,
    Part,
    Vec3,
    build_glb,
    cylinder_x,
    palette_uv,
    write_outputs,
)

INDUSTRY, INDUSTRY_DARK, SNOW = 14, 15, 16
SEED = 20261219
TILE_HALF = 500.0  # sample terrain tile: 1 x 1 km centred on the origin
TILE_CELLS = 60  # 60 x 60 quads = 7,200 triangles
SHADER_PATH = "assets/env/shared/terrain/env_neu_biome_ground.gdshader"

# Palette cells (colour, variant) that the shared palette shader paints as terrain or water
# (assets/palette/pal_neu_surface.gdshader: wet_surface, surface_finish). Props must avoid them.
FORBIDDEN_SLOTS = {9, 11, 12, 13, 30}  # field, rock, water, deep water, foam: every variant
FORBIDDEN_CELLS = {(8, v) for v in range(8) if v != SHADE2} | {(10, SHADE)}


def forbidden_cell(colour: int, variant: int) -> bool:
    return colour in FORBIDDEN_SLOTS or (colour, variant) in FORBIDDEN_CELLS


# ---------------------------------------------------------------------------------------------------
# Small mesh helpers


def cyl(m: Mesh, centre: Vec3, radius: float, height: float, sides: int, colour: int, variant: int = 0,
        top: float | None = None) -> None:
    """Upright (optionally tapered) cylinder with a flat top: 3 x `sides` triangles."""
    rings_solid(m, centre, [(0.0, radius), (height, radius if top is None else top)], sides, colour, variant)


def cone(m: Mesh, centre: Vec3, radius: float, height: float, sides: int, colour: int, variant: int = 0,
         phase: float = 0.0) -> None:
    """Closed cone (bottom disc + mantle): 2 x `sides` triangles."""
    rings_solid(m, centre, [(0.0, 0.0), (0.0, radius), (height, 0.0)], sides, colour, variant, phase)


def beam(m: Mesh, a: Vec3, b: Vec3, half: float, colour: int, variant: int = 0) -> None:
    """Square beam of half-width `half` from `a` to `b` in a vertical plane (12 triangles)."""
    dx, dy, dz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
    horizontal = math.hypot(dx, dz)
    length = math.sqrt(dx * dx + dy * dy + dz * dz)
    start = len(m.positions)
    shaded_box(m, (0.0, -half, -half), (length, half, half), colour, variant)
    rotated_z(m, start, math.atan2(dy, horizontal), (0.0, 0.0, 0.0))
    rotated_y(m, start, math.atan2(-dz, dx), (0.0, 0.0, 0.0))
    for k in range(start, len(m.positions)):
        x, y, z = m.positions[k]
        m.positions[k] = (x + a[0], y + a[1], z + a[2])


def quad_panel(m: Mesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, colour: int, variant: int, outward: Vec3) -> None:
    """Thin two-sided panel (flag, net, cloth): both faces, 4 triangles."""
    start = len(m.positions)
    m.quad(a, b, c, d, colour, None, outward)
    m.quad(a, b, c, d, colour, None, (-outward[0], -outward[1], -outward[2]))
    recolour(m, start, colour, variant)


def translate(m: Mesh, start: int, offset: Vec3) -> None:
    for k in range(start, len(m.positions)):
        x, y, z = m.positions[k]
        m.positions[k] = (x + offset[0], y + offset[1], z + offset[2])


def drum(m: Mesh, x: float, z: float, colour: int, variant: int, y: float = 0.0) -> None:
    cyl(m, (x, y, z), 0.32, 0.88, 7, colour, variant)


# ---------------------------------------------------------------------------------------------------
# Iron Valley props: industry, rail yards, workers' terraces, birch on the slag-grey slopes


def iron_chimney() -> Mesh:
    m = Mesh()
    shaded_box(m, (-2.6, -0.5, -2.6), (2.6, 3.0, 2.6), TILE, SHADE2)  # plinth
    rings_solid(m, (0.0, 3.0, 0.0), [(0.0, 2.1), (22.0, 1.35), (23.4, 1.6), (25.0, 1.6)], 8, TILE, SHADE)
    rings_solid(m, (0.0, 24.6, 0.0), [(0.0, 1.62), (0.6, 1.62)], 8, INDUSTRY_DARK, SHADE2)  # soot cap
    return m


def iron_slag_heap() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -1.0, 0.0), [(0.0, 15.0), (3.5, 11.5), (8.0, 5.0), (10.0, 0.0)], 9, INDUSTRY_DARK, SHADE)
    blob(m, (5.5, 1.4, 6.0), 4.0, 3.2, 6, INDUSTRY_DARK, SHADE3, 0.7)  # tipped load
    return m


def iron_coal_heap() -> Mesh:
    m = Mesh()
    blob(m, (0.0, 0.8, 0.0), 5.0, 3.0, 7, INDUSTRY_DARK, SHADE3, 0.2)
    blob(m, (3.5, 0.5, -1.5), 2.6, 1.8, 6, INDUSTRY_DARK, SHADE2, 1.3)
    return m


def iron_rail_track() -> Mesh:
    """20 m of standard-gauge track along Z, centred on the origin, on its ballast bed."""
    m = Mesh()
    rings = [(-2.4, 0.0), (-1.6, 0.45), (1.6, 0.45), (2.4, 0.0)]
    start = len(m.positions)
    for (xa, ya), (xb, yb) in zip(rings, rings[1:]):
        m.quad((xa, ya - 0.3, -10.0), (xb, yb - 0.3, -10.0), (xb, yb - 0.3, 10.0), (xa, ya - 0.3, 10.0), STONE,
               None, (0.0, 1.0, 0.0))
    recolour(m, start, STONE, SHADE2)
    for k in range(9):
        z = -9.0 + 2.25 * k
        shaded_box(m, (-1.3, 0.15, z - 0.14), (1.3, 0.3, z + 0.14), TIMBER, SHADE3)
    for x in (-0.72, 0.72):
        shaded_box(m, (x - 0.05, 0.3, -10.0), (x + 0.05, 0.46, 10.0), METAL_DARK, 0)
    return m


def iron_hopper_wagon() -> Mesh:
    m = Mesh()
    shaded_box(m, (-1.3, 0.75, -5.0), (1.3, 1.05, 5.0), METAL_DARK, SHADE)  # frame
    start = len(m.positions)
    for z0, z1 in ((-4.6, -0.2), (0.2, 4.6)):  # two hoppers: slanted ends
        mid = (z0 + z1) / 2
        a, b, c, d = (-1.4, 3.4, z0), (1.4, 3.4, z0), (1.4, 3.4, z1), (-1.4, 3.4, z1)
        e, f, g, h = (-1.4, 1.5, mid - 0.9), (1.4, 1.5, mid - 0.9), (1.4, 1.5, mid + 0.9), (-1.4, 1.5, mid + 0.9)
        m.quad(a, b, f, e, TILE, None, (0.0, 0.0, -1.0))
        m.quad(d, h, g, c, TILE, None, (0.0, 0.0, 1.0))
        m.quad(a, e, h, d, TILE, None, (-1.0, 0.0, 0.0))
        m.quad(b, c, g, f, TILE, None, (1.0, 0.0, 0.0))
        m.quad(e, f, g, h, TILE, None, (0.0, -1.0, 0.0))
    recolour(m, start, TILE, SHADE3)
    for z in (-3.6, -2.4, 2.4, 3.6):
        st = len(m.positions)
        cylinder_x(m, (0.0, 0.45, z), 0.45, 2.0, 6, TYRE)
        recolour(m, st, TYRE, 0)
    blob(m, (0.0, 3.2, -2.4), 1.3, 0.7, 6, INDUSTRY_DARK, SHADE3, 0.4)  # coal load
    blob(m, (0.0, 3.2, 2.4), 1.3, 0.7, 6, INDUSTRY_DARK, SHADE3, 1.1)
    return m


def iron_gantry_crane() -> Mesh:
    m = Mesh()
    for x in (-7.0, 7.0):
        for z in (-1.2, 1.2):
            shaded_box(m, (x - 0.3, 0.0, z - 0.3), (x + 0.3, 11.0, z + 0.3), INDUSTRY, SHADE)
        shaded_box(m, (x - 0.5, 0.0, -1.8), (x + 0.5, 0.6, 1.8), METAL_DARK, 0)  # bogie
    shaded_box(m, (-8.0, 11.0, -1.5), (8.0, 12.2, 1.5), BRASS, 0)  # bridge girder
    shaded_box(m, (1.0, 12.2, -1.3), (3.4, 13.6, 1.3), BRASS, SHADE)  # trolley
    shaded_box(m, (2.1, 6.2, -0.06), (2.3, 11.0, 0.06), METAL_DARK, SHADE2)  # hoist cable
    shaded_box(m, (1.6, 5.4, -0.5), (2.8, 6.2, 0.5), METAL_DARK, 0)  # hook block
    return m


def iron_power_pylon() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.5, 0.0), [(0.0, 2.6), (14.0, 0.9), (24.0, 0.55), (26.0, 0.0)], 4, METAL_LIGHT, SHADE,
                math.pi / 4)
    for y, half in ((16.0, 5.0), (20.5, 3.8)):
        shaded_box(m, (-half, y, -0.25), (half, y + 0.5, 0.25), METAL_LIGHT, SHADE)
        for x in (-half + 0.3, half - 0.3):
            shaded_box(m, (x - 0.12, y - 1.3, -0.12), (x + 0.12, y, 0.12), GLASS, TINT)  # insulators
    return m


def iron_pipe_rack() -> Mesh:
    """20 m pipe bridge along X."""
    m = Mesh()
    for x in (-9.0, 0.0, 9.0):
        for z in (-1.4, 1.4):
            shaded_box(m, (x - 0.2, -0.3, z - 0.2), (x + 0.2, 5.0, z + 0.2), INDUSTRY_DARK, 0)
        shaded_box(m, (x - 0.25, 5.0, -1.8), (x + 0.25, 5.4, 1.8), INDUSTRY_DARK, SHADE)
    for z, radius, colour, variant in ((-0.8, 0.55, INDUSTRY, TINT), (0.7, 0.4, TILE, SHADE3)):
        st = len(m.positions)
        cylinder_x(m, (0.0, 5.4 + radius, z), radius, 20.0, 6, colour)
        recolour(m, st, colour, variant)
    return m


def iron_storage_tank() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.3, 0.0), [(0.0, 6.2), (9.3, 6.2), (10.3, 4.6), (10.9, 0.0)], 12, INDUSTRY, TINT)
    shaded_box(m, (6.1, 0.0, -0.4), (6.5, 10.0, 0.4), METAL_DARK, 0)  # ladder cage
    shaded_box(m, (-6.6, 0.0, -0.3), (-6.1, 1.2, 0.3), INDUSTRY_DARK, 0)  # valve
    return m


def iron_row_houses() -> Mesh:
    """A terrace of four workers' houses, 24 m along X."""
    m = Mesh()
    shaded_box(m, (-12.0, 0.0, -4.0), (12.0, 6.5, 4.0), TILE, SHADE)
    gable_roof(m, -12.0, 12.0, -4.0, 4.0, 6.5, 3.0, SLATE, SHADE, TILE, SHADE)
    for k in range(4):
        x = -9.0 + 6.0 * k
        shaded_box(m, (x - 0.6, 0.0, 3.95), (x + 0.6, 2.4, 4.1), TIMBER, SHADE3)  # door
        shaded_box(m, (x + 1.2, 3.6, 3.95), (x + 2.4, 5.0, 4.1), GLASS, 0)  # window
        if k % 2 == 0:
            shaded_box(m, (x + 2.6, 8.0, -0.4), (x + 3.4, 10.6, 0.4), TILE, SHADE2)  # shared chimney
    return m


def iron_work_shed() -> Mesh:
    """Sawtooth-roof workshop, 18 x 12 m."""
    m = Mesh()
    shaded_box(m, (-9.0, 0.0, -6.0), (9.0, 5.5, 6.0), INDUSTRY, 0)
    for k in range(3):  # slopes rise toward -Z, glazed north lights face -Z
        z0, z1 = -6.0 + 4.0 * k, -2.0 + 4.0 * k
        a, b = (-9.0, 5.5, z1), (9.0, 5.5, z1)
        c, d = (9.0, 8.0, z0), (-9.0, 8.0, z0)
        m.quad(a, b, c, d, SLATE, None, (0.0, 1.0, 1.0))
        m.quad((-9.0, 5.5, z0), d, c, (9.0, 5.5, z0), GLASS, None, (0.0, 0.0, -1.0))
        m.tri((-9.0, 5.5, z0), (-9.0, 5.5, z1), d, INDUSTRY, None, (-1.0, 0.0, 0.0))
        m.tri((9.0, 5.5, z0), (9.0, 5.5, z1), c, INDUSTRY, None, (1.0, 0.0, 0.0))
    shaded_box(m, (-3.0, 0.0, 5.95), (3.0, 4.5, 6.15), INDUSTRY_DARK, SHADE)  # rolling door
    return m


def iron_oil_drums() -> Mesh:
    m = Mesh()
    for k, (x, z) in enumerate(((0.0, 0.0), (0.7, 0.1), (1.4, -0.1), (0.3, 0.7), (1.0, 0.75), (2.4, 0.5))):
        drum(m, x, z, (RED_DARK, INDUSTRY_DARK, METAL_DARK)[k % 3], 0)
    drum(m, 0.35, 0.05, INDUSTRY_DARK, SHADE, 0.88)  # stacked
    return m


def iron_pallets() -> Mesh:
    m = Mesh()
    shaded_box(m, (-1.2, 0.0, -0.8), (1.2, 0.15, 0.8), TIMBER, SHADE)
    shaded_box(m, (-1.1, 0.15, -0.7), (1.1, 1.1, 0.7), CANVAS, SHADE)  # sacks
    shaded_box(m, (1.5, 0.0, -0.8), (3.9, 0.15, 0.8), TIMBER, SHADE)
    shaded_box(m, (1.6, 0.15, -0.7), (3.8, 0.75, 0.7), METAL_DARK, SHADE)  # steel billets
    shaded_box(m, (0.0, 1.1, -0.6), (1.0, 1.7, 0.4), TIMBER, TINT)
    return m


def iron_birch() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 0.22), (7.0, 0.12)], 5, IVORY, SHADE)  # white bark
    blob(m, (0.0, 7.6, 0.0), 2.0, 5.0, 6, LEAF, 0, 0.5)
    blob(m, (0.9, 5.6, 0.6), 1.4, 2.8, 6, LEAF, TINT2, 1.4)
    return m


def iron_dead_tree() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 0.32), (6.5, 0.14)], 5, TIMBER, CHAR)
    for (bx, by, bz), (ex, ey, ez) in (((0.0, 3.0, 0.0), (2.0, 5.2, 0.6)), ((0.0, 4.2, 0.0), (-1.7, 6.4, -0.4)),
                                       ((0.0, 5.2, 0.0), (0.5, 7.2, -1.4))):
        beam(m, (bx, by, bz), (ex, ey, ez), 0.08, TIMBER, CHAR)
    return m


def iron_water_tower() -> Mesh:
    m = Mesh()
    for x in (-2.2, 2.2):
        for z in (-2.2, 2.2):
            shaded_box(m, (x - 0.22, -0.3, z - 0.22), (x + 0.22, 12.0, z + 0.22), METAL_DARK, SHADE)
    shaded_box(m, (-2.4, 5.8, -0.1), (2.4, 6.1, 0.1), METAL_DARK, SHADE2)
    shaded_box(m, (-0.1, 5.8, -2.4), (0.1, 6.1, 2.4), METAL_DARK, SHADE2)
    cyl(m, (0.0, 12.0, 0.0), 3.4, 5.0, 10, INDUSTRY, SHADE)
    cone(m, (0.0, 17.0, 0.0), 3.6, 1.8, 10, SLATE, SHADE)
    return m


# ---------------------------------------------------------------------------------------------------
# Ash Coast props: coastal defences, fishing harbour, dunes


def ash_bunker() -> Mesh:
    m = Mesh()
    start = len(m.positions)
    a, b, c, d = (-5.0, 0.0, -4.0), (5.0, 0.0, -4.0), (5.0, 0.0, 4.0), (-5.0, 0.0, 4.0)
    e, f, g, h = (-4.2, 3.0, -3.2), (4.2, 3.0, -3.2), (4.2, 3.0, 4.0), (-4.2, 3.0, 4.0)
    m.quad(a, b, f, e, STONE, None, (0.0, 0.4, -1.0))  # sloped seaward face (-Z)
    m.quad(b, c, g, f, STONE, None, (1.0, 0.3, 0.0))
    m.quad(d, a, e, h, STONE, None, (-1.0, 0.3, 0.0))
    m.quad(c, d, h, g, STONE, None, (0.0, 0.0, 1.0))
    m.quad(e, f, g, h, STONE, None, (0.0, 1.0, 0.0))
    recolour(m, start, STONE, SHADE)
    shaded_box(m, (-3.0, 1.5, -3.9), (3.0, 2.2, -3.5), TYRE, 0)  # embrasure
    shaded_box(m, (-0.8, 0.0, 3.95), (0.8, 2.2, 4.15), METAL_DARK, SHADE)  # rear door
    blob(m, (3.8, 3.0, 2.0), 1.6, 0.8, 6, CANVAS, SHADE2, 0.3)  # sand drift on the roof
    return m


def ash_hedgehog() -> Mesh:
    """Czech hedgehog: three crossed steel angles."""
    m = Mesh()
    for k in range(3):
        yaw = math.tau * k / 3
        c, s = math.cos(yaw), math.sin(yaw)
        beam(m, (-1.0 * c, 0.0, 1.0 * s), (1.0 * c, 1.8, -1.0 * s), 0.09, METAL_DARK, SHADE)
    return m


def ash_sandbags() -> Mesh:
    """Curved sandbag wall, two courses."""
    m = Mesh()
    for course, (y, offset) in enumerate(((0.0, 0.0), (0.42, 0.5))):
        for k in range(6 - course):
            angle = math.radians(-50.0 + 20.0 * (k + offset))
            x, z = 3.0 * math.sin(angle), -3.0 * math.cos(angle) + 3.0
            start = len(m.positions)
            shaded_box(m, (-0.5, y, -0.25), (0.5, y + 0.42, 0.25), CANVAS, SHADE if (k + course) % 2 else SHADE2)
            rotated_y(m, start, -angle)
            translate(m, start, (x, 0.0, z))
    return m


def ash_pier() -> Mesh:
    """Timber jetty 30 m long, running from the origin toward -Z, deck 1.6 m above sea level."""
    m = Mesh()
    shaded_box(m, (-1.8, 1.4, -30.0), (1.8, 1.65, 0.0), TIMBER, 0)
    for z in (-29.0, -22.0, -15.0, -8.0):
        for x in (-1.6, 1.6):
            shaded_box(m, (x - 0.18, -2.0, z - 0.18), (x + 0.18, 1.4, z + 0.18), TIMBER, SHADE3)
    for x in (-1.5, 1.5):
        cyl(m, (x, 1.65, -29.2), 0.18, 0.6, 6, METAL_DARK, 0)  # bollards
    return m


def ash_net_rack() -> Mesh:
    m = Mesh()
    for x in (-3.0, 0.0, 3.0):
        shaded_box(m, (x - 0.08, -0.3, -0.08), (x + 0.08, 2.4, 0.08), TIMBER, SHADE2)
    shaded_box(m, (-3.1, 2.3, -0.06), (3.1, 2.42, 0.06), TIMBER, SHADE2)
    quad_panel(m, (-2.9, 2.3, 0.1), (2.9, 2.3, 0.1), (2.9, 0.6, 0.5), (-2.9, 0.6, 0.5), NAVY, TINT, (0.0, 0.2, 1.0))
    return m


def ash_fishing_boat() -> Mesh:
    """Boat 9 m long, bow toward -Z, waterline at y = 0."""
    m = Mesh()
    start = len(m.positions)
    deck = [(0.0, 1.2, -4.8), (1.4, 1.2, -2.5), (1.5, 1.1, 2.0), (1.1, 1.1, 4.2), (-1.1, 1.1, 4.2), (-1.5, 1.1, 2.0),
            (-1.4, 1.2, -2.5)]
    keel = [(0.0, -0.3, -4.2), (0.7, -0.5, -2.2), (0.8, -0.5, 2.0), (0.6, -0.3, 4.0), (-0.6, -0.3, 4.0),
            (-0.8, -0.5, 2.0), (-0.7, -0.5, -2.2)]
    n = len(deck)
    for k in range(n):
        j = (k + 1) % n
        out = ((deck[k][0] + deck[j][0]) / 2, 0.0, (deck[k][2] + deck[j][2]) / 2)
        m.quad(deck[k], deck[j], keel[j], keel[k], IVORY, None, out)
    recolour(m, start, IVORY, SHADE)
    start = len(m.positions)
    for k in range(1, n - 1):
        m.tri(deck[0], deck[k], deck[k + 1], TIMBER, None, (0.0, 1.0, 0.0))
    recolour(m, start, TIMBER, TINT)
    shaded_box(m, (-0.9, 1.1, 0.6), (0.9, 2.9, 2.8), IVORY, 0)  # wheelhouse
    shaded_box(m, (-1.0, 2.9, 0.5), (1.0, 3.1, 2.9), NAVY, 0)
    shaded_box(m, (-0.8, 2.1, 0.55), (0.8, 2.6, 0.6), GLASS, 0)
    shaded_box(m, (-0.07, 1.2, -2.2), (0.07, 6.5, -2.0), TIMBER, SHADE2)  # mast
    shaded_box(m, (-1.52, 0.7, -2.5), (1.52, 0.95, 2.0), NAVY, SHADE)  # rubbing strake
    return m


def ash_buoy() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 0.0), (0.0, 0.7), (0.8, 0.8), (1.2, 0.5)], 8, RED_PRIMARY, 0)
    cyl(m, (0.0, 0.8, 0.0), 0.12, 2.2, 5, METAL_DARK, 0)
    cyl(m, (0.0, 2.6, 0.0), 0.3, 0.5, 6, IVORY, 0)
    cyl(m, (0.0, 3.1, 0.0), 0.16, 0.3, 6, GLASS, TINT2)  # light
    return m


def ash_harbour_crane() -> Mesh:
    m = Mesh()
    for x in (-3.0, 3.0):
        for z in (-3.0, 3.0):
            shaded_box(m, (x - 0.35, 0.0, z - 0.35), (x + 0.35, 8.0, z + 0.35), BRASS, SHADE)
    shaded_box(m, (-3.4, 8.0, -3.4), (3.4, 9.0, 3.4), BRASS, SHADE)  # portal
    cyl(m, (0.0, 9.0, 0.0), 1.6, 6.0, 8, BRASS, 0)  # slewing tower
    shaded_box(m, (-1.7, 15.0, -1.6), (1.7, 18.0, 2.0), BRASS, 0)  # machine house
    shaded_box(m, (-1.0, 15.6, 2.0), (1.0, 17.4, 4.2), METAL_DARK, 0)  # counterweight
    shaded_box(m, (-0.9, 16.4, -1.65), (0.9, 17.3, -1.55), GLASS, 0)
    beam(m, (0.0, 16.5, -1.6), (0.0, 25.0, -19.0), 0.45, BRASS, TINT)  # jib
    shaded_box(m, (-0.05, 12.0, -18.9), (0.05, 24.8, -18.7), METAL_DARK, SHADE2)  # rope
    shaded_box(m, (-0.4, 11.4, -19.2), (0.4, 12.0, -18.4), METAL_DARK, 0)
    return m


def ash_containers() -> Mesh:
    m = Mesh()
    for (x, y, z, colour, variant) in ((0.0, 0.0, 0.0, TILE, SHADE), (0.0, 0.0, 2.6, NAVY, TINT),
                                       (0.0, 2.6, 1.3, WINE, 0), (0.0, 0.0, 5.2, INDUSTRY, 0)):
        shaded_box(m, (x - 6.0, y, z - 1.2), (x + 6.0, y + 2.55, z + 1.2), colour, variant)
        shaded_box(m, (x + 5.95, y + 0.2, z - 1.0), (x + 6.05, y + 2.35, z + 1.0), colour, SHADE2)  # doors
    return m


def ash_fisher_hut() -> Mesh:
    m = Mesh()
    shaded_box(m, (-3.5, 0.0, -2.5), (3.5, 3.0, 2.5), IVORY, TINT)  # whitewashed
    shaded_box(m, (-3.6, 0.0, -2.6), (3.6, 0.5, 2.6), STONE, SHADE)
    gable_roof(m, -3.5, 3.5, -2.5, 2.5, 3.0, 1.8, TILE, 0, IVORY, TINT)
    shaded_box(m, (-0.5, 0.0, 2.45), (0.5, 2.0, 2.6), NAVY, 0)
    shaded_box(m, (1.4, 1.2, 2.45), (2.4, 2.1, 2.6), NAVY, TINT)
    shaded_box(m, (2.2, 3.4, -0.3), (2.8, 5.2, 0.3), STONE, 0)
    return m


def ash_dune_grass() -> Mesh:
    m = Mesh()
    rng = random.Random(7)
    for _k in range(9):
        x, z = rng.uniform(-1.6, 1.6), rng.uniform(-1.6, 1.6)
        pyramid(m, x, z, rng.uniform(0.25, 0.4), -0.1, rng.uniform(0.7, 1.3), GRASS, SHADE2)
    return m


def ash_sea_stack() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -3.0, 0.0), [(0.0, 7.5), (6.0, 6.0), (13.0, 4.6), (17.0, 3.0), (18.0, 0.0)], 7, STONE,
                SHADE2, 0.4)
    blob(m, (4.5, 0.5, 3.0), 3.6, 6.0, 6, STONE, SHADE3, 1.2)
    cone(m, (-0.4, 14.6, 0.3), 2.6, 1.2, 6, IVORY, TINT)  # guano cap
    return m


def ash_coastal_pine() -> Mesh:
    """Wind-bent umbrella pine."""
    m = Mesh()
    beam(m, (0.0, -0.4, 0.0), (1.6, 6.5, 0.4), 0.22, TIMBER, SHADE2)
    beam(m, (1.6, 6.5, 0.4), (2.6, 8.4, 0.6), 0.16, TIMBER, SHADE2)
    blob(m, (2.4, 9.0, 0.5), 3.8, 2.2, 7, LEAF, SHADE, 0.6)
    blob(m, (0.6, 8.2, -0.8), 2.2, 1.5, 6, LEAF, SHADE2, 1.6)
    return m


def ash_wire_fence() -> Mesh:
    """10 m of barbed-wire entanglement on crossed posts, along X."""
    m = Mesh()
    for x in (-4.5, -1.5, 1.5, 4.5):
        beam(m, (x - 0.5, 0.0, -0.3), (x + 0.5, 1.5, 0.3), 0.05, TIMBER, SHADE3)
        beam(m, (x + 0.5, 0.0, -0.3), (x - 0.5, 1.5, 0.3), 0.05, TIMBER, SHADE3)
    for y, z in ((0.5, -0.3), (1.0, 0.0), (1.4, 0.3)):
        shaded_box(m, (-5.0, y - 0.02, z - 0.02), (5.0, y + 0.02, z + 0.02), METAL_DARK, 0)
    return m


def ash_searchlight() -> Mesh:
    m = Mesh()
    cyl(m, (0.0, 0.0, 0.0), 1.1, 0.6, 8, STONE, SHADE)
    shaded_box(m, (-0.7, 0.6, -0.1), (-0.55, 1.8, 0.1), METAL_DARK, 0)  # yoke
    shaded_box(m, (0.55, 0.6, -0.1), (0.7, 1.8, 0.1), METAL_DARK, 0)
    start = len(m.positions)
    rings_solid(m, (0.0, 0.0, 0.0), [(-0.6, 0.0), (-0.6, 0.55), (0.6, 0.55), (0.6, 0.0)], 8, METAL_DARK, 0)
    rings_solid(m, (0.0, 0.62, 0.0), [(0.0, 0.48), (0.04, 0.48)], 8, GLASS, TINT2)
    # Lay the drum on its side, lens toward -Z, raised 25 degrees.
    for k in range(start, len(m.positions)):
        x, y, z = m.positions[k]
        nx, ny, nz = m.normals[k]
        m.positions[k] = (x, z, -y)
        m.normals[k] = (nx, nz, -ny)
    pivot = (0.0, 0.0, 0.0)
    for k in range(start, len(m.positions)):  # tilt up about X
        x, y, z = m.positions[k]
        nx, ny, nz = m.normals[k]
        a = math.radians(25.0)
        m.positions[k] = (x, pivot[1] + y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a))
        m.normals[k] = (nx, ny * math.cos(a) - nz * math.sin(a), ny * math.sin(a) + nz * math.cos(a))
    translate(m, start, (0.0, 1.5, 0.0))
    return m


def ash_warehouse() -> Mesh:
    m = Mesh()
    shaded_box(m, (-12.0, 0.0, -7.0), (12.0, 7.0, 7.0), INDUSTRY, TINT)
    gable_roof(m, -12.0, 12.0, -7.0, 7.0, 7.0, 2.4, SLATE, 0, INDUSTRY, TINT, 0.5, True)
    for x in (-6.0, 0.0, 6.0):
        shaded_box(m, (x - 2.0, 0.0, 6.95), (x + 2.0, 4.6, 7.15), NAVY, SHADE)
    shaded_box(m, (-12.1, 0.0, -7.1), (12.1, 0.8, 7.1), STONE, SHADE)
    return m


# ---------------------------------------------------------------------------------------------------
# Red Citadel props: alpine forest, scree, Red fortifications and air defence


def _pine(snow: bool) -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.4, 0.0), [(0.0, 0.3), (3.0, 0.22)], 5, TIMBER, SHADE3)
    for k, (y, r, h) in enumerate(((2.2, 3.0, 4.6), (5.0, 2.3, 4.0), (7.6, 1.5, 3.6))):
        colour, variant = (SNOW, 0) if snow and k == 2 else (GRASS, SHADE2)
        cone(m, (0.0, y, 0.0), r, h, 7, colour, variant, 0.3 * k)
        if snow and k < 2:
            rings_solid(m, (0.0, y + 0.55 * h, 0.0), [(0.0, 0.48 * r), (0.2, 0.42 * r), (0.45 * h, 0.0)], 7, SNOW, 0,
                        0.3 * k)
    return m


def cit_pine() -> Mesh:
    return _pine(False)


def cit_snow_pine() -> Mesh:
    return _pine(True)


def cit_boulder() -> Mesh:
    m = Mesh()
    blob(m, (0.0, 0.9, 0.0), 2.4, 2.6, 6, STONE, SHADE, 0.4)
    blob(m, (1.6, 0.5, 1.0), 1.5, 1.6, 5, STONE, SHADE2, 1.1)
    cone(m, (-0.3, 2.05, -0.2), 1.3, 0.35, 6, SNOW, 0, 0.4)  # snow crust
    return m


def cit_scree() -> Mesh:
    m = Mesh()
    rng = random.Random(11)
    for _k in range(14):
        x, z = rng.uniform(-3.5, 3.5), rng.uniform(-3.5, 3.5)
        pyramid(m, x, z, rng.uniform(0.3, 0.8), -0.2, rng.uniform(0.4, 1.0), STONE, (SHADE, SHADE2, SHADE3)[_k % 3])
    return m


def cit_fort_wall() -> Mesh:
    """12 m wall section along X with a crenellated parapet."""
    m = Mesh()
    shaded_box(m, (-6.0, -1.0, -1.6), (6.0, 6.0, 1.6), STONE, SHADE)
    shaded_box(m, (-6.0, 6.0, -1.6), (6.0, 6.5, -0.9), STONE, SHADE2)  # walkway lip
    for k in range(6):
        x = -5.5 + 2.2 * k
        shaded_box(m, (x - 0.55, 6.0, 0.9), (x + 0.55, 7.4, 1.6), STONE, SHADE)  # merlons (outer face +Z)
    shaded_box(m, (-6.05, 2.0, 1.55), (6.05, 2.4, 1.7), RED_DARK, 0)  # Red band
    return m


def cit_watchtower() -> Mesh:
    m = Mesh()
    for x in (-1.8, 1.8):
        for z in (-1.8, 1.8):
            beam(m, (x * 1.3, -0.4, z * 1.3), (x, 8.0, z), 0.16, TIMBER, SHADE2)
    shaded_box(m, (-2.3, 8.0, -2.3), (2.3, 8.3, 2.3), TIMBER, SHADE)
    shaded_box(m, (-2.2, 8.3, -2.2), (2.2, 9.3, 2.2), TIMBER, 0)
    for x in (-2.1, 2.1):
        shaded_box(m, (x - 0.1, 9.3, -2.1), (x + 0.1, 10.8, 2.1 if x > 0 else -1.9), TIMBER, SHADE2)
    pyramid(m, 0.0, 0.0, 2.8, 10.8, 1.8, RED_PRIMARY, SHADE)
    pyramid(m, 0.0, 0.0, 2.8, 10.82, 1.6, SNOW, 0)
    return m


def cit_sam_pit() -> Mesh:
    """Empty launcher revetment under a camouflage net (gameplay SAM sites are separate units)."""
    m = Mesh()
    rings_solid(m, (0.0, -0.6, 0.0), [(0.0, 10.0), (2.4, 7.6), (2.4, 6.6)], 10, EARTH, SHADE2)
    shaded_box(m, (-6.8, -0.2, -6.8), (6.8, 1.0, 6.8), STONE, SHADE2)  # floor slab inside the ring
    shaded_box(m, (-1.5, 1.0, -2.5), (1.5, 1.7, 2.5), METAL_DARK, SHADE)  # launcher cradle
    for x in (-3.0, 3.0):
        cyl(m, (x, 1.0, 4.0), 0.12, 3.0, 4, METAL_DARK, 0)  # net poles
    quad_panel(m, (-5.0, 3.6, 4.5), (5.0, 3.6, 4.5), (5.0, 2.6, -4.5), (-5.0, 2.6, -4.5), CANVAS, SHADE3,
               (0.0, 1.0, 0.0))
    return m


def cit_radar_dome() -> Mesh:
    m = Mesh()
    shaded_box(m, (-3.4, -0.5, -3.4), (3.4, 3.0, 3.4), SLATE, 0)
    rings_solid(m, (0.0, 3.0, 0.0), [(0.0, 3.2), (1.5, 2.9), (2.6, 2.1), (3.2, 0.0)], 10, IVORY, 0)
    shaded_box(m, (-0.6, 0.0, 3.35), (0.6, 2.0, 3.5), RED_DARK, 0)
    return m


def cit_tunnel_portal() -> Mesh:
    """Concrete tunnel mouth facing +Z, set into a slope (the back is buried)."""
    m = Mesh()
    shaded_box(m, (-6.0, -1.0, -1.0), (-3.5, 7.0, 1.0), STONE, TINT)
    shaded_box(m, (3.5, -1.0, -1.0), (6.0, 7.0, 1.0), STONE, TINT)
    shaded_box(m, (-6.0, 5.0, -1.0), (6.0, 7.0, 1.0), STONE, TINT)
    shaded_box(m, (-3.5, -0.2, -1.0), (3.5, 5.0, -0.6), TYRE, 0)  # dark mouth
    shaded_box(m, (-6.5, 7.0, -1.2), (6.5, 7.5, 1.3), STONE, SHADE)
    shaded_box(m, (-3.0, 5.4, 1.0), (3.0, 6.4, 1.1), RED_PRIMARY, 0)  # Red marking
    start = len(m.positions)  # earth fill behind the portal
    m.quad((-6.0, 7.0, -1.0), (6.0, 7.0, -1.0), (8.0, -1.0, -10.0), (-8.0, -1.0, -10.0), EARTH, None, (0.0, 1.0, -0.5))
    recolour(m, start, EARTH, SHADE2)
    return m


def cit_pillbox() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.5, 0.0), [(0.0, 3.4), (2.2, 3.2)], 6, STONE, SHADE)
    rings_solid(m, (0.0, 1.0, 0.0), [(0.0, 3.25), (0.4, 3.25)], 6, TYRE, 0)  # firing slit band
    rings_solid(m, (0.0, 1.4, 0.0), [(0.0, 3.25), (0.9, 3.4), (1.3, 0.0)], 6, STONE, TINT)  # roof slab
    cone(m, (0.0, 2.55, 0.0), 2.5, 0.35, 6, SNOW, 0)
    return m


def cit_barracks() -> Mesh:
    m = Mesh()
    shaded_box(m, (-10.0, -0.5, -4.0), (10.0, 3.6, 4.0), TIMBER, SHADE)
    gable_roof(m, -10.0, 10.0, -4.0, 4.0, 3.6, 2.2, SNOW, 0, TIMBER, SHADE)
    for x in (-6.0, -2.0, 2.0, 6.0):
        shaded_box(m, (x - 0.6, 1.4, 3.95), (x + 0.6, 2.4, 4.1), GLASS, 0)
    shaded_box(m, (8.0, 0.0, 3.95), (9.2, 2.3, 4.1), RED_DARK, 0)
    shaded_box(m, (-7.0, 5.0, -0.4), (-6.2, 6.6, 0.4), STONE, SHADE)  # stove pipe
    return m


def cit_fuel_drums() -> Mesh:
    m = Mesh()
    for k, (x, z) in enumerate(((0.0, 0.0), (0.7, 0.0), (1.4, 0.0), (2.1, 0.0), (0.35, 0.65), (1.05, 0.65),
                                (1.75, 0.65))):
        drum(m, x, z, RED_PRIMARY if k % 3 else RED_DARK, SHADE)
    shaded_box(m, (-0.5, 0.0, 1.2), (2.6, 0.12, 1.6), TIMBER, SHADE2)
    blob(m, (1.0, 0.92, 0.3), 1.4, 0.3, 6, SNOW, 0, 0.2)  # snow on the lids
    return m


def cit_antenna_mast() -> Mesh:
    m = Mesh()
    rings_solid(m, (0.0, -0.3, 0.0), [(0.0, 0.7), (18.0, 0.18)], 3, METAL_LIGHT, SHADE)
    for y in (6.0, 12.0, 17.0):
        shaded_box(m, (-1.2, y, -0.05), (1.2, y + 0.12, 0.05), METAL_LIGHT, 0)
    cyl(m, (0.0, 18.0, 0.0), 0.08, 2.0, 4, RED_PRIMARY, 0)
    shaded_box(m, (-1.5, -0.3, -1.0), (1.5, 2.2, 1.0), SLATE, 0)  # equipment hut
    pyramid(m, 0.0, 0.0, 1.6, 2.2, 0.6, SNOW, 0)
    return m


def cit_dragons_teeth() -> Mesh:
    m = Mesh()
    for k in range(6):
        x = -6.25 + 2.5 * k
        z = 0.9 if k % 2 else -0.9
        rings_solid(m, (x, -0.3, z), [(0.0, 0.95), (1.4, 0.35), (1.5, 0.0)], 4, STONE, TINT, math.pi / 4)
    return m


def cit_flag_pole() -> Mesh:
    m = Mesh()
    cyl(m, (0.0, -0.3, 0.0), 0.1, 10.3, 5, METAL_LIGHT, 0)
    quad_panel(m, (0.1, 9.8, 0.0), (3.4, 9.6, 0.3), (3.4, 7.8, 0.3), (0.1, 7.9, 0.0), RED_PRIMARY, 0,
               (0.0, 0.0, 1.0))
    quad_panel(m, (1.2, 9.25, 0.12), (2.2, 8.85, 0.22), (2.2, 8.65, 0.22), (1.2, 9.05, 0.12), RED_ACCENT, 0,
               (0.0, 0.0, 1.0))  # chevron stripe
    cyl(m, (0.0, -0.3, 0.0), 0.6, 0.6, 6, STONE, SHADE)
    return m


def cit_ammo_bunker() -> Mesh:
    """Earth-covered magazine with a concrete headwall facing +Z."""
    m = Mesh()
    rings_solid(m, (0.0, -0.8, -1.0), [(0.0, 6.0), (2.5, 4.6), (4.2, 2.4), (4.8, 0.0)], 8, EARTH, SHADE2)
    shaded_box(m, (-3.0, -0.5, 3.6), (3.0, 3.0, 4.6), STONE, TINT)
    shaded_box(m, (-1.3, 0.0, 4.55), (1.3, 2.3, 4.7), METAL_DARK, SHADE)
    cone(m, (0.0, 2.9, -1.0), 3.2, 1.0, 8, SNOW, 0)
    return m


# ---------------------------------------------------------------------------------------------------
# Landmarks (<= 8,000 triangles)


def iron_rail_bridge() -> Mesh:
    """Three-span through-truss rail bridge, 150 m along Z, deck top at y = 0 (the rail level)."""
    m = Mesh()
    span, panels, height, half_w = 50.0, 8, 9.0, 3.4
    for s in range(3):
        z0 = -75.0 + span * s
        step = span / panels
        for side in (-half_w, half_w):
            beam(m, (side, 0.0, z0), (side, 0.0, z0 + span), 0.3, TILE, SHADE3)  # bottom chord
            beam(m, (side, height, z0 + step), (side, height, z0 + span - step), 0.3, TILE, SHADE3)  # top chord
            beam(m, (side, 0.0, z0), (side, height, z0 + step), 0.28, TILE, SHADE3)  # end posts
            beam(m, (side, 0.0, z0 + span), (side, height, z0 + span - step), 0.28, TILE, SHADE3)
            for p in range(1, panels):
                z = z0 + step * p
                beam(m, (side, 0.0, z), (side, height, z), 0.18, TILE, SHADE3)
                if p < panels - 1:
                    zz = z + step if p >= panels // 2 else z
                    za = z if p >= panels // 2 else z + step
                    beam(m, (side, 0.0, za), (side, height, zz), 0.14, TILE, SHADE3)  # diagonals
        for p in range(1, panels):
            z = z0 + step * p
            shaded_box(m, (-half_w, height - 0.2, z - 0.15), (half_w, height + 0.1, z + 0.15), TILE, SHADE3)
        shaded_box(m, (-half_w - 0.3, -1.0, z0), (half_w + 0.3, -0.25, z0 + span), INDUSTRY_DARK, SHADE)  # deck
    for x in (-0.72, 0.72):
        shaded_box(m, (x - 0.05, -0.25, -75.0), (x + 0.05, 0.0, 75.0), METAL_DARK, 0)
    for z in (-25.0, 25.0):  # masonry piers down into the ravine
        rings_solid(m, (0.0, -24.0, z), [(0.0, 6.0), (22.0, 4.6), (23.0, 5.0)], 8, STONE, SHADE, math.pi / 8)
    for z in (-75.0, 75.0):  # abutments
        shaded_box(m, (-6.0, -12.0, z - 4.0 if z < 0 else z), (6.0, -0.9, z if z < 0 else z + 4.0), STONE, SHADE)
    return m


def ash_lighthouse_cape() -> Mesh:
    """Lighthouse, keeper's cottage and boundary wall on a rock outcrop (sits on the cape's crest)."""
    m = Mesh()
    rings_solid(m, (0.0, -6.0, 0.0), [(0.0, 26.0), (4.0, 22.0), (6.5, 15.0), (7.2, 0.0)], 12, STONE, SHADE2, 0.2)
    blob(m, (-14.0, -1.0, 10.0), 8.0, 7.0, 8, STONE, SHADE3, 0.9)
    blob(m, (12.0, -1.5, -12.0), 9.0, 6.0, 8, STONE, SHADE, 1.7)
    tower = [(0.0, 4.2), (6.0, 3.9), (12.0, 3.5), (18.0, 3.1), (24.0, 2.8)]
    for k, ((ya, ra), (yb, rb)) in enumerate(zip(tower, tower[1:])):
        colour, variant = (IVORY, 0) if k % 2 == 0 else (TILE, 0)
        rings_solid(m, (0.0, 1.2 + ya, 0.0), [(0.0, ra), (yb - ya, rb)], 12, colour, variant)
    rings_solid(m, (0.0, 25.2, 0.0), [(0.0, 3.6), (0.5, 3.6)], 12, METAL_DARK, 0)  # gallery
    rings_solid(m, (0.0, 25.7, 0.0), [(0.0, 2.0), (3.0, 2.0)], 8, GLASS, TINT2)  # lantern
    rings_solid(m, (0.0, 28.7, 0.0), [(0.0, 2.3), (1.4, 0.8), (2.2, 0.0)], 8, RED_DARK, 0)
    shaded_box(m, (5.0, 1.2, -4.0), (13.0, 5.4, 3.0), IVORY, TINT)  # keeper's cottage
    gable_roof(m, 5.0, 13.0, -4.0, 3.0, 5.4, 2.4, TILE, 0, IVORY, TINT)
    shaded_box(m, (8.2, 1.2, 2.95), (9.4, 3.4, 3.1), NAVY, 0)
    shaded_box(m, (11.0, 7.0, -1.0), (11.8, 9.0, -0.2), STONE, 0)
    for (xa, za), (xb, zb) in (((-12.0, -10.0), (16.0, -10.0)), ((16.0, -10.0), (16.0, 8.0)),
                               ((16.0, 8.0), (-12.0, 8.0))):
        beam(m, (xa, 1.2, za), (xb, 1.2, zb), 0.35, IVORY, SHADE)  # whitewashed wall
    return m


def ash_port_mole() -> Mesh:
    """L-shaped breakwater with a quay apron and the harbour light; local -Z points out to sea."""
    m = Mesh()
    blocks = [(-6.0, -110.0, 6.0, 0.0), (-6.0, -122.0, 70.0, -110.0)]
    for x0, z0, x1, z1 in blocks:
        shaded_box(m, (x0 - 3.0, -4.0, z0 - 3.0), (x1 + 3.0, 0.5, z1 + 3.0), STONE, SHADE2)  # rubble toe
        shaded_box(m, (x0, 0.5, z0), (x1, 3.0, z1), STONE, TINT)  # mole crown
    for k in range(10):  # tetrapod-like armour blocks on the seaward face
        z = -12.0 - 10.0 * k
        pyramid(m, -9.5, z, 1.6, -0.5, 2.4, STONE, SHADE)
    for k in range(7):
        x = 4.0 + 9.0 * k
        pyramid(m, x, -126.0, 1.6, -0.5, 2.4, STONE, SHADE)
    shaded_box(m, (-40.0, -2.0, -6.0), (6.0, 2.6, 30.0), STONE, TINT2)  # quay apron at the root
    for x in (-36.0, -24.0, -12.0):
        cyl(m, (x, 2.6, -5.0), 0.25, 0.7, 6, METAL_DARK, 0)  # bollards
    cyl(m, (64.0, 3.0, -116.0), 1.8, 9.0, 8, RED_PRIMARY, 0)  # harbour light
    cyl(m, (64.0, 12.0, -116.0), 1.0, 1.4, 8, GLASS, TINT2)
    cone(m, (64.0, 13.4, -116.0), 1.3, 1.2, 8, RED_DARK, 0)
    shaded_box(m, (-34.0, 2.6, 6.0), (-16.0, 9.0, 24.0), INDUSTRY, TINT)  # harbour office
    gable_roof(m, -34.0, -16.0, 6.0, 24.0, 9.0, 3.0, TILE, 0, INDUSTRY, TINT)
    shaded_box(m, (-27.0, 2.6, 5.9), (-23.0, 6.0, 6.1), NAVY, 0)
    return m


def cit_radar_station() -> Mesh:
    """Early-warning station for a summit: big radome, lattice tower with antenna, bunker, wall."""
    m = Mesh()
    rings_solid(m, (0.0, -4.0, 0.0), [(0.0, 34.0), (3.0, 31.0), (4.2, 30.0)], 14, STONE, SHADE)  # levelled pad
    shaded_box(m, (-10.0, 0.2, -10.0), (6.0, 6.0, 6.0), SLATE, TINT)  # radome base
    rings_solid(m, (-2.0, 6.0, -2.0), [(0.0, 9.0), (4.0, 8.4), (7.5, 6.4), (10.0, 3.6), (11.0, 0.0)], 14, IVORY, 0)
    for x in (12.0, 18.0):  # lattice tower
        for z in (6.0, 12.0):
            beam(m, (x, 0.2, z), (15.0 + (x - 15.0) * 0.35, 20.0, 9.0 + (z - 9.0) * 0.35), 0.22, METAL_LIGHT, SHADE)
    for y in (6.0, 13.0):
        shaded_box(m, (12.4 + y * 0.1, y, 6.4 + y * 0.1), (17.6 - y * 0.1, y + 0.3, 11.6 - y * 0.1), METAL_LIGHT, SHADE)
    shaded_box(m, (13.0, 20.0, 7.0), (17.0, 21.0, 11.0), METAL_DARK, 0)
    # Rotating antenna (static mesh): a curved reflector built from beams.
    for k in range(7):
        a = math.radians(-36.0 + 12.0 * k)
        b = math.radians(-24.0 + 12.0 * k)
        beam(m, (15.0 + 7.0 * math.sin(a), 22.5 - 0.4 * abs(math.sin(a)), 9.0 + 1.6 * math.cos(a)),
             (15.0 + 7.0 * math.sin(b), 22.5 - 0.4 * abs(math.sin(b)), 9.0 + 1.6 * math.cos(b)), 0.9, METAL_LIGHT, 0)
    shaded_box(m, (14.6, 21.0, 8.6), (15.4, 22.6, 9.4), METAL_DARK, 0)
    shaded_box(m, (-22.0, 0.2, 10.0), (-6.0, 4.4, 22.0), STONE, TINT)  # operations bunker
    shaded_box(m, (-22.5, 4.4, 9.5), (-5.5, 5.0, 22.5), SNOW, 0)
    shaded_box(m, (-15.0, 0.2, 21.95), (-12.0, 3.0, 22.15), RED_DARK, 0)
    for k in range(16):  # perimeter wall
        a0, a1 = math.tau * k / 16, math.tau * (k + 0.8) / 16
        beam(m, (29.0 * math.cos(a0), 4.4, 29.0 * math.sin(a0)), (29.0 * math.cos(a1), 4.4, 29.0 * math.sin(a1)),
             0.6, SLATE, SHADE)
    cyl(m, (-24.0, 4.2, -14.0), 0.1, 9.0, 5, METAL_LIGHT, 0)
    quad_panel(m, (-23.9, 12.8, -14.0), (-20.6, 12.6, -13.7), (-20.6, 10.8, -13.7), (-23.9, 10.9, -14.0),
               RED_PRIMARY, 0, (0.0, 0.0, 1.0))
    return m


# ---------------------------------------------------------------------------------------------------
# Terrain: height functions, sample tile, shader material, sky preset


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def gauss(x: float, z: float, cx: float, cz: float, r: float) -> float:
    return math.exp(-((x - cx) ** 2 + (z - cz) ** 2) / (r * r))


def ripple(x: float, z: float) -> float:
    """Deterministic smooth relief in [-1, 1] (sum of incommensurate sines)."""
    return (0.5 * math.sin(x / 97.0 + 0.4) * math.cos(z / 131.0 - 0.9) + 0.3 * math.sin((x + z) / 59.0 + 1.7)
            + 0.2 * math.cos((x - 2.0 * z) / 43.0 + 0.3))


# Iron Valley: an industrial plain between low valley sides, a canal ravine crossed by the rail line.
IRON_RAIL_X = -120.0
IRON_RAVINE_Z = 150.0
IRON_FACTORY = (190.0, -170.0)


def iron_height(x: float, z: float) -> float:
    sides = 26.0 * smoothstep(240.0, 520.0, abs(x - 40.0)) ** 1.4
    h = sides + 2.2 * ripple(x, z)
    ravine = abs(z - (IRON_RAVINE_Z + 18.0 * math.sin(x / 120.0)))
    h -= 17.0 * (1.0 - smoothstep(12.0, 42.0, ravine))
    rail = abs(x - IRON_RAIL_X)
    if ravine > 44.0:
        h = h + (1.4 - h) * (1.0 - smoothstep(10.0, 26.0, rail))  # embankment at +1.4 m
    for cx, cz in (IRON_FACTORY, (-300.0, -260.0)):  # levelled yards
        h *= smoothstep(70.0, 120.0, math.hypot(x - cx, z - cz)) * 0.85 + 0.15
    return h


# Ash Coast: a plateau ending in cliffs over the sea (+X), a lighthouse cape and a port cove.
ASH_CAPE = (300.0, 340.0)
ASH_PORT = (0.0, -170.0)  # x unused: the port sits on the cove shore, ash_coast_x(z)


def ash_coast_x(z: float) -> float:
    cove = 85.0 * math.exp(-(((z - ASH_PORT[1]) / 110.0) ** 2))
    cape = 230.0 * math.exp(-(((z - ASH_CAPE[1]) / 75.0) ** 2))
    return 140.0 + 40.0 * math.sin(z / 170.0) + 18.0 * math.sin(z / 61.0 + 1.0) - cove + cape


def ash_height(x: float, z: float) -> float:
    d = ash_coast_x(z) - x  # metres inland from the coastline
    plateau = 28.0 + 6.0 * ripple(x, z) - 10.0 * smoothstep(-200.0, -500.0, x)
    cliff_height = plateau * smoothstep(50.0, 130.0, abs(z - ASH_PORT[1]))  # low quay inside the cove
    land = 1.5 + cliff_height * smoothstep(20.0, 55.0, d)
    if d >= 0.0:
        return land
    return max(-6.0, 1.5 + 0.35 * d)  # beach and sea floor (sea level 0)


# Red Citadel: a central peak for the fortress, a radar summit, alpine valleys and a southern pass.
CIT_PEAK = (-40.0, -90.0)
CIT_RADAR = (270.0, 230.0)


def cit_height(x: float, z: float) -> float:
    h = 45.0 + 18.0 * ripple(x, z) + 14.0 * ripple(z * 1.7, -x * 1.3)
    h += 200.0 * gauss(x, z, *CIT_PEAK, 210.0)
    h += 120.0 * gauss(x, z, *CIT_RADAR, 140.0)
    h += 150.0 * gauss(x, z, -380.0, 300.0, 170.0)
    h += 90.0 * smoothstep(380.0, 520.0, math.hypot(x, z))
    pass_z = 380.0
    h -= 30.0 * (1.0 - smoothstep(30.0, 140.0, abs(z - pass_z))) * smoothstep(-300.0, 0.0, -abs(x))
    for (cx, cz), r in ((CIT_PEAK, 55.0), (CIT_RADAR, 40.0)):  # summit pads for the landmarks
        top = 45.0 + (200.0 if (cx, cz) == CIT_PEAK else 120.0)
        w = 1.0 - smoothstep(r, r * 1.8, math.hypot(x - cx, z - cz))
        h = h + (top - h) * w
    return h


@dataclass
class Biome:
    key: str
    title: str
    height: Callable[[float, float], float]
    material: dict[str, str]
    sky: dict[str, str]
    sun: tuple[float, float]  # elevation, azimuth (degrees)
    sun_color: str
    sun_energy: float
    props: list[tuple[str, Callable[[], Mesh], bool]] = field(default_factory=list)
    landmarks: list[tuple[str, Callable[[], Mesh]]] = field(default_factory=list)


def colour(r: float, g: float, b: float) -> str:
    return f"Color({r}, {g}, {b}, 1)"


BIOMES: list[Biome] = [
    Biome(
        "iron_valley", "Iron Valley", iron_height,
        {
            "base_color": colour(0.3, 0.27, 0.23), "patch_color": colour(0.33, 0.33, 0.24),
            "slope_color": colour(0.34, 0.31, 0.29), "cap_color": colour(0.36, 0.36, 0.25),
            "layer_roughness": "Vector4(0.95, 0.92, 0.88, 0.9)", "patch_scale_m": "70.0", "patch_cover": "0.35",
            "slope_start": "0.93", "slope_full": "0.8", "strata_m": "0.0", "cap_mode": "1",
            "cap_height_m": "12.0", "cap_blend_m": "6.0", "cap_min_normal_y": "0.9", "sea_level_m": "-7.0",
            "sea_shallow": colour(0.17, 0.21, 0.19), "sea_deep": colour(0.08, 0.11, 0.1), "sea_depth_m": "6.0", "sea_swell": "0.1",
            "macro_strength": "0.22",
        },
        {"sky_top": colour(0.42, 0.45, 0.5), "sky_horizon": colour(0.73, 0.69, 0.62),
         "ground_bottom": colour(0.33, 0.3, 0.27), "ambient": colour(0.62, 0.6, 0.58), "ambient_energy": "0.8",
         "fog_color": colour(0.7, 0.65, 0.58), "fog_density": "0.66", "fog_begin": "450.0", "fog_end": "4200.0",
         "exposure": "1.0"},
        (38.0, 200.0), colour(0.95, 0.88, 0.78), 0.95,
    ),
    Biome(
        "ash_coast", "Ash Coast", ash_height,
        {
            "base_color": colour(0.52, 0.48, 0.4), "patch_color": colour(0.33, 0.36, 0.24),
            "slope_color": colour(0.43, 0.41, 0.39), "cap_color": colour(0.4, 0.36, 0.29),
            "layer_roughness": "Vector4(0.9, 0.92, 0.82, 0.55)", "patch_scale_m": "55.0", "patch_cover": "0.55",
            "slope_start": "0.86", "slope_full": "0.66", "strata_m": "4.5", "cap_mode": "-1",
            "cap_height_m": "1.2", "cap_blend_m": "1.6", "cap_min_normal_y": "0.0", "sea_level_m": "0.0",
            "sea_shallow": colour(0.16, 0.33, 0.38), "sea_deep": colour(0.05, 0.13, 0.2), "sea_depth_m": "6.0", "sea_swell": "0.8",
            "macro_strength": "0.16",
        },
        {"sky_top": colour(0.3, 0.42, 0.58), "sky_horizon": colour(0.74, 0.78, 0.8),
         "ground_bottom": colour(0.3, 0.33, 0.35), "ambient": colour(0.6, 0.66, 0.72), "ambient_energy": "0.75",
         "fog_color": colour(0.7, 0.75, 0.78), "fog_density": "0.6", "fog_begin": "550.0", "fog_end": "4600.0",
         "exposure": "1.0"},
        (32.0, 240.0), colour(1.0, 0.9, 0.8), 1.2,
    ),
    Biome(
        "red_citadel", "Red Citadel", cit_height,
        {
            "base_color": colour(0.36, 0.34, 0.3), "patch_color": colour(0.2, 0.27, 0.19),
            "slope_color": colour(0.35, 0.33, 0.32), "cap_color": colour(0.86, 0.9, 0.94),
            "layer_roughness": "Vector4(0.93, 0.95, 0.86, 0.6)", "patch_scale_m": "85.0", "patch_cover": "0.45",
            "slope_start": "0.82", "slope_full": "0.62", "strata_m": "7.0", "cap_mode": "1",
            "cap_height_m": "175.0", "cap_blend_m": "22.0", "cap_min_normal_y": "0.55", "sea_level_m": "-1000.0",
            "sea_shallow": colour(0.16, 0.33, 0.38), "sea_deep": colour(0.05, 0.13, 0.2), "sea_depth_m": "6.0", "sea_swell": "0.8",
            "macro_strength": "0.2",
        },
        {"sky_top": colour(0.2, 0.36, 0.66), "sky_horizon": colour(0.78, 0.83, 0.88),
         "ground_bottom": colour(0.36, 0.38, 0.4), "ambient": colour(0.62, 0.7, 0.82), "ambient_energy": "0.7",
         "fog_color": colour(0.8, 0.85, 0.9), "fog_density": "0.55", "fog_begin": "700.0", "fog_end": "5200.0",
         "exposure": "1.05"},
        (45.0, 215.0), colour(1.0, 0.95, 0.88), 1.35,
    ),
]

# (prop key, builder, casts shadow); keys become `env_neu_<prefix>_<key>.glb`.
BIOMES[0].props = [
    ("chimney", iron_chimney, True), ("slag_heap", iron_slag_heap, True), ("coal_heap", iron_coal_heap, False),
    ("rail_track", iron_rail_track, False), ("hopper_wagon", iron_hopper_wagon, False),
    ("gantry_crane", iron_gantry_crane, True), ("power_pylon", iron_power_pylon, True),
    ("pipe_rack", iron_pipe_rack, False), ("storage_tank", iron_storage_tank, True),
    ("row_houses", iron_row_houses, True), ("work_shed", iron_work_shed, True), ("oil_drums", iron_oil_drums, False),
    ("pallets", iron_pallets, False), ("birch", iron_birch, True), ("dead_tree", iron_dead_tree, False),
    ("water_tower", iron_water_tower, True),
]
BIOMES[1].props = [
    ("bunker", ash_bunker, False), ("hedgehog", ash_hedgehog, False), ("sandbags", ash_sandbags, False),
    ("pier", ash_pier, False), ("net_rack", ash_net_rack, False), ("fishing_boat", ash_fishing_boat, False),
    ("buoy", ash_buoy, False), ("harbour_crane", ash_harbour_crane, True), ("containers", ash_containers, False),
    ("fisher_hut", ash_fisher_hut, True), ("dune_grass", ash_dune_grass, False), ("sea_stack", ash_sea_stack, True),
    ("coastal_pine", ash_coastal_pine, True), ("wire_fence", ash_wire_fence, False),
    ("searchlight", ash_searchlight, False), ("warehouse", ash_warehouse, True),
]
BIOMES[2].props = [
    ("pine", cit_pine, True), ("snow_pine", cit_snow_pine, True), ("boulder", cit_boulder, False),
    ("scree", cit_scree, False), ("fort_wall", cit_fort_wall, True), ("watchtower", cit_watchtower, True),
    ("sam_pit", cit_sam_pit, False), ("radar_dome", cit_radar_dome, True), ("tunnel_portal", cit_tunnel_portal, False),
    ("pillbox", cit_pillbox, False), ("barracks", cit_barracks, True), ("fuel_drums", cit_fuel_drums, False),
    ("antenna_mast", cit_antenna_mast, True), ("dragons_teeth", cit_dragons_teeth, False),
    ("flag_pole", cit_flag_pole, False), ("ammo_bunker", cit_ammo_bunker, False),
]
BIOMES[0].landmarks = [("env_neu_iron_rail_bridge", iron_rail_bridge)]
BIOMES[1].landmarks = [("env_neu_lighthouse_cape", ash_lighthouse_cape), ("env_neu_port_mole", ash_port_mole)]
BIOMES[2].landmarks = [("env_neu_radar_station", cit_radar_station)]

# sky_art landmarks (tools/sky_art.py, the user's art pass): placed by the kit scenes, never rewritten.
SKY_ART_LANDMARKS = {
    "iron_valley": [("SteelWorks", "assets/env/iron/landmarks/env_neu_factory.glb", IRON_FACTORY, 200.0, 1.4)],
    "red_citadel": [("Citadel", "assets/env/citadel/landmarks/env_neu_citadel.glb", CIT_PEAK, 160.0, 1.4)],
}
PROP_PREFIX = {"iron_valley": "iron", "ash_coast": "ash", "red_citadel": "citadel"}


def kit_dir(biome: Biome) -> str:
    return f"assets/env/{biome.key}"


def prop_path(biome: Biome, key: str) -> str:
    return f"{kit_dir(biome)}/props/env_neu_{PROP_PREFIX[biome.key]}_{key}.glb"


def tile_path(biome: Biome) -> str:
    return f"{kit_dir(biome)}/terrain/env_neu_{biome.key}_tile.glb"


def material_path(biome: Biome) -> str:
    return f"{kit_dir(biome)}/terrain/env_neu_{biome.key}_ground.tres"


def sky_path(biome: Biome) -> str:
    return f"{kit_dir(biome)}/env_neu_{biome.key}_sky.tres"


def scene_path(biome: Biome) -> str:
    return f"{kit_dir(biome)}/env_neu_{biome.key}_kit.tscn"


def terrain_tile(height: Callable[[float, float], float]) -> Mesh:
    """Flat-shaded height field over the sample tile. The ground material ignores UVs; they point at
    the industry-dark palette cell, which the palette shader does not treat as terrain."""
    m = Mesh()
    step = 2.0 * TILE_HALF / TILE_CELLS
    grid = [[(-TILE_HALF + i * step, height(-TILE_HALF + i * step, -TILE_HALF + j * step), -TILE_HALF + j * step)
             for j in range(TILE_CELLS + 1)] for i in range(TILE_CELLS + 1)]
    for i in range(TILE_CELLS):
        for j in range(TILE_CELLS):
            a, b, c, d = grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]
            if (i + j) % 2 == 0:
                m.tri(a, d, c, INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
                m.tri(a, c, b, INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
            else:
                m.tri(a, d, b, INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
                m.tri(b, d, c, INDUSTRY_DARK, None, (0.0, 1.0, 0.0))
    return m


def slope(height: Callable[[float, float], float], x: float, z: float) -> float:
    """Gradient magnitude (rise per metre) by central differences over 4 m."""
    dx = (height(x + 2.0, z) - height(x - 2.0, z)) / 4.0
    dz = (height(x, z + 2.0) - height(x, z - 2.0)) / 4.0
    return math.hypot(dx, dz)


def material_tres(biome: Biome) -> str:
    lines = [
        '[gd_resource type="ShaderMaterial" load_steps=2 format=3]',
        "",
        f'[ext_resource type="Shader" path="res://{SHADER_PATH}" id="1_ground"]',
        "",
        "[resource]",
        f'resource_name = "env_neu_{biome.key}_ground"',
        'shader = ExtResource("1_ground")',
    ]
    lines += [f"shader_parameter/{key} = {value}" for key, value in biome.material.items()]
    lines.append("shader_parameter/detail_strength = 1.0")
    return "\n".join(lines) + "\n"


def sky_tres(biome: Biome) -> str:
    s = biome.sky
    return (
        '[gd_resource type="Environment" load_steps=3 format=3]\n\n'
        '[sub_resource type="ProceduralSkyMaterial" id="sky_mat"]\n'
        f"sky_top_color = {s['sky_top']}\n"
        f"sky_horizon_color = {s['sky_horizon']}\n"
        f"ground_horizon_color = {s['sky_horizon']}\n"
        f"ground_bottom_color = {s['ground_bottom']}\n"
        "sun_angle_max = 7.0\n\n"
        '[sub_resource type="Sky" id="sky"]\nsky_material = SubResource("sky_mat")\n\n'
        "[resource]\n"
        f'resource_name = "env_neu_{biome.key}_sky"\n'
        "background_mode = 2\n"
        'sky = SubResource("sky")\n'
        "ambient_light_source = 2\n"
        f"ambient_light_color = {s['ambient']}\n"
        f"ambient_light_energy = {s['ambient_energy']}\n"
        f"tonemap_mode = 3\ntonemap_exposure = {s['exposure']}\ntonemap_white = 4.0\n"
        "fog_enabled = true\n"
        "fog_mode = 1\n"
        f"fog_light_color = {s['fog_color']}\n"
        f"fog_density = {s['fog_density']}\n"
        f"fog_depth_begin = {s['fog_begin']}\n"
        f"fog_depth_end = {s['fog_end']}\n"
        "fog_sky_affect = 0.0\n"
    )


# ---------------------------------------------------------------------------------------------------
# Kit scene layout: every prop placed by a rule over the sample tile


Instance = tuple[float, float, float, float, float]
Rule = Callable[[float, float, float, float], bool]  # (x, z, height, slope) -> allowed


@dataclass
class Layout:
    biome: Biome
    rng: random.Random
    keepout: list[tuple[float, float, float]] = field(default_factory=list)
    placed: dict[str, list[Instance]] = field(default_factory=dict)

    def ground(self, x: float, z: float, radius: float) -> float:
        """Base height for a footprint of `radius`: sink the origin by the local rise across it."""
        h = self.biome.height(x, z)
        return h - min(2.5, radius * slope(self.biome.height, x, z))

    def add(self, key: str, x: float, z: float, yaw: float, scale: float = 1.0, radius: float = 2.0,
            y: float | None = None) -> None:
        y_val = self.ground(x, z, radius * scale) if y is None else y
        self.placed.setdefault(key, []).append((x, y_val, z, yaw, scale))

    def free(self, x: float, z: float, radius: float) -> bool:
        return all(math.hypot(x - kx, z - kz) > kr + radius for kx, kz, kr in self.keepout)

    def scatter(self, key: str, count: int, rule: Rule, radius: float, area: tuple[float, float, float, float] | None = None,
                spacing: float = 0.0, scale: tuple[float, float] = (1.0, 1.0), keep: bool = True) -> None:
        x0, z0, x1, z1 = area or (-TILE_HALF + 20.0, -TILE_HALF + 20.0, TILE_HALF - 20.0, TILE_HALF - 20.0)
        mine: list[tuple[float, float]] = []
        tries = 0
        while len(mine) < count and tries < count * 400:
            tries += 1
            x, z = self.rng.uniform(x0, x1), self.rng.uniform(z0, z1)
            h = self.biome.height(x, z)
            if not rule(x, z, h, slope(self.biome.height, x, z)) or not self.free(x, z, radius):
                continue
            if spacing > 0.0 and any(math.hypot(x - px, z - pz) < spacing for px, pz in mine):
                continue
            mine.append((x, z))
            s = self.rng.uniform(*scale)
            self.add(key, x, z, self.rng.uniform(0.0, 360.0), s, radius)
            if keep:
                self.keepout.append((x, z, radius * s))
        if len(mine) < count:
            raise RuntimeError(f"{self.biome.key}/{key}: placed {len(mine)} of {count}")


def iron_layout(lay: Layout) -> None:
    h = lay.biome.height
    lay.keepout += [(IRON_FACTORY[0], IRON_FACTORY[1], 95.0), (IRON_RAIL_X, IRON_RAVINE_Z, 80.0)]
    for k in range(50):  # main line on its embankment, minus the bridge
        z = -490.0 + 20.0 * k
        if abs(z - IRON_RAVINE_Z) > 80.0:
            lay.add("rail_track", IRON_RAIL_X, z, 0.0, 1.0, 0.0, max(h(IRON_RAIL_X, z), 1.4))
    for k in range(12):  # siding into the works
        z = -330.0 + 20.0 * k
        lay.add("rail_track", IRON_RAIL_X + 9.0, z, 0.0, 1.0, 0.0, max(h(IRON_RAIL_X + 9.0, z), 1.4))
    lay.keepout += [(IRON_RAIL_X, z, 14.0) for z in range(-500, 501, 20)]
    for k, z in enumerate((-300.0, -286.0, -272.0, -258.0, -230.0, -216.0)):
        lay.add("hopper_wagon", IRON_RAIL_X + 9.0, z, 0.0, 1.0, 0.0, max(h(IRON_RAIL_X + 9.0, z), 1.4) + 0.46)
    for k in range(12):  # power line across the valley
        x, z = -470.0 + 85.0 * k, 420.0 - 75.0 * k
        lay.add("power_pylon", x, z, -41.0, 1.0, 3.0)
        lay.keepout.append((x, z, 6.0))
    fx, fz = IRON_FACTORY
    for dx, dz in ((-95.0, -40.0), (-95.0, 30.0), (100.0, 70.0)):
        lay.add("chimney", fx + dx, fz + dz, 0.0, 1.0, 3.0)
    for dx, dz in ((-60.0, 105.0), (-30.0, 110.0), (0.0, 108.0)):
        lay.add("storage_tank", fx + dx, fz + dz, 0.0, 1.0, 7.0)
    for dx, dz, yaw in ((-80.0, 95.0, 0.0), (40.0, 100.0, 0.0), (-115.0, -5.0, 90.0)):
        lay.add("pipe_rack", fx + dx, fz + dz, yaw, 1.0, 10.0)
    lay.add("gantry_crane", IRON_RAIL_X + 9.0, -180.0, 90.0, 1.0, 8.0)
    lay.add("gantry_crane", fx + 115.0, fz - 60.0, 15.0, 1.0, 8.0)
    for dx, dz, yaw in ((-140.0, -70.0, 90.0), (-140.0, -40.0, 90.0), (130.0, 10.0, 0.0)):
        lay.add("work_shed", fx + dx, fz + dz, yaw, 1.0, 10.0)
    lay.add("water_tower", IRON_RAIL_X + 26.0, -140.0, 0.0, 1.0, 4.0)
    lay.keepout += [(fx, fz, 160.0), (IRON_RAIL_X + 9.0, -230.0, 110.0)]
    lay.scatter("coal_heap", 6, lambda x, z, hh, s: hh < 3.0, 6.0, (IRON_RAIL_X + 18.0, -420.0, IRON_RAIL_X + 70.0, -320.0))
    lay.scatter("slag_heap", 5, lambda x, z, hh, s: s < 0.08, 16.0, (260.0, -60.0, 460.0, 120.0), spacing=40.0,
                scale=(0.8, 1.3))
    lay.scatter("dead_tree", 10, lambda x, z, hh, s: s < 0.3, 2.0, (220.0, -100.0, 480.0, 160.0))
    for row in range(4):  # workers' quarter
        for col in range(3):
            x, z = -360.0 + 40.0 * col, -320.0 + 22.0 * row
            lay.add("row_houses", x, z, 0.0, 1.0, 12.0)
            lay.keepout.append((x, z, 14.0))
    lay.scatter("oil_drums", 8, lambda x, z, hh, s: s < 0.1, 2.0, (-80.0, -420.0, 20.0, -260.0))
    lay.scatter("pallets", 8, lambda x, z, hh, s: s < 0.1, 2.5, (-80.0, -420.0, 20.0, -260.0))
    lay.scatter("birch", 70, lambda x, z, hh, s: hh > 6.0 and s < 0.45, 2.5, spacing=9.0, scale=(0.8, 1.25))


def ash_layout(lay: Layout) -> None:
    h = lay.biome.height
    cx, cz = ASH_CAPE
    port_x = ash_coast_x(ASH_PORT[1])
    lay.keepout += [(cx, cz, 34.0), (port_x + 60.0, ASH_PORT[1] - 30.0, 120.0)]
    lay.add("harbour_crane", port_x - 12.0, ASH_PORT[1] - 40.0, 90.0, 1.0, 5.0)
    lay.add("harbour_crane", port_x - 12.0, ASH_PORT[1] + 10.0, 90.0, 1.0, 5.0)
    for k, dz in enumerate((-70.0, -40.0, 20.0, 45.0)):
        lay.add("containers", port_x - 42.0, ASH_PORT[1] + dz, 90.0 if k % 2 else 0.0, 1.0, 7.0)
    for dz in (-30.0, 30.0):
        lay.add("warehouse", port_x - 80.0, ASH_PORT[1] + dz, 0.0, 1.0, 14.0)
    lay.keepout.append((port_x - 40.0, ASH_PORT[1], 110.0))
    for k, (dx, dz) in enumerate(((40.0, -60.0), (55.0, -20.0), (30.0, 25.0), (70.0, 60.0))):
        lay.add("fishing_boat", port_x + dx, ASH_PORT[1] + dz, 60.0 * k + 20.0, 1.0, 0.0, 0.0)
    for k in range(5):
        z = -420.0 + 150.0 * k + (40.0 if k >= 3 else 0.0)
        if abs(z - ASH_PORT[1]) < 150.0 or abs(z - cz) < 110.0:
            continue
        lay.add("pier", ash_coast_x(z) - 6.0, z, -90.0, 1.0, 0.0, 0.0)
        lay.keepout.append((ash_coast_x(z) + 10.0, z, 20.0))
    for k in range(14):
        z = -460.0 + 70.0 * k
        lay.add("buoy", ash_coast_x(z) + 140.0 + 30.0 * math.sin(k), z, 0.0, 1.0, 0.0, 0.0)
    for x, z in ((ash_coast_x(-380.0) + 70.0, -380.0), (ash_coast_x(60.0) + 55.0, 60.0), (cx + 70.0, cz - 50.0),
                 (cx + 40.0, cz + 70.0), (ash_coast_x(470.0) + 60.0, 470.0)):
        lay.add("sea_stack", x, z, (x * 7.0) % 360.0, 1.0, 0.0, 0.0)
    cliff_top: Rule = lambda x, z, hh, s: hh > 14.0 and s < 0.25 and 25.0 < ash_coast_x(z) - x < 70.0
    lay.scatter("bunker", 9, cliff_top, 6.0, spacing=60.0)
    lay.scatter("searchlight", 6, cliff_top, 2.0, spacing=80.0)
    lay.scatter("sandbags", 12, lambda x, z, hh, s: hh > 14.0 and s < 0.2 and ash_coast_x(z) - x < 90.0, 3.5)
    beach: Rule = lambda x, z, hh, s: -0.4 < hh < 2.0 and s < 0.5
    lay.scatter("hedgehog", 40, beach, 1.6, spacing=10.0)
    lay.scatter("wire_fence", 14, lambda x, z, hh, s: 1.2 < hh < 3.5 and s < 0.5, 5.0)
    lay.scatter("dune_grass", 60, lambda x, z, hh, s: 1.4 < hh < 16.0 and s < 0.35, 1.6, scale=(0.8, 1.4), keep=False)
    for dx, dz in ((-70.0, 95.0), (-90.0, 115.0), (-60.0, 125.0), (-110.0, 90.0)):
        x, z = port_x + dx, ASH_PORT[1] + dz
        lay.add("fisher_hut", x, z, (dx * 3.0) % 360.0, 1.0, 5.0)
        lay.keepout.append((x, z, 6.0))
    lay.scatter("net_rack", 5, lambda x, z, hh, s: s < 0.2, 3.0, (port_x - 130.0, ASH_PORT[1] + 70.0, port_x - 40.0,
                                                                    ASH_PORT[1] + 150.0))
    lay.scatter("coastal_pine", 55, lambda x, z, hh, s: hh > 18.0 and s < 0.3 and ash_coast_x(z) - x > 60.0, 3.5,
                spacing=14.0, scale=(0.8, 1.2))


def cit_layout(lay: Layout) -> None:
    px, pz = CIT_PEAK
    rx, rz = CIT_RADAR
    lay.keepout += [(px, pz, 80.0), (rx, rz, 45.0)]
    for k in range(9):  # pass defences
        x = -160.0 + 40.0 * k
        lay.add("dragons_teeth", x, 395.0, 0.0, 1.0, 7.0)
        if k % 2 == 0:
            lay.add("fort_wall", x + 6.0, 360.0, 0.0, 1.0, 6.0)
        lay.keepout.append((x, 380.0, 22.0))
    lay.add("watchtower", -200.0, 360.0, 0.0, 1.0, 3.0)
    lay.add("watchtower", 200.0, 360.0, 0.0, 1.0, 3.0)
    lay.add("pillbox", -120.0, 330.0, 0.0, 1.0, 3.5)
    lay.add("pillbox", 120.0, 330.0, 30.0, 1.0, 3.5)
    lay.keepout += [(-200.0, 360.0, 6.0), (200.0, 360.0, 6.0), (-120.0, 330.0, 6.0), (120.0, 330.0, 6.0)]
    for dx, dz in ((-55.0, 40.0), (55.0, -30.0), (10.0, 60.0)):
        lay.add("sam_pit", rx + dx, rz + dz, 0.0, 1.0, 10.0)
        lay.keepout.append((rx + dx, rz + dz, 12.0))
    lay.add("radar_dome", rx - 60.0, rz - 40.0, 0.0, 1.0, 4.0)
    lay.add("radar_dome", px + 70.0, pz + 60.0, 0.0, 1.0, 4.0)
    camp = (-260.0, 120.0)
    for k in range(3):
        lay.add("barracks", camp[0] + 30.0 * k, camp[1], 0.0, 1.0, 10.0)
    lay.add("fuel_drums", camp[0] + 10.0, camp[1] + 18.0, 15.0, 1.0, 2.0)
    lay.add("fuel_drums", camp[0] + 40.0, camp[1] + 18.0, 0.0, 1.0, 2.0)
    lay.add("antenna_mast", camp[0] - 25.0, camp[1] + 10.0, 0.0, 1.0, 2.0)
    lay.add("flag_pole", camp[0] + 30.0, camp[1] + 28.0, 0.0, 1.0, 0.6)
    lay.add("flag_pole", px + 20.0, pz + 45.0, 0.0, 1.0, 0.6)
    lay.add("ammo_bunker", camp[0] + 80.0, camp[1] - 10.0, 0.0, 1.0, 6.0)
    lay.add("ammo_bunker", camp[0] + 80.0, camp[1] + 25.0, 0.0, 1.0, 6.0)
    lay.add("antenna_mast", rx + 35.0, rz - 45.0, 0.0, 1.0, 2.0)
    lay.keepout.append((camp[0] + 30.0, camp[1] + 10.0, 75.0))
    # Tunnel mouth at the foot of the peak, facing the pass road (south, +Z).
    lay.add("tunnel_portal", px + 20.0, pz + 210.0, 0.0, 1.0, 6.0)
    lay.keepout.append((px + 20.0, pz + 210.0, 14.0))
    lay.scatter("pine", 120, lambda x, z, hh, s: 40.0 < hh < 150.0 and s < 0.5, 3.0, spacing=8.0, scale=(0.8, 1.3))
    lay.scatter("snow_pine", 50, lambda x, z, hh, s: 150.0 < hh < 200.0 and s < 0.6, 3.0, spacing=9.0,
                scale=(0.8, 1.2))
    lay.scatter("boulder", 30, lambda x, z, hh, s: 0.45 < s < 1.0, 2.5, scale=(0.8, 1.8))
    lay.scatter("scree", 30, lambda x, z, hh, s: s > 0.6, 4.0, keep=False)


LAYOUTS = {"iron_valley": iron_layout, "ash_coast": ash_layout, "red_citadel": cit_layout}

# Landmark placements per biome: (node, kit landmark name, x, z, yaw, y override).
LANDMARK_PLACEMENTS: dict[str, list[tuple[str, str, float, float, float, float | None]]] = {
    "iron_valley": [("RailBridge", "env_neu_iron_rail_bridge", IRON_RAIL_X, IRON_RAVINE_Z, 0.0, 1.4)],
    "ash_coast": [
        ("LighthouseCape", "env_neu_lighthouse_cape", ASH_CAPE[0], ASH_CAPE[1], 0.0, None),
        ("PortMole", "env_neu_port_mole", ash_coast_x(ASH_PORT[1]) + 6.0, ASH_PORT[1] + 10.0, 90.0, 0.0),
    ],
    "red_citadel": [("RadarStation", "env_neu_radar_station", CIT_RADAR[0], CIT_RADAR[1], 30.0, None)],
}


def landmark_path(biome: Biome, name: str) -> str:
    return f"{kit_dir(biome)}/landmarks/{name}.glb"


def packed(values: list[Instance]) -> str:
    return "PackedFloat32Array(" + ", ".join(f"{v:.2f}" for inst in values for v in inst) + ")"


def kit_scene(biome: Biome) -> str:
    lay = Layout(biome, random.Random(f"{SEED}-{biome.key}"))
    LAYOUTS[biome.key](lay)
    ext: list[str] = []
    ids: dict[str, str] = {}

    def ext_res(kind: str, path: str) -> str:
        if path not in ids:
            ids[path] = f"{len(ext) + 1}_r"
            ext.append(f'[ext_resource type="{kind}" path="{path}" id="{ids[path]}"]')
        return ids[path]

    scatter_script = ext_res("Script", "res://src/mission/prop_scatter.gd")
    terrain_script = ext_res("Script", "res://src/mission/river_light.gd")
    sky = ext_res("Environment", f"res://{sky_path(biome)}")
    ground = ext_res("Material", f"res://{material_path(biome)}")
    tile = ext_res("PackedScene", f"res://{tile_path(biome)}")
    prop_nodes = []
    for key, _builder, shadow in biome.props:
        rid = ext_res("PackedScene", f"res://{prop_path(biome, key)}")
        node = "".join(part.capitalize() for part in key.split("_"))
        prop_nodes.append(
            f'[node name="{node}" type="MultiMeshInstance3D" parent="Props"]\n'
            f'script = ExtResource("{scatter_script}")\n'
            f'prop_scene = ExtResource("{rid}")\n'
            f"instances = {packed(lay.placed.get(key, []))}\n" + ("" if shadow else "cast_shadow = 0\n")
        )
    scenery = []
    placements = [(n, landmark_path(biome, name), x, z, yaw, y, 1.0)
                  for n, name, x, z, yaw, y in LANDMARK_PLACEMENTS[biome.key]]
    placements += [(n, path, pos[0], pos[1], yaw, None, scale)
                   for n, path, pos, yaw, scale in SKY_ART_LANDMARKS.get(biome.key, [])]
    for node, path, x, z, yaw, y, scale in placements:
        rid = ext_res("PackedScene", f"res://{path}")
        y_val = biome.height(x, z) if y is None else y
        c, s = math.cos(math.radians(yaw)) * scale, math.sin(math.radians(yaw)) * scale
        scenery.append(
            f'[node name="{node}" parent="Landmarks" instance=ExtResource("{rid}")]\n'
            f"transform = Transform3D({c:.6f}, 0, {-s:.6f}, 0, {scale:.6f}, 0, {s:.6f}, 0, {c:.6f}, "
            f"{x:.2f}, {y_val:.2f}, {z:.2f})\n"
        )
    elevation, azimuth = biome.sun
    return (
        f"[gd_scene load_steps={len(ext) + 1} format=3]\n\n" + "\n".join(ext) + "\n\n"
        f'[node name="{biome.title.replace(" ", "")}Kit" type="Node3D"]\n'
        f'metadata/biome = "{biome.key}"\n'
        f"metadata/half_extent_m = {TILE_HALF:.1f}\n\n"
        '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]\n'
        f'environment = ExtResource("{sky}")\n\n'
        '[node name="Sun" type="DirectionalLight3D" parent="."]\n'
        f"transform = Transform3D({_sun_basis(elevation, azimuth)}, 0, 400, 0)\n"
        f"light_color = {biome.sun_color}\nlight_energy = {biome.sun_energy}\n"
        "shadow_bias = 0.047\nshadow_normal_bias = 1.25\nshadow_enabled = true\n"
        "directional_shadow_mode = 1\ndirectional_shadow_max_distance = 600.0\n\n"
        '[node name="Terrain" type="Node3D" parent="."]\n'
        f'script = ExtResource("{terrain_script}")\n'
        "terrain_casts_shadows = false\n"
        f'ground_material = ExtResource("{ground}")\n\n'
        f'[node name="TerrainTile" parent="Terrain" instance=ExtResource("{tile}")]\n\n'
        '[node name="Props" type="Node3D" parent="."]\n\n' + "\n".join(prop_nodes)
        + '\n[node name="Landmarks" type="Node3D" parent="."]\n\n' + "\n".join(scenery)
    )


# ---------------------------------------------------------------------------------------------------


def outputs() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    for biome in BIOMES:
        for key, builder, _shadow in biome.props:
            stem = Path(prop_path(biome, key)).stem
            out[prop_path(biome, key)] = build_glb(stem, [Part("Mesh", builder())])
        for name, builder in biome.landmarks:
            out[landmark_path(biome, name)] = build_glb(name, [Part("Mesh", builder())])
        out[tile_path(biome)] = build_glb(Path(tile_path(biome)).stem, [Part("Ground", terrain_tile(biome.height))])
        out[material_path(biome)] = material_tres(biome).encode("utf-8")
        out[sky_path(biome)] = sky_tres(biome).encode("utf-8")
        out[scene_path(biome)] = kit_scene(biome).encode("utf-8")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
