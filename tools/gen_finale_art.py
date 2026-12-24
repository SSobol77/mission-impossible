#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Art of the dogfight setup, the campaign report and the aircraft swap (M8-20), cut from the owner's pictures.

Sources in source_assets/ui/screens/: ui_neu_dogfight_design.jpg, ui_neu_{finale,swap}_design.webp, the pictures as
delivered; the two small ones are brought to the height of the first. Outputs in assets/ui/screens/, listed in the
manifest. Window frame, title plate and golden button are those of tools/gen_window_art.py and
tools/gen_dialog_art.py, which the pictures repeat. Painted texts are removed; the game draws its own.

Usage:
  gen_finale_art.py            write every picture and the manifest
  gen_finale_art.py --check    outputs exist and belong to the current sources (CI)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from gen_dialog_art import solid
from gen_menu_art import clean
from gen_screen_art import icon, picture
from gen_window_art import HEIGHT, Box, chamfered, patch, stencil
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "source_assets" / "ui" / "screens"
OUT = ROOT / "assets" / "ui" / "screens"
MANIFEST = ROOT / "tools" / "gen_finale_art_manifest.json"
FILES = {
    "dogfight": "ui_neu_dogfight_design.jpg",
    "finale": "ui_neu_finale_design.webp",
    "swap": "ui_neu_swap_design.webp",
}

# Pictograms: source, box (boxes of "finale" and "swap" refer to the enlarged pictures).
ICONS: dict[str, tuple[str, Box]] = {
    "setup_rank": ("dogfight", (1706, 520, 1776, 610)),
    "setup_fighter": ("dogfight", (1698, 718, 1786, 796)),
    "setup_gun": ("dogfight", (1702, 902, 1792, 986)),
    "setup_wings": ("dogfight", (2340, 518, 2466, 566)),
    "setup_wing": ("dogfight", (1800, 300, 1948, 380)),
    "take_off": ("dogfight", (2590, 1106, 2656, 1162)),
    "finale_wing": ("finale", (1058, 966, 1192, 1026)),
    "finale_rank": ("finale", (1256, 974, 1312, 1038)),
    "swap_fighter": ("swap", (888, 618, 972, 690)),
    "swap_bomber": ("swap", (884, 766, 976, 840)),
    "chevrons_right": ("swap", (1096, 956, 1148, 1006)),
    "chevrons_left": ("swap", (1446, 956, 1500, 1006)),
}
# Pictograms on a scratched or lined ground, whose traces have to go.
ON_SKIN = ("setup_wing", "setup_wings", "take_off", "finale_wing", "finale_rank")


def load(name: str) -> np.ndarray:
    with Image.open(SOURCES / FILES[name]) as image:
        image = image.convert("RGB")
        if image.height != HEIGHT:
            image = image.resize((round(image.width * HEIGHT / image.height), HEIGHT), Image.LANCZOS)
        return np.asarray(image).astype(np.float32)


def stepper(source: np.ndarray, box: Box, cut: int, margin: int = 10) -> Image.Image:
    """Square button with cyan brackets on one side, whose light becomes transparency outside the frame."""
    x0, y0, x1, y1 = box
    pixels = source[y0 - margin:y1 + margin, x0 - margin:x1 + margin]
    size = (pixels.shape[1], pixels.shape[0])
    inner = np.asarray(chamfered(size, cut, margin)).astype(np.float32) / 255
    cyan = np.clip((pixels[..., 1:].min(2) - pixels[..., 0] - 28) / 90, 0, 1)
    edge = np.minimum(np.arange(size[0]), np.arange(size[0])[::-1])[None, :]
    edge = np.minimum(edge, np.minimum(np.arange(size[1]), np.arange(size[1])[::-1])[:, None])
    glow = cyan * np.clip(edge / 5, 0, 1) * (1 - inner)
    light = np.broadcast_to(np.array((110, 222, 240), np.float32), pixels.shape)
    return picture(pixels * inner[..., None] + light * (1 - inner[..., None]), np.maximum(inner, glow))


def level(image: Image.Image, seam: int, reach: int = 18) -> Image.Image:
    """Even out the light of the two halves of a shortened frame, which meet in the column `seam`."""
    pixels = np.asarray(image).astype(np.float32)
    colour, width = pixels[..., :3], pixels.shape[1]
    left = colour[:, seam - reach - 8:seam - reach].mean(1, keepdims=True)
    right = colour[:, seam + reach:seam + reach + 8].mean(1, keepdims=True)
    step = (left - right) / 2
    x = np.arange(width)[None, :, None]
    colour += np.where(x < seam, -step * x / seam, step * (width - x) / (width - seam))
    middle = (left + right) / 2
    t = np.clip((reach - np.abs(x - seam)) / 6 + 1, 0, 1)
    colour[:] = colour * (1 - t) + middle * t
    return Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))


