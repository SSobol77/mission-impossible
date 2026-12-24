#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Write a solid-colour RGBA PNG (stdlib only). Used for placeholder UI/textures.

Usage: make_placeholder_png.py OUT.png WIDTH HEIGHT RRGGBB[AA]
"""

from __future__ import annotations

import struct
import sys
import zlib
from pathlib import Path


def png_bytes(width: int, height: int, rgba: tuple[int, int, int, int]) -> bytes:
    if width <= 0 or height <= 0:
        raise ValueError("width and height must be positive")
    row = b"\x00" + bytes(rgba) * width  # filter type 0 per scanline
    raw = row * height

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)  # 8-bit RGBA
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def parse_hex(value: str) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    if len(value) not in (6, 8):
        raise ValueError("colour must be RRGGBB or RRGGBBAA")
    comps = [int(value[i:i + 2], 16) for i in range(0, len(value), 2)]
    if len(comps) == 3:
        comps.append(255)
    return comps[0], comps[1], comps[2], comps[3]


def main() -> int:
    if len(sys.argv) != 5:
        print(__doc__, file=sys.stderr)
        return 2
    out = Path(sys.argv[1])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(png_bytes(int(sys.argv[2]), int(sys.argv[3]), parse_hex(sys.argv[4])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
