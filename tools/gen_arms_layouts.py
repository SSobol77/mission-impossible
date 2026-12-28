#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Measure where pylons, gun barrels, turrets and bomb bay doors sit on every airframe (M8-53).

Writes `content/arms/<team>_<type>.tres` (ArmsLayoutDef). The table below only says how many of each an airframe
has and roughly where; the exact points are measured on the LOD0 mesh, so that a pylon starts at the skin of the
wing and a barrel leaves the skin of the nose. Run it again after changing an airframe.

Usage:
  gen_arms_layouts.py            write the layouts
  gen_arms_layouts.py --check    exit 1 if a committed layout differs
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gen_placeholder_models as gpm  # noqa: E402
from gen_landing_gear import Tris, airframe, model_path  # noqa: E402
from gen_placeholder_models import Vec3  # noqa: E402

DORSAL, VENTRAL, TAIL = 0, 1, 2
# ArmsLayoutDef.Barrel
PORT, BLISTER, BALL = 0, 1, 2
# Part of the wing chord, from the leading edge, where the middle of a store hangs.
CHORD_SHARE = 0.42
STEP = 0.05
# A wing is found where the skin has at least this chord.
MIN_CHORD = 0.5


@dataclass(frozen=True)
class Arms:
    """Arms of one airframe, in metres of the model. Each gun is a pair (x and -x) unless x = 0 or it is `single`.

    The places follow real aircraft of the same kind (docs/04 "Where the guns sit"):
      ("wing", x)       in the leading edge at x, outside the propeller disc;
      ("nose", x, y)    port in the front of the fuselage;
      ("ball", x, y)    the same on a ball mount in a glazed nose;
      ("deck", x, z)    trough in the top of the engine cowling, muzzle at z, ahead of the windscreen;
      ("top", x, z)     on feet on the cowling, muzzle at z (the first war's way);
      ("cheek", y, z)   blister on the side of the fuselage at height y, muzzle at z.
    `turrets` = (mount, z)."""

    guns: tuple[tuple, ...]
    pylons: tuple[float, ...] = ()
    centre: float | None = None
    bay: tuple[float, float, float] | None = None  # z front, z rear, width
    turrets: tuple[tuple[int, float], ...] = ()
    barrel: tuple[float, float] = (0.9, 0.05)  # length, radius
    # How far the muzzle stands out of the skin.
    out: float = 0.45
    turret_radius: float = 0.5
    pylon_height: float = 0.2
    # The turret replaces a dome of the model: how far its ring lies under the highest point of that dome.
    turret_sink: float = 0.0
    # One gun on the left side only.
    single: bool = False


