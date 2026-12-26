#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Art of the flight controls and the mission HUD (M8-19), cut from the owner's picture or drawn after it.

Source: source_assets/ui/screens/ui_neu_flight_hud_design.jpg, the picture as delivered. Outputs in assets/ui/hud/,
listed in the manifest. The metal parts are cut out and their words and pictograms removed. The glass parts (flight
stick, glowing rings, bars), through which the landscape shows, are drawn with the sizes measured in the picture.
Parts that move in the game (dashes of the fire button, brackets of the lever, arrow and waves) are files of their own.
The glass panels, compass, thrust gauge, map rim and headset of the view behind the aircraft (M8-21) are drawn with the
sizes measured in source_assets/ui/screens/ui_neu_training_design.webp, which is too small to cut them out.

Usage:
  gen_flight_hud_art.py            write every picture and the manifest
  gen_flight_hud_art.py --check    outputs exist and belong to the current source (CI)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from collections.abc import Callable
from pathlib import Path

import numpy as np
from gen_dialog_art import disc, empty, solid
from gen_menu_art import clean
from gen_screen_art import icon, picture
from gen_window_art import Box, stencil
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "source_assets" / "ui" / "screens" / "ui_neu_flight_hud_design.jpg"
OUT = ROOT / "assets" / "ui" / "hud"
MANIFEST = ROOT / "tools" / "gen_flight_hud_art_manifest.json"

CYAN = (112, 218, 246)
CYAN_SOFT = (84, 164, 190)
SLATE = (66, 86, 102)
# Round parts in the picture: centre and radius.
FIRE = ((2600.5, 1033.5), 238.0)
BUTTON = ((2162.0, 1109.0), 158.0)
KNOB = ((2716.0, 449.5), 98.0)
PAUSE = ((285.0, 193.0), 117.0)
LEVER: Box = (2602, 145, 2832, 752)
LEVER_RIM = 8
# Glowing dashes of the fire button: radii of the annulus they fill, share of the plate's radius.
DASHES = (0.795, 0.872)
# Pictograms on the dark faces: boxes in the picture.
ICONS: dict[str, Box] = {
    "bullet": (2486, 890, 2716, 1118),
    "rocket": (2094, 1018, 2224, 1146),
    "camera": (2096, 606, 2230, 716),
    "pause": (254, 156, 316, 230),
    "plus": (2676, 212, 2756, 290),
    "minus": (2676, 636, 2756, 660),
}
# Colour of the pictograms that are not in the picture (flares, camera view), as bright as those that are.
PICTOGRAM = (214, 224, 232)
# View behind the aircraft: dark glass, its edge, and the bright pieces in its cut corners.
GLASS = (30, 44, 56)
GLASS_EDGE = (132, 163, 178)
GLASS_CORNER = (206, 226, 234)
GLASS_SIDE = 64
GLASS_CUT = 11
# Sides of a panel that lie on the edge of the screen: no line and no cut corner there.
GLASS_PANELS: dict[str, str] = {"glass": "", "glass_top": "t", "glass_top_right": "tr", "glass_bottom": "b"}
# Thrust gauge, viewport units; the pictures of this view have two pixels per unit.
GAUGE_SIZE = (132, 344)
GAUGE_TAB = (4, 50, 294, 340)
GAUGE_NECK = (84.0, 110.0)
GAUGE_BAR = (41.0, 61.0, 25.0)
MAP_SIDE = 376
MAP_RADIUS = 181.0
# Largest size of the drawn parts: four samples per pixel keep their edges smooth.
OVERSAMPLE = 4


def load() -> np.ndarray:
    with Image.open(SOURCE) as image:
        return np.asarray(image.convert("RGB")).astype(np.float32)


