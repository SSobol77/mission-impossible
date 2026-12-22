#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the app icon set (M8-03) from the owner's logo `icon.svg` (never modified here).

Outputs in assets/branding/ (committed; Godot export presets and store uploads use them):
  android/ui_neu_appicon_192.png                  legacy launcher icon (opaque, full logo)
  android/ui_neu_appicon_adaptive_fg_432.png   logo without its background square, scaled into the
                                        adaptive-icon safe zone (66 % of the canvas), transparent
  android/ui_neu_appicon_adaptive_bg_432.png   solid logo background colour #172127
  android/ui_neu_appicon_adaptive_mono_432.png   themed-icon layer: white, alpha = logo luminance x alpha
  ios/ui_neu_appicon_1024.png                     App Store / iOS icon, opaque RGB (Apple rejects alpha)
  store/ui_neu_appicon_play_512.png               Google Play listing icon, opaque RGB, 512 x 512
  linux/ui_neu_appicon_<n>.png                    hicolor sizes 64, 128, 256, 512 (tar.gz and Flatpak)

Rasterising uses rsvg-convert (librsvg), image work uses Pillow. PNG bytes depend on the librsvg
version, so `--check` does not compare pixels: it checks that every output exists with the right
size and mode and that icon.svg still has the SHA-256 recorded in tools/gen_app_icons_manifest.json
(a changed logo means the set must be regenerated).

Usage:
  gen_app_icons.py            regenerate every icon and the manifest
  gen_app_icons.py --check    verify outputs and the source hash (exit 1 on a problem)
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "icon.svg"
OUT = ROOT / "assets/branding"
MANIFEST = ROOT / "tools/gen_app_icons_manifest.json"
BACKGROUND = (0x17, 0x21, 0x27)
# Adaptive icons: 108 dp canvas, 72 dp visible, launchers may mask down to a 66 dp circle.
SAFE_ZONE = 0.66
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


def rasterise(svg: Path, size: int) -> Image.Image:
    data = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), str(svg)], check=True,
                          capture_output=True).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")


def without_background(svg_text: str) -> str:
    """The logo minus its first path: the full-canvas background square (fill #172127)."""
    match = re.search(r"<path\b[^>]*/>", svg_text)
    if match is None or 'fill="#172127"' not in match.group(0):
        raise SystemExit("gen_app_icons: icon.svg no longer starts with the #172127 background square")
    return svg_text[:match.start()] + svg_text[match.end():]


def opaque(image: Image.Image) -> Image.Image:
    base = Image.new("RGB", image.size, BACKGROUND)
    base.paste(image, mask=image.getchannel("A"))
    return base


def build(tmp: Path) -> dict[str, Image.Image]:
    full_1024 = rasterise(SOURCE, 1024)
    stripped = tmp / "foreground.svg"
    stripped.write_text(without_background(SOURCE.read_text(encoding="utf-8")), encoding="utf-8")
    inner = round(432 * SAFE_ZONE)
    logo = rasterise(stripped, inner)
    foreground = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    foreground.paste(logo, ((432 - inner) // 2, (432 - inner) // 2), logo)
    luminance = foreground.convert("L")
    alpha = Image.eval(luminance, lambda v: min(255, v * 2)).point(lambda v: v)
    alpha = Image.composite(alpha, Image.new("L", alpha.size, 0), foreground.getchannel("A"))
    monochrome = Image.new("RGBA", (432, 432), (255, 255, 255, 0))
    monochrome.putalpha(alpha)
    out: dict[str, Image.Image] = {
        "android/ui_neu_appicon_192.png": opaque(full_1024.resize((192, 192), Image.LANCZOS)),
        "android/ui_neu_appicon_adaptive_fg_432.png": foreground,
        "android/ui_neu_appicon_adaptive_bg_432.png": Image.new("RGB", (432, 432), BACKGROUND),
        "android/ui_neu_appicon_adaptive_mono_432.png": monochrome,
        "ios/ui_neu_appicon_1024.png": opaque(full_1024),
        "store/ui_neu_appicon_play_512.png": opaque(full_1024.resize((512, 512), Image.LANCZOS)),
    }
    for n in LINUX_SIZES:
        out[f"linux/ui_neu_appicon_{n}.png"] = rasterise(SOURCE, n)
    return out


def check() -> int:
    problems: list[str] = []
    if not MANIFEST.is_file():
        problems.append(f"{MANIFEST.relative_to(ROOT)} missing: run tools/gen_app_icons.py")
    elif json.loads(MANIFEST.read_text(encoding="utf-8")).get("source_sha256") != sha256(SOURCE):
        problems.append("icon.svg changed since the icons were generated: run tools/gen_app_icons.py")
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
    if shutil.which("rsvg-convert") is None:
        raise SystemExit("gen_app_icons: rsvg-convert not found (apt install librsvg2-bin)")
    with tempfile.TemporaryDirectory() as tmp:
        images = build(Path(tmp))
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
    MANIFEST.write_text(json.dumps({"source": "icon.svg", "source_sha256": sha256(SOURCE)}, indent=2) + "\n",
                        encoding="utf-8")
    return check()


if __name__ == "__main__":
    sys.exit(main())
