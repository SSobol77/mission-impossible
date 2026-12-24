#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the weapon and munition models WP-* of docs/assets/11-art-bible.md §7 (M4-12) as binary
glTF without Blender, with the mesh helpers of gen_placeholder_models.py.

Contract (same as every generated model): metres, +Y up, forward = -Z, origin at the centre of the
store (where it hangs from its pylon: the top of the body), one material `mat_palette` sampled by
palette UVs, flat shading. Each file has one node `Body`. Sizes carry the art bible's 1.5x
readability scale-up for small objects, like the drones, so stores read on the aircraft at the
chase-camera distance and the in-flight pools can use the meshes unscaled.

Faction identity: Blue missiles have "+" fins and a cyan seeker band, Red missiles have "x" fins
(rotated 45 degrees) and an orange band; neutral munitions are slate with a crimson nose band.

Usage:
  gen_weapon_models.py            write all models (+ minimal .import files mapping the palette)
  gen_weapon_models.py --check    exit 1 if a committed model differs from the generator
"""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_placeholder_models as gpm  # noqa: E402
from gen_placeholder_models import Mesh, Part, loft, panel, ring  # noqa: E402

BLUE_ACCENT = gpm.BLUE_ACCENT
BLUE_DARK = gpm.BLUE_DARK
RED_ACCENT = gpm.RED_ACCENT
RED_PRIMARY = gpm.RED_PRIMARY
RED_DARK = gpm.RED_DARK
METAL_DARK = gpm.METAL_DARK
# Palette columns after the art-bible §2 table order (see gen_palette.py).
IVORY, GLASS, RUBBER, CRIMSON, SLATE = 19, 21, 22, 23, 26

SIDES = 6


def body(sections: list[tuple[float, float, int]], top: float) -> Mesh:
    """Round body from (z, radius, colour) stations, front (-Z) to back; the colour of a station
    paints the segment behind it. The body hangs below y = `top` (its pylon attachment)."""
    mesh = Mesh()
    rings = [ring(z, r, r, SIDES, top - max(r for _, r, _ in sections)) for z, r, _ in sections]
    for s in range(len(sections) - 1):
        loft(mesh, [rings[s], rings[s + 1]], sections[s][2], None, cap_front=s == 0,
             cap_back=s == len(sections) - 2)
    return mesh


def fins(mesh: Mesh, z_le: float, z_te: float, root: float, span: float, centre_y: float, colour: int,
         rotation_deg: float, count: int = 4, sweep: float = 0.4) -> None:
    """`count` swept fins around the body axis at `centre_y`, starting `rotation_deg` from +Y."""
    for k in range(count):
        a = math.radians(rotation_deg + 360.0 * k / count)
        d = (math.sin(a), math.cos(a))

        def at(radius: float, z: float) -> gpm.Vec3:
            return (d[0] * radius, centre_y + d[1] * radius, z)

        chord = z_te - z_le
        tip_le = z_le + chord * sweep
        panel(mesh, at(root, z_le), at(root, z_te), at(root + span, tip_le), at(root + span, z_te), 0.05, 0.03,
              colour, None, vertical=abs(d[0]) < 0.5)


def missile(length: float, radius: float, faction: str, seeker: int, long_wings: bool) -> Mesh:
    """IR (short canards) or radar (long mid wings) air-to-air missile."""
    band = BLUE_ACCENT if faction == "blue" else RED_ACCENT
    tail = BLUE_DARK if faction == "blue" else RED_DARK
    rot = 0.0 if faction == "blue" else 45.0
    half = length / 2
    mesh = body([(-half, radius * 0.25, seeker), (-half + length * 0.12, radius, band),
                 (-half + length * 0.2, radius, IVORY), (half, radius * 0.9, IVORY)], 0.0)
    cy = -radius
    if long_wings:
        fins(mesh, -half + length * 0.35, -half + length * 0.62, radius * 0.9, radius * 1.4, cy, IVORY, rot,
             sweep=0.55)
    else:
        fins(mesh, -half + length * 0.2, -half + length * 0.3, radius * 0.9, radius * 0.9, cy, IVORY, rot, sweep=0.3)
    fins(mesh, half - length * 0.16, half, radius * 0.85, radius * 1.5, cy, tail, rot)
    return mesh


def ir_missile(faction: str) -> Mesh:
    return missile(3.2, 0.16, faction, GLASS, long_wings=False)


def radar_missile(faction: str) -> Mesh:
    return missile(4.0, 0.18, faction, RUBBER, long_wings=True)


def sam_missile() -> Mesh:
    """WP-RED-SAM-MSL: large two-stage body, red nose band, big tail fins and mid wings."""
    length, radius = 5.0, 0.26
    half = length / 2
    mesh = body([(-half, radius * 0.3, RUBBER), (-half + 0.55, radius, RED_PRIMARY), (-half + 0.9, radius, IVORY),
                 (0.6, radius, IVORY), (0.75, radius * 1.15, METAL_DARK), (half, radius * 1.15, METAL_DARK)], 0.0)
    cy = -radius * 1.15
    fins(mesh, -half + 1.2, -half + 2.0, radius * 0.9, radius * 1.0, cy, IVORY, 45.0, sweep=0.5)
    fins(mesh, half - 1.0, half, radius * 1.1, radius * 2.0, cy, RED_DARK, 45.0)
    return mesh


def rocket() -> Mesh:
    """WP-NEU-ROCKET: one unguided rocket with three wrap-around fins."""
    length, radius = 1.6, 0.09
    half = length / 2
    mesh = body([(-half, radius * 0.2, CRIMSON), (-half + 0.25, radius, SLATE), (half, radius, SLATE)], 0.0)
    fins(mesh, half - 0.25, half, radius * 0.9, radius * 1.2, -radius, METAL_DARK, 0.0, count=3, sweep=0.2)
    return mesh


def rocket_pod() -> Mesh:
    """WP-NEU-ROCKET pod of 7: octagonal tube, rounded nose fairing, seven dark tube mouths in front."""
    radius, length = 0.36, 1.9
    half = length / 2
    mesh = Mesh()
    sides = 8
    cy = -radius
    rings = [ring(-half, radius * 0.92, radius * 0.92, sides, cy), ring(-half + 0.12, radius, radius, sides, cy),
             ring(half - 0.2, radius, radius, sides, cy), ring(half, radius * 0.6, radius * 0.6, sides, cy)]
    loft(mesh, rings, SLATE, METAL_DARK, cap_front=False, cap_back=True)
    # Front plate with seven tube mouths (centre + hexagon), each a small dark hexagon just in front.
    centre = (0.0, cy, -half)
    for i in range(sides):
        mesh.tri(centre, rings[0][i], rings[0][(i + 1) % sides], METAL_DARK, None, (0.0, 0.0, -1.0))
    tube = 0.09
    mouths = [(0.0, 0.0)] + [(0.2 * math.cos(math.pi / 3 * k), 0.2 * math.sin(math.pi / 3 * k)) for k in range(6)]
    for mx, my in mouths:
        z = -half - 0.005
        c = (mx, cy + my, z)
        hexagon = [(mx + tube * math.cos(math.pi / 3 * k), cy + my + tube * math.sin(math.pi / 3 * k), z)
                   for k in range(6)]
        for k in range(6):
            mesh.tri(c, hexagon[k], hexagon[(k + 1) % 6], RUBBER, None, (0.0, 0.0, -1.0))
    return mesh


def bomb_250() -> Mesh:
    """WP-NEU-BOMB-250: slate body with a crimson nose band and a box tail."""
    length, radius = 1.8, 0.22
    half = length / 2
    mesh = body([(-half, radius * 0.35, CRIMSON), (-half + 0.3, radius, SLATE), (half - 0.45, radius, SLATE),
                 (half, radius * 0.35, METAL_DARK)], 0.0)
    fins(mesh, half - 0.45, half, radius * 0.3, radius * 1.0, -radius, METAL_DARK, 45.0, sweep=0.0)
    return mesh


def glide_bomb() -> Mesh:
    """WP-BLU-BOMB-GLIDE: bomb body with small straight wings, tail fins and a cyan seeker nose."""
    length, radius = 2.4, 0.25
    half = length / 2
    mesh = body([(-half, radius * 0.4, BLUE_ACCENT), (-half + 0.3, radius, BLUE_DARK),
                 (-half + 0.45, radius, SLATE), (half - 0.4, radius, SLATE), (half, radius * 0.5, METAL_DARK)], 0.0)
    cy = -radius
    for side in (-1.0, 1.0):
        panel(mesh, (side * radius * 0.8, cy + radius * 0.6, -0.35), (side * radius * 0.8, cy + radius * 0.6, 0.25),
              (side * 1.1, cy + radius * 0.6, -0.15), (side * 1.1, cy + radius * 0.6, 0.25), 0.05, 0.03, SLATE, None)
    fins(mesh, half - 0.4, half, radius * 0.45, radius * 1.1, cy, BLUE_DARK, 45.0, sweep=0.3)
    return mesh


def glb(name: str, mesh: Mesh) -> bytes:
    return gpm.build_glb(name, [Part("Body", mesh)])


MODELS = {
    "assets/weapons/neutral/rocket/wp_neu_rocket.glb": lambda: glb("wp_neu_rocket", rocket()),
    "assets/weapons/neutral/rocket/wp_neu_rocket_pod.glb": lambda: glb("wp_neu_rocket_pod", rocket_pod()),
    "assets/weapons/blue/msl_ir/wp_blu_msl_ir.glb": lambda: glb("wp_blu_msl_ir", ir_missile("blue")),
    "assets/weapons/red/msl_ir/wp_red_msl_ir.glb": lambda: glb("wp_red_msl_ir", ir_missile("red")),
    "assets/weapons/blue/msl_rdr/wp_blu_msl_rdr.glb": lambda: glb("wp_blu_msl_rdr", radar_missile("blue")),
    "assets/weapons/red/msl_rdr/wp_red_msl_rdr.glb": lambda: glb("wp_red_msl_rdr", radar_missile("red")),
    "assets/weapons/neutral/bomb_250/wp_neu_bomb_250.glb": lambda: glb("wp_neu_bomb_250", bomb_250()),
    "assets/weapons/blue/bomb_glide/wp_blu_bomb_glide.glb": lambda: glb("wp_blu_bomb_glide", glide_bomb()),
    "assets/weapons/red/sam_msl/wp_red_sam_msl.glb": lambda: glb("wp_red_sam_msl", sam_missile()),
}

# Triangle budgets per model (docs/assets/11-art-bible.md §7).
BUDGETS = {
    "wp_neu_rocket": 120,
    "wp_neu_rocket_pod": 300,
    "wp_blu_msl_ir": 150,
    "wp_red_msl_ir": 150,
    "wp_blu_msl_rdr": 180,
    "wp_red_msl_rdr": 180,
    "wp_neu_bomb_250": 100,
    "wp_blu_bomb_glide": 200,
    "wp_red_sam_msl": 180,
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare instead of writing")
    args = parser.parse_args()
    return gpm.write_outputs({rel: build() for rel, build in MODELS.items()}, args.check)


if __name__ == "__main__":
    sys.exit(main())
