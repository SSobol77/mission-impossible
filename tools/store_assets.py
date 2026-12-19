#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Store listing assets (M8-05): listing text limits, screenshot sets and the Play feature graphic.

  store_assets.py --check-listing
      Every field of docs/store/listing-<lang>.md within its store limit (both languages present).
  store_assets.py assemble RAW_DIR OUT_DIR
      Takes the raw captures of tools/capture_store_screenshots.sh (RAW_DIR/<profile>/<locale>/*.png),
      converts them to opaque RGB PNG in store order (OUT_DIR/<profile>/<locale>/NN_<shot>.png) and
      writes the Play feature graphic (OUT_DIR/play_feature_graphic_<locale>.png, 1024 x 500) from the
      key-art still plus the logo icon.svg. Then runs the check below.
  store_assets.py --check-shots OUT_DIR
      Sizes, count and format of every screenshot set against the store rules in PROFILES.

Store rules (2026-12; re-check in the consoles before upload):
  Google Play: JPEG or 24-bit PNG (no alpha), sides 320-3840 px, long side <= 2x short side, 2-8 per
  device type; feature graphic exactly 1024 x 500; title <= 30, short description <= 80, full
  description <= 4000 characters.
  App Store: exact display sizes (iPhone 6.9" 2868 x 1320 landscape, iPad 13" 2752 x 2064), 1-10 per
  size, no alpha; name and subtitle <= 30, promotional text <= 170, keywords <= 100, description
  <= 4000 characters.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
LISTING_DIR = ROOT / "docs/store"
LOCALES = ("en", "pl")
FEATURE_SIZE = (1024, 500)

# Field -> character limit. Every field must be present in every listing file.
LISTING_LIMITS: dict[str, int] = {
    "Title": 30,
    "Play short description": 80,
    "App Store subtitle": 30,
    "App Store promotional text": 170,
    "App Store keywords": 100,
    "Description": 4000,
    "Release notes": 500,
}

# Shots in store order: (output name, raw file stem). The first shots carry the store's first
# impression: key art, then the HUD in flight, then the meta game.
SHOT_ORDER: list[tuple[str, str]] = [
    ("01_key_art", "trailer_1"),
    ("02_in_flight", "layout_mission"),
    ("03_campaign_map", "layout_map"),
    ("04_hangar", "layout_hangar"),
    ("05_briefing", "layout_briefing"),
    ("06_citadel", "trailer_2"),
    ("07_results", "layout_results"),
    ("08_title", "trailer_4"),
]
KEY_ART_STILL = "trailer_3"


@dataclass(frozen=True)
class Profile:
    store: str
    window: tuple[int, int]
    dp_height: int
    exact: bool  # App Store accepts only exact display sizes


PROFILES: dict[str, Profile] = {
    "play_phone": Profile("play", (1920, 1080), 411, False),
    "play_tablet": Profile("play", (2560, 1600), 800, False),
    "appstore_iphone_69": Profile("appstore", (2868, 1320), 440, True),
    "appstore_ipad_13": Profile("appstore", (2752, 2064), 1032, True),
}


def parse_listing(path: Path) -> dict[str, str]:
    """`## Field` sections of a listing file -> stripped text."""
    fields: dict[str, str] = {}
    current: str | None = None
    lines: list[str] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        match = re.match(r"^## (.+)$", line)
        if match:
            if current is not None:
                fields[current] = "\n".join(lines).strip()
            current, lines = match.group(1).strip(), []
        elif current is not None:
            lines.append(line)
    if current is not None:
        fields[current] = "\n".join(lines).strip()
    return fields


def listing_problems() -> list[str]:
    problems: list[str] = []
    for locale in LOCALES:
        path = LISTING_DIR / f"listing-{locale}.md"
        if not path.is_file():
            problems.append(f"{path.relative_to(ROOT)}: missing")
            continue
        fields = parse_listing(path)
        for field, limit in LISTING_LIMITS.items():
            text = fields.get(field, "")
            if not text:
                problems.append(f"listing-{locale}: field '{field}' missing or empty")
            elif len(text) > limit:
                problems.append(f"listing-{locale}: '{field}' has {len(text)} characters (limit {limit})")
        keywords = fields.get("App Store keywords", "")
        if ", " in keywords:
            problems.append(f"listing-{locale}: App Store keywords are comma-separated without spaces")
        if fields.get("Title") != "Sky Clans":
            problems.append(f"listing-{locale}: title must be the decided name 'Sky Clans' (docs/01 D-1)")
    return problems


def shot_problems(out_dir: Path) -> list[str]:
    problems: list[str] = []
    for name, profile in PROFILES.items():
        for locale in LOCALES:
            folder = out_dir / name / locale
            shots = sorted(folder.glob("*.png")) if folder.is_dir() else []
            low, high = (2, 8) if profile.store == "play" else (1, 10)
            if not low <= len(shots) <= high:
                problems.append(f"{name}/{locale}: {len(shots)} screenshots (store allows {low}-{high})")
            for shot in shots:
                with Image.open(shot) as image:
                    w, h = image.size
                    if image.mode != "RGB":
                        problems.append(f"{shot.relative_to(out_dir)}: mode {image.mode}, stores need RGB")
                if profile.exact and (w, h) != profile.window:
                    problems.append(f"{shot.relative_to(out_dir)}: {w}x{h}, App Store needs {profile.window}")
                if profile.store == "play" and (min(w, h) < 320 or max(w, h) > 3840 or max(w, h) > 2 * min(w, h)):
                    problems.append(f"{shot.relative_to(out_dir)}: {w}x{h} outside Play limits")
    for locale in LOCALES:
        feature = out_dir / f"play_feature_graphic_{locale}.png"
        if not feature.is_file():
            problems.append(f"{feature.name}: missing")
            continue
        with Image.open(feature) as image:
            if image.size != FEATURE_SIZE or image.mode != "RGB":
                problems.append(f"{feature.name}: {image.size} {image.mode}, Play needs 1024x500 RGB")
    return problems


def cover(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Scale to fill `size` and crop the centre (no letterboxing)."""
    scale = max(size[0] / image.width, size[1] / image.height)
    resized = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
    left = (resized.width - size[0]) // 2
    top = (resized.height - size[1]) // 2
    return resized.crop((left, top, left + size[0], top + size[1]))


def feature_graphic(key_art: Path, logo_px: int = 440) -> Image.Image:
    """Key-art still filling 1024 x 500 with the logo (without its background square) on the right."""
    base = cover(Image.open(key_art).convert("RGB"), FEATURE_SIZE)
    with tempfile.TemporaryDirectory() as tmp:
        svg = ROOT / "icon.svg"
        text = svg.read_text(encoding="utf-8")
        match = re.search(r"<path\b[^>]*/>", text)
        stripped = Path(tmp) / "logo.svg"
        stripped.write_text(text[:match.start()] + text[match.end():] if match else text, encoding="utf-8")
        png = subprocess.run(["rsvg-convert", "-w", str(logo_px), "-h", str(logo_px), str(stripped)],
                             check=True, capture_output=True).stdout
        logo_path = Path(tmp) / "logo.png"
        logo_path.write_bytes(png)
        logo = Image.open(logo_path).convert("RGBA")
        logo.load()
    canvas = base.convert("RGBA")
    canvas.alpha_composite(logo, (FEATURE_SIZE[0] - logo_px - 40, (FEATURE_SIZE[1] - logo_px) // 2))
    return canvas.convert("RGB")


def assemble(raw_dir: Path, out_dir: Path) -> int:
    for name in PROFILES:
        for locale in LOCALES:
            src = raw_dir / name / locale
            dst = out_dir / name / locale
            dst.mkdir(parents=True, exist_ok=True)
            for old in dst.glob("*.png"):
                old.unlink()
            for out_name, stem in SHOT_ORDER:
                raw = src / f"{stem}.png"
                if not raw.is_file():
                    print(f"store_assets: {name}/{locale}: no capture {raw.name}, skipped")
                    continue
                with Image.open(raw) as image:
                    image.convert("RGB").save(dst / f"{out_name}.png", "PNG")
    for locale in LOCALES:
        key_art = raw_dir / "play_phone" / locale / f"{KEY_ART_STILL}.png"
        if key_art.is_file():
            feature_graphic(key_art).save(out_dir / f"play_feature_graphic_{locale}.png", "PNG")
    problems = shot_problems(out_dir)
    for problem in problems:
        print(problem)
    print(f"store_assets: {out_dir}: {len(problems)} problem(s)")
    return 1 if problems else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check-listing", action="store_true", help="check the listing text limits")
    parser.add_argument("--check-shots", type=Path, metavar="OUT_DIR", help="check an assembled screenshot set")
    parser.add_argument("command", nargs="*", help="assemble RAW_DIR OUT_DIR")
    args = parser.parse_args()
    if args.check_listing:
        problems = listing_problems()
        for problem in problems:
            print(problem)
        print(f"store_assets: listing {', '.join(LOCALES)}: {len(problems)} problem(s)")
        return 1 if problems else 0
    if args.check_shots:
        problems = shot_problems(args.check_shots)
        for problem in problems:
            print(problem)
        return 1 if problems else 0
    if len(args.command) == 3 and args.command[0] == "assemble":
        return assemble(Path(args.command[1]), Path(args.command[2]))
    parser.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
