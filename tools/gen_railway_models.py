#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Railway models of the generated land of the slim version (M8-97, docs/18-wide-land.md section 3).

Station house, platform, level crossing, buffer stop, signal, steam engine, coach and closed wagon, written to
assets/env/wide/railway/. Everything uses the shared palette, so a whole station is drawn as one mesh.

Stationary models lie along X with the track on their -Z side; vehicles lie along Z, the front at -Z, like the wagons of
tools/gen_biome_kits.py. The rails stand 2.2 m apart.

    python3 tools/gen_railway_models.py [--check]
"""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_biome_kits import INDUSTRY, INDUSTRY_DARK, beam, cone, cyl  # noqa: E402  (path set up above)
from gen_border_kit import (  # noqa: E402
    BRASS,
    GLASS,
    IVORY,
    SHADE,
    SHADE2,
    SHADE3,
    SLATE,
    STONE,
    TILE,
    TIMBER,
    TINT,
    TYRE,
    blob,
    gable_roof,
    recolour,
    shaded_box,
)
from gen_placeholder_models import (  # noqa: E402
    METAL_DARK,
    METAL_LIGHT,
    RED_ACCENT,
    RED_PRIMARY,
    Mesh,
    Part,
    build_glb,
    cylinder_x,
    write_outputs,
)

OUT = "assets/env/wide/railway/env_neu_rail_%s.glb"


def station_house() -> Mesh:
    """Two storeys with a lower wing on each side, 34 m long, and a roof over the edge of the platform."""
    m = Mesh()
    shaded_box(m, (-17.4, -2.5, -4.9), (17.4, 0.5, 4.9), STONE, SHADE)
    shaded_box(m, (-7.0, 0.5, -4.6), (7.0, 8.2, 4.6), TILE, SHADE)
    gable_roof(m, -7.8, 7.8, -5.4, 5.4, 8.2, 3.8, SLATE, SHADE, TILE, SHADE)
    for x0, x1 in ((-17.0, -7.0), (7.0, 17.0)):
        shaded_box(m, (x0, 0.5, -3.9), (x1, 4.6, 3.9), IVORY, SHADE)
        gable_roof(m, x0 - 0.5, x1 + 0.5, -4.6, 4.6, 4.6, 2.7, SLATE, SHADE2, IVORY, SHADE)
    for side in (-1.0, 1.0):
        front = 4.6 * side
        for x in (-5.0, -1.7, 1.7, 5.0):
            for y in (1.6, 5.4):
                z0, z1 = sorted((front, front + 0.12 * side))
                shaded_box(m, (x - 0.65, y, z0), (x + 0.65, y + 1.9, z1), GLASS, 0)
        for x in (-14.5, -11.5, 11.5, 14.5):
            z0, z1 = sorted((3.9 * side, 4.02 * side))
            shaded_box(m, (x - 0.6, 1.6, z0), (x + 0.6, 3.4, z1), GLASS, 0)
    for x in (-4.0, 4.0):
        shaded_box(m, (x - 0.5, 10.5, -0.5), (x + 0.5, 13.4, 0.5), TILE, SHADE2)
    shaded_box(m, (-7.0, 4.1, -8.4), (7.0, 4.35, -4.6), SLATE, SHADE3)  # porch towards the track
    for x in (-6.6, 0.0, 6.6):
        shaded_box(m, (x - 0.12, 0.0, -8.2), (x + 0.12, 4.1, -7.96), TIMBER, SHADE2)
    start = len(m.positions)
    cylinder_x(m, (0.0, 9.6, 0.0), 0.9, 0.2, 12, IVORY)  # clock in the gable
    recolour(m, start, IVORY, 0)
    for k in range(start, len(m.positions)):
        x, y, z = m.positions[k]
        m.positions[k] = (x + 7.9, y, z)
    return m


def platform() -> Mesh:
    """20 m of platform; pieces stand in a row, each at the height of its ground."""
    m = Mesh()
    shaded_box(m, (-10.05, -2.0, -2.4), (10.05, 0.85, 2.4), STONE, SHADE)
    shaded_box(m, (-10.05, 0.85, -2.4), (10.05, 0.93, -1.9), IVORY, 0)
    for x in (-8.0, 8.0):
        shaded_box(m, (x - 0.08, 0.85, 1.7), (x + 0.08, 4.6, 1.86), METAL_DARK, SHADE)
        shaded_box(m, (x - 0.3, 4.6, 1.3), (x + 0.3, 4.8, 1.9), BRASS, TINT)
    shaded_box(m, (-3.0, 0.85, 1.2), (-0.6, 1.35, 1.8), TIMBER, SHADE)
    shaded_box(m, (1.5, 0.85, 0.9), (2.9, 1.8, 1.9), TIMBER, SHADE2)
    return m


def canopy() -> Mesh:
    """20 m of platform roof on two rows of posts."""
    m = Mesh()
    shaded_box(m, (-10.0, 4.4, -2.2), (10.0, 4.62, 2.2), SLATE, SHADE)
    shaded_box(m, (-10.0, 4.1, -2.3), (10.0, 4.5, -2.15), RED_PRIMARY, SHADE)
    for x in (-7.5, -2.5, 2.5, 7.5):
        shaded_box(m, (x - 0.12, 0.8, -0.2), (x + 0.12, 4.4, 0.04), METAL_DARK, SHADE)
        beam(m, (x, 3.4, -0.1), (x, 4.4, -1.6), 0.08, METAL_DARK, SHADE)
        beam(m, (x, 3.4, -0.1), (x, 4.4, 1.4), 0.08, METAL_DARK, SHADE)
    return m


def crossing() -> Mesh:
    """Planks along X (the road), two raised barriers with red and white arms, warning crosses."""
    m = Mesh()
    for x0, x1 in ((-4.6, -1.35), (-0.85, 0.85), (1.35, 4.6)):
        shaded_box(m, (x0, -0.6, -3.9), (x1, 0.62, 3.9), TIMBER, SHADE2)
    for side in (-1.0, 1.0):
        x, z = 9.0 * side, 5.0 * side
        shaded_box(m, (x - 0.25, -1.5, z - 0.25), (x + 0.25, 1.5, z + 0.25), IVORY, SHADE)
        shaded_box(m, (x - 0.4, 0.9, z + (0.3 if side > 0 else -1.1)), (x + 0.4, 1.7, z + (1.1 if side > 0 else -0.3)),
                   METAL_DARK, SHADE)
        for k in range(6):  # the arm points up, a little over the road
            a = (x, 1.3 + 1.05 * k, z - 0.32 * side * k)
            b = (x, 1.3 + 1.05 * (k + 1), z - 0.32 * side * (k + 1))
            beam(m, a, b, 0.11, RED_ACCENT if k % 2 else IVORY, 0)
        wx, wz = 12.5 * side, 5.2 * side
        shaded_box(m, (wx - 0.1, -1.0, wz - 0.1), (wx + 0.1, 3.4, wz + 0.1), METAL_LIGHT, SHADE)
        beam(m, (wx + 0.12 * side, 2.5, wz - 0.75), (wx + 0.12 * side, 3.8, wz + 0.75), 0.13, RED_ACCENT, 0)
        beam(m, (wx + 0.12 * side, 3.8, wz - 0.75), (wx + 0.12 * side, 2.5, wz + 0.75), 0.13, IVORY, 0)
    return m


def keeper_house() -> Mesh:
    """The small house of the crossing keeper."""
    m = Mesh()
    shaded_box(m, (-3.2, -1.5, -2.6), (3.2, 3.1, 2.6), TILE, SHADE)
    gable_roof(m, -3.7, 3.7, -3.2, 3.2, 3.1, 2.4, SLATE, SHADE, TILE, SHADE)
    shaded_box(m, (-0.5, 0.0, -2.72), (0.5, 2.1, -2.58), TIMBER, SHADE3)
    for x in (-2.0, 2.0):
        shaded_box(m, (x - 0.5, 1.1, -2.72), (x + 0.5, 2.3, -2.58), GLASS, 0)
    shaded_box(m, (1.6, 4.0, -0.3), (2.2, 6.2, 0.3), TILE, SHADE2)
    return m


def buffer_stop() -> Mesh:
    """End of a track; the rails come from +X."""
    m = Mesh()
    for z in (-1.1, 1.1):
        beam(m, (0.0, -0.3, z), (0.0, 1.7, z), 0.16, METAL_DARK, SHADE)
        beam(m, (-2.2, -0.3, z), (0.0, 1.5, z), 0.13, METAL_DARK, SHADE)
    shaded_box(m, (-0.2, 1.1, -1.6), (0.3, 1.75, 1.6), RED_ACCENT, 0)
    blob(m, (-3.6, -0.4, 0.0), 2.6, 1.9, 7, STONE, SHADE2)
    return m


def signal() -> Mesh:
    """Semaphore with a raised arm."""
    m = Mesh()
    shaded_box(m, (-0.16, -1.0, -0.16), (0.16, 8.6, 0.16), METAL_LIGHT, SHADE)
    beam(m, (0.25, 7.7, 0.0), (2.1, 8.6, 0.0), 0.2, RED_ACCENT, 0)
    shaded_box(m, (-0.3, 6.2, -0.3), (0.3, 7.0, 0.3), METAL_DARK, SHADE)
    shaded_box(m, (-0.7, 0.0, 0.3), (0.7, 1.5, 1.2), METAL_DARK, SHADE2)
    return m


def _wheels(m: Mesh, spots: tuple[float, ...], radius: float) -> None:
    for z in spots:
        start = len(m.positions)
        cylinder_x(m, (0.0, radius, z), radius, 2.4, 10, TYRE)
        recolour(m, start, TYRE, 0)


def engine() -> Mesh:
    """Steam engine with its tender, 19 m between the buffers."""
    m = Mesh()
    _wheels(m, (-7.4, -6.2), 0.5)
    _wheels(m, (-4.4, -2.7, -1.0), 0.85)
    _wheels(m, (3.6, 5.0, 7.4, 8.8), 0.5)
    shaded_box(m, (-1.3, 0.9, -9.3), (1.3, 1.35, 2.0), INDUSTRY_DARK, SHADE2)
    shaded_box(m, (-1.5, 0.9, -9.6), (1.5, 1.4, -9.3), RED_ACCENT, 0)
    previous: list[tuple[float, float, float]] = []
    for z in (-9.0, -0.6):  # boiler
        ring = [(1.12 * math.sin(math.tau * k / 10), 2.55 + 1.12 * math.cos(math.tau * k / 10), z) for k in range(10)]
        start = len(m.positions)
        for k in range(10):
            a, b = ring[k], ring[(k + 1) % 10]
            if previous:
                c, d = previous[(k + 1) % 10], previous[k]
                m.quad(a, b, c, d, INDUSTRY_DARK, None, (a[0] + b[0], a[1] + b[1] - 5.1, 0.0))
            else:
                m.tri((0.0, 2.55, z), a, b, METAL_DARK, None, (0.0, 0.0, -1.0))
        recolour(m, start, INDUSTRY_DARK, SHADE2)
        previous = ring
    cyl(m, (0.0, 3.5, -8.1), 0.36, 1.5, 8, INDUSTRY_DARK, SHADE3, 0.46)
    cyl(m, (0.0, 3.5, -5.2), 0.42, 0.8, 8, BRASS, 0)
    cyl(m, (0.0, 3.5, -3.0), 0.35, 0.7, 8, INDUSTRY_DARK, SHADE2)
    shaded_box(m, (-1.4, 1.35, -0.6), (1.4, 4.1, 1.8), INDUSTRY_DARK, SHADE)
    shaded_box(m, (-1.55, 4.1, -0.9), (1.55, 4.3, 2.4), METAL_DARK, SHADE2)
    for side in (-1.0, 1.0):
        x0, x1 = sorted((1.4 * side, 1.47 * side))
        shaded_box(m, (x0, 2.7, 0.0), (x1, 3.7, 1.2), GLASS, 0)
        x0, x1 = sorted((1.18 * side, 1.3 * side))
        shaded_box(m, (x0, 0.75, -4.6), (x1, 0.95, -0.8), METAL_LIGHT, 0)
    shaded_box(m, (-1.35, 0.95, 2.6), (1.35, 2.9, 9.4), INDUSTRY_DARK, SHADE)
    shaded_box(m, (-1.37, 1.9, 2.6), (1.37, 2.1, 9.42), RED_ACCENT, SHADE)
    blob(m, (0.0, 2.6, 5.0), 1.25, 0.9, 7, INDUSTRY_DARK, SHADE3)
    cone(m, (0.0, 2.9, 8.2), 0.6, 0.3, 8, METAL_DARK, SHADE)
    return m


def coach() -> Mesh:
    """Passenger coach, 15 m."""
    m = Mesh()
    _wheels(m, (-5.8, -4.4, 4.4, 5.8), 0.48)
    shaded_box(m, (-1.3, 0.75, -7.4), (1.3, 1.1, 7.4), METAL_DARK, SHADE)
    shaded_box(m, (-1.4, 1.1, -7.2), (1.4, 2.2, 7.2), RED_PRIMARY, SHADE)
    shaded_box(m, (-1.4, 2.2, -7.2), (1.4, 3.7, 7.2), IVORY, SHADE)
    shaded_box(m, (-1.5, 3.7, -7.4), (1.5, 3.85, 7.4), SLATE, SHADE)
    shaded_box(m, (-0.9, 3.85, -7.3), (0.9, 4.15, 7.3), SLATE, SHADE)
    for k in range(7):
        z = -5.7 + 1.9 * k
        for side in (-1.0, 1.0):
            x0, x1 = sorted((1.4 * side, 1.45 * side))
            shaded_box(m, (x0, 2.35, z - 0.55), (x1, 3.35, z + 0.55), GLASS, 0)
    return m


def box_wagon() -> Mesh:
    """Closed goods wagon, 11 m."""
    m = Mesh()
    _wheels(m, (-3.4, 3.4), 0.48)
    shaded_box(m, (-1.3, 0.75, -5.4), (1.3, 1.05, 5.4), METAL_DARK, SHADE)
    shaded_box(m, (-1.4, 1.05, -5.1), (1.4, 3.6, 5.1), TIMBER, SHADE)
    shaded_box(m, (-1.5, 3.6, -5.3), (1.5, 3.8, 5.3), INDUSTRY, SHADE)
    for side in (-1.0, 1.0):
        x0, x1 = sorted((1.4 * side, 1.5 * side))
        shaded_box(m, (x0, 1.2, -1.1), (x1, 3.4, 1.1), TIMBER, SHADE3)
        for z in (-3.4, 3.4):
            shaded_box(m, (x0, 1.05, z - 0.1), (x1, 3.6, z + 0.1), METAL_DARK, SHADE)
    return m


MODELS: dict[str, Callable[[], Mesh]] = {
    "station_house": station_house,
    "platform": platform,
    "canopy": canopy,
    "crossing": crossing,
    "keeper_house": keeper_house,
    "buffer_stop": buffer_stop,
    "signal": signal,
    "engine": engine,
    "coach": coach,
    "box_wagon": box_wagon,
}


def outputs() -> dict[str, bytes]:
    return {OUT % key: build_glb(f"env_neu_rail_{key}", [Part("Mesh", build())]) for key, build in MODELS.items()}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if committed files differ")
    args = parser.parse_args()
    return write_outputs(outputs(), args.check)


if __name__ == "__main__":
    sys.exit(main())
