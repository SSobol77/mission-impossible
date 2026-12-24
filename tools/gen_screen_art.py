#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Art of the campaign map, briefing and hangar screens (M8-14), cut from the owner's design pictures.

Sources in source_assets/ui/screens/:
  ui_neu_{map,briefing,hangar}_design.*   the pictures as delivered (1368 x 704 or 2736 x 1408)
  ui_neu_{map,briefing}_design_2x.jpg     the two small pictures enlarged with Real-ESRGAN x2plus
  ui_neu_plate_*.jpg                      the same pictures without texts, buttons, markers and the painted
                                          aircraft (LaMa inpainting): bare wall, hangar, map frame with panel,
                                          and the relief of the map (pixel / team colour, 100 = unchanged)
All sources are 2736 x 1408 except the relief. Outputs in assets/ui/screens/, listed in OUTPUTS. Everything
that depends on the game (texts, sector colours, front line, nodes, mission terrain, aircraft) is drawn live.

Usage:
  gen_screen_art.py            write every picture and the manifest (needs opencv-python-headless)
  gen_screen_art.py --check    outputs exist and belong to the current sources (CI)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from gen_menu_art import Frame, button, clean
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "source_assets" / "ui" / "screens"
OUT = ROOT / "assets" / "ui" / "screens"
MANIFEST = ROOT / "tools" / "gen_screen_art_manifest.json"
SOURCE_NAMES = (
    "ui_neu_map_design_2x.jpg", "ui_neu_briefing_design_2x.jpg", "ui_neu_hangar_design.jpg",
    "ui_neu_plate_wall.jpg", "ui_neu_plate_hangar.jpg", "ui_neu_plate_map.jpg", "ui_neu_plate_terrain.jpg",
)
Box = tuple[int, int, int, int]

GOLD = Frame((2094, 1118, 2684, 1232), (2330, 1146, 2446, 1204), 16, (92, 500), 6, glow=True)
STEEL = Frame((2096, 1248, 2682, 1356), (2310, 1272, 2462, 1330), 14, (48, 540), 6, icon=(2122, 1272, 2190, 1330))
MAP_FRAME: Box = (54, 56, 2120, 1364)
TERRAIN_HOLE: Box = (144, 140, 2040, 1272)
SHADOW = 10
# Map colours of the design; the relief is stored for both team colours at once (see terrain()).
BLUE = (70.0, 100.0, 125.0)
RED = (131.0, 70.0, 55.0)

# Light pictograms on a plain ground: source, box.
ICONS: dict[str, tuple[str, Box]] = {
    "back": ("hangar", (2128, 1278, 2184, 1324)),
    "engine": ("hangar", (2122, 634, 2186, 694)),
    "armor": ("hangar", (2124, 760, 2180, 824)),
    "weapons": ("hangar", (2120, 888, 2184, 950)),
    "film": ("map", (2196, 720, 2252, 770)),
    "medal": ("map", (2390, 402, 2430, 458)),
    "emblem": ("map", (2514, 82, 2656, 186)),
    "target": ("map", (206, 198, 246, 238)),
    "star": ("map", (208, 688, 248, 726)),
    "eagle": ("briefing", (1264, 144, 1388, 258)),
    "chevrons": ("briefing", (1264, 650, 1326, 720)),
    "camera": ("briefing", (1274, 756, 1364, 840)),
    "crosshair": ("briefing", (1282, 858, 1356, 932)),
}


def load(name: str) -> np.ndarray:
    with Image.open(SOURCES / name) as image:
        return np.asarray(image.convert("RGB")).astype(np.float32)


def picture(pixels: np.ndarray, alpha: np.ndarray | Image.Image | None = None) -> Image.Image:
    out = Image.fromarray(np.clip(np.rint(pixels), 0, 255).astype(np.uint8))
    if alpha is not None:
        if isinstance(alpha, np.ndarray):
            alpha = Image.fromarray(np.clip(np.rint(alpha * 255), 0, 255).astype(np.uint8))
        out.putalpha(alpha)
    return out


def unblend(pixels: np.ndarray, ground: np.ndarray, floor: float) -> tuple[np.ndarray, np.ndarray]:
    """Colour and smallest alpha that give `pixels` when laid over `ground`; alpha below `floor` becomes 0."""
    lighter = (pixels - ground) / np.maximum(255.0 - ground, 1.0)
    darker = (ground - pixels) / np.maximum(ground, 1.0)
    alpha = np.clip(np.maximum(lighter, darker).max(2), 0.0, 1.0)
    colour = ground + (pixels - ground) / np.maximum(alpha, 1e-3)[..., None]
    return np.clip(colour, 0, 255), np.clip((alpha - floor) / (1.0 - floor), 0.0, 1.0)