def without_ring(pixels: np.ndarray, center: tuple[float, float], inner: float, outer: float) -> None:
    """Replaces an annulus by a blend between the pixels just inside and just outside of it."""
    x0, y0 = int(center[0] - outer) - 2, int(center[1] - outer) - 2
    side = int(outer * 2) + 5
    ys, xs = np.mgrid[y0:y0 + side, x0:x0 + side]
    dx, dy = xs - center[0], ys - center[1]
    radius = np.maximum(np.hypot(dx, dy), 1e-3)
    inside = (radius >= inner) & (radius <= outer)
    share = ((radius - inner) / (outer - inner))[..., None]

    def ring(at: float) -> np.ndarray:
        """Colour of the circle `at`, averaged along the circle so that no pattern is smeared inwards."""
        angles = np.linspace(0, 2 * np.pi, 720, endpoint=False)
        line = pixels[np.rint(center[1] + np.sin(angles) * at).astype(int),
                      np.rint(center[0] + np.cos(angles) * at).astype(int)]
        kernel = np.hanning(61)
        kernel /= kernel.sum()
        smooth = np.stack([np.convolve(np.pad(line[:, c], 30, mode="wrap"), kernel, "valid") for c in range(3)], 1)
        index = np.rint(np.arctan2(dy, dx) / (2 * np.pi) * 720).astype(int) % 720
        return smooth[index]

    blend = ring(inner) * (1 - share) + ring(outer) * share
    pixels[y0:y0 + side, x0:x0 + side][inside] = blend[inside]


def drawn(size: tuple[int, int], paint: Callable[[ImageDraw.ImageDraw, int], None],
          colour: tuple[int, int, int], glow: float = 0.0, strength: float = 0.0) -> Image.Image:
    """Shapes painted by `paint(draw, scale)` in white on black, coloured, with an optional soft glow around."""
    big = Image.new("L", (size[0] * OVERSAMPLE, size[1] * OVERSAMPLE), 0)
    paint(ImageDraw.Draw(big), OVERSAMPLE)
    sharp = big.resize(size, Image.LANCZOS)
    alpha = np.asarray(sharp).astype(np.float32) / 255
    if glow > 0:
        soft = np.asarray(sharp.filter(ImageFilter.GaussianBlur(glow))).astype(np.float32) / 255
        alpha = np.maximum(alpha, np.clip(soft * strength, 0, 1))
    return picture(np.broadcast_to(np.array(colour, np.float32), (size[1], size[0], 3)), alpha)


def over(*layers: Image.Image) -> Image.Image:
    out = layers[0]
    for layer in layers[1:]:
        out = Image.alpha_composite(out, layer)
    return out


def circle(draw: ImageDraw.ImageDraw, scale: int, middle: float, radius: float, width: float, tone: int = 255) -> None:
    outer = radius + width / 2
    draw.ellipse([(middle - outer) * scale, (middle - outer) * scale, (middle + outer) * scale,
                  (middle + outer) * scale], outline=tone, width=max(round(width * scale), 1))


def tick(draw: ImageDraw.ImageDraw, scale: int, middle: float, angle: float, start: float, end: float,
         width: float) -> None:
    along = np.array((np.cos(np.radians(angle)), np.sin(np.radians(angle))))
    draw.line([tuple((middle + along * start) * scale), tuple((middle + along * end) * scale)], fill=255,
              width=round(width * scale))


def radial(side: int, stops: tuple[tuple[float, float], ...], colour: tuple[int, int, int]) -> Image.Image:
    """Disc whose opacity follows `stops` (share of the half side, opacity)."""
    ys, xs = np.mgrid[0:side, 0:side]
    share = np.hypot(xs - (side - 1) / 2, ys - (side - 1) / 2) / (side / 2)
    alpha = np.interp(share, [s for s, _ in stops], [a for _, a in stops])
    return picture(np.broadcast_to(np.array(colour, np.float32), (side, side, 3)), alpha)


