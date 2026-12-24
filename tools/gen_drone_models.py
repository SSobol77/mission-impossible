#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the drone models of docs/assets/11-art-bible.md §5 that the placeholder set lacks
(M4-11): DR-RED-KAMI Hornet, DR-RED-JAM Static and DR-BLU-RECON recon quadcopter, as binary glTF
with the mesh helpers of gen_placeholder_models.py (which keeps the target drone, Watcher and decoy).

Contract (same as every generated aircraft): metres, +Y up, forward = -Z, origin at the centre of
mass, one material `mat_palette` sampled by palette UVs, flat shading, a `Body` node; drones with a
pusher propeller add a `Propeller` node and the looping `prop_spin` animation. Sizes carry the art
bible's 1.5x readability scale-up for drones, LOD0 <= 400 triangles, no LOD1.

Usage:
  gen_drone_models.py            write all models (+ minimal .import files mapping the palette)
  gen_drone_models.py --check    exit 1 if a committed model differs from the generator
"""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_placeholder_models as gpm  # noqa: E402
from gen_placeholder_models import Mesh, Part, SpinAnimation, box, loft, panel, ring  # noqa: E402

K = 1.5  # art bible §5 readability scale-up
SIDES = 6
# Palette columns after the art-bible §2 table order (see gen_palette.py).
GLASS, RUBBER, SLATE = 21, 22, 26

# Triangle budget per model (art bible §5: drones LOD0 <= 400).
BUDGET = 400


def hornet() -> tuple[Mesh, Mesh, tuple[float, float, float]]:
    """DR-RED-KAMI Hornet: slim loitering munition, mid wing, X-tail, pusher prop, orange warhead and
    tail tips (the blinking orange light is FX). Physical span 2.4 m."""
    body = Mesh()
    fuselage = [
        ring(-1.0 * K, 0.04 * K, 0.04 * K, SIDES),
        ring(-0.8 * K, 0.12 * K, 0.12 * K, SIDES),
        ring(0.5 * K, 0.12 * K, 0.12 * K, SIDES),
        ring(0.85 * K, 0.06 * K, 0.06 * K, SIDES),
    ]
    loft(body, fuselage[:2], gpm.RED_ACCENT, None, cap_front=True, cap_back=False)
    loft(body, fuselage[1:], gpm.RED_DARK, gpm.METAL_DARK, cap_front=False, cap_back=True)
    for side in (-1.0, 1.0):
        # Swept mid wing.
        panel(body, (0.0, 0.0, -0.3 * K), (0.0, 0.0, 0.1 * K), (side * 1.2 * K, 0.0, 0.05 * K),
              (side * 1.2 * K, 0.0, 0.25 * K), 0.05 * K, 0.025 * K, gpm.RED_PRIMARY, gpm.METAL_DARK)
    for k in range(4):
        # X-tail: four fins at 45 degrees, orange tips.
        a = math.radians(45.0 + 90.0 * k)
        d = (math.sin(a), math.cos(a))
        r0, r1 = 0.08 * K, 0.42 * K
        panel(body, (d[0] * r0, d[1] * r0, 0.5 * K), (d[0] * r0, d[1] * r0, 0.82 * K),
              (d[0] * r1, d[1] * r1, 0.7 * K), (d[0] * r1, d[1] * r1, 0.86 * K), 0.03 * K, 0.02 * K,
              gpm.RED_ACCENT if k % 2 == 0 else gpm.RED_PRIMARY, None, vertical=abs(d[0]) < 0.5)
    prop = Mesh()
    for side in (-1.0, 1.0):
        panel(prop, (0.0, side * 0.03 * K, -0.02 * K), (0.0, side * 0.03 * K, 0.02 * K),
              (0.0, side * 0.3 * K, -0.01 * K), (0.0, side * 0.3 * K, 0.01 * K), 0.03 * K, 0.015 * K,
              gpm.METAL_DARK, None, vertical=True)
    return body, prop, (0.0, 0.0, 0.9 * K)


def static_jammer() -> Mesh:
    """DR-RED-JAM Static: round body with a crimson emitter ring, four antenna masts and a small
    pusher-less tail; slow and conspicuous (the pulsing ring is FX). Physical span 2.2 m."""
    mesh = Mesh()
    hull = [
        ring(-0.7 * K, 0.1 * K, 0.08 * K, 8),
        ring(-0.45 * K, 0.45 * K, 0.3 * K, 8),
        ring(0.3 * K, 0.45 * K, 0.3 * K, 8),
        ring(0.7 * K, 0.12 * K, 0.1 * K, 8),
    ]
    loft(mesh, hull, gpm.RED_DARK, gpm.METAL_DARK, cap_front=True, cap_back=True)
    # Emitter ring: a flat band around the hull's waist.
    band = [ring(-0.1 * K, 0.52 * K, 0.08 * K, 8), ring(0.1 * K, 0.52 * K, 0.08 * K, 8)]
    loft(mesh, band, gpm.RED_ACCENT, None, cap_front=True, cap_back=True)
    for sx, sz in ((-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)):
        # Antenna masts with dark tips.
        x, z = sx * 0.28 * K, sz * 0.22 * K
        box(mesh, (x - 0.02 * K, 0.25 * K, z - 0.02 * K), (x + 0.02 * K, 0.75 * K, z + 0.02 * K), gpm.METAL_LIGHT)
        box(mesh, (x - 0.04 * K, 0.75 * K, z - 0.04 * K), (x + 0.04 * K, 0.82 * K, z + 0.04 * K), SLATE)
    for side in (-1.0, 1.0):
        # Stub wings.
        panel(mesh, (side * 0.4 * K, 0.0, -0.2 * K), (side * 0.4 * K, 0.0, 0.25 * K),
              (side * 1.1 * K, 0.0, 0.0), (side * 1.1 * K, 0.0, 0.25 * K), 0.06 * K, 0.03 * K,
              gpm.RED_PRIMARY, gpm.METAL_DARK)
    return mesh


def recon_quad() -> Mesh:
    """DR-BLU-RECON recon quadcopter: cobalt body, four arms with rotor discs (motion-blurred, so no
    spin node), gimbal camera under the nose. Physical size 1.6 m across."""
    mesh = Mesh()
    box(mesh, (-0.22 * K, -0.08 * K, -0.3 * K), (0.22 * K, 0.1 * K, 0.3 * K), gpm.BLUE_PRIMARY, gpm.METAL_DARK)
    for sx, sz in ((-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)):
        x, z = sx * 0.55 * K, sz * 0.55 * K
        # Arm from the body corner to the motor.
        panel(mesh, (sx * 0.18 * K, 0.04 * K, sz * 0.2 * K), (sx * 0.22 * K, 0.04 * K, sz * 0.26 * K),
              (x - sx * 0.02 * K, 0.04 * K, z - sz * 0.04 * K), (x, 0.04 * K, z), 0.05 * K, 0.04 * K,
              gpm.BLUE_DARK, None)
        box(mesh, (x - 0.05 * K, 0.0, z - 0.05 * K), (x + 0.05 * K, 0.12 * K, z + 0.05 * K), gpm.METAL_DARK)
        # Rotor disc: a hexagonal blur disc above the motor, visible from above and below.
        y, r = 0.14 * K, 0.32 * K
        rim = [(x + r * math.cos(math.tau * i / SIDES), y, z + r * math.sin(math.tau * i / SIDES))
               for i in range(SIDES)]
        for i in range(SIDES):
            a, b = rim[i], rim[(i + 1) % SIDES]
            mesh.tri((x, y, z), a, b, gpm.BLUE_ACCENT, None, (0.0, 1.0, 0.0))
            mesh.tri((x, y, z), a, b, gpm.METAL_DARK, None, (0.0, -1.0, 0.0))
    # Gimbal camera: dark ball with a glass lens facing forward.
    box(mesh, (-0.08 * K, -0.22 * K, -0.32 * K), (0.08 * K, -0.08 * K, -0.16 * K), RUBBER)
    box(mesh, (-0.05 * K, -0.19 * K, -0.35 * K), (0.05 * K, -0.11 * K, -0.32 * K), GLASS)
    return mesh


def hornet_glb() -> bytes:
    body, prop, origin = hornet()
    return gpm.build_glb("dr_red_hornet", [Part("Body", body), Part("Propeller", prop, origin)],
                         [SpinAnimation("prop_spin", "Propeller")])


MODELS = {
    "assets/drones/red/hornet/dr_red_hornet.glb": hornet_glb,
    "assets/drones/red/static/dr_red_static.glb": lambda: gpm.build_glb("dr_red_static", [Part("Body", static_jammer())]),
    "assets/drones/blue/recon/dr_blu_recon_quad.glb": lambda: gpm.build_glb("dr_blu_recon_quad",
                                                                            [Part("Body", recon_quad())]),
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare instead of writing")
    args = parser.parse_args()
    return gpm.write_outputs({rel: build() for rel, build in MODELS.items()}, args.check)


if __name__ == "__main__":
    sys.exit(main())
