#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Validate files in assets/ against docs/assets/README.md (naming, provenance) and
docs/assets/11-art-bible.md (triangle budgets).

Rules
  A1  File name: <category>_<faction>_<name>[_variant].<ext>, lowercase ASCII, digits, underscores.
      Categories ac dr gu wp env fx ui pal use faction blu|red|neu; sfx mus vo vid amb take any token.
  A2  Provenance: a source in source_assets/ with the same relative path and stem (any extension),
      or an entry in ASSETS_LICENSES.md, or an entry in assets/generated_assets.txt.
  A3  Triangle budget of .glb files by folder (LOD0 as exported; Godot generates further LODs);
      an explicit aircraft LOD1 (`*_lod1.glb`) has its own budget of 600,
      landing gear (`*_gear.glb`) one of 3,600.
  A4  Wreck chunks (`*_wreck.glb`): 2-4 meshes, each within 150 triangles (art bible §4).
  A5  The `.import` file does not record a failed import (`valid=false`): Godot never retries it, so the
      asset would be missing in the game.

Exit 1 with `path: An message` lines on any violation.
"""

from __future__ import annotations

import argparse
import json
import re
import struct
import sys
from pathlib import Path

FACTION_CATEGORIES = {"ac", "dr", "gu", "wp", "env", "fx", "ui", "pal"}
FREE_CATEGORIES = {"sfx", "mus", "vo", "vid", "amb"}
RE_NAME = re.compile(r"^(?P<cat>[a-z]+)_(?P<tok>[a-z0-9]+)_(?P<rest>[a-z0-9]+(?:_[a-z0-9]+)*)\.(?P<ext>[a-z0-9]+)$")
IGNORED_NAMES = {".gitkeep", "README.md", "generated_assets.txt"}
IGNORED_SUFFIXES = {".import", ".uid"}

# (path prefix under assets/, triangle budget); first match wins, most specific first.
TRI_BUDGETS: list[tuple[str, int]] = [
    ("aircraft/", 2500),
    ("drones/", 400),
    ("ground/red/hq/", 8000),
    ("ground/blue/depot/", 3000), ("ground/red/depot/", 3000),
    ("ground/blue/factory/", 3000), ("ground/red/factory/", 3000),
    ("ground/blue/airfield/", 3000), ("ground/red/airfield/", 3000),
    ("ground/neutral/", 3000),
    ("ground/vehicles/", 6000),  # M8-65; far models: VEHICLE_FAR_BUDGET
    ("ground/", 1500),
    ("weapons/", 300),
    ("env/wide/railway/", 700),  # merged into one mesh per station
    ("env/", 300),  # props; landmarks and terrain overridden below
]
TRI_OVERRIDES: list[tuple[str, int]] = [("/landmarks/", 8000), ("/terrain/", 8000)]
LOD1_BUDGET = 600
VEHICLE_FAR_BUDGET = 1300
# Landing gear: only shown in the hangar and in the first seconds of a flight (tools/gen_landing_gear.py).
GEAR_BUDGET = 3600
WRECK_CHUNKS = (2, 4)
WRECK_CHUNK_BUDGET = 150


def glb_mesh_triangles(path: Path) -> list[int]:
    """Triangles of each mesh of a binary glTF (reads only the JSON chunk)."""
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError("not a binary glTF file")
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:  # 'JSON'
        raise ValueError("first chunk is not JSON")
    doc = json.loads(data[20:20 + chunk_len].decode("utf-8"))
    accessors = doc.get("accessors", [])
    counts: list[int] = []
    for mesh in doc.get("meshes", []):
        total = 0
        for prim in mesh.get("primitives", []):
            mode = prim.get("mode", 4)
            if "indices" in prim:
                count = accessors[prim["indices"]]["count"]
            else:
                count = accessors[prim["attributes"]["POSITION"]]["count"]
            if mode == 4:
                total += count // 3
            elif mode in (5, 6):  # strip / fan
                total += max(0, count - 2)
        counts.append(total)
    return counts


def glb_triangles(path: Path) -> int:
    """Count triangles of all mesh primitives in a binary glTF."""
    return sum(glb_mesh_triangles(path))


def tri_budget(rel_in_assets: str) -> int | None:
    if rel_in_assets.startswith("aircraft/") and rel_in_assets.endswith("_lod1.glb"):
        return LOD1_BUDGET
    if rel_in_assets.startswith("aircraft/") and rel_in_assets.endswith("_gear.glb"):
        return GEAR_BUDGET
    if rel_in_assets.startswith("ground/vehicles/") and rel_in_assets.endswith("_lod1.glb"):
        return VEHICLE_FAR_BUDGET
    for marker, budget in TRI_OVERRIDES:
        if marker in "/" + rel_in_assets:
            return budget
    for prefix, budget in TRI_BUDGETS:
        if rel_in_assets.startswith(prefix):
            return budget
    return None


def wreck_problems(rel: str, per_mesh: list[int]) -> list[str]:
    lo, hi = WRECK_CHUNKS
    problems: list[str] = []
    if not lo <= len(per_mesh) <= hi:
        problems.append(f"{rel}: A4 {len(per_mesh)} wreck chunks, expected {lo}-{hi}")
    for k, tris in enumerate(per_mesh):
        if tris > WRECK_CHUNK_BUDGET:
            problems.append(f"{rel}: A4 chunk {k + 1} has {tris} triangles, budget {WRECK_CHUNK_BUDGET}")
    return problems


def check(root: Path) -> list[str]:
    assets = root / "assets"
    sources = root / "source_assets"
    licenses = (root / "ASSETS_LICENSES.md").read_text(encoding="utf-8") if (root / "ASSETS_LICENSES.md").is_file() else ""
    generated: set[str] = set()
    gen_file = assets / "generated_assets.txt"
    if gen_file.is_file():
        for line in gen_file.read_text(encoding="utf-8").splitlines():
            if line.strip() and not line.startswith("#"):
                generated.add(line.split("|", 1)[0].strip())
    problems: list[str] = []
    if not assets.is_dir():
        return problems
    for path in sorted(p for p in assets.rglob("*") if p.is_file()):
        if path.name in IGNORED_NAMES or path.suffix in IGNORED_SUFFIXES:
            continue
        rel = path.relative_to(root).as_posix()
        rel_in_assets = path.relative_to(assets).as_posix()
        record = path.with_name(path.name + ".import")
        if record.is_file() and "\nvalid=false" in record.read_text(encoding="utf-8"):
            problems.append(f"{rel}: A5 failed import recorded in {record.name}: restore it and import again")
        m = RE_NAME.match(path.name)
        if not m:
            problems.append(f"{rel}: A1 name must be <category>_<faction>_<name>.<ext> (lowercase, underscores)")
        else:
            cat, tok = m["cat"], m["tok"]
            if cat in FACTION_CATEGORIES:
                if tok not in ("blu", "red", "neu"):
                    problems.append(f"{rel}: A1 faction must be blu, red or neu (got {tok!r})")
            elif cat not in FREE_CATEGORIES:
                problems.append(f"{rel}: A1 unknown category {cat!r}")
        src_dir = sources / Path(rel_in_assets).parent
        has_source = src_dir.is_dir() and any(s.stem == path.stem for s in src_dir.iterdir() if s.is_file())
        if not (has_source or rel in generated or rel_in_assets in licenses or path.name in licenses):
            problems.append(f"{rel}: A2 no source in source_assets/, no ASSETS_LICENSES.md entry, not generated")
        if path.suffix == ".glb":
            budget = tri_budget(rel_in_assets)
            try:
                per_mesh = glb_mesh_triangles(path)
            except (ValueError, KeyError, IndexError, json.JSONDecodeError) as exc:
                problems.append(f"{rel}: A3 cannot read glTF ({exc})")
                continue
            tris = sum(per_mesh)
            if path.stem.endswith("_wreck"):
                problems += wreck_problems(rel, per_mesh)
            elif budget is not None and tris > budget:
                problems.append(f"{rel}: A3 {tris} triangles exceed budget {budget}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    args = parser.parse_args()
    problems = check(args.root)
    for p in problems:
        print(p)
    if problems:
        print(f"asset check: {len(problems)} problem(s)", file=sys.stderr)
        return 1
    print("asset check: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
