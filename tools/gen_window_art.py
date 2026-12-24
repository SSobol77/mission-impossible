#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Art of the Multiplayer windows and the save slots (M8-15), cut from the owner's design pictures.

Sources in source_assets/ui/screens/: ui_neu_{mp_home,mp_host,mp_code,slots}_design.jpg, the pictures as
delivered. Outputs in assets/ui/screens/ui_neu_{window,button,key,card,icon}_*.png, listed in the manifest.
Frames are nine-patches (src/ui/theme/frame_style_box.gd): corners from the picture and a short middle part.
Painted texts, codes and numbers are removed; the game draws its own (src/ui/theme/ui_window_theme.gd).

Usage:
  gen_window_art.py            write every picture and the manifest
  gen_window_art.py --check    outputs exist and belong to the current sources (CI)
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
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "source_assets" / "ui" / "screens"
OUT = ROOT / "assets" / "ui" / "screens"
MANIFEST = ROOT / "tools" / "gen_window_art_manifest.json"
NAMES = ("mp_home", "mp_host", "mp_code", "slots")
# Pictures stand for a 1080-unit viewport: all of them are brought to the height of the first one.
HEIGHT = 1460
RIM = 10  # transparent rim around every frame for its shadow
MIDDLE = 24  # length of the stretched middle part
Box = tuple[int, int, int, int]
Points = tuple[tuple[int, int], ...]

# Pictograms on a plain ground: source, box. "mp_host" boxes refer to the resized picture.
ICONS: dict[str, tuple[str, Box]] = {
    "antenna": ("mp_home", (708, 760, 778, 816)),
    "wifi": ("mp_home", (1182, 762, 1244, 812)),
    "globe": ("mp_home", (1506, 758, 1562, 816)),
    "bluetooth": ("mp_home", (1842, 758, 1882, 816)),
    "host": ("mp_home", (754, 1056, 808, 1116)),
    "join": ("mp_home", (1264, 1054, 1328, 1118)),
    "network": ("mp_code", (770, 1060, 826, 1110)),
    "callsign": ("mp_home", (1194, 894, 1278, 934)),
    "title_wing": ("mp_home", (998, 330, 1114, 396)),
    "undo": ("mp_host", (1212, 1136, 1256, 1178)),
    "display_arc": ("mp_host", (852, 858, 906, 976)),
    "code_mark": ("mp_code", (996, 526, 1148, 626)),
    "slot_emblem": ("slots", (1792, 422, 1900, 516)),
    "slot_empty": ("slots", (1802, 668, 1892, 760)),
    "slot_medal": ("slots", (2112, 482, 2144, 524)),
    "slot_sectors": ("slots", (2314, 484, 2350, 522)),
}


def load(name: str) -> np.ndarray:
    with Image.open(SOURCES / f"ui_neu_{name}_design.jpg") as image:
        image = image.convert("RGB")
        if name != "slots" and image.height != HEIGHT:
            image = image.resize((round(image.width * HEIGHT / image.height), HEIGHT), Image.LANCZOS)
        return np.asarray(image).astype(np.float32)


def outline(size: tuple[int, int], points: Points) -> Image.Image:
    """Anti-aliased mask of a polygon."""
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(big).polygon([(x * 4, y * 4) for x, y in points], fill=255)
    return big.resize(size, Image.LANCZOS)


def chamfered(size: tuple[int, int], cut: int, inset: int = RIM) -> Image.Image:
    x0, y0, x1, y1 = inset, inset, size[0] - inset, size[1] - inset
    c = cut
    return outline(size, ((x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1),
                          (x0, y1 - c), (x0, y0 + c)))


def shadowed(front: Image.Image, strength: float = 0.6) -> Image.Image:
    alpha = front.getchannel("A")
    back = Image.new("RGBA", front.size, (0, 0, 0, 0))
    back.putalpha(alpha.filter(ImageFilter.GaussianBlur(5)).point(lambda v: round(v * strength)))
    back.alpha_composite(front)
    return back


def shorten(pixels: np.ndarray, left: int, right: int, axis: int) -> np.ndarray:
    """Keeps `left` and `right` pixels at the ends and MIDDLE pixels that blend from one to the other."""
    pixels = np.moveaxis(pixels, axis, 0)
    before, after = pixels[left - 4:left].mean(0), pixels[-right:-right + 4].mean(0)
    t = np.linspace(0, 1, MIDDLE).reshape((MIDDLE,) + (1,) * before.ndim)
    out = np.concatenate([pixels[:left], before * (1 - t) + after * t, pixels[-right:]])
    return np.moveaxis(out, 0, axis)