def icon(source: np.ndarray, box: Box) -> Image.Image:
    x0, y0, x1, y1 = box
    crop = source[y0:y1, x0:x1]
    edge = np.concatenate([crop[:2].reshape(-1, 3), crop[-2:].reshape(-1, 3), crop[:, :2].reshape(-1, 3),
                           crop[:, -2:].reshape(-1, 3)])
    ground = np.broadcast_to(np.median(edge, 0), crop.shape)
    colour, alpha = unblend(crop, ground, 0.07)
    # The pictogram is brighter than its ground; the darker rest is shade of the button.
    alpha = np.where(crop.mean(2) > ground.mean(2) - 4, alpha, 0.0)
    return picture(colour, np.clip(alpha / max(float(np.percentile(alpha, 98)), 0.2), 0, 1))


def rounded(size: tuple[int, int], radius: int, cut: int = 0) -> Image.Image:
    """Mask of a rounded (or, with `cut`, chamfered) rectangle inset by SHADOW."""
    k = 4
    mask = Image.new("L", (size[0] * k, size[1] * k), 0)
    draw = ImageDraw.Draw(mask)
    x0, y0, x1, y1 = SHADOW * k, SHADOW * k, (size[0] - SHADOW) * k - 1, (size[1] - SHADOW) * k - 1
    if cut:
        c = cut * k
        draw.polygon([(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1),
                      (x0, y1 - c), (x0, y0 + c)], fill=255)
    else:
        draw.rounded_rectangle((x0, y0, x1, y1), radius * k, fill=255)
    return mask.resize(size, Image.LANCZOS)


def panel(source: np.ndarray, box: Box, radius: int, cut: int = 0) -> Image.Image:
    """A panel with a soft shadow in its rim."""
    x0, y0, x1, y1 = box
    crop = source[y0:y1, x0:x1]
    padded = np.pad(crop, ((SHADOW, SHADOW), (SHADOW, SHADOW), (0, 0)), "edge")
    size = (padded.shape[1], padded.shape[0])
    alpha = rounded(size, radius, cut)
    front = picture(padded, alpha)
    back = Image.new("RGBA", size, (0, 0, 0, 0))
    back.putalpha(alpha.filter(ImageFilter.GaussianBlur(5)).point(lambda v: round(v * 0.6)))
    back.alpha_composite(front)
    return back


def hole(image: Image.Image, box: Box, radius: int) -> Image.Image:
    """Cuts a rounded opening; `box` is relative to the picture."""
    mask = Image.new("L", (image.width * 2, image.height * 2), 255)
    ImageDraw.Draw(mask).rounded_rectangle([v * 2 for v in box], radius * 2, fill=0)
    alpha = np.asarray(image.getchannel("A")).astype(np.float32) * np.asarray(mask.resize(image.size, Image.LANCZOS))
    image.putalpha(Image.fromarray(np.rint(alpha / 255).astype(np.uint8)))
    return image


def terrain(relief: np.ndarray) -> Image.Image:
    """Relief as a transparent layer over the flat sector colours. It is computed for both team colours, and the
    smooth mean of the two fits a sector of either owner."""
    ratio = relief / 100.0
    # Large soft spots come from removed labels: keep only a third of them.
    import cv2

    small = cv2.resize(ratio.mean(2), None, fx=0.25, fy=0.25, interpolation=cv2.INTER_AREA)
    slow = cv2.resize(cv2.GaussianBlur(small, (0, 0), 14), ratio.shape[1::-1], interpolation=cv2.INTER_CUBIC)
    ratio = ratio * (1.0 + 0.66 * (float(np.median(slow)) / np.maximum(slow, 0.2) - 1.0))[..., None]
    grey = ratio.mean(2, keepdims=True)
    # Water is bluish on the red side and stays so; everything else loses its colour cast.
    water = np.clip((ratio[..., 2:] - ratio[..., :1] - 0.18) / 0.2, 0, 1) * (grey < 0.95)
    ratio = grey * (1 - water) + ratio * water
    layers = []
    for team in (BLUE, RED):
        ground = np.broadcast_to(np.array(team, np.float32), ratio.shape)
        target = np.clip(ground * (ratio if team is RED else grey * (1 - water) + 0.62 * water), 0, 255)
        layers.append(unblend(target, ground, 0.0))
    colour = (layers[0][0] * layers[0][1][..., None] + layers[1][0] * layers[1][1][..., None])
    weight = layers[0][1] + layers[1][1]
    colour = colour / np.maximum(weight, 1e-3)[..., None]
    # Light strokes (roads, shores) turn violet between the two team colours: make them paper-coloured.
    light = np.clip((colour.mean(axis=2) - 120) / 60, 0, 1)[..., None]
    colour = colour * (1 - light) + np.array((232, 214, 184), np.float32) * light
    return picture(colour, weight / 2)