def stick() -> dict[str, Image.Image]:
    """Flight stick: the glass base (radius 343 of the picture's 1190 lines = 1.0), knob, arrow, waves."""
    side, middle = 720, 359.5
    unit = 352.0
    bright, inner, faint = 0.927 * unit, 0.5685 * unit, 0.985 * unit

    def bright_lines(draw: ImageDraw.ImageDraw, scale: int) -> None:
        circle(draw, scale, middle, bright, 6.5)
        for angle in range(0, 360, 90):
            tick(draw, scale, middle, angle, bright, bright - 40, 6.0)
        for angle in range(45, 360, 90):
            tick(draw, scale, middle, angle, bright, bright - 27, 4.0)

    def soft_lines(draw: ImageDraw.ImageDraw, scale: int) -> None:
        circle(draw, scale, middle, inner, 5.0)
        for angle in range(0, 360, 90):
            tick(draw, scale, middle, angle, inner - 31, inner + 31, 5.0)

    base = over(
        radial(side, ((0, 0.42), (0.55, 0.36), (0.88, 0.3), (0.905, 0.3), (0.925, 0.0)), (10, 32, 42)),
        radial(side, ((0, 0.0), (0.55, 0.05), (0.8, 0.14), (0.9, 0.34), (0.915, 0.3), (0.96, 0.0)), (60, 150, 180)),
        drawn((side, side), lambda draw, scale: circle(draw, scale, middle, faint, 4.0, 150), (198, 208, 208)),
        drawn((side, side), soft_lines, CYAN_SOFT),
        drawn((side, side), bright_lines, CYAN, 9, 1.1),
    )
    ring = 244
    knob = over(
        radial(ring, ((0, 0.78), (0.6, 0.72), (0.72, 0.62), (0.76, 0.0)), (24, 44, 56)),
        radial(ring, ((0, 0.0), (0.5, 0.05), (0.72, 0.45), (0.82, 0.35), (1.0, 0.0)), (70, 170, 205)),
        drawn((ring, ring), lambda draw, scale: circle(draw, scale, 121.5, 90.0, 7.0), CYAN, 7, 1.0),
    )
    # Arrow and waves point to the right; the game turns them.
    arrow = drawn((92, 116), lambda draw, scale: draw.polygon(
        [(20 * scale, 20 * scale), (30 * scale, 37 * scale), (33 * scale, 58 * scale), (30 * scale, 79 * scale),
         (20 * scale, 96 * scale), (72 * scale, 58 * scale)], fill=255), (222, 246, 252), 9, 0.9)

    def wave(draw: ImageDraw.ImageDraw, scale: int) -> None:
        # Sickle: a disc without a disc that is moved to the left.
        draw.ellipse([-150 * scale, -20 * scale, 42 * scale, 172 * scale], fill=255)
        draw.ellipse([-162 * scale, -24 * scale, 36 * scale, 176 * scale], fill=0)

    height, width = 200, 128
    beam = np.linspace(1, 0, width)[None, :] ** 1.3 * np.ones((height, 1)) * 0.5
    beam[:3] *= 1.5
    beam[-3:] *= 1.5
    return {
        "stick_base": base,
        "stick_knob": knob,
        "stick_arrow": arrow,
        "stick_wave": drawn((56, 152), wave, CYAN, 3, 0.5),
        "stick_beam": picture(np.broadcast_to(np.array((96, 186, 214), np.float32), (height, width, 3)), beam),
    }


def lever(source: np.ndarray) -> dict[str, Image.Image]:
    """Body of the throttle lever without its knob, and the two glowing brackets beside it."""
    pixels = source.copy()
    clean(pixels, ICONS["plus"])
    clean(pixels, ICONS["minus"])
    x0, y0, x1, y1 = LEVER
    r = LEVER_RIM
    body = pixels[y0 - r:y1 + r, x0 - r:x1 + r].copy()
    # The rails pass behind the knob: rows between the plates and the knob, repeated.
    top, bottom = 344 - y0 + r, 560 - y0 + r
    t = np.linspace(0, 1, bottom - top)[:, None, None]
    body[top:bottom] = body[top - 2:top].mean(0) * (1 - t) + body[bottom:bottom + 2].mean(0) * t
    size = (body.shape[1], body.shape[0])
    mask = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([r * 4, r * 4, (size[0] - r) * 4, (size[1] - r) * 4],
                                           (x1 - x0) * 2, fill=255)

    def bracket(draw: ImageDraw.ImageDraw, scale: int) -> None:
        points = [(46, 14), (24, 38), (24, 142), (46, 166)]
        draw.line([(x * scale, y * scale) for x, y in points], fill=255, width=7 * scale, joint="curve")

    return {
        "lever": picture(body, mask.resize(size, Image.LANCZOS)),
        "lever_bracket": drawn((56, 180), bracket, CYAN, 8, 1.1),
    }