def patch(source: np.ndarray, box: Box, borders: Box, cut: int) -> Image.Image:
    """Nine-patch of a chamfered frame; `borders` are left, top, right, bottom without rim (0 = keep the axis)."""
    x0, y0, x1, y1 = box
    pixels = source[y0 - RIM:y1 + RIM, x0 - RIM:x1 + RIM]
    left, top, right, bottom = borders
    if left:
        pixels = shorten(pixels, left + RIM, right + RIM, 1)
    if top:
        pixels = shorten(pixels, top + RIM, bottom + RIM, 0)
    return shadowed(picture(pixels, chamfered((pixels.shape[1], pixels.shape[0]), cut)))


def glowing(source: np.ndarray, box: Box, borders: Box, cut: int, floor: float, margin: int = 22) -> Image.Image:
    """Nine-patch of a frame that shines onto its surroundings: outside, brightness becomes transparency."""
    x0, y0, x1, y1 = box
    pixels = source[y0 - margin:y1 + margin, x0 - margin:x1 + margin]
    pixels = shorten(pixels, borders[0] + margin, borders[2] + margin, 1)
    size = (pixels.shape[1], pixels.shape[0])
    inner = np.asarray(chamfered(size, cut, margin)).astype(np.float32) / 255
    glow = np.clip((pixels.max(2) - floor) / 120, 0, 1)
    # Rivets and bars nearby are grey, the light is not.
    glow = glow * np.clip((pixels.max(2) - pixels.min(2) - 25) / 30, 0, 1)
    # The glow fades out before the picture ends.
    edge = np.minimum(np.arange(size[0]), np.arange(size[0])[::-1])[None, :]
    edge = np.minimum(edge, np.minimum(np.arange(size[1]), np.arange(size[1])[::-1])[:, None])
    glow = glow * np.clip(edge / (margin / 2), 0, 1)
    colour = pixels / np.maximum(pixels.max(2, keepdims=True), 1) * np.maximum(pixels.max(2, keepdims=True), 170)
    return picture(pixels * inner[..., None] + colour * (1 - inner[..., None]), np.maximum(inner, glow * (1 - inner)))


def interior(pixels: np.ndarray, box: Box) -> None:
    """Bare ground of a window: the picture's own vertical shading next to the left and right edge."""
    x0, y0, x1, y1 = box
    crop = pixels[y0:y1, x0:x1]
    sides = np.concatenate([crop[:, 22:42], crop[:, -42:-22]], 1).mean(1)
    kernel = np.hanning(61)
    padded = np.pad(sides, ((30, 30), (0, 0)), "edge")
    shade = np.stack([np.convolve(padded[:, c], kernel / kernel.sum(), "valid") for c in range(3)], 1)
    edge = np.minimum(np.arange(x1 - x0), np.arange(x1 - x0)[::-1])
    t = np.clip((edge - 22) / 20, 0, 1)[None, :, None]
    crop[:] = crop * (1 - t) + shade[:, None] * t


WINDOW: Box = (571, 256, 2246, 1218)