ARMS: dict[tuple[str, str], Arms] = {
    ("blue", "biplane_t1"): Arms((("top", 0.24, -3.2),), (1.9,), 0.9, barrel=(1.3, 0.075)),
    ("blue", "scout_t1"): Arms((("cheek", 0.4, -5.5),), barrel=(1.0, 0.045), single=True),
    ("blue", "scout_t2"): Arms((("cheek", 0.05, -3.55),), barrel=(0.8, 0.035)),
    ("blue", "scout_t3"): Arms((("cheek", -0.3, -3.5),), barrel=(0.8, 0.035)),
    ("blue", "stork_t1"): Arms((("cheek", -0.12, -2.1),), barrel=(0.8, 0.035), single=True),
    ("blue", "falcon_t1"): Arms((("wing", 1.95), ("wing", 2.2), ("wing", 2.45)), (3.05, 3.95), barrel=(0.7, 0.045),
                                out=0.35),
    ("blue", "goshawk_t1"): Arms((("wing", 2.66),), (3.4,), 0.2, barrel=(1.3, 0.06), out=0.15),
    ("blue", "fighter_t1_la"): Arms((("deck", 0.24, -3.3),), (2.3, 3.2), barrel=(1.0, 0.045)),
    ("blue", "fighter_t2"): Arms((("cheek", -0.32, -3.45),), (1.7, 2.6, 3.5), barrel=(0.9, 0.045)),
    ("blue", "fighter_t3"): Arms((("cheek", -0.35, -3.85),), (2.1, 3.2), barrel=(1.0, 0.05)),
    ("blue", "bomber_t1"): Arms((("nose", 0.2, -0.35), ("cheek", -0.58, -5.7)), bay=(-1.6, 2.2, 0.95),
                                turrets=((DORSAL, 1.2),), barrel=(1.0, 0.045), out=0.25, turret_radius=0.55),
    ("blue", "bomber_t2"): Arms((("nose", 0.21, -0.38), ("cheek", -0.62, -6.3)), bay=(-1.8, 2.0, 1.0),
                                turrets=((DORSAL, 1.4), (VENTRAL, 3.6)), barrel=(1.1, 0.05), out=0.25, turret_radius=0.55),
    ("blue", "bomber_t3"): Arms((("nose", 0.24, -0.45), ("cheek", -0.72, -7.4)), bay=(-2.0, 2.4, 1.15),
                                turrets=((DORSAL, 1.6), (VENTRAL, 4.2)), barrel=(1.2, 0.055), out=0.25, turret_radius=0.62),
    ("blue", "condor_t1"): Arms((("ball", 0.13, -0.5), ("cheek", -0.7, -6.4)), bay=(-2.4, 2.0, 1.2),
                                turrets=((DORSAL, -3.0), (TAIL, 0.1)), barrel=(1.1, 0.05), out=0.55,
                                turret_radius=0.72, turret_sink=0.42),
    ("blue", "kestrel_t1"): Arms((("deck", 0.22, -2.35),), (1.75, 2.35, 2.95), barrel=(0.55, 0.045)),
    ("red", "scout_t1"): Arms((("nose", 0.0, -0.16),), barrel=(0.8, 0.04), out=0.25),
    ("red", "scout_t2"): Arms((("cheek", -0.28, -3.2),), barrel=(0.8, 0.035)),
    ("red", "scout_t3"): Arms((("cheek", -0.3, -3.5),), barrel=(0.8, 0.035)),
    ("red", "fighter_t1"): Arms((("wing", 1.35),), (2.0, 3.0), barrel=(0.9, 0.045), out=0.42),
    ("red", "fighter_t2"): Arms((("cheek", -0.35, -3.85),), (1.9, 2.8, 3.7), barrel=(0.9, 0.045)),
    ("red", "fighter_t3"): Arms((("cheek", -0.38, -4.25),), (2.2, 3.3), barrel=(1.0, 0.05)),
    ("red", "bomber_t1"): Arms((("nose", 0.2, -0.35), ("cheek", -0.58, -6.3)), bay=(-1.6, 2.4, 0.95),
                               turrets=((DORSAL, 1.4),), barrel=(1.0, 0.045), out=0.25, turret_radius=0.55),
    ("red", "bomber_t2"): Arms((("nose", 0.24, -0.42), ("cheek", -0.7, -7.1)), bay=(-1.8, 2.4, 1.1),
                               turrets=((DORSAL, 1.6), (VENTRAL, 4.0)), barrel=(1.2, 0.055), out=0.25, turret_radius=0.6),
    ("red", "bomber_t3"): Arms((("nose", 0.26, -0.5), ("cheek", -0.8, -8.7)), bay=(-2.2, 2.8, 1.3),
                               turrets=((DORSAL, 1.8), (VENTRAL, 4.8)), barrel=(1.3, 0.06), out=0.25, turret_radius=0.7),
}


@dataclass
class Airframe:
    tris: Tris
    hits: dict[tuple[int, float, float], list[float]] = field(default_factory=dict)

    def along(self, axis: int, u: float, v: float) -> list[float]:
        """Sorted coordinates on `axis` where the line through (u, v) of the two other axes cuts the skin."""
        key = (axis, round(u, 4), round(v, 4))
        if key not in self.hits:
            i, j = [k for k in range(3) if k != axis]
            found: list[float] = []
            for a, b, c in self.tris:
                d = (b[j] - c[j]) * (a[i] - c[i]) + (c[i] - b[i]) * (a[j] - c[j])
                if abs(d) < 1e-9:
                    continue
                s = ((b[j] - c[j]) * (u - c[i]) + (c[i] - b[i]) * (v - c[j])) / d
                t = ((c[j] - a[j]) * (u - c[i]) + (a[i] - c[i]) * (v - c[j])) / d
                if s >= 0.0 and t >= 0.0 and s + t <= 1.0:
                    found.append(s * a[axis] + t * b[axis] + (1.0 - s - t) * c[axis])
            self.hits[key] = sorted(found)
        return self.hits[key]

    def chord(self, x: float) -> tuple[float, float]:
        """Leading and trailing edge of the wing at `x`: the first stretch of skin from the front."""
        zs = [p[2] for tri in self.tris for p in tri]
        z = min(zs)
        start: float | None = None
        while z < max(zs):
            inside = bool(self.along(1, x, z))
            if inside and start is None:
                start = z
            elif not inside and start is not None:
                if z - start >= MIN_CHORD:
                    return start, z
                start = None
            z += STEP
        raise ValueError(f"no wing at x = {x}")

    def below(self, x: float, z: float) -> Vec3:
        return (x, self.along(1, x, z)[0], z)

    def above(self, x: float, z: float) -> Vec3:
        return (x, self.along(1, x, z)[-1], z)