def dashes() -> Image.Image:
    """Ring of light of the fire button: eight long dashes, a dot on every diagonal."""
    side = 476
    middle = (side - 1) / 2
    unit = side / 2

    def arcs(draw: ImageDraw.ImageDraw, scale: int) -> None:
        radius = 0.827 * unit + 4.5
        box = [(middle - radius) * scale, (middle - radius) * scale, (middle + radius) * scale,
               (middle + radius) * scale]
        for quarter in range(0, 360, 90):
            for start, end in ((3, 39.5), (43.5, 46.5), (50.5, 87)):
                draw.arc(box, quarter + start, quarter + end, fill=255, width=9 * scale)

    return drawn((side, side), arcs, CYAN, 8, 0.95)


def strip() -> Image.Image:
    """Dark glass behind a line of text: round corners on the left, fades out to the right."""
    width, height = 256, 56
    alpha = np.interp(np.linspace(0, 1, width), (0, 0.55, 1), (0.8, 0.72, 0))[None, :] * np.ones((height, 1))
    alpha[:2] *= 1.12
    alpha[-2:] *= 1.12
    mask = Image.new("L", (width * 4, height * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, (width + 20) * 4, height * 4 - 1), 7 * 4, fill=255)
    alpha *= np.asarray(mask.resize((width, height), Image.LANCZOS)).astype(np.float32) / 255
    return picture(np.broadcast_to(np.array(SLATE, np.float32), (height, width, 3)), alpha)


def glass(edges: str) -> Image.Image:
    """Nine-patch panel with cut corners; `edges` names the sides (t, r, b, l) that touch the edge of the screen."""
    side, cut = GLASS_SIDE, GLASS_CUT
    reach = 40
    left, right = (-reach if "l" in edges else 1), (side + reach if "r" in edges else side - 2)
    top, bottom = (-reach if "t" in edges else 1), (side + reach if "b" in edges else side - 2)
    outline = [(left + cut, top), (right - cut, top), (right, top + cut), (right, bottom - cut), (right - cut, bottom),
               (left + cut, bottom), (left, bottom - cut), (left, top + cut)]

    def scaled(points: list[tuple[float, float]], scale: int) -> list[tuple[float, float]]:
        return [(x * scale, y * scale) for x, y in points]

    def corners(draw: ImageDraw.ImageDraw, scale: int) -> None:
        for first in (1, 3, 5, 7):
            a, b = outline[first], outline[(first + 1) % 8]
            before, after = outline[first - 1], outline[(first + 2) % 8]
            start = tuple(p + float(np.sign(q - p)) * 5 for p, q in zip(a, before))
            end = tuple(p + float(np.sign(q - p)) * 5 for p, q in zip(b, after))
            draw.line(scaled([start, a, b, end], scale), fill=255, width=round(2.4 * scale), joint="curve")

    body = drawn((side, side), lambda d, k: d.polygon(scaled(outline, k), fill=200), GLASS)
    edge = drawn((side, side), lambda d, k: d.line(scaled([*outline, outline[0]], k), fill=190, width=round(1.5 * k)),
                 GLASS_EDGE)
    return over(body, edge, drawn((side, side), corners, GLASS_CORNER))


def bow(start: float, depth: float, y: float) -> float:
    """Horizontal place of a line of the thrust gauge that bends towards the edge of the screen in the middle."""
    middle = GAUGE_SIZE[1] / 2
    return start + depth * ((y - middle) / (middle - GAUGE_TAB[1])) ** 2


