#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Art of the pause window, results, cinematics, help, credits, settings and the touch controls (M8-17), cut from
the owner's pictures.

Sources in source_assets/ui/screens/: ui_neu_{pause,pause_settings,results,cinematics,help,credits,settings}_design.jpg,
the pictures as delivered. Outputs in assets/ui/screens/, listed in the manifest. Window frame, title plate and
"back" button are those of the Multiplayer windows (tools/gen_window_art.py), which the pictures repeat.
Painted texts and numbers are removed; the game draws its own (src/ui/theme/ui_dialog_theme.gd).

Usage:
  gen_dialog_art.py            write every picture and the manifest
  gen_dialog_art.py --check    outputs exist and belong to the current sources (CI)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from gen_menu_art import clean
from gen_screen_art import icon, picture
from gen_window_art import RIM, Box, glowing, neutral, outline, patch, shadowed, shorten, stencil
from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "source_assets" / "ui" / "screens"
OUT = ROOT / "assets" / "ui" / "screens"
MANIFEST = ROOT / "tools" / "gen_dialog_art_manifest.json"
NAMES = ("pause", "pause_settings", "results", "cinematics", "help", "credits", "settings")

# Pictograms on a plain ground: source, box.
ICONS: dict[str, tuple[str, Box]] = {
    "play": ("pause", (936, 598, 984, 654)),
    "forward": ("pause", (1702, 599, 1762, 653)),
    "restart": ("pause", (929, 725, 989, 787)),
    "gear": ("pause", (928, 853, 991, 916)),
    "next": ("results", (1254, 1108, 1294, 1168)),
    "leave": ("pause", (930, 985, 994, 1047)),
    "warning": ("pause", (1702, 985, 1764, 1043)),
    "speaker": ("pause_settings", (930, 1034, 990, 1084)),
    "laurel": ("results", (968, 421, 1042, 533)),
    "stars_wing": ("results", (979, 598, 1144, 641)),
    "kills": ("results", (900, 902, 960, 962)),
    "stopwatch": ("results", (1452, 900, 1505, 960)),
    "credits_mark": ("results", (1121, 987, 1146, 1043)),
    "archive_line": ("cinematics", (876, 570, 1163, 595)),
    "help_wing": ("help", (1900, 174, 2054, 257)),
    "info": ("help", (1662, 346, 1712, 397)),
    "touch": ("help", (1692, 488, 1760, 574)),
    "keyboard": ("help", (1688, 697, 1767, 763)),
    "gamepad": ("help", (1688, 892, 1767, 951)),
    "radar": ("help", (1688, 1047, 1767, 1129)),
    "credits_wing": ("credits", (1632, 177, 1790, 270)),
    "credits_line": ("credits", (1686, 1002, 2337, 1052)),
    "monitor": ("settings", (1882, 48, 1924, 85)),
    "sound": ("settings", (2083, 48, 2124, 83)),
    "access": ("settings", (2457, 46, 2497, 86)),
    "clipboard": ("settings", (2228, 1349, 2277, 1404)),
    "touch_pause": ("pause", (150, 146, 214, 220)),
    "touch_camera": ("pause", (1914, 814, 2046, 920)),
    "touch_rocket": ("pause", (1914, 1202, 2040, 1326)),
    "touch_bullet": ("pause", (2286, 1082, 2504, 1300)),
}
# Pictograms of the settings tabs take the colour of their caption.
TAB_ICONS = ("monitor", "sound", "access")
# Pictograms on a scratched or lined ground, whose traces have to go.
ON_SKIN = ("help_wing", "credits_wing", "info", "laurel", "stars_wing", "archive_line", "radar", "gamepad", "credits_line")
# Round ones: whatever lies in the corners of their boxes is not theirs.
ROUND = ("radar", "touch_bullet", "kills")
# The ornament of the credits is a faint one.
CREDITS_LINE_STRENGTH = 0.6


def load(name: str) -> np.ndarray:
    with Image.open(SOURCES / f"ui_neu_{name}_design.jpg") as image:
        return np.asarray(image.convert("RGB")).astype(np.float32)


def solid(source: np.ndarray, box: Box, gain: float = 6.0) -> Image.Image:
    """Opaque golden object: its own pixels wherever they differ clearly from the ground."""
    x0, y0, x1, y1 = box
    crop = source[y0:y1, x0:x1]
    edge = np.concatenate([crop[:2].reshape(-1, 3), crop[-2:].reshape(-1, 3), crop[:, :2].reshape(-1, 3),
                           crop[:, -2:].reshape(-1, 3)])
    ground = np.median(edge, 0)
    warmth = (crop[..., 0] - crop[..., 2]) - (ground[0] - ground[2])
    light = crop.max(2) - ground.max()
    return picture(crop, np.clip((np.maximum(warmth, light) / 255 - 0.08) * gain, 0, 1))