def muzzles(frame: Airframe, arms: Arms) -> tuple[list[Vec3], list[int]]:
    """Front ends of the barrels and how each one leaves the skin."""
    out: list[Vec3] = []
    mounts: list[int] = []
    length, radius = arms.barrel
    for gun in arms.guns:
        kind, mount = gun[0], PORT
        if kind == "wing":
            x = gun[1]
            front, _ = frame.chord(x)
            heights = frame.along(1, x, front + 0.12)
            point = (x, (heights[0] + heights[-1]) / 2.0, front - arms.out)
        elif kind in ("nose", "ball"):
            x = gun[1]
            point = (x, gun[2], frame.along(2, x, gun[2])[0] - arms.out)
            mount = BALL if kind == "ball" else PORT
        elif kind == "deck":
            # Half of the barrel shows in its trough; the skin rises behind it.
            x = gun[1]
            point = (x, frame.above(x, gun[2] + length * 0.25)[1] + radius * 0.3, gun[2])
        elif kind == "top":
            x = gun[1]
            tops = [frame.above(x, gun[2] + length * k / 6.0)[1] for k in range(1, 6)]
            point = (x, max(tops) + radius * 0.8, gun[2])
        else:
            # The barrel runs along the widest skin of its length, so that it never floats beside the fuselage.
            y, z = gun[1], gun[2]
            sides = [min(x for x in frame.along(0, y, z + length * k / 6.0) if x > 0.0) for k in range(1, 7)]
            point = (sides[2] + radius * 0.6, y, z)
            mount = BLISTER
        if arms.single:
            point = (-point[0], point[1], point[2])
        out.append(point)
        mounts.append(mount)
        if point[0] != 0.0 and not arms.single:
            out.append((-point[0], point[1], point[2]))
            mounts.append(mount)
    return out, mounts


def layout(team: str, kind: str, arms: Arms) -> str:
    frame = Airframe(airframe(model_path(team, kind)))
    pylons = []
    for x in arms.pylons:
        front, rear = frame.chord(x)
        z = front + (rear - front) * CHORD_SHARE
        pylons.append(frame.below(x, z))
    points: list[Vec3] = []
    for mount, at in arms.turrets:
        if mount == TAIL:
            points.append((0.0, at, frame.along(2, 0.0, at)[-1] - 0.1))
        else:
            x, y, z = frame.above(0.0, at) if mount == DORSAL else frame.below(0.0, at)
            points.append((x, y - arms.turret_sink, z))

    def vec(p: Vec3) -> str:
        return "Vector3(" + ", ".join(num(c) for c in p) + ")"

    def num(c: float) -> str:
        r = round(c, 3)
        return str(int(r)) if r == int(r) else str(r)

    def array(ps: list[Vec3]) -> str:
        return "PackedVector3Array(" + ", ".join(num(c) for p in ps for c in p) + ")"

    lines = [
        '[gd_resource type="Resource" script_class="ArmsLayoutDef" format=3]',
        "",
        '[ext_resource type="Script" path="res://src/data/arms_layout_def.gd" id="1_def"]',
        "",
        "[resource]",
        'script = ExtResource("1_def")',
        f'id = &"{team}_{kind}"',
    ]
    if pylons:
        lines.append(f"pylons = {array(pylons)}")
        lines.append(f"pylon_height = {num(arms.pylon_height)}")
    if arms.centre is not None:
        lines.append(f"centre = {vec(frame.below(0.0, arms.centre))}")
    if arms.bay is not None:
        front, rear, width = arms.bay
        a, b = frame.below(0.0, front), frame.below(0.0, rear)
        # The belly is round: the doors lie under its deepest point.
        sag = max(a[1] + (b[1] - a[1]) * k / 8.0 - frame.below(0.0, front + (rear - front) * k / 8.0)[1]
                  for k in range(9))
        lines += ["internal_bay = true", f"bay_front = {vec((0.0, a[1] - sag, front))}",
                  f"bay_rear = {vec((0.0, b[1] - sag, rear))}", f"bay_width = {num(width)}"]
    fronts, mounts = muzzles(frame, arms)
    lines += [f"muzzles = {array(fronts)}",
              "barrel_mounts = PackedInt32Array(" + ", ".join(str(m) for m in mounts) + ")",
              f"barrel_length = {num(arms.barrel[0])}",
              f"barrel_radius = {num(arms.barrel[1])}"]
    if points:
        lines += [f"turret_points = {array(points)}",
                  "turret_mounts = PackedInt32Array(" + ", ".join(str(m) for m, _ in arms.turrets) + ")",
                  f"turret_radius = {num(arms.turret_radius)}"]
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="compare instead of writing")
    args = parser.parse_args()
    outputs = {f"content/arms/{team}_{kind}.tres": layout(team, kind, arms).encode("utf-8")
               for (team, kind), arms in ARMS.items()}
    return gpm.write_outputs(outputs, args.check)


if __name__ == "__main__":
    sys.exit(main())
