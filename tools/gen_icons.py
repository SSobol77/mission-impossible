#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate icon set v1 (M3-12, docs/assets/14-ui.md §5) as SVG: 64 dp grid, 2 dp stroke, filled glyphs.

Every glyph is built from simple geometry in this file, so the icons are own work and
byte-reproducible: `--check` rebuilds them in memory and compares with the committed files.

Families and naming (docs/assets/README.md §2, category `ui`):
- Units: `ui_blu_unit_<name>.svg` (ally: rounded-square frame, Blue primary fill) and
  `ui_red_unit_<name>.svg` (enemy: diamond frame, Red primary fill). Ally and enemy differ by frame
  **shape** as well as colour, so they stay distinguishable in greyscale and for colour-blind players.
- Weapons, objectives, UI: `ui_neu_<family>_<name>.svg`, a light glyph on transparent ground, meant to
  be tinted with `modulate` (objectives and rewards in Objective yellow, docs/assets/14 §1).

Usage: python3 tools/gen_icons.py [--check]
"""

from __future__ import annotations

import argparse
import math
import sys
from collections.abc import Callable
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ICON_DIR = ROOT / "assets" / "ui" / "icons"
GENERATED_LIST = ROOT / "assets" / "generated_assets.txt"
COMMAND = "python3 tools/gen_icons.py"

SIZE = 64
STROKE = 2.0
GLYPH = "#E8EEF5"
INK = "#0E1726"
ALLY_FILL = "#2D6CDF"
ALLY_EDGE = "#5FD3F3"
ENEMY_FILL = "#C8312B"
ENEMY_EDGE = "#FF8A3D"

Point = tuple[float, float]


def _f(v: float) -> str:
    """Compact, stable number formatting."""
    text = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def poly(points: list[Point], fill: str = GLYPH) -> str:
    pts = " ".join(f"{_f(x)},{_f(y)}" for x, y in points)
    return f'<polygon points="{pts}" fill="{fill}"/>'


def rect(x: float, y: float, w: float, h: float, r: float = 0.0, fill: str = GLYPH) -> str:
    radius = f' rx="{_f(r)}"' if r > 0 else ""
    return f'<rect x="{_f(x)}" y="{_f(y)}" width="{_f(w)}" height="{_f(h)}"{radius} fill="{fill}"/>'


def circle(cx: float, cy: float, r: float, fill: str = GLYPH) -> str:
    return f'<circle cx="{_f(cx)}" cy="{_f(cy)}" r="{_f(r)}" fill="{fill}"/>'


def ring(cx: float, cy: float, r: float, width: float = STROKE * 1.5, color: str = GLYPH) -> str:
    return f'<circle cx="{_f(cx)}" cy="{_f(cy)}" r="{_f(r)}" fill="none" stroke="{color}" stroke-width="{_f(width)}"/>'


def line(points: list[Point], width: float = STROKE * 1.5, color: str = GLYPH) -> str:
    pts = " ".join(f"{_f(x)},{_f(y)}" for x, y in points)
    return (
        f'<polyline points="{pts}" fill="none" stroke="{color}" stroke-width="{_f(width)}" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
    )


def arc(cx: float, cy: float, r: float, start_deg: float, end_deg: float, width: float = STROKE * 1.5) -> str:
    """Open circular arc (degrees, 0 = +x, clockwise on screen)."""
    steps = max(4, int(abs(end_deg - start_deg) / 10))
    pts = [
        (cx + r * math.cos(math.radians(start_deg + (end_deg - start_deg) * i / steps)),
         cy + r * math.sin(math.radians(start_deg + (end_deg - start_deg) * i / steps)))
        for i in range(steps + 1)
    ]
    return line(pts, width)


def mirror(half: list[Point], axis_x: float = 32.0) -> list[Point]:
    """Closes a left-half outline (top to bottom) with its mirror image about x = axis_x."""
    return half + [(2 * axis_x - x, y) for x, y in reversed(half)]


def star_points(cx: float, cy: float, outer: float, inner: float) -> list[Point]:
    pts: list[Point] = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.radians(-90 + 36 * i)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def gear_points(cx: float, cy: float, outer: float, inner: float, teeth: int) -> list[Point]:
    pts: list[Point] = []
    step = 360.0 / teeth
    for i in range(teeth):
        base = -90 + i * step
        for offset, r in ((-0.30, inner), (-0.18, outer), (0.18, outer), (0.30, inner)):
            a = math.radians(base + offset * step)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def up_badge() -> str:
    """Small up-arrow badge (upgrade icons), bottom right."""
    return circle(49, 49, 10, INK) + poly([(49, 41), (56, 50), (52, 50), (52, 56), (46, 56), (46, 50), (42, 50)])


# --- Unit glyphs (drawn inside the frame, roughly x/y 16..48) ---


def g_scout() -> str:
    body = mirror([(32, 14), (30, 18), (30, 28), (15, 30), (15, 34), (30, 34), (30, 42), (25, 46), (25, 48), (32, 47)])
    return poly(body)


def g_fighter() -> str:
    return poly(mirror([(32, 13), (29, 22), (16, 38), (16, 42), (29, 38), (28, 45), (23, 50), (32, 48)]))


def g_bomber() -> str:
    wing = mirror([(32, 15), (29, 20), (29, 26), (12, 32), (12, 37), (29, 35), (29, 43), (22, 48), (22, 50), (32, 49)])
    engines = "".join(rect(x - 2, 28, 4, 9, 1.5, INK) for x in (19, 24, 40, 45))
    return poly(wing) + engines


def g_drone_recon() -> str:
    arms = line([(20, 20), (44, 44)], 4) + line([(44, 20), (20, 44)], 4)
    rotors = "".join(circle(x, y, 6.5) for x, y in ((20, 20), (44, 20), (20, 44), (44, 44)))
    return arms + rotors + circle(32, 32, 5, INK) + circle(32, 32, 3)


def g_drone_kamikaze() -> str:
    dart = poly([(32, 14), (44, 44), (32, 38), (20, 44)])
    return dart + poly([(32, 44), (35, 50), (32, 48), (29, 50)])


def g_drone_jammer() -> str:
    body = line([(24, 32), (40, 32)], 4) + circle(24, 32, 5.5) + circle(40, 32, 5.5) + rect(29, 28, 6, 8, 2)
    waves = arc(32, 32, 13, 200, 340, 2.5) + arc(32, 32, 18, 205, 335, 2.5)
    return body + waves


def g_tank() -> str:
    return rect(16, 34, 32, 12, 4) + rect(22, 26, 16, 10, 3) + rect(36, 28.5, 14, 4, 1.5) + "".join(
        circle(x, 46, 2.2, INK) for x in (21, 27, 33, 39, 45 - 2)
    )


def g_apc() -> str:
    hull = poly([(15, 42), (17, 30), (40, 30), (49, 36), (49, 42)])
    wheels = "".join(circle(x, 44, 3.8) for x in (21, 31, 41))
    return hull + wheels + rect(22, 33, 5, 4, 1, INK) + rect(30, 33, 5, 4, 1, INK)


def g_truck() -> str:
    return rect(15, 26, 22, 16, 2) + poly([(38, 31), (45, 31), (49, 37), (49, 42), (38, 42)]) + "".join(
        circle(x, 44, 3.8) for x in (21, 30, 44)
    )


def g_aa() -> str:
    barrels = line([(30, 36), (42, 16)], 3.2) + line([(35, 37), (47, 17)], 3.2)
    return barrels + poly([(18, 47), (22, 36), (40, 36), (44, 47)]) + circle(32, 36, 7)


def g_sam() -> str:
    missile = line([(21, 41), (41, 21)], 6) + poly([(38, 18), (48, 14), (44, 24)])
    fins = poly([(22, 42), (18, 38), (21, 37)]) + poly([(22, 42), (26, 46), (27, 43)])
    return missile + fins + rect(16, 44, 32, 5, 2) + line([(30, 44), (36, 34)], 3)


def g_radar() -> str:
    dish = poly([(18, 22), (24, 16), (40, 32), (34, 38)])
    return dish + line([(29, 27), (40, 18)], 2.5) + circle(41, 17, 2.5) + line([(30, 35), (32, 46)], 4) + rect(22, 45, 20, 4, 2)


def g_bridge() -> str:
    deck = rect(13, 30, 38, 5, 1.5)
    arch = arc(32, 46, 16, 180, 360, 4)
    piers = rect(16, 35, 4, 13) + rect(44, 35, 4, 13)
    return deck + arch + piers


def g_depot() -> str:
    roof = poly([(14, 30), (32, 18), (50, 30)])
    return roof + rect(17, 30, 30, 17) + rect(27, 36, 10, 11, 0, INK) + line([(27, 41), (37, 41)], 1.5, GLYPH)


def g_factory() -> str:
    saw = poly([(14, 47), (14, 30), (22, 24), (22, 30), (30, 24), (30, 30), (38, 24), (38, 30), (50, 30), (50, 47)])
    chimney = rect(42, 14, 5, 16)
    return saw + chimney + "".join(rect(x, 37, 4, 5, 0, INK) for x in (18, 26, 34, 42))


def g_airfield() -> str:
    runway = poly([(22, 50), (14, 46), (42, 14), (50, 18)])
    dashes = "".join(line([(a, b), (a + 3, b - 3.4)], 1.8, INK) for a, b in ((23, 42), (29, 35), (35, 28)))
    return runway + dashes


def g_hq() -> str:
    building = rect(16, 30, 26, 17) + poly([(14, 30), (29, 22), (44, 30)])
    flag = line([(46, 46), (46, 14)], 2.5) + poly([(46, 14), (54, 17), (46, 21)])
    return building + flag + poly(star_points(29, 38, 5, 2.2), INK)


def g_ship() -> str:
    hull = poly([(12, 38), (52, 38), (46, 46), (17, 46)])
    deck = rect(22, 30, 18, 8, 1) + rect(27, 23, 8, 7, 1) + line([(31, 23), (31, 16)], 2)
    return hull + deck + line([(40, 33), (48, 29)], 2.5)


UNITS: dict[str, Callable[[], str]] = {
    "scout": g_scout,
    "fighter": g_fighter,
    "bomber": g_bomber,
    "drone_recon": g_drone_recon,
    "drone_kamikaze": g_drone_kamikaze,
    "drone_jammer": g_drone_jammer,
    "tank": g_tank,
    "apc": g_apc,
    "truck": g_truck,
    "aa": g_aa,
    "sam": g_sam,
    "radar": g_radar,
    "bridge": g_bridge,
    "depot": g_depot,
    "factory": g_factory,
    "airfield": g_airfield,
    "hq": g_hq,
    "ship": g_ship,
}


# --- Weapon glyphs (full 64 grid) ---


def w_mg() -> str:
    def bullet(x: float) -> str:
        return rect(x, 24, 8, 24, 1.5) + poly([(x, 24), (x + 4, 12), (x + 8, 24)])

    return bullet(14) + bullet(28) + bullet(42)


def _missile() -> str:
    body = rect(26, 16, 12, 34, 2) + poly([(26, 16), (32, 6), (38, 16)])
    fins = poly([(26, 40), (18, 52), (26, 50)]) + poly([(38, 40), (46, 52), (38, 50)])
    return body + fins


def w_missile_ir() -> str:
    heat = "".join(line([(x, 58), (x + 2, 55), (x - 1, 52)], 2.2) for x in (25, 32, 39))
    return _missile() + heat


def w_missile_radar() -> str:
    return _missile() + arc(32, 16, 16, 200, 240, 2.5) + arc(32, 16, 16, 300, 340, 2.5) + arc(
        32, 16, 23, 205, 235, 2.5
    ) + arc(32, 16, 23, 305, 335, 2.5)


def w_rocket_pod() -> str:
    pod = rect(12, 20, 40, 24, 10)
    tubes = "".join(circle(x, y, 3.6, INK) for x, y in ((24, 27), (32, 27), (40, 27), (24, 37), (32, 37), (40, 37)))
    return pod + tubes


def w_bomb() -> str:
    body = rect(22, 12, 20, 34, 10)
    fins = poly([(24, 44), (18, 56), (46, 56), (40, 44)])
    return body + fins + rect(24, 50, 16, 3, 0, INK)


def w_glide_bomb() -> str:
    body = rect(26, 10, 12, 40, 6)
    wings = poly([(26, 26), (8, 34), (8, 38), (26, 33)]) + poly([(38, 26), (56, 34), (56, 38), (38, 33)])
    return body + wings + poly([(28, 48), (24, 56), (40, 56), (36, 48)])


def w_flares() -> str:
    trails = line([(32, 54), (16, 18)], 2.5) + line([(32, 54), (32, 14)], 2.5) + line([(32, 54), (48, 18)], 2.5)
    return trails + "".join(poly(star_points(x, y, 6.5, 2.6)) for x, y in ((16, 16), (32, 12), (48, 16)))


def w_decoy() -> str:
    plane = mirror([(32, 10), (29, 20), (12, 36), (12, 40), (29, 36), (28, 46), (22, 52), (32, 50)])
    return poly(plane) + line([(10, 56), (54, 56)], 2) + "".join(rect(x, 54, 4, 4, 0, INK) for x in (16, 28, 40))


def w_mark() -> str:
    """Scout Mark: reticle with an up chevron (the target takes more damage)."""
    reticle = ring(28, 36, 17, 3.2) + circle(28, 36, 4)
    ticks = (
        line([(28, 12), (28, 22)], 3.2)
        + line([(28, 50), (28, 60)], 3.2)
        + line([(4, 36), (14, 36)], 3.2)
        + line([(42, 36), (52, 36)], 3.2)
    )
    chevron = poly([(50, 4), (62, 16), (57, 16), (50, 9), (43, 16), (38, 16)])
    return reticle + ticks + chevron


WEAPONS: dict[str, Callable[[], str]] = {
    "mg": w_mg,
    "missile_ir": w_missile_ir,
    "missile_radar": w_missile_radar,
    "rocket_pod": w_rocket_pod,
    "bomb": w_bomb,
    "glide_bomb": w_glide_bomb,
    "flares": w_flares,
    "decoy": w_decoy,
    "mark": w_mark,
}


# --- Objective glyphs ---


def o_destroy() -> str:
    return ring(32, 32, 18, 4) + line([(32, 6), (32, 20)], 4) + line([(32, 44), (32, 58)], 4) + line(
        [(6, 32), (20, 32)], 4
    ) + line([(44, 32), (58, 32)], 4) + circle(32, 32, 4)


def o_recon() -> str:
    return rect(8, 20, 48, 32, 6) + rect(22, 13, 20, 9, 3) + circle(32, 36, 11, INK) + circle(32, 36, 7) + circle(
        48, 27, 2.5, INK
    )


def o_protect() -> str:
    shield = poly([(32, 6), (54, 14), (52, 36), (32, 58), (12, 36), (10, 14)])
    return shield + line([(22, 32), (30, 40), (43, 24)], 4.5, INK)


def o_escort() -> str:
    return line([(12, 44), (24, 30), (36, 44)], 5) + line([(28, 34), (40, 20), (52, 34)], 5)


def o_reach() -> str:
    pin = poly(
        [(32, 58)]
        + [(32 + 16 * math.cos(math.radians(a)), 24 + 16 * math.sin(math.radians(a))) for a in range(150, 391, 15)]
    )
    return pin + circle(32, 24, 6, INK)


def o_survive() -> str:
    return ring(32, 34, 21, 4) + line([(32, 34), (32, 20)], 4) + line([(32, 34), (42, 40)], 4) + rect(28, 6, 8, 6, 1)


def o_capture() -> str:
    pole = line([(16, 58), (16, 8)], 4)
    flag = poly([(16, 8), (52, 14), (40, 22), (52, 30), (16, 34)])
    return pole + flag


OBJECTIVES: dict[str, Callable[[], str]] = {
    "destroy": o_destroy,
    "recon": o_recon,
    "protect": o_protect,
    "escort": o_escort,
    "reach": o_reach,
    "survive": o_survive,
    "capture": o_capture,
}


# --- UI glyphs ---


def u_settings() -> str:
    return poly(gear_points(32, 32, 26, 19, 8)) + circle(32, 32, 8, INK)


def u_pause() -> str:
    return rect(16, 12, 11, 40, 2) + rect(37, 12, 11, 40, 2)


def u_back() -> str:
    return poly([(8, 32), (30, 12), (30, 24), (56, 24), (56, 40), (30, 40), (30, 52)])


def u_lock() -> str:
    corners = "".join(
        line(pts, 4)
        for pts in (
            [(8, 22), (8, 8), (22, 8)],
            [(42, 8), (56, 8), (56, 22)],
            [(56, 42), (56, 56), (42, 56)],
            [(22, 56), (8, 56), (8, 42)],
        )
    )
    return corners + circle(32, 32, 7)


def u_star_empty() -> str:
    pts = star_points(32, 33, 26, 11)
    return line(pts + [pts[0]], 3.5)


def u_star_full() -> str:
    return poly(star_points(32, 33, 26, 11))


def u_credits() -> str:
    return circle(32, 32, 25) + ring(32, 32, 19, 2.5, INK) + arc(32, 32, 10, 45, 315, 4.5).replace(
        f'stroke="{GLYPH}"', f'stroke="{INK}"'
    )


def u_upgrade_engine() -> str:
    blades = "".join(
        poly([(32, 30), (32 + 22 * math.cos(math.radians(a - 12)), 30 + 22 * math.sin(math.radians(a - 12))),
              (32 + 22 * math.cos(math.radians(a + 12)), 30 + 22 * math.sin(math.radians(a + 12)))])
        for a in (-90, 30, 150)
    )
    return blades + circle(32, 30, 6) + up_badge()


def u_upgrade_armour() -> str:
    return poly([(30, 6), (50, 13), (48, 33), (30, 52), (12, 33), (10, 13)]) + up_badge()


def u_upgrade_weapon() -> str:
    return rect(22, 22, 12, 30, 2) + poly([(22, 22), (28, 6), (34, 22)]) + up_badge()


def u_lock_warning() -> str:
    tri = poly([(32, 6), (60, 56), (4, 56)])
    return tri + rect(29, 22, 6, 18, 2, INK) + circle(32, 47, 3.5, INK)


def u_wind() -> str:
    def gust(y: float, length: float, curl: float) -> str:
        pts = [(8, y), (8 + length, y)]
        pts += [(8 + length + curl * math.sin(math.radians(a)), y - curl + curl * math.cos(math.radians(a)))
                for a in range(0, 271, 30)]
        return line(pts, 4)

    return gust(22, 34, 7) + gust(36, 42, 6) + line([(8, 48), (36, 48)], 4)


def u_night() -> str:
    moon = f'<path d="M40 8 A24 24 0 1 0 56 44 A19 19 0 1 1 40 8 Z" fill="{GLYPH}"/>'
    return moon + poly(star_points(46, 18, 5, 2))


def u_globe() -> str:
    """Earth with meridians and parallels: the language button of the main menu."""
    def meridian(half_width: float) -> str:
        return (
            f'<ellipse cx="32" cy="32" rx="{_f(half_width)}" ry="25" fill="none" stroke="{GLYPH}" '
            f'stroke-width="{_f(STROKE * 1.5)}"/>'
        )

    parallels = [line([(32 - half, y), (32 + half, y)]) for y, half in ((19.0, 21.4), (32.0, 25.0), (45.0, 21.4))]
    return ring(32, 32, 25, 4) + meridian(11) + "".join(parallels)


def magnifier(sign: str) -> str:
    return ring(27, 27, 19, 4.5) + line([(41, 41), (57, 57)], 7) + sign


def u_zoom_in() -> str:
    return magnifier(rect(17, 25, 20, 4, 1) + rect(25, 17, 4, 20, 1))


def u_zoom_out() -> str:
    return magnifier(rect(17, 25, 20, 4, 1))


def u_rotate() -> str:
    """Two crossing orbits with arrowheads: turns the 3D model of the hangar."""
    def orbit(rx: float, ry: float) -> str:
        return (
            f'<ellipse cx="32" cy="32" rx="{_f(rx)}" ry="{_f(ry)}" fill="none" stroke="{GLYPH}" '
            f'stroke-width="{_f(STROKE * 1.5)}"/>'
        )

    return orbit(27, 11) + orbit(11, 27) + poly([(44, 36), (55, 42), (44, 50)]) + poly([(15, 14), (22, 2), (27, 15)])


UI: dict[str, Callable[[], str]] = {
    "settings": u_settings,
    "pause": u_pause,
    "back": u_back,
    "lock": u_lock,
    "star_empty": u_star_empty,
    "star_full": u_star_full,
    "credits": u_credits,
    "upgrade_engine": u_upgrade_engine,
    "upgrade_armour": u_upgrade_armour,
    "upgrade_weapon": u_upgrade_weapon,
    "lock_warning": u_lock_warning,
    "wind": u_wind,
    "night": u_night,
    "globe": u_globe,
    "zoom_in": u_zoom_in,
    "zoom_out": u_zoom_out,
    "rotate": u_rotate,
}


# --- Frames and files ---


def ally_frame() -> str:
    return (
        f'<rect x="4" y="4" width="56" height="56" rx="14" fill="{ALLY_FILL}" '
        f'stroke="{ALLY_EDGE}" stroke-width="{_f(STROKE)}"/>'
    )


def enemy_frame() -> str:
    return (
        f'<polygon points="32,1 63,32 32,63 1,32" fill="{ENEMY_FILL}" stroke="{ENEMY_EDGE}" '
        f'stroke-width="{_f(STROKE)}" stroke-linejoin="round"/>'
    )


def svg(body: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">'
        f"{body}</svg>\n"
    )


def enemy_glyph(glyph: str) -> str:
    """Enemy glyphs are drawn 0.86× about the centre so they sit inside the diamond."""
    return f'<g transform="translate(4.48 4.48) scale(0.86)">{glyph}</g>'


def catalogue() -> dict[str, str]:
    files: dict[str, str] = {}
    for name, fn in UNITS.items():
        files[f"ui_blu_unit_{name}.svg"] = svg(ally_frame() + fn())
        files[f"ui_red_unit_{name}.svg"] = svg(enemy_frame() + enemy_glyph(fn()))
    for family, table in (("weapon", WEAPONS), ("objective", OBJECTIVES), ("icon", UI)):
        for name, fn in table.items():
            files[f"ui_neu_{family}_{name}.svg"] = svg(fn())
    return files


def _generated_entries(names: list[str]) -> list[str]:
    return [f"{(ICON_DIR / n).relative_to(ROOT).as_posix()} | {COMMAND}" for n in names]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify committed files are up to date")
    args = parser.parse_args()
    files = catalogue()
    listed = GENERATED_LIST.read_text(encoding="utf-8").splitlines()
    expected = _generated_entries(sorted(files))
    missing = [e for e in expected if e not in listed]
    obsolete = [e for e in listed if e.endswith(f"| {COMMAND}") and e not in expected]
    if args.check:
        stale = [n for n, text in files.items() if not (ICON_DIR / n).exists() or (ICON_DIR / n).read_text() != text]
        for n in stale:
            print(f"assets/ui/icons/{n}: out of date, run {COMMAND}")
        for e in missing:
            print(f"assets/generated_assets.txt: missing entry '{e}'")
        for e in obsolete:
            print(f"assets/generated_assets.txt: obsolete entry '{e}'")
        return 1 if stale or missing or obsolete else 0
    ICON_DIR.mkdir(parents=True, exist_ok=True)
    for name, text in files.items():
        (ICON_DIR / name).write_text(text, encoding="utf-8")
    print(f"wrote {len(files)} icons to {ICON_DIR.relative_to(ROOT)}")
    if missing or obsolete:
        kept = [e for e in listed if e not in obsolete] + missing
        GENERATED_LIST.write_text("\n".join(kept) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