def node(source: np.ndarray) -> Image.Image:
    pixels = source.copy()
    clean(pixels, (206, 192, 331, 246))
    return panel(pixels, (192, 164, 342, 272), 8)


def node_selected(source: np.ndarray) -> Image.Image:
    pixels = source.copy()
    plain(pixels, (610, 660, 746, 756))
    marks = picture(pixels)
    draw = ImageDraw.Draw(marks)
    for x, dx in ((620, 1), (736, -1)):
        for y, dy in ((668, 1), (748, -1)):
            draw.line([(x + 14 * dx, y), (x, y), (x, y + 12 * dy)], fill=(240, 190, 84), width=3)
    pixels = np.asarray(marks).astype(np.float32)
    x0, y0, x1, y1 = 574, 624, 786, 792
    crop = pixels[y0:y1, x0:x1]
    gold = np.clip((np.minimum(crop[..., 0], crop[..., 1]) - 95) / 95, 0, 1)
    # Outside the frame only its four corner brackets stay, not the map behind them.
    corners = np.zeros_like(gold)
    for left, right in ((12, 60), (150, 197)):
        for top, bottom in ((14, 54), (112, 156)):
            corners[top:bottom, left:right] = 1.0
    gold = gold * corners
    inner = Image.new("L", (x1 - x0, y1 - y0), 0)
    ImageDraw.Draw(inner).rounded_rectangle((29, 29, 181, 137), 10, fill=255)
    alpha = np.maximum(gold, np.asarray(inner) / 255.0)
    # The map's front line touches two corners of the picture: all four are copies of the clean one.
    rows, columns = (y1 - y0) // 2, (x1 - x0) // 2
    for layer in (crop, alpha):
        layer[:, columns:] = layer[:, columns - 1 :: -1]
        layer[rows:] = layer[rows - 1 :: -1]
    return picture(crop, alpha)