def disc(source: np.ndarray, center: tuple[float, float], radius: float) -> Image.Image:
    x0, y0 = round(center[0] - radius) - 2, round(center[1] - radius) - 2
    side = round(radius * 2) + 4
    mask = Image.new("L", (side * 4, side * 4), 0)
    cx, cy = (center[0] - x0) * 4, (center[1] - y0) * 4
    ImageDraw.Draw(mask).ellipse((cx - radius * 4, cy - radius * 4, cx + radius * 4, cy + radius * 4), fill=255)
    return picture(source[y0:y0 + side, x0:x0 + side], mask.resize((side, side), Image.LANCZOS))


def pill(source: np.ndarray, box: Box, margin: int, floor: float | None) -> Image.Image:
    """Capsule (or knob) with round ends; with `floor` the light around it becomes transparency."""
    x0, y0, x1, y1 = box
    pixels = source[y0 - margin:y1 + margin, x0 - margin:x1 + margin]
    size = (pixels.shape[1], pixels.shape[0])
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle(
        (margin * 4, margin * 4, (size[0] - margin) * 4, (size[1] - margin) * 4), (y1 - y0) * 2, fill=255)
    inner = np.asarray(big.resize(size, Image.LANCZOS)).astype(np.float32) / 255
    if floor is None:
        return picture(pixels, inner)
    glow = np.clip((pixels.max(2) - floor) / 190, 0, 1)
    edge = np.minimum(np.arange(size[0]), np.arange(size[0])[::-1])[None, :]
    edge = np.minimum(edge, np.minimum(np.arange(size[1]), np.arange(size[1])[::-1])[:, None])
    glow = glow * np.clip(edge / (margin * 0.7), 0, 1) * (1 - inner)
    colour = np.broadcast_to(np.array((95, 211, 243), np.float32), pixels.shape)
    return picture(pixels * inner[..., None] + colour * (1 - inner[..., None]), np.maximum(inner, glow))


def shaped(pixels: np.ndarray, points: tuple[tuple[int, int], ...]) -> Image.Image:
    return shadowed(picture(pixels, outline((pixels.shape[1], pixels.shape[0]), points)))


def rows(pause: np.ndarray, settings: np.ndarray, cinematics: np.ndarray) -> dict[str, Image.Image]:
    pause, settings, cinematics = pause.copy(), settings.copy(), cinematics.copy()
    clean(settings, (1728, 150, 1892, 218))
    clean(settings, (2518, 152, 2640, 212))
    for box in ((932, 596, 988, 656), (1698, 596, 1766, 656), (928, 724, 992, 790), (928, 984, 996, 1048),
                (1700, 984, 1766, 1044)):
        clean(pause, box)
    for box in ((914, 678, 990, 740), (1500, 678, 1784, 740), (914, 812, 990, 872)):
        clean(cinematics, box)
    return {
        "row_gold": glowing(pause, (890, 571, 1798, 683), (104, 0, 104, 0), 18, 70),
        "row_steel": patch(pause, (892, 701, 1796, 812), (104, 44, 104, 44), 18),
        "row_danger": patch(pause, (892, 960, 1796, 1070), (104, 44, 104, 44), 18),
        "row_panel": patch(settings, (1661, 125, 2683, 238), (110, 44, 110, 44), 20),
        "film_gold": glowing(cinematics, (872, 649, 1815, 769), (124, 0, 112, 0), 18, 70),
        "film_steel": patch(cinematics, (879, 788, 1809, 894), (124, 0, 90, 0), 12),
    }


def empty(pixels: np.ndarray, center: tuple[int, int], radius: int) -> None:
    """Bare face of a round button: every row blends between its two ends on the circle."""
    for y in range(center[1] - radius, center[1] + radius + 1):
        half = round((radius**2 - (y - center[1]) ** 2) ** 0.5)
        if half > 2:
            clean(pixels, (center[0] - half, y, center[0] + half, y + 1))


