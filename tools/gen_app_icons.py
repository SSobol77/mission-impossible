#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the app icon set (M8-03, new logo M8-13) from the owner's logo.

Sources in source_assets/branding/: `ui_neu_logo.jpg` (the logo on its dark background, 2048 px, as
delivered) and `ui_neu_logo_cutout.png` (the same emblem, transparent around it).

Outputs in assets/branding/ (committed; Godot export presets and store uploads use them):
  android/ui_neu_appicon_192.png                  legacy launcher icon (opaque, logo with background)
  android/ui_neu_appicon_adaptive_fg_432.png   emblem alone, scaled into the adaptive-icon safe zone
                                        (66 % of the canvas), transparent
  android/ui_neu_appicon_adaptive_bg_432.png   solid menu colour #172127
  android/ui_neu_appicon_adaptive_mono_432.png   themed-icon layer: white, alpha = luminance x alpha
  ios/ui_neu_appicon_1024.png                     App Store / iOS icon, opaque RGB (Apple rejects alpha)
  store/ui_neu_appicon_play_512.png               Google Play listing icon, opaque RGB, 512 x 512
  linux/ui_neu_appicon_<n>.png                    hicolor sizes 64, 128, 256, 512 (Flatpak), emblem alone
and `icon.svg`, the project icon and scalable icon of the tar.gz package: a vector trace of the
opaque icon (vtracer 0.6, `pip install "vtracer<1"`).

`--check` compares no pixels: it checks that every output exists with the right size and mode and that
the sources and icon.svg still have the SHA-256 recorded in tools/gen_app_icons_manifest.json.

Usage:
  gen_app_icons.py            regenerate every icon, icon.svg and the manifest
  gen_app_icons.py --check    verify outputs and hashes (exit 1 on a problem)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "source_assets/branding/ui_neu_logo.jpg"
CUTOUT = ROOT / "source_assets/branding/ui_neu_logo_cutout.png"
ICON_SVG = ROOT / "icon.svg"
OUT = ROOT / "assets/branding"
MANIFEST = ROOT / "tools/gen_app_icons_manifest.json"
BACKGROUND = (0x17, 0x21, 0x27)
# Adaptive icons: 108 dp canvas, 72 dp visible, launchers may mask down to a 66 dp circle.
SAFE_ZONE = 0.66
# Square of the logo picture that the opaque icons show: the emblem with a small margin.
CROP = (108, 96, 1940, 1928)
LINUX_SIZES = (64, 128, 256, 512)

# Relative path -> (size, mode) of every output.
OUTPUTS: dict[str, tuple[int, str]] = {
    "android/ui_neu_appicon_192.png": (192, "RGB"),
    "android/ui_neu_appicon_adaptive_fg_432.png": (432, "RGBA"),
    "android/ui_neu_appicon_adaptive_bg_432.png": (432, "RGB"),
    "android/ui_neu_appicon_adaptive_mono_432.png": (432, "RGBA"),
    "ios/ui_neu_appicon_1024.png": (1024, "RGB"),
    "store/ui_neu_appicon_play_512.png": (512, "RGB"),
    **{f"linux/ui_neu_appicon_{n}.png": (n, "RGBA") for n in LINUX_SIZES},
}


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def emblem(size: int) -> Image.Image:
    """The emblem alone, centred in a transparent square of `size` pixels."""
    with Image.open(CUTOUT) as image:
        cut = image.convert("RGBA")
    # Sparks and smoke fade out: the solid part of the emblem decides the size.
    box = cut.getchannel("A").point(lambda v: 255 if v > 127 else 0).getbbox()
    cut = cut.crop(box)
    side = max(cut.size)
    square = Image.new("RGBA", (side, side), BACKGROUND + (0,))
    square.paste(cut, ((side - cut.width) // 2, (side - cut.height) // 2))
    return square.resize((size, size), Image.LANCZOS)


def build() -> dict[str, Image.Image]:
    with Image.open(SOURCE) as image:
        full = image.convert("RGB").crop(CROP)
    inner = int(432 * SAFE_ZONE)
    foreground = Image.new("RGBA", (432, 432), BACKGROUND + (0,))
    foreground.paste(emblem(inner), ((432 - inner) // 2, (432 - inner) // 2))
    alpha = foreground.convert("L").point(lambda v: min(255, v * 2))
    alpha = ImageChops.multiply(alpha, foreground.getchannel("A"))
    monochrome = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
    monochrome.putalpha(alpha)
    out: dict[str, Image.Image] = {
        "android/ui_neu_appicon_192.png": full.resize((192, 192), Image.LANCZOS),
        "android/ui_neu_appicon_adaptive_fg_432.png": foreground,
        "android/ui_neu_appicon_adaptive_bg_432.png": Image.new("RGB", (432, 432), BACKGROUND),
        "android/ui_neu_appicon_adaptive_mono_432.png": monochrome,
        "ios/ui_neu_appicon_1024.png": full.resize((1024, 1024), Image.LANCZOS),
        "store/ui_neu_appicon_play_512.png": full.resize((512, 512), Image.LANCZOS),
    }
    for n in LINUX_SIZES:
        out[f"linux/ui_neu_appicon_{n}.png"] = emblem(n)
    return out


def trace(picture: Path) -> None:
    import vtracer

    vtracer.convert_image_to_svg_py(str(picture), str(ICON_SVG), colormode="color", hierarchical="stacked",
                                    mode="spline", filter_speckle=3, color_precision=6, layer_difference=12,
                                    path_precision=1)


def hashes() -> dict[str, str]:
    return {path.relative_to(ROOT).as_posix(): sha256(path) for path in (SOURCE, CUTOUT, ICON_SVG)}


def check() -> int:
    problems: list[str] = []
    if not MANIFEST.is_file():
        problems.append(f"{MANIFEST.relative_to(ROOT)} missing: run tools/gen_app_icons.py")
    else:
        recorded = json.loads(MANIFEST.read_text(encoding="utf-8")).get("sha256", {})
        for name, digest in hashes().items():
            if recorded.get(name) != digest:
                problems.append(f"{name} changed since the icons were generated: run tools/gen_app_icons.py")
    for rel, (size, mode) in OUTPUTS.items():
        path = OUT / rel
        if not path.is_file():
            problems.append(f"{rel}: missing")
            continue
        with Image.open(path) as image:
            if image.size != (size, size) or image.mode != mode:
                problems.append(f"{rel}: {image.size} {image.mode}, expected {size}x{size} {mode}")
    for problem in problems:
        print(problem)
    print(f"gen_app_icons: {len(OUTPUTS)} icons, {len(problems)} problem(s)")
    return 1 if problems else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify instead of writing")
    args = parser.parse_args()
    if args.check:
        return check()
    images = build()
    for rel, image in images.items():
        path = OUT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path, "PNG")
        print(f"{rel}: {image.size[0]}x{image.size[1]} {image.mode}")
    listing = ROOT / "assets/generated_assets.txt"
    lines = listing.read_text(encoding="utf-8").splitlines()
    for rel in OUTPUTS:
        entry = f"assets/branding/{rel} | python3 tools/gen_app_icons.py"
        if entry not in lines:
            lines.append(entry)
    listing.write_text("\n".join(lines) + "\n", encoding="utf-8")
    trace(OUT / "ios/ui_neu_appicon_1024.png")
    MANIFEST.write_text(json.dumps({"sha256": hashes()}, indent=2) + "\n", encoding="utf-8")
    return check()


if __name__ == "__main__":
    sys.exit(main())