def plain(pixels: np.ndarray, box: Box, known: int = 0) -> None:
    """Replace the contents of a panel by its own soft vertical shading; with `known`, that of its first rows only."""
    x0, y0, x1, y1 = box
    rows = np.percentile(pixels[y0:y1, x0:x1], 25, axis=1)
    if known:
        rows[known:] = np.median(rows[:known], axis=0)
    reach = min(120, (y1 - y0) // 2)
    weights = np.hanning(2 * reach + 1)
    padded = np.pad(rows, ((reach, reach), (0, 0)), "edge")
    shade = np.stack([np.convolve(padded[:, c], weights / weights.sum(), "valid") for c in range(3)], 1)
    edge = np.minimum(np.arange(x1 - x0), np.arange(x1 - x0)[::-1])
    blend = np.clip(edge / 12.0, 0, 1)[None, :, None]
    side = np.where(np.arange(x1 - x0)[None, :, None] < (x1 - x0) / 2, pixels[y0:y1, x0 - 1:x0], pixels[y0:y1, x1:x1 + 1])
    pixels[y0:y1, x0:x1] = shade[:, None] * blend + side * (1 - blend)


def hangar_panels(source: np.ndarray) -> dict[str, Image.Image]:
    pixels = source.copy()
    plain(pixels, (2098, 68, 2678, 100))
    plain(pixels, (2084, 100, 2691, 962), 420)
    plain(pixels, (2098, 962, 2678, 974))
    clean(pixels, (60, 62, 300, 142))
    plain(pixels, (584, 1064, 1990, 1346))
    # Unreadable micro text of the painted panel.
    for box in ((640, 1044, 1930, 1062), (640, 1344, 1930, 1362)):
        x0, y0, x1, y1 = box
        pixels[y0:y1, x0:x1] = pixels[y0:y1, 1200:1240].mean(1, keepdims=True)
    active = source.copy()
    plain(active, (82, 200, 456, 348))
    x0, y0, x1, y1 = 28, 156, 516, 388
    crop = active[y0:y1, x0:x1]
    inner = Image.new("L", (x1 - x0, y1 - y0), 0)
    ImageDraw.Draw(inner).rounded_rectangle((34, 32, 456, 200), 6, fill=255)
    glow = np.clip((np.minimum(crop[..., 1], crop[..., 2]) - 45) / 110, 0, 1)
    glow[216:] = 0.0
    glow[:, 470:] = 0.0
    return {
        "hangar_details": panel(pixels, (2074, 44, 2700, 1002), 14),
        "hangar_title": panel(pixels, (0, 44, 517, 154), 10),
        "hangar_stats": panel(pixels, (560, 1042, 2010, 1366), 0, 14),
        "hangar_active": picture(crop, np.maximum(glow, np.asarray(inner) / 255.0)),
    }


def build() -> dict[str, Image.Image]:
    src = {name: load(f"ui_neu_{name}_design{'' if name == 'hangar' else '_2x'}.jpg") for name in
           ("map", "briefing", "hangar")}
    plate = load("ui_neu_plate_map.jpg")
    x0, y0, x1, y1 = MAP_FRAME
    frame = panel(plate, MAP_FRAME, 12)
    hx0, hy0, hx1, hy1 = (TERRAIN_HOLE[0] - x0 + SHADOW, TERRAIN_HOLE[1] - y0 + SHADOW,
                          TERRAIN_HOLE[2] - x0 + SHADOW, TERRAIN_HOLE[3] - y0 + SHADOW)
    preview = hole(panel(src["briefing"], (90, 82, 1194, 1326), 0, 20), (50, 46, 1074, 1216), 18)
    text = src["briefing"].copy()
    clean(text, (1316, 330, 2604, 544))
    out = {
        "screen_wall": picture(load("ui_neu_plate_wall.jpg")),
        "hangar_room": picture(load("ui_neu_plate_hangar.jpg")),
        "map_frame": hole(frame, (hx0, hy0, hx1, hy1), 0),
        "map_panel": panel(plate, (2120, 54, 2686, 1360), 16),
        "map_terrain": terrain(load("ui_neu_plate_terrain.jpg")),
        "map_node": node(src["map"]),
        "map_node_selected": node_selected(src["map"]),
        "briefing_frame": preview,
        "briefing_text": panel(text, (1272, 292, 2636, 582), 14),
        "button_gold": button(src["hangar"], GOLD),
        "button_steel": button(src["hangar"], STEEL),
        **hangar_panels(src["hangar"]),
        **{f"icon_{name}": icon(src[source], box) for name, (source, box) in ICONS.items()},
    }
    x0, y0, x1, y1 = 208, 1086, 316, 1212
    shield = src["map"][y0:y1, x0:x1]
    out["map_shield"] = icon_shield(shield)
    return {f"ui_neu_{name}.png": image for name, image in out.items()}


def icon_shield(crop: np.ndarray) -> Image.Image:
    """The Blue clan shield of the home sectors, opaque inside its outline."""
    mask = Image.new("L", (crop.shape[1] * 4, crop.shape[0] * 4), 0)
    outline = ((4, 6), (103, 6), (103, 90), (54, 121), (4, 90))
    ImageDraw.Draw(mask).polygon([(x * 4, y * 4) for x, y in outline], fill=235)
    return picture(crop, mask.resize((crop.shape[1], crop.shape[0]), Image.LANCZOS))


def sources_sha256() -> str:
    digest = hashlib.sha256()
    for name in SOURCE_NAMES:
        digest.update((SOURCES / name).read_bytes())
    return digest.hexdigest()


def check() -> list[str]:
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    problems: list[str] = []
    if recorded.get("sources_sha256") != sources_sha256():
        problems.append("a source picture changed: run tools/gen_screen_art.py")
    if not recorded.get("outputs"):
        problems.append("no outputs recorded: run tools/gen_screen_art.py")
    for name, digest in recorded.get("outputs", {}).items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_screen_art.py")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            problems.append(f"{name} differs from the generated file: run tools/gen_screen_art.py")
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
            print(f"gen_screen_art: wrote {name} {image.size[0]}x{image.size[1]}")
        manifest = {"sources_sha256": sources_sha256(), "outputs": hashes}
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_screen_art: {problem}")
    if not problems:
        print("gen_screen_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
