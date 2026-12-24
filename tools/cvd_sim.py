#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Colour-vision-deficiency simulator for the colour-blind mode (M7-09).

Simulation: Machado, Oliveira & Fernandes (2009), severity 1.0 (protanopia, deuteranopia,
tritanopia), applied to linear-light sRGB. Distances: CIE76 ΔE in CIELAB (D65).

Modes
- ``--check`` (CI, numpy only): reads the colour-blind palette from ``src/core/accessibility.gd``
  and the normal HUD contact colours from ``src/ui/hud/hud_contacts.gd``; under every simulated
  deficiency the enemy, ally and objective colours of the colour-blind palette must stay at least
  ``MIN_DELTA_E`` apart. Prints the table (normal palette for comparison; it is not required to pass).
- ``--image IN.png --out SHEET.png`` (needs Pillow): writes a 2 × 2 sheet: original, protanopia,
  deuteranopia, tritanopia, the "simulator screenshot" evidence of the issue.

Usage: python3 tools/cvd_sim.py --check | --image hud.png --out sheet.png
"""

from __future__ import annotations

import argparse
import itertools
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
ACCESSIBILITY = ROOT / "src" / "core" / "accessibility.gd"
HUD_CONTACTS = ROOT / "src" / "ui" / "hud" / "hud_contacts.gd"
MIN_DELTA_E = 20.0
# Roles compared (index into the palettes): enemy/red, ally/blue, objective.
ROLE_NAMES = ("red/enemy", "blue/ally", "objective")

MACHADO: dict[str, np.ndarray] = {
    "protanopia": np.array(
        [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
    ),
    "deuteranopia": np.array(
        [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
    ),
    "tritanopia": np.array(
        [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
    ),
}
RE_COLOR = re.compile(r"Color\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)")


def to_linear(srgb: np.ndarray) -> np.ndarray:
    return np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)


def to_srgb(linear: np.ndarray) -> np.ndarray:
    linear = np.clip(linear, 0.0, 1.0)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def simulate(srgb: np.ndarray, kind: str) -> np.ndarray:
    """sRGB in [0, 1], shape (..., 3) -> simulated sRGB."""
    if kind == "normal":
        return srgb
    return to_srgb(to_linear(srgb) @ MACHADO[kind].T)


def to_lab(srgb: np.ndarray) -> np.ndarray:
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = to_linear(srgb) @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > (6 / 29) ** 3, np.cbrt(xyz), xyz / (3 * (6 / 29) ** 2) + 4 / 29)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], axis=-1)


def delta_e(a: np.ndarray, b: np.ndarray) -> float:
    return float(np.linalg.norm(to_lab(a) - to_lab(b)))


def colours_in(path: Path, constant: str, count: int) -> list[np.ndarray]:
    """First `count` Color(r, g, b) literals of `const <constant>` in a GDScript file."""
    text = path.read_text(encoding="utf-8")
    start = text.index(f"const {constant}")
    found = RE_COLOR.findall(text[start:])[:count]
    return [np.array([float(v) for v in c]) for c in found]


def palettes() -> dict[str, list[np.ndarray]]:
    blind = colours_in(ACCESSIBILITY, "COLORBLIND", 3)  # BLUE, RED, OBJECTIVE
    normal = colours_in(HUD_CONTACTS, "COLORS", 3)  # ENEMY, ALLY, OBJECTIVE
    return {"normal": normal, "colorblind": [blind[1], blind[0], blind[2]]}


def min_distances(palette: list[np.ndarray]) -> dict[str, tuple[float, str]]:
    """Smallest pairwise ΔE per vision type, with the closest pair."""
    out: dict[str, tuple[float, str]] = {}
    for kind in ("normal", *MACHADO):
        sims = [simulate(c, kind) for c in palette]
        best = (float("inf"), "")
        for i, j in itertools.combinations(range(len(sims)), 2):
            d = delta_e(sims[i], sims[j])
            if d < best[0]:
                best = (d, f"{ROLE_NAMES[i]} vs {ROLE_NAMES[j]}")
        out[kind] = best
    return out


def check() -> list[str]:
    problems: list[str] = []
    for name, palette in palettes().items():
        for kind, (d, pair) in min_distances(palette).items():
            print(f"cvd_sim: {name:10s} {kind:12s} min ΔE {d:5.1f} ({pair})")
            if name == "colorblind" and d < MIN_DELTA_E:
                problems.append(f"colour-blind palette: {pair} only ΔE {d:.1f} under {kind} (need {MIN_DELTA_E})")
    return problems


def sheet(image: Path, out: Path) -> None:
    from PIL import Image, ImageDraw

    src = Image.open(image).convert("RGB")
    rgb = np.asarray(src, dtype=np.float64) / 255.0
    tiles = [("original", rgb)] + [(kind, simulate(rgb, kind)) for kind in MACHADO]
    w, h = src.size
    canvas = Image.new("RGB", (w * 2, h * 2))
    for index, (label, data) in enumerate(tiles):
        tile = Image.fromarray(np.clip(data * 255.0 + 0.5, 0, 255).astype(np.uint8))
        ImageDraw.Draw(tile).text((16, 16), label, fill=(255, 255, 255))
        canvas.paste(tile, ((index % 2) * w, (index // 2) * h))
    canvas.save(out)
    print(f"cvd_sim: wrote {out}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Colour-vision-deficiency simulator (M7-09)")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--image", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args(argv)
    if args.image is not None:
        sheet(args.image, args.out or args.image.with_name(args.image.stem + "_cvd.png"))
        return 0
    problems = check()
    for problem in problems:
        print(f"cvd_sim: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