def gauge() -> Image.Image:
    """Plate of the thrust gauge: two tabs joined by a bent neck with the empty frame of the bar."""
    width, height = GAUGE_SIZE
    top0, top1, low0, low1 = GAUGE_TAB
    neck, wide = GAUGE_NECK
    steps = np.linspace(top1, low0, 40)
    side = [(bow(neck, wide - neck, y), y) for y in steps]
    right = width - 5
    outline = [(-9, top0), (right - 6, top0), (right, top0 + 6), (right, top1 - 6), (right - 6, top1), *side,
               (right - 6, low0), (right, low0 + 6), (right, low1 - 6), (right - 6, low1), (-9, low1)]
    inner, outer, depth = GAUGE_BAR
    bar_rows = np.linspace(top1 + 3, low0 - 3, 40)
    bar = [(bow(inner, depth, y), y) for y in bar_rows] + [(bow(outer, depth, y), y) for y in bar_rows[::-1]]
    middle = height / 2

    def at(points: list[tuple[float, float]], scale: int) -> list[tuple[float, float]]:
        return [(x * 2 * scale, y * 2 * scale) for x, y in points]

    size = (width * 2, height * 2)
    body = drawn(size, lambda d, k: d.polygon(at(outline, k), fill=205), GLASS)
    edge = drawn(size, lambda d, k: d.line(at([*outline, outline[0]], k), fill=190, width=3 * k), GLASS_EDGE)
    hollow = drawn(size, lambda d, k: d.polygon(at(bar, k), fill=150), (12, 20, 28))
    frame = drawn(size, lambda d, k: d.line(at([*bar, bar[0]], k), fill=235, width=3 * k), GLASS_CORNER)

    def zero(draw: ImageDraw.ImageDraw, scale: int) -> None:
        for x0, x1 in ((20, 37), (67, 78)):
            draw.line(at([(x0, middle), (x1, middle)], scale), fill=130, width=3 * scale)

    return over(body, edge, hollow, frame, drawn(size, zero, GLASS_EDGE))


def compass() -> Image.Image:
    """Glass of the compass band: fades out to both sides, a light line bends along its lower edge."""
    width, height, line_ends, sag = 1024, 88, 58.0, 14.0
    ys, xs = np.mgrid[0:height, 0:width].astype(np.float32)
    off = np.abs(xs / (width - 1) * 2 - 1)
    line = line_ends + sag * (1 - off ** 2)
    fade = np.interp(off, (0, 0.55, 1), (1, 0.85, 0))
    body = np.clip(line - ys + 0.5, 0, 1) * np.interp(ys, (0, 30, 72), (0.74, 0.62, 0.42)) * fade
    glow = np.clip(1.6 - np.abs(ys - line), 0, 1) * np.interp(off, (0, 0.6, 1), (0.95, 0.75, 0))
    under = np.broadcast_to(np.array(GLASS, np.float32) * 1.25, (height, width, 3))
    over_line = np.broadcast_to(np.array(GLASS_CORNER, np.float32), (height, width, 3))
    return over(picture(under, body), picture(over_line, glow))


def map_rim() -> Image.Image:
    """Rim, distance rings, ticks and cross lines of the round map."""
    side = MAP_SIDE * 2
    middle, radius = side / 2 - 0.5, MAP_RADIUS * 2

    def rings(draw: ImageDraw.ImageDraw, scale: int) -> None:
        for share in (0.25, 0.5, 0.75):
            circle(draw, scale, middle, radius * share, 2.2)
        for angle in range(0, 180, 90):
            tick(draw, scale, middle, angle, -radius, radius, 2.0)

    def ticks(draw: ImageDraw.ImageDraw, scale: int) -> None:
        for step in range(72):
            length = 26.0 if step % 18 == 0 else 20.0 if step % 6 == 0 else 11.0
            tick(draw, scale, middle, step * 5.0, radius - length, radius, 3.4 if step % 6 == 0 else 2.0)

    faint = drawn((side, side), rings, GLASS_CORNER)
    alpha = np.asarray(faint).copy()
    alpha[..., 3] = (alpha[..., 3] * 0.32).astype(np.uint8)
    return over(Image.fromarray(alpha), drawn((side, side), ticks, GLASS_CORNER),
                drawn((side, side), lambda d, k: circle(d, k, middle, radius, 4.5), (190, 224, 236), 5.0, 0.5))


