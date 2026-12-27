#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Main menu art of "Skies of Clans" (M8-13), cut from the owner's design picture.

Source: source_assets/ui/screens/ui_neu_menu_design.jpg (2738 x 1408, the whole menu in one picture)
and ui_neu_menu_logo_mask.png (alpha of the emblem, 1020 x 1020 at LOGO_ORIGIN). Outputs in
assets/ui/screens/:
  ui_neu_menu_fire_noise.png  seamless noise for the flames of src/ui/menu_fire.gdshader (M8-46)
  ui_neu_menu_skin.png        the background without emblem, buttons and texts. The holes are filled with
                              the riveted sheet of tools/gen_menu_background.py, which the design was
                              painted over, so rivets and seams continue where they were
  ui_neu_menu_logo.png        the emblem, transparent around it
  ui_neu_menu_button_*.png    button frames without texts (src/ui/theme/frame_style_box.gd)
  ui_neu_menu_ornament.png    gold chevron line under the heading

Usage:
  gen_menu_art.py            write every picture and the manifest (needs opencv-python-headless)
  gen_menu_art.py --check    outputs exist with the right size and belong to the current sources (CI)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "source_assets" / "ui" / "screens"
DESIGN = SOURCES / "ui_neu_menu_design.jpg"
LOGO_MASK = SOURCES / "ui_neu_menu_logo_mask.png"
OUT = ROOT / "assets" / "ui" / "screens"
MANIFEST = ROOT / "tools" / "gen_menu_art_manifest.json"
SIZE = (2738, 1408)
LOGO_ORIGIN = (237, 199)
LOGO_SIZE = 1020
# Homography design -> sheet (scaled to the design width, cropped to its height), found once with
# cv2.findTransformECC on the parts of the design that show bare metal (correlation 0.88).
SHEET_FIT = (
    (9.98254597e-01, -3.95865791e-04, 2.48039395e-01),
    (-4.93862099e-05, 9.98855710e-01, -1.70790458e00),
    (1.40965454e-07, -1.05399764e-07, 1.0),
)
# Smoke and sparks of the emblem that lie outside its mask.
SMOKE = (
    ((285, 350), (420, 385), (520, 440), (560, 520), (430, 520), (290, 430)),
    ((880, 260), (1010, 255), (1200, 375), (1190, 440), (1080, 440), (880, 330)),
)
NOISE_SIZE = 256
ORNAMENT_SIZE = (742, 48)
ORNAMENT_COLOUR = (0xB4, 0xA6, 0x7C)
SHADOW = 10  # transparent rim around every frame for its shadow or glow


@dataclass(frozen=True)
class Frame:
    """Button frame in the design: outer box, columns and rows of its text (and icon), chamfer, the
    span between the corner brackets where the edge is `inset` pixels further in."""

    box: tuple[int, int, int, int]
    text: tuple[int, int, int, int]
    chamfer: int
    span: tuple[int, int]
    inset: int = 4
    glow: bool = False
    icon: tuple[int, int, int, int] | None = None


FRAMES: dict[str, Frame] = {
    "gold": Frame((1752, 352, 2498, 467), (2038, 388, 2212, 432), 16, (112, 634), glow=True),
    "wide": Frame((1753, 486, 2497, 597), (2040, 520, 2210, 566), 15, (108, 636)),
    "left": Frame((1753, 750, 2112, 859), (1786, 783, 2078, 830), 15, (95, 304)),
    "right": Frame((2138, 750, 2497, 859), (2226, 783, 2406, 834), 15, (55, 264)),
    "small": Frame((2004, 880, 2246, 988), (2032, 914, 2216, 954), 14, (50, 192)),
    "foot": Frame((2140, 1010, 2495, 1111), (2220, 1040, 2412, 1084), 12, (0, 0)),
    "globe": Frame((1755, 1010, 2109, 1111), (1948, 1042, 1998, 1080), 12, (0, 0), icon=(1786, 1028, 1858, 1096)),
}
# Further boxes that only have to vanish from the background.
OTHER_BOXES = (
    (1970, 238, 2276, 288), (1820, 296, 2430, 340), (1753, 618, 2497, 729), (1753, 880, 1978, 988),
    (2272, 880, 2497, 988), (2008, 1134, 2242, 1168),
)

OUTPUTS: dict[str, tuple[tuple[int, int], str]] = {
    "ui_neu_menu_skin.png": (SIZE, "RGB"),
    "ui_neu_menu_fire_noise.png": ((NOISE_SIZE, NOISE_SIZE), "L"),
    "ui_neu_menu_logo.png": ((LOGO_SIZE, LOGO_SIZE), "RGBA"),
    "ui_neu_menu_ornament.png": (ORNAMENT_SIZE, "RGBA"),
    **{
        f"ui_neu_menu_button_{name}.png":
            ((f.box[2] - f.box[0] + 2 * SHADOW, f.box[3] - f.box[1] + 2 * SHADOW), "RGBA")
        for name, f in FRAMES.items()
    },
}


def sources_sha256() -> str:
    digest = hashlib.sha256()
    for path in (DESIGN, LOGO_MASK):
        digest.update(path.read_bytes())
    return digest.hexdigest()


