#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Build the Simplified Chinese UI fallback font (M7-08) from Noto Sans SC.

Inter (body), Rajdhani (headings) and JetBrains Mono (symbols) have no CJK glyphs. The full Noto Sans
SC variable font is ~17 MB, too large for a mobile build, so this tool writes a static Regular (wght
400) subset with:

- every character of every language file `i18n/*.json` that Inter does not cover,
- the 3,755 level-1 hanzi of GB 2312 (the most frequent characters; new strings rarely need a rebuild),
- CJK symbols and punctuation (U+3000-303F) and the full-width forms (U+FF01-FF5E).

Source: the upstream file is pinned by URL and SHA-256 (google/fonts, OFL-1.1, Reserved Font Name
"Source" which this subset does not use). It is downloaded into `build/fonts/` on demand, or given
with `--source`.

`--check` needs no network: it verifies that the committed subset is a static font that covers every
character of every language file missing from Inter, and that the licence text is present. CI runs it,
so a new Chinese string with a rare character fails until the subset is rebuilt.

Usage: python3 tools/gen_cjk_font.py [--check] [--source NotoSansSC[wght].ttf]
Needs fonttools (requirements-dev.txt).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import urllib.request
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
I18N_DIR = ROOT / "i18n"
FONT_DIR = ROOT / "assets" / "ui" / "fonts"
OUTPUT = FONT_DIR / "ui_neu_font_notosanssc_subset.ttf"
LICENCE = FONT_DIR / "ui_neu_font_notosanssc_ofl.txt"
INTER = FONT_DIR / "ui_neu_font_inter_var.ttf"
CACHE = ROOT / "build" / "fonts" / "NotoSansSC[wght].ttf"
SOURCE_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf"
SOURCE_SHA256 = "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da"
LICENCE_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/OFL.txt"
WEIGHT = 400
FAMILY = "Noto Sans SC"


def language_files() -> list[Path]:
    return sorted(I18N_DIR.glob("*.json"))


def translated_chars() -> set[str]:
    """Every character of every text of every language file."""
    chars: set[str] = set()
    for path in language_files():
        data = json.loads(path.read_text(encoding="utf-8"))
        for text in data.get("strings", {}).values():
            if isinstance(text, str):
                chars.update(text)
    return chars


def cmap_of(path: Path) -> set[int]:
    font = TTFont(path, lazy=True)
    try:
        return set(font.getBestCmap().keys())
    finally:
        font.close()


def needed_codepoints() -> set[int]:
    """Characters of the language files that Inter cannot draw (whitespace and controls excluded)."""
    inter = cmap_of(INTER)
    return {ord(c) for c in translated_chars() if ord(c) > 32 and ord(c) not in inter}


def gb2312_level1() -> set[int]:
    """The 3,755 level-1 hanzi of GB 2312 (rows 16-55, by pinyin)."""
    out: set[int] = set()
    for row in range(0xB0, 0xD8):
        for cell in range(0xA1, 0xFF):
            if row == 0xD7 and cell > 0xF9:
                break
            out.add(ord(bytes([row, cell]).decode("gb2312")))
    return out


def subset_codepoints() -> set[int]:
    extra = set(range(0x3000, 0x3040)) | set(range(0xFF01, 0xFF5F))
    return needed_codepoints() | gb2312_level1() | extra


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def fetch(url: str, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(url, timeout=120) as response, target.open("wb") as out:
        while block := response.read(1 << 20):
            out.write(block)


def source_font(given: Path | None) -> Path:
    path = given or CACHE
    if given is None and not path.is_file():
        print(f"downloading {SOURCE_URL}")
        fetch(SOURCE_URL, path)
    actual = sha256(path)
    if actual != SOURCE_SHA256:
        raise SystemExit(f"{path}: SHA-256 {actual} does not match the pinned {SOURCE_SHA256}")
    return path


def set_names(font: TTFont) -> None:
    """Static Regular names (the variable font's default instance is called Thin)."""
    names = font["name"]
    for record in list(names.names):
        if record.nameID in (16, 17, 25) or record.nameID >= 256:
            names.removeNames(nameID=record.nameID)
    names.setName(FAMILY, 1, 3, 1, 0x409)
    names.setName("Regular", 2, 3, 1, 0x409)
    names.setName(f"{FAMILY} Regular (Sky Clans UI subset)", 3, 3, 1, 0x409)
    names.setName(f"{FAMILY} Regular", 4, 3, 1, 0x409)
    names.setName("NotoSansSC-Regular", 6, 3, 1, 0x409)
    font["OS/2"].usWeightClass = WEIGHT


def build(source: Path) -> None:
    font = TTFont(source)
    static = instancer.instantiateVariableFont(font, {"wght": WEIGHT})
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.hinting = False
    subsetter = subset.Subsetter(options=options)
    subsetter.populate(unicodes=sorted(subset_codepoints()))
    subsetter.subset(static)
    set_names(static)
    FONT_DIR.mkdir(parents=True, exist_ok=True)
    static.save(OUTPUT)
    if not LICENCE.is_file():
        fetch(LICENCE_URL, LICENCE)
    print(f"wrote {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size // 1024} KiB, {len(static.getBestCmap())} chars)")


def check() -> list[str]:
    problems: list[str] = []
    if not OUTPUT.is_file():
        return [f"{OUTPUT.relative_to(ROOT)} missing: run python3 tools/gen_cjk_font.py"]
    if not LICENCE.is_file():
        problems.append(f"{LICENCE.relative_to(ROOT)} missing (OFL text must ship with the font)")
    font = TTFont(OUTPUT, lazy=True)
    if "fvar" in font:
        problems.append(f"{OUTPUT.name}: must be a static instance, found a variable font")
    covered = set(font.getBestCmap().keys())
    font.close()
    missing = sorted(needed_codepoints() - covered)
    if missing:
        sample = "".join(chr(c) for c in missing[:40])
        problems.append(
            f"{OUTPUT.name}: {len(missing)} character(s) of i18n/*.json not covered ({sample}); "
            "rebuild with python3 tools/gen_cjk_font.py"
        )
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify the committed subset (no network)")
    parser.add_argument("--source", type=Path, help="local copy of NotoSansSC[wght].ttf (pinned SHA-256)")
    args = parser.parse_args(argv)
    if args.check:
        problems = check()
        for problem in problems:
            print(f"gen_cjk_font: {problem}", file=sys.stderr)
        if not problems:
            print(f"gen_cjk_font: {OUTPUT.name} covers every character of {len(language_files())} language file(s)")
        return 1 if problems else 0
    build(source_font(args.source))
    return 0


if __name__ == "__main__":
    sys.exit(main())