def headset() -> Image.Image:
    """Radio pictogram: white headset on a blue tile."""
    side = 80

    def tile(draw: ImageDraw.ImageDraw, scale: int) -> None:
        draw.rounded_rectangle((scale, scale, (side - 1) * scale, (side - 1) * scale), 11 * scale, fill=255)

    def phones(draw: ImageDraw.ImageDraw, scale: int) -> None:
        draw.arc([v * scale for v in (18, 16, 62, 60)], 180, 360, fill=255, width=6 * scale)
        for x in (15, 53):
            draw.rounded_rectangle([v * scale for v in (x, 36, x + 12, 55)], 5 * scale, fill=255)
        draw.arc([v * scale for v in (28, 38, 60, 66)], 20, 100, fill=255, width=4 * scale)
        draw.ellipse([v * scale for v in (36, 60, 47, 69)], fill=255)

    return over(drawn((side, side), tile, (47, 104, 186)), drawn((side, side), phones, (245, 249, 252)))


def flares() -> Image.Image:
    """Three flares that fall away from the aircraft, each with its trail."""

    def paint(draw: ImageDraw.ImageDraw, scale: int) -> None:
        for x0, x1, y in ((52, 20, 82), (66, 66, 100), (80, 112, 82)):
            draw.line([(x0 * scale, 14 * scale), (x1 * scale, y * scale)], fill=255, width=7 * scale)
            for angle in range(0, 180, 45):
                reach = 17 if angle % 90 == 0 else 11
                along = np.array((np.cos(np.radians(angle)), np.sin(np.radians(angle)))) * reach
                ends = [((x1 + side * along[0]) * scale, (y + side * along[1]) * scale) for side in (-1, 1)]
                draw.line(ends, fill=255, width=6 * scale)
            draw.ellipse([(x1 - 9) * scale, (y - 9) * scale, (x1 + 9) * scale, (y + 9) * scale], fill=255)

    return drawn((132, 124), paint, PICTOGRAM)


def bomb() -> Image.Image:
    """Bomb that falls nose down, with its tail fins."""

    def paint(draw: ImageDraw.ImageDraw, scale: int) -> None:
        def shape(points: list[tuple[float, float]]) -> None:
            draw.polygon([(x * scale, y * scale) for x, y in points], fill=255)

        draw.ellipse([v * scale for v in (36, 36, 84, 128)], fill=255)
        shape([(50, 44), (70, 44), (66, 14), (54, 14)])
        shape([(50, 40), (30, 24), (30, 4), (52, 20)])
        shape([(70, 40), (90, 24), (90, 4), (68, 20)])

    return drawn((120, 132), paint, PICTOGRAM)


def view() -> Image.Image:
    """Camera view: an eye."""

    def paint(draw: ImageDraw.ImageDraw, scale: int) -> None:
        # Two arcs that meet in the corners of the eye.
        angles = np.linspace(-np.pi / 2 - 0.93, -np.pi / 2 + 0.93, 40)
        lid = [(68 + 70 * np.cos(a), 86 + 70 * np.sin(a)) for a in angles]
        outline = [*lid, *[(x, 88 - y) for x, y in reversed(lid)], *lid[:2]]
        draw.line([(x * scale, y * scale) for x, y in outline], fill=255, width=8 * scale, joint="curve")
        draw.ellipse([(68 - 17) * scale, (44 - 17) * scale, (68 + 17) * scale, (44 + 17) * scale], fill=255)

    return drawn((136, 88), paint, PICTOGRAM)