def background(design: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """The design with emblem and menu replaced by bare metal."""
    import cv2

    import gen_menu_background

    width, height = SIZE
    holes = np.zeros((height, width), np.uint8)
    x, y = LOGO_ORIGIN
    holes[y:y + LOGO_SIZE, x:x + LOGO_SIZE] = np.where(mask > 20, 255, 0)
    holes = cv2.dilate(holes, np.ones((23, 23), np.uint8))
    for polygon in SMOKE:
        cv2.fillPoly(holes, [np.array(polygon, np.int32)], 255)
    for frame in FRAMES.values():
        rim = 22 if frame.glow else 9
        cv2.rectangle(holes, (frame.box[0] - rim, frame.box[1] - rim), (frame.box[2] + rim, frame.box[3] + rim), 255, -1)
    for box in OTHER_BOXES:
        cv2.rectangle(holes, (box[0] - 9, box[1] - 9), (box[2] + 9, box[3] + 9), 255, -1)

    sheet = np.asarray(gen_menu_background.render()).astype(np.float32)
    sheet = cv2.resize(sheet, (width, round(sheet.shape[0] * width / sheet.shape[1])), interpolation=cv2.INTER_CUBIC)
    top = (sheet.shape[0] - height) // 2
    sheet = cv2.warpPerspective(sheet[top:top + height], np.array(SHEET_FIT), (width, height),
                                flags=cv2.INTER_LANCZOS4 | cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REFLECT)
    # Relief of the sheet, nearly colourless as in the design; the colour comes from around the hole.
    detail = sheet - cv2.GaussianBlur(sheet, (0, 0), 40)
    detail = 1.1 * (0.8 * detail.mean(2, keepdims=True) + 0.2 * detail)
    known = (holes == 0).astype(np.float32)
    quarter = {"fx": 0.25, "fy": 0.25, "interpolation": cv2.INTER_AREA}
    colour, weight = cv2.resize(design * known[..., None], None, **quarter), cv2.resize(known, None, **quarter)
    total, share = np.zeros_like(colour), np.full_like(weight, 1e-9)
    for sigma, factor in ((10, 1.0), (30, 1e-2), (80, 1e-4)):
        total += factor * cv2.GaussianBlur(colour, (0, 0), sigma)
        share += factor * cv2.GaussianBlur(weight, (0, 0), sigma)
    fill = cv2.resize(total / share[..., None], (width, height), interpolation=cv2.INTER_CUBIC) + detail
    blend = cv2.GaussianBlur(cv2.dilate(holes, np.ones((5, 5), np.uint8)), (0, 0), 4).astype(np.float32) / 255
    blend = np.maximum(blend, holes / 255.0)[..., None]
    return np.clip(np.rint(fill * blend + design * (1 - blend)), 0, 255).astype(np.uint8)


def without_sparks(skin: np.ndarray) -> np.ndarray:
    """The background without its painted sparks: burning ones move over it (menu_fire.gdshader, M8-46)."""
    import cv2

    pixels = skin.astype(np.float32)
    warmth = pixels[..., 0] - pixels[..., 2]
    sparks = (warmth - cv2.GaussianBlur(warmth, (0, 0), 14) > 26).astype(np.uint8) * 255
    sparks = cv2.dilate(sparks, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15)))
    return cv2.inpaint(skin, sparks, 7, cv2.INPAINT_TELEA)


def fire_noise() -> Image.Image:
    """Seamless cloud noise for the flames of menu_fire.gdshader."""
    random = np.random.default_rng(46)
    spectrum = np.fft.fft2(random.standard_normal((NOISE_SIZE, NOISE_SIZE)))
    f = np.hypot(*np.meshgrid(*[np.fft.fftfreq(NOISE_SIZE) * NOISE_SIZE] * 2))
    f[0, 0] = 1.0
    spectrum *= f ** -1.7 * (f >= 2.5) * np.exp(-((f / 60.0) ** 2))
    field = np.fft.ifft2(spectrum).real
    rank = np.clip(0.5 + field / field.std() * 0.2, 0, 1)
    return Image.fromarray(np.rint(rank * 255).astype(np.uint8))


def outline(frame: Frame, scale: int) -> list[tuple[int, int]]:
    """Outer edge of a frame, relative to its picture."""
    w, h, c, i = frame.box[2] - frame.box[0], frame.box[3] - frame.box[1], frame.chamfer, frame.inset
    a, b = frame.span
    upper = [(c, 0), (w - c, 0)] if b == 0 else [(c, 0), (a - i, 0), (a, i), (b, i), (b + i, 0), (w - c, 0)]
    lower = [(x, h - y) for x, y in reversed(upper)]
    points = [*upper, (w, c), (w, h - c), *lower, (0, h - c), (0, c)]
    return [((x + SHADOW) * scale, (y + SHADOW) * scale) for x, y in points]