def window_mask(size: tuple[int, int], corner: tuple[int, int, int, int]) -> Image.Image:
    """Outer edge of a window: bolted corner plates stand out from the thinner bars between them."""
    w, h = size[0] - RIM, size[1] - RIM
    r = RIM
    bar_x, bar_y, plate_x, plate_y = corner
    c = 42
    quarter = ((r, h // 2), (r + bar_x, h // 2), (r + bar_x, r + plate_y), (r, r + plate_y - bar_x), (r, r + c), (r + c, r),
               (r + plate_x - bar_y, r), (r + plate_x, r + bar_y), (w // 2, r + bar_y))[1:]
    top = [*quarter, *[(size[0] - x, y) for x, y in reversed(quarter)]]
    points = [*top, *[(x, size[1] - y) for x, y in reversed(top)]]
    return outline(size, tuple(points))


def window(source: np.ndarray, box: Box, header: Box, footer: int, borders: Box) -> Image.Image:
    """Window without contents. `header`: clean columns of the header strip (x0, x1) and its rows; `footer`:
    first row of the footer strip, or 0."""
    pixels = source.copy()
    x0, y0, x1, y1 = box
    inner_x = (x0 + 50, x1 - 50)
    hx0, hx1, hy0, hy1 = header
    middle = (x0 + borders[0], x1 - borders[2])
    pixels[hy0:hy1, middle[0]:middle[1]] = pixels[hy0:hy1, hx0:hx1].mean(1, keepdims=True)
    bottom = footer if footer else y1 - 54
    interior(pixels, (inner_x[0], hy1 + 2, inner_x[1], bottom - 2))
    crop = pixels[y0 - RIM:y1 + RIM, x0 - RIM:x1 + RIM]
    crop = shorten(crop, borders[0] + RIM, borders[2] + RIM, 1)
    crop = shorten(crop, borders[1] + RIM, borders[3] + RIM, 0)
    return shadowed(picture(crop, window_mask((crop.shape[1], crop.shape[0]), (18, 16, 197, 196))))


def trapezoid(source: np.ndarray, box: Box, slant: int, keep_length: bool, borders: tuple[int, int]) -> Image.Image:
    """Title plate with slanted ends; the longer edge is on top."""
    x0, y0, x1, y1 = box
    pixels = source[y0 - RIM:y1 + RIM, x0 - RIM:x1 + RIM]
    if not keep_length:
        pixels = shorten(pixels, borders[0] + RIM, borders[1] + RIM, 1)
    size = (pixels.shape[1], pixels.shape[0])
    left, right, top, bottom = RIM, size[0] - RIM, RIM, size[1] - RIM
    mask = outline(size, ((left, top), (right, top), (right - slant, bottom), (left + slant, bottom)))
    return shadowed(picture(pixels, mask))


def lines(source: np.ndarray, box: Box, border: int) -> Image.Image:
    """Thin bracket frame without its ground."""
    x0, y0, x1, y1 = box
    pixels = shorten(shorten(source[y0:y1, x0:x1], border, border, 1), border, border, 0)
    ground = np.median(pixels[12:-12, 12:-12].reshape(-1, 3), 0)
    light = np.clip((pixels - ground).max(2) / (255 - ground.mean()), 0, 1)
    light = np.clip((light - 0.03) / 0.97, 0, 1)
    colour = ground + (pixels - ground) / np.maximum(light, 0.02)[..., None]
    return picture(colour, light)


def display(source: np.ndarray, box: Box) -> np.ndarray:
    """Room code display: contents and small print removed, the measuring grid drawn again."""
    pixels = source.copy()
    # Between the corner marks the unreadable print reaches further out than beside them.
    for contents in ((680, 806, 1918, 846), (668, 846, 1938, 1000), (680, 1000, 1918, 1024)):
        clean(pixels, contents)
    x0, y0, x1, y1 = box
    pitch = 42
    glow = np.array((96, 150, 168), np.float32)
    for x in range(x0 + 48, x1 - 30, pitch):
        pixels[y0 + 16:y1 - 16, x] = pixels[y0 + 16:y1 - 16, x] * 0.82 + glow * 0.18
    for y in range(y0 + 40, y1 - 24, pitch):
        pixels[y, x0 + 24:x1 - 24] = pixels[y, x0 + 24:x1 - 24] * 0.86 + glow * 0.14
    return pixels


def windows(home: np.ndarray, host: np.ndarray, code: np.ndarray) -> dict[str, Image.Image]:
    home, host, code = home.copy(), host.copy(), code.copy()
    clean(home, (650, 1016, 2170, 1160))
    # Wings of the title lie over the header strip of the tall window.
    for x0, x1, a, b in ((694, 776, 674, 692), (1792, 1904, 1905, 1918)):
        host[306:368, x0:x1] = host[306:368, a:b].mean(1, keepdims=True)
    # The code window has no footer strip: its ground reaches down to the frame.
    ground = code[1000:1012, 640:650].mean((0, 1))
    for y in range(1012, 1177):
        left = 640 + max(0, y - 1128)
        code[y, left:2816 - left] = ground
    return {
        "window": window(home, WINDOW, (836, 850, 262, 434), 990, (268, 240, 268, 240)),
        "window_tall": window(host, (526, 232, 2068, 1279), (744, 758, 238, 467), 1075, (225, 245, 225, 225)),
        "window_open": window(code, WINDOW, (836, 850, 262, 464), 0, (268, 240, 268, 240)),
    }


def cards(slots: np.ndarray) -> dict[str, Image.Image]:
    pixels = slots.copy()
    clean(pixels, (1790, 425, 2378, 440))
    clean(pixels, (1790, 440, 2478, 530))
    clean(pixels, (1892, 530, 2478, 574))
    clean(pixels, (1786, 642, 2487, 812))
    return {
        "card_gold": glowing(pixels, (1762, 378, 2510, 596), (160, 0, 150, 0), 26, 70),
        "card_steel": patch(pixels, (1762, 624, 2510, 836), (110, 0, 110, 0), 26),
    }


def build() -> dict[str, Image.Image]:
    home, host, code, slots = (load(name) for name in NAMES)
    source = {"mp_home": home, "mp_host": host, "mp_code": code, "slots": slots}
    title = home.copy()
    clean(title, (988, 322, 1826, 404))
    status = host.copy()
    clean(status, (1076, 398, 1522, 462))
    back, connect, keys = home.copy(), code.copy(), code.copy()
    clean(back, (1716, 1060, 1770, 1112))
    clean(connect, (1046, 1050, 1112, 1122))
    clean(keys, (948, 702, 980, 752))
    clean(keys, (834, 702, 874, 752))
    screen = code.copy()
    clean(screen, (686, 502, 2130, 638))
    big: Box = (612, 792, 1984, 1039)
    out = {
        **windows(home, host, code),
        "window_title": trapezoid(title, (863, 288, 1948, 436), 70, True, (0, 0)),
        "window_status": trapezoid(status, (956, 392, 1642, 471), 45, False, (100, 100)),
        "window_box": lines(home, (664, 474, 2152, 658), 40),
        "window_nameplate": patch(home, (1171, 878, 1645, 949), (22, 0, 24, 0), 12),
        "window_display": patch(display(host, big), big, (0, 0, 0, 0), 22),
        "window_code": patch(screen, (665, 494, 2151, 647), (60, 0, 60, 0), 12),
        "button_host": glowing(home, (657, 1027, 1137, 1145), (90, 0, 92, 0), 24, 90),
        "button_join": glowing(home, (1168, 1027, 1647, 1145), (92, 0, 92, 0), 24, 90),
        "button_connect": glowing(connect, (657, 1027, 1137, 1145), (92, 0, 84, 0), 24, 90),
        "button_back": patch(back, (1684, 1029, 2158, 1143), (80, 0, 80, 0), 22),
        "button_cancel": glowing(host, (1040, 1106, 1556, 1211), (90, 0, 90, 0), 22, 90),
        "button_link": patch(home, (1109, 733, 1420, 840), (44, 0, 44, 0), 14),
        "button_link_on": glowing(home, (1450, 730, 1768, 844), (52, 0, 52, 0), 18, 80),
        "key": patch(keys, (918, 680, 1013, 776), (36, 0, 36, 0), 12),
        "key_focus": glowing(keys, (799, 674, 910, 783), (38, 0, 38, 0), 16, 80, 9),
        **cards(slots),
        **{f"icon_{name}": icon(source[origin], box) for name, (origin, box) in ICONS.items()},
    }
    out["icon_display_arc"] = stencil(out["icon_display_arc"], 60)
    for name in ("icon_wifi", "icon_globe", "icon_bluetooth", "icon_antenna"):
        out[name] = neutral(out[name])
    return {f"ui_neu_{name}.png": image for name, image in out.items()}


def neutral(image: Image.Image) -> Image.Image:
    """White pictogram that the theme colours (grey, or cyan on the chosen connection)."""
    out = Image.new("RGBA", image.size, (255, 255, 255, 0))
    out.putalpha(image.getchannel("A"))
    return out


def stencil(image: Image.Image, floor: int) -> Image.Image:
    """Drops the faint grid behind a pictogram."""
    image.putalpha(image.getchannel("A").point(lambda v: max(0, v - floor) * 255 // (255 - floor)))
    return image


def sources_sha256() -> str:
    digest = hashlib.sha256()
    for name in NAMES:
        digest.update((SOURCES / f"ui_neu_{name}_design.jpg").read_bytes())
    return digest.hexdigest()


def check() -> list[str]:
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    problems: list[str] = []
    if recorded.get("sources_sha256") != sources_sha256():
        problems.append("a source picture changed: run tools/gen_window_art.py")
    if not recorded.get("outputs"):
        problems.append("no outputs recorded: run tools/gen_window_art.py")
    for name, digest in recorded.get("outputs", {}).items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_window_art.py")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            problems.append(f"{name} differs from the generated file: run tools/gen_window_art.py")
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
            print(f"gen_window_art: wrote {name} {image.size[0]}x{image.size[1]}")
        manifest = {"sources_sha256": sources_sha256(), "outputs": hashes}
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_window_art: {problem}")
    if not problems:
        print("gen_window_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