def touch_parts(pause: np.ndarray) -> dict[str, Image.Image]:
    """Round buttons, throttle lever and its knob without their pictograms and words."""
    pixels = pause.copy()
    for center, radius in (((1980, 1291), 118), ((2394, 1219), 160), ((2504, 666), 51)):
        empty(pixels, center, radius)
    clean(pixels, (2466, 442, 2542, 518))
    clean(pixels, (2466, 842, 2542, 866))
    x0, y0, x1, y1 = 2366, 372, 2644, 962
    lever = pixels[y0:y1, x0:x1].copy()
    # The rails pass behind the knob: rows between the plates and the knob, repeated.
    top, bottom = 570 - y0, 762 - y0
    t = np.linspace(0, 1, bottom - top)[:, None, None]
    lever[top:bottom] = lever[top - 2:top].mean(0) * (1 - t) + lever[bottom:bottom + 2].mean(0) * t
    size = (x1 - x0, y1 - y0)
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    body = [v * 4 for v in (2398 - x0, 382 - y0, 2611 - x0, 951 - y0)]
    ImageDraw.Draw(big).rounded_rectangle(body, 107 * 4, fill=255)
    inside = np.asarray(big.resize(size, Image.LANCZOS)).astype(np.float32) / 255
    # The two cyan brackets shine beside the body.
    sides = pixels[y0:y1, x0:x1]
    light = np.clip((sides[..., 2] - sides[..., 0] - 24) / 110, 0, 1)
    light[:580 - y0] = 0
    light[752 - y0:] = 0
    cyan = np.broadcast_to(np.array((108, 216, 240), np.float32), lever.shape)
    colour = lever * inside[..., None] + cyan * (1 - inside[..., None])
    return {
        "touch_button": disc(pixels, (1980, 1290.7), 148.0),
        "touch_fire": disc(pixels, (2394.3, 1219.3), 224.0),
        "touch_knob": disc(pixels, (2504.3, 666.4), 92.0),
        "touch_lever": picture(colour, np.maximum(inside, light * (1 - inside))),
    }


def results_parts(results: np.ndarray) -> dict[str, Image.Image]:
    pixels = results.copy()
    clean(pixels, (1172, 556, 1516, 636))
    clean(pixels, (1197, 636, 1492, 657))
    for box in ((900, 702, 960, 758), (900, 902, 960, 962), (904, 1108, 966, 1168), (1248, 1108, 1294, 1168)):
        clean(pixels, box)
    stars = shorten(pixels[552 - RIM:667 + RIM, 1107 - RIM:1580 + RIM], 100 + RIM, 100 + RIM, 1)
    w, h = stars.shape[1], stars.shape[0]
    return {
        "stars_plate": shaped(stars, ((RIM, RIM), (w - RIM, RIM), (w - RIM - 64, h - RIM), (RIM + 64, h - RIM))),
        "strip_gold": patch(pixels, (877, 686, 1811, 774), (88, 0, 96, 0), 14),
        "stats_box": patch(pixels, (877, 882, 1811, 1020), (88, 46, 88, 46), 14),
        "credits_plate": patch(pixels, (1148, 974, 1540, 1056), (32, 0, 32, 0), 12),
        "button_next": glowing(pixels, (877, 1081, 1328, 1196), (98, 0, 98, 0), 18, 80),
        "icon_star_gold": solid(results, (1184, 559, 1284, 654)),
        "icon_star_small": solid(results, (901, 702, 957, 757)),
        "icon_coin": disc(results, (1210.3, 1014.3), 25.5),
    }


def title_tab(pause: np.ndarray) -> Image.Image:
    """Small plate that hangs under the title and names the state."""
    pixels = pause.copy()
    clean(pixels, (1146, 526, 1542, 548))
    x0, y0, x1, y1 = 1123, 517, 1565, 553
    crop = shorten(pixels[y0 - RIM:y1 + RIM, x0 - RIM:x1 + RIM], 40 + RIM, 40 + RIM, 1)
    w, h, r = crop.shape[1], crop.shape[0], RIM
    return shaped(crop, ((r + 16, r), (w - r - 16, r), (w - r, r + 21), (w - r - 14, h - r), (r + 14, h - r), (r, r + 21)))