def soften(pixels: np.ndarray, center: tuple[float, float], radius: float) -> None:
    """Evens out a face whose words were removed row by row."""
    x0, y0, side = int(center[0] - radius) - 24, int(center[1] - radius) - 24, int(radius * 2) + 48
    crop = pixels[y0:y0 + side, x0:x0 + side]
    image = Image.fromarray(np.clip(np.rint(crop), 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(7))
    ys, xs = np.mgrid[y0:y0 + side, x0:x0 + side]
    share = np.clip((radius - np.hypot(xs - center[0], ys - center[1])) / 8, 0, 1)[..., None]
    pixels[y0:y0 + side, x0:x0 + side] = crop * (1 - share) + np.asarray(image).astype(np.float32) * share


def fire_plate(source: np.ndarray) -> Image.Image:
    """Fire button without dashes, crosshair and word; the blue light at the edge of its face stays."""
    pixels = source.copy()
    center, radius = FIRE
    without_ring(pixels, center, radius * DASHES[0], radius * DASHES[1])
    clean(pixels, (2510, 1112, 2692, 1184))
    clean(pixels, (2580, 888, 2622, 930))
    empty(pixels, (round(center[0]), round(center[1])), round(radius * 0.55))
    soften(pixels, center, radius * 0.72)
    return disc(pixels, center, radius)


def plate(pixels: np.ndarray, part: tuple[tuple[float, float], float], face: float) -> Image.Image:
    """Round metal part with a bare face (`face` = its share of the radius)."""
    center, radius = part
    empty(pixels, (round(center[0]), round(center[1])), round(radius * face))
    soften(pixels, center, radius * face)
    return disc(pixels, center, radius)


def build() -> dict[str, Image.Image]:
    source = load()
    pixels = source.copy()
    out: dict[str, Image.Image] = {
        "touch_fire": fire_plate(source),
        "touch_button": plate(pixels, BUTTON, 0.78),
        "touch_knob": plate(pixels, KNOB, 0.56),
        "touch_pause": plate(pixels, PAUSE, 0.72),
        "touch_fire_ring": dashes(),
        **{f"touch_{name}": image for name, image in lever(source).items()},
        **stick(),
        "strip": strip(),
        **{name: glass(edges) for name, edges in GLASS_PANELS.items()},
        "gauge": gauge(),
        "compass": compass(),
        "map_rim": map_rim(),
        "headset": headset(),
        "icon_flares": flares(),
        "icon_bomb": bomb(),
        "icon_view": view(),
        "star": solid(source, (2592, 58, 2658, 122)),
        "star_empty": solid(source, (2800, 58, 2866, 122)),
        "watch": stencil(icon(source, (2298, 58, 2360, 124)), 40),
    }
    for name, box in ICONS.items():
        out[f"icon_{name}"] = stencil(icon(source, box), 40)
    return {f"ui_neu_hud_{name}.png": image for name, image in out.items()}


def source_sha256() -> str:
    return hashlib.sha256(SOURCE.read_bytes()).hexdigest()


def check() -> list[str]:
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    problems: list[str] = []
    if recorded.get("source_sha256") != source_sha256():
        problems.append("the source picture changed: run tools/gen_flight_hud_art.py")
    if not recorded.get("outputs"):
        problems.append("no outputs recorded: run tools/gen_flight_hud_art.py")
    for name, digest in recorded.get("outputs", {}).items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_flight_hud_art.py")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            problems.append(f"{name} differs from the generated file: run tools/gen_flight_hud_art.py")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify instead of writing")
    args = parser.parse_args()
    if not args.check:
        OUT.mkdir(parents=True, exist_ok=True)
        hashes: dict[str, str] = {}
        for name, image in build().items():
            image.save(OUT / name)
            hashes[name] = hashlib.sha256((OUT / name).read_bytes()).hexdigest()
            print(f"gen_flight_hud_art: wrote {name} {image.size[0]}x{image.size[1]}")
        MANIFEST.write_text(json.dumps({"source_sha256": source_sha256(), "outputs": hashes}, indent=2) + "\n",
                            encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_flight_hud_art: {problem}")
    if not problems:
        print("gen_flight_hud_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