def clean(pixels: np.ndarray, box: tuple[int, int, int, int]) -> None:
    """Replace a text or icon by the button fill: straight blend between the columns beside it."""
    x0, y0, x1, y1 = box
    before = pixels[y0:y1, x0 - 6:x0].mean(1, keepdims=True)
    after = pixels[y0:y1, x1:x1 + 6].mean(1, keepdims=True)
    t = np.linspace(0, 1, x1 - x0)[None, :, None]
    pixels[y0:y1, x0:x1] = before * (1 - t) + after * t


def button(design: np.ndarray, frame: Frame) -> Image.Image:
    pixels = design.copy()
    clean(pixels, frame.text)
    if frame.icon is not None:
        clean(pixels, frame.icon)
    x0, y0, x1, y1 = frame.box
    size = (x1 - x0 + 2 * SHADOW, y1 - y0 + 2 * SHADOW)
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(big).polygon(outline(frame, 4), fill=255)
    alpha = big.resize(size, Image.LANCZOS)
    picture = Image.fromarray(np.clip(pixels[y0 - SHADOW:y1 + SHADOW, x0 - SHADOW:x1 + SHADOW], 0, 255).astype(np.uint8))
    picture.putalpha(alpha)
    rim = Image.new("RGBA", size, (0xE0, 0x90, 0x30, 0) if frame.glow else (0, 0, 0, 0))
    rim.putalpha(alpha.filter(ImageFilter.GaussianBlur(4.5 if frame.glow else 4)).point(lambda v: round(v * 0.6)))
    rim.alpha_composite(picture)
    return rim


def ornament() -> Image.Image:
    """The chevron with its two rails, drawn from the outlines in the design (4x, then reduced)."""
    k = 4
    width, height = ORNAMENT_SIZE
    mask = Image.new("L", (width * k, height * k), 0)
    draw = ImageDraw.Draw(mask)
    middle = width / 2

    def shape(points: tuple[tuple[float, float], ...], fill: int = 255) -> None:
        for side in (-1, 1):
            draw.polygon([((middle + side * x) * k, y * k) for x, y in points], fill=fill)

    shape(((0, 19.5), (15, 4.5), (38, 4.5), (28, 12), (16.5, 12), (0, 28.5)))
    shape(((0, 32), (17, 15), (29, 15), (20, 24), (0, 40)))
    shape(((371, 5.5), (47, 5.5), (36, 19.5), (117, 19.5), (125, 12.5), (124, 12.5), (116.5, 17), (47, 17), (53, 10),
           (371, 10)))
    mask = mask.resize(ORNAMENT_SIZE, Image.LANCZOS)
    x = np.abs(np.arange(width) - middle)
    fade = np.clip((middle - x) / 230, 0, 1) ** 1.2
    alpha = np.asarray(mask).astype(np.float32) * fade
    picture = Image.new("RGBA", ORNAMENT_SIZE, ORNAMENT_COLOUR + (0,))
    picture.putalpha(Image.fromarray(np.rint(alpha).astype(np.uint8)))
    return picture


def build() -> dict[str, Image.Image]:
    with Image.open(DESIGN) as image:
        design = np.asarray(image.convert("RGB")).astype(np.float32)
    with Image.open(LOGO_MASK) as image:
        mask = np.asarray(image.convert("L"))
    x, y = LOGO_ORIGIN
    logo = Image.fromarray(design[y:y + LOGO_SIZE, x:x + LOGO_SIZE].astype(np.uint8))
    logo.putalpha(Image.fromarray(np.where(mask < 6, 0, mask).astype(np.uint8)))
    out = {
        "ui_neu_menu_skin.png": Image.fromarray(without_sparks(background(design, mask))),
        "ui_neu_menu_fire_noise.png": fire_noise(),
        "ui_neu_menu_logo.png": logo,
        "ui_neu_menu_ornament.png": ornament(),
    }
    for name, frame in FRAMES.items():
        out[f"ui_neu_menu_button_{name}.png"] = button(design, frame)
    return out


def check() -> list[str]:
    problems: list[str] = []
    recorded = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    if recorded.get("sources_sha256") != sources_sha256():
        problems.append("the design picture or the emblem mask changed: run tools/gen_menu_art.py")
    for name, (size, mode) in OUTPUTS.items():
        path = OUT / name
        if not path.is_file():
            problems.append(f"{name} is missing: run tools/gen_menu_art.py")
            continue
        if recorded.get("outputs", {}).get(name) != hashlib.sha256(path.read_bytes()).hexdigest():
            problems.append(f"{name} differs from the generated file: run tools/gen_menu_art.py")
        with Image.open(path) as image:
            if image.size != size or image.mode != mode:
                problems.append(f"{name}: {image.size} {image.mode}, expected {size} {mode}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify instead of writing")
    args = parser.parse_args()
    if not args.check:
        hashes: dict[str, str] = {}
        for name, picture in build().items():
            picture.save(OUT / name)
            hashes[name] = hashlib.sha256((OUT / name).read_bytes()).hexdigest()
            print(f"gen_menu_art: wrote {name} {picture.size[0]}x{picture.size[1]}")
        manifest = {"sources_sha256": sources_sha256(), "outputs": hashes}
        MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    problems = check()
    for problem in problems:
        print(f"gen_menu_art: {problem}")
    if not problems:
        print("gen_menu_art: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