def about_panel(credits: np.ndarray) -> Image.Image:
    """Panel with golden corners; its bars are thinner than the corner pieces."""
    pixels = credits.copy()
    clean(pixels, (1680, 996, 2344, 1056))
    x0, y0, x1, y1 = 1514, 362, 2508, 1223
    crop = shorten(pixels[y0 - RIM:y1 + RIM, x0 - RIM:x1 + RIM], 192 + RIM, 192 + RIM, 1)
    crop = shorten(crop, 214 + RIM, 214 + RIM, 0)
    w, h, r = crop.shape[1], crop.shape[0], RIM
    corner = ((r + 7, h // 2), (r + 7, r + 118), (r, r + 108), (r, r + 28), (r + 28, r), (r + 160, r), (r + 172, r + 7),
              (w // 2, r + 7))
    top = [*corner, *[(w - x, y) for x, y in reversed(corner)]]
    return shaped(crop, tuple([*top, *[(x, h - y) for x, y in reversed(top)]]))


def tab(source: np.ndarray, box: Box, light: tuple[int, int] | None) -> Image.Image:
    """Settings tab, open at its foot; `light` = columns of the golden line under the chosen one."""
    x0, y0, x1, y1 = box
    crop = source[y0:y1, x0:x1].copy()
    if light:
        foot = source[y1 - 9:y1, light[0]:light[1]].mean(1, keepdims=True)
        crop[-9:, 14:-14] = foot
    side = 14
    out = shorten(crop, side, side, 1)
    if light:
        out[-9:, side - 2:-side + 2] = foot
    w, h = out.shape[1], out.shape[0]
    return picture(out, outline((w, h), ((0, h), (0, 9), (9, 0), (w - 9, 0), (w, 9), (w, h))))


def info_strip() -> Image.Image:
    """Golden band behind the first line of the help: it fades out to the right (help picture, y 336-408)."""
    w, h = 256, 74
    t = np.linspace(0, 1, w)
    fade = np.clip((1 - t) / 0.45, 0, 1)[None, :] * np.clip(t / 0.02, 0, 1)[None, :]
    alpha = np.full((h, w), 0.17) * fade
    for row, strength in ((0, 0.45), (1, 1.0), (2, 0.6), (h - 3, 0.5), (h - 2, 0.85), (h - 1, 0.35)):
        alpha[row] = strength * fade[0] * 0.8
    return picture(np.broadcast_to(np.array((214, 160, 78), np.float32), (h, w, 3)), alpha)


def build() -> dict[str, Image.Image]:
    source = {name: load(name) for name in NAMES}
    out: dict[str, Image.Image] = {
        **rows(source["pause"], source["settings"], source["cinematics"]),
        **results_parts(source["results"]),
        **touch_parts(source["pause"]),
        "title_tab": title_tab(source["pause"]),
        "about_panel": about_panel(source["credits"]),
        "tab": tab(source["settings"], (1868, 32, 2058, 95), None),
        "tab_on": tab(source["settings"], (1669, 33, 1859, 97), (1745, 1755)),
        "info_strip": info_strip(),
        "switch_on": pill(source["pause_settings"], (1647, 486, 1749, 533), 10, 60),
        "switch_off": pill(source["pause_settings"], (1647, 739, 1749, 787), 10, None),
        "slider_knob": disc(source["pause_settings"], (1507, 1057), 16.5),
        "icon_film_gold": solid(source["cinematics"], (916, 679, 989, 739)),
        "icon_film_steel": solid(source["cinematics"], (916, 812, 989, 871)),
        "icon_pilot_wings": solid(source["credits"], (1846, 436, 2175, 576)),
        # Room (in units) that the theme keeps for the knob and the switch, which TickSlider and SwitchButton draw.
        "slider_gap": Image.new("RGBA", (30, 30), (0, 0, 0, 0)),
        "switch_gap": Image.new("RGBA", (74, 34), (0, 0, 0, 0)),
    }
    for name, (origin, box) in ICONS.items():
        out[f"icon_{name}"] = icon(source[origin], box)
    for name in TAB_ICONS:
        out[f"icon_{name}"] = neutral(out[f"icon_{name}"])
    out["icon_pad"] = neutral(out["icon_gamepad"])
    for name in ON_SKIN:
        out[f"icon_{name}"] = stencil(out[f"icon_{name}"], 70)
    for name in ROUND:
        mark = out[f"icon_{name}"]
        mask = Image.new("L", (mark.width * 4, mark.height * 4), 0)
        ImageDraw.Draw(mask).ellipse((0, 0, mask.width - 1, mask.height - 1), fill=255)
        mark.putalpha(ImageChops.multiply(mark.getchannel("A"), mask.resize(mark.size, Image.LANCZOS)))
    line = out["icon_credits_line"]
    line.putalpha(line.getchannel("A").point(lambda v: round(v * CREDITS_LINE_STRENGTH)))
    return {f"ui_neu_{name}.png": image for name, image in out.items()}


def sources_sha256() -> str:
    digest = hashlib.sha256()
    for name in NAMES:
        digest.update((SOURCES / f"ui_neu_{name}_design.jpg").read_bytes())
    return digest.hexdigest()


def check() -> list[str]:
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    problems: list[str] = []
    if recorded.get("sources_sha256") != sources_sha256():
        problems.append("a source picture changed: run tools/gen_dialog_art.py")
    if not recorded.get("outputs"):
        problems.append("no outputs recorded: run tools/gen_dialog_art.py")
    for name, digest in recorded.get("outputs", {}).items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_dialog_art.py")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            problems.append(f"{name} differs from the generated file: run tools/gen_dialog_art.py")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify instead of writing")
    args = parser.parse_args()
    if not args.check:
        hashes: dict[str, str] = {}
        for name, image in build().items():
            image.save(OUT / name)
            hashes[name] = hashlib.sha256((OUT / name).read_bytes()).hexdigest()
            print(f"gen_dialog_art: wrote {name} {image.size[0]}x{image.size[1]}")
        manifest = {"sources_sha256": sources_sha256(), "outputs": hashes}
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_dialog_art: {problem}")
    if not problems:
        print("gen_dialog_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
