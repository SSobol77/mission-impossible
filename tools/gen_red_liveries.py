#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Red paint for the aircraft that bring their own picture instead of the palette (M8-35).

A campaign flown for the Red clans (src/core/home_side.gd) shows the player's aircraft in Red. Aircraft with a
Red counterpart take its model; the ones below exist only once, so their blue paint is turned red here:
every pixel with a blue hue keeps its light and shade and gets a red hue, everything else (white undersides,
wood, metal, tyres) stays. The eagle shield of the campaign map is repainted in the same way.

Needs Pillow and numpy. The pictures are committed; `--check` compares sizes and that no blue paint is left.

Usage: python3 tools/gen_red_liveries.py [--check]
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AIRCRAFT = ("biplane_t1", "falcon_t1", "goshawk_t1", "stork_t1", "condor_t1")
SHIELD = "assets/ui/screens/ui_neu_map_shield"
# Hue in degrees: blue paint, the soft edge of that range, and the red it becomes.
BLUE_FROM, BLUE_TO, EDGE = 190.0, 255.0, 9.0
# These four have grey-blue canopy glass (hue 203) beside clear blue paint (hue 221): the glass stays.
CLEAR_BLUE_FROM = 215.0
CLEAR_BLUE = ("falcon_t1", "goshawk_t1", "stork_t1", "condor_t1")
RED_HUE = 2.0
# Greys have a hue too: below this saturation a pixel is left as it is, above the second it is paint.
GREY, PAINT = 0.10, 0.25
MAX_BLUE_LEFT = 0.03


def jobs() -> dict[Path, Path]:
    out = {}
    for name in AIRCRAFT:
        folder = ROOT / "assets" / "aircraft" / "blue" / name
        out[folder / f"ac_blu_{name}_atlas.png"] = folder / f"ac_red_{name}_atlas.png"
    out[ROOT / f"{SHIELD}.png"] = ROOT / f"{SHIELD}_red.png"
    return out


def first_hue(path: Path) -> float:
    return CLEAR_BLUE_FROM if path.parent.name in CLEAR_BLUE else BLUE_FROM


def blue_share(rgb, blue_from: float):  # numpy uint8 (h, w, 3) -> weight 0..1 per pixel, saturation, value
    import numpy as np

    c = rgb.astype(np.float32) / 255.0
    high, low = c.max(axis=2), c.min(axis=2)
    span = np.maximum(high - low, 1e-6)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    hue = np.where(high == r, (g - b) / span % 6.0, np.where(high == g, (b - r) / span + 2.0, (r - g) / span + 4.0))
    hue *= 60.0
    saturation = np.where(high > 0.0, (high - low) / np.maximum(high, 1e-6), 0.0)
    in_range = np.minimum(hue - (blue_from - EDGE), (BLUE_TO + EDGE) - hue) / EDGE
    painted = (saturation - GREY) / (PAINT - GREY)
    return np.clip(in_range, 0.0, 1.0) * np.clip(painted, 0.0, 1.0), saturation, high


def repaint(source: Path):
    import numpy as np
    from PIL import Image

    image = Image.open(source)
    rgb = np.asarray(image.convert("RGB"))
    weight, saturation, value = blue_share(rgb, first_hue(source))
    # Hue near 0: red = value, blue = value * (1 - saturation), green a little above it.
    low = value * (1.0 - saturation)
    green = low + (value - low) * (RED_HUE / 60.0)
    red = np.stack([value, green, low], axis=2) * 255.0
    mixed = rgb + (red - rgb) * weight[..., None]
    out = Image.fromarray(np.clip(np.rint(mixed), 0, 255).astype(np.uint8), "RGB")
    if image.mode == "RGBA":
        out.putalpha(image.getchannel("A"))
    return out


def problems() -> list[str]:
    import numpy as np
    from PIL import Image

    out = []
    for source, target in jobs().items():
        name = target.relative_to(ROOT)
        if not target.is_file():
            out.append(f"{name}: missing, run tools/gen_red_liveries.py")
            continue
        with Image.open(target) as image, Image.open(source) as original:
            if image.size != original.size:
                out.append(f"{name}: {image.size}, its blue picture is {original.size}")
                continue
            share = blue_share(np.asarray(image.convert("RGB")), first_hue(source))[0]
            left = float(np.mean(share > 0.5))
        if left > MAX_BLUE_LEFT:
            out.append(f"{name}: {left:.1%} of it is still blue")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check:
        found = problems()
        for problem in found:
            print(f"red liveries: {problem}", file=sys.stderr)
        if not found:
            print("red liveries: OK")
        return 1 if found else 0
    for source, target in jobs().items():
        repaint(source).save(target)
        print(f"wrote {target.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
