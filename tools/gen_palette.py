#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the shared palette texture from the hex table in docs/assets/11-art-bible.md §2.

Layout: 16×16 grid of 16 px swatches (256×256 PNG). Base colours are taken from the doc table
in order (rows with "A / B" contribute both). Base colour i sits in column i % 16 of the
two-row band of variant k: row = 2*k + i // 16.

Variants (k): 0 base, 1 shade 85 %, 2 shade 70 %, 3 shade 55 %, 4 tint 115 %, 5 tint 130 %,
6 charred (60 % towards #2B2520), 7 charred dark (80 % towards #2B2520).

`pal_neu_mirrored.png` is the same grid with the paints of the two clans exchanged (`MIRRORED`): a
campaign flown for the Red clans draws every model with it (M8-35, src/core/home_side.gd).

Usage:
  gen_palette.py            write assets/palette/pal_neu_main.png and pal_neu_mirrored.png
  gen_palette.py --check    exit 1 if a committed PNG differs from the doc (CI)
"""

from __future__ import annotations

import argparse
import re
import struct
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOC = ROOT / "docs" / "assets" / "11-art-bible.md"
OUT = ROOT / "assets" / "palette" / "pal_neu_main.png"
OUT_MIRRORED = OUT.with_name("pal_neu_mirrored.png")
# Paints that change places: primary, accent, dark, and the cobalt and crimson of the flight paint.
MIRRORED = (("2D6CDF", "C8312B"), ("5FD3F3", "FF8A3D"), ("1B2A4A", "4A1B1B"), ("214D95", "A73530"))
GRID = 16
SWATCH = 16
CHAR = (0x2B, 0x25, 0x20)
FILLER = (0x80, 0x80, 0x80)
RE_HEX = re.compile(r"`#([0-9A-Fa-f]{6})`")


def doc_colours(doc: Path = DOC) -> list[tuple[int, int, int]]:
    text = doc.read_text(encoding="utf-8")
    section = re.search(r"^## 2\. Palette.*?(?=^## 3\.)", text, re.M | re.S)
    if not section:
        raise ValueError(f"{doc}: section '## 2. Palette' not found")
    colours = []
    for line in section.group(0).splitlines():
        if not line.startswith("|") or "---" in line:
            continue
        cells = line.split("|")
        if len(cells) < 3:
            continue
        for match in RE_HEX.finditer(cells[2]):
            h = match.group(1)
            colours.append((int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)))
    if not colours or len(colours) > 2 * GRID:
        raise ValueError(f"expected 1..{2 * GRID} palette colours, found {len(colours)}")
    return colours


def mirrored(colours: list[tuple[int, int, int]]) -> list[tuple[int, int, int]]:
    swap: dict[tuple[int, int, int], tuple[int, int, int]] = {}
    for blue, red in MIRRORED:
        a, b = (tuple(bytes.fromhex(h)) for h in (blue, red))
        if a not in colours or b not in colours:
            raise ValueError(f"mirrored paints #{blue} / #{red} are not in the palette table")
        swap[a], swap[b] = b, a  # type: ignore[index, assignment]
    return [swap.get(c, c) for c in colours]


def variant(rgb: tuple[int, int, int], k: int) -> tuple[int, int, int]:
    def scale(f: float) -> tuple[int, int, int]:
        return tuple(max(0, min(255, round(c * f))) for c in rgb)  # type: ignore[return-value]

    def mix(t: float) -> tuple[int, int, int]:
        return tuple(round(c + (d - c) * t) for c, d in zip(rgb, CHAR))  # type: ignore[return-value]

    table = {0: lambda: rgb, 1: lambda: scale(0.85), 2: lambda: scale(0.70), 3: lambda: scale(0.55),
             4: lambda: scale(1.15), 5: lambda: scale(1.30), 6: lambda: mix(0.60), 7: lambda: mix(0.80)}
    return table[k]()


def render(colours: list[tuple[int, int, int]]) -> bytes:
    grid = [[FILLER for _ in range(GRID)] for _ in range(GRID)]
    for k in range(8):
        for i in range(2 * GRID):
            base = colours[i] if i < len(colours) else FILLER
            grid[2 * k + i // GRID][i % GRID] = variant(base, k)
    raw = bytearray()
    for row in range(GRID * SWATCH):
        raw.append(0)
        for col in range(GRID * SWATCH):
            raw.extend(grid[row // SWATCH][col // SWATCH])

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    size = GRID * SWATCH
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)  # 8-bit RGB
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    colours = doc_colours()
    files = {OUT: render(colours), OUT_MIRRORED: render(mirrored(colours))}
    if args.check:
        stale = [out for out, data in files.items() if not out.is_file() or out.read_bytes() != data]
        for out in stale:
            print(f"palette out of date: run tools/gen_palette.py ({out.relative_to(ROOT)})", file=sys.stderr)
        if not stale:
            print("palette: OK")
        return 1 if stale else 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    for out, data in files.items():
        out.write_bytes(data)
        print(f"wrote {out.relative_to(ROOT)} ({len(colours)} base colours × 8 variants)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