def traces(source: np.ndarray, box: Box, floor: float) -> Image.Image:
    """Faint lines and marks printed on the metal: their brightness over the ground becomes transparency."""
    x0, y0, x1, y1 = box
    light = source[y0:y1, x0:x1].max(2)
    alpha = np.clip((light - floor) / 45, 0, 1) * 0.7
    return picture(np.broadcast_to(np.array((104, 126, 136), np.float32), (*light.shape, 3)), alpha)


def setup_line() -> Image.Image:
    """Line beside the subtitle of the dogfight setup: it fades away from the text."""
    t = np.linspace(0, 1, 112)[None, :]
    alpha = np.repeat(t, 5, 0) * np.array((0.15, 0.7, 0.9, 0.7, 0.15))[:, None]
    return picture(np.broadcast_to(np.array((150, 168, 178), np.float32), (5, 112, 3)), alpha)


def tab_line() -> Image.Image:
    """Open tray under the title of the campaign report: a line that dips below the subtitle."""
    scale = 4
    width, height = 460, 56
    image = Image.new("L", (width * scale, height * scale), 0)
    half = [(4, 6), (20, 20), (150, 20), (182, 50), (width // 2, 50)]
    points = [*half, *[(width - x, y) for x, y in reversed(half)]]
    ImageDraw.Draw(image).line([(x * scale, y * scale) for x, y in points], fill=255, width=2 * scale, joint="curve")
    alpha = np.asarray(image.resize((width, height), Image.LANCZOS)).astype(np.float32) / 255 * 0.75
    return picture(np.broadcast_to(np.array((98, 128, 142), np.float32), (height, width, 3)), alpha)


def build() -> dict[str, Image.Image]:
    source = {name: load(name) for name in FILES}
    dogfight, finale, swap = (source[name].copy() for name in FILES)
    clean(dogfight, (1698, 512, 1990, 616))
    clean(dogfight, (2140, 494, 2656, 638))
    clean(finale, (584, 632, 2009, 792))
    clean(finale, (541, 966, 1186, 1128))
    clean(finale, (1254, 968, 1652, 1056))
    clean(finale, (1004, 452, 1590, 484))
    clean(swap, (884, 612, 1450, 694))
    out: dict[str, Image.Image] = {
        "setup_row": level(patch(dogfight, (1661, 478, 2685, 650), (170, 0, 110, 0), 22), 180),
        "setup_step": stepper(source["dogfight"], (2161, 510, 2275, 622), 14),
        "setup_line": setup_line(),
        "report_box": level(patch(finale, (490, 512, 2105, 917), (290, 150, 290, 150), 30), 300),
        "game_plate": level(patch(finale, (502, 944, 1214, 1147), (96, 0, 96, 0), 20), 106),
        "role_plate": patch(finale, (1241, 947, 1675, 1075), (30, 0, 30, 0), 10),
        "swap_row": patch(swap, (859, 589, 1735, 717), (104, 0, 128, 0), 20),
        "finale_tab": tab_line(),
        "role_marks": traces(source["finale"], (1241, 1080, 1678, 1146), 50.0),
        "skip_marks": traces(source["finale"], (1692, 944, 2100, 1006), 50.0),
        "icon_finale_star": solid(source["finale"], (1128, 394, 1468, 456), 5.0),
    }
    for name, (origin, box) in ICONS.items():
        out[f"icon_{name}"] = icon(source[origin], box)
    for name in ON_SKIN:
        out[f"icon_{name}"] = stencil(out[f"icon_{name}"], 60)
    return {f"ui_neu_{name}.png": image for name, image in out.items()}


def sources_sha256() -> str:
    digest = hashlib.sha256()
    for file in FILES.values():
        digest.update((SOURCES / file).read_bytes())
    return digest.hexdigest()


def check() -> list[str]:
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    problems: list[str] = []
    if recorded.get("sources_sha256") != sources_sha256():
        problems.append("a source picture changed: run tools/gen_finale_art.py")
    if not recorded.get("outputs"):
        problems.append("no outputs recorded: run tools/gen_finale_art.py")
    for name, digest in recorded.get("outputs", {}).items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_finale_art.py")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            problems.append(f"{name} differs from the generated file: run tools/gen_finale_art.py")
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
            print(f"gen_finale_art: wrote {name} {image.size[0]}x{image.size[1]}")
        manifest = {"sources_sha256": sources_sha256(), "outputs": hashes}
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_finale_art: {problem}")
    if not problems:
        print("gen_finale_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
