#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Enforce the UI theme rule of M3-12 (docs/assets/14-ui.md §7): HUD and menus get their look only
from the project theme (`assets/ui/ui_neu_theme_main.tres`, type variations), never from
per-control overrides.

Rule
  T1  No `add_theme_*_override(` call in src/**/*.gd and no `theme_override_*` property in
      src/**/*.tscn, except the documented exceptions in ALLOWED (path, override name).

Output: one line per violation, `path:line: T1 message`. Exit 1 if any violation.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# Documented exceptions (docs/assets/14-ui.md §7): (repo-relative path, override name).
ALLOWED: dict[tuple[str, str], str] = {
    ("src/ui/hud/mission_hud.gd", "margin_left"): "safe-area margins follow the display cutout at runtime",
    ("src/ui/hud/mission_hud.gd", "margin_top"): "safe-area margins follow the display cutout at runtime",
    ("src/ui/hud/mission_hud.gd", "margin_right"): "safe-area margins follow the display cutout at runtime",
    ("src/ui/hud/mission_hud.gd", "margin_bottom"): "safe-area margins follow the display cutout at runtime",
    ("src/ui/hud/components/hud_radio_box.gd", "font_size"): "enlarged text shrinks to stay above the aircraft",
    ("src/ui/safe_area_margin.gd", "margin_left"): "menu screens follow the display cutout at runtime (M6-08)",
    ("src/ui/safe_area_margin.gd", "margin_top"): "menu screens follow the display cutout at runtime (M6-08)",
    ("src/ui/safe_area_margin.gd", "margin_right"): "menu screens follow the display cutout at runtime (M6-08)",
    ("src/ui/safe_area_margin.gd", "margin_bottom"): "menu screens follow the display cutout at runtime (M6-08)",
}

RE_GD = re.compile(r"add_theme_(?:color|constant|font|font_size|icon|stylebox)_override\(\s*&?\"([A-Za-z_]+)\"")
RE_GD_ANY = re.compile(r"add_theme_[a-z_]+_override\(")
RE_TSCN = re.compile(r"^theme_override_[a-z_]+/([A-Za-z_]+)\s*=")


def check(root: Path) -> list[str]:
    problems: list[str] = []
    src = root / "src"
    for path in sorted(src.rglob("*.gd")):
        rel = path.relative_to(root).as_posix()
        for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("#", 1)[0] if not line.lstrip().startswith("##") else ""
            if not RE_GD_ANY.search(code):
                continue
            m = RE_GD.search(code)
            name = m.group(1) if m else "?"
            if (rel, name) not in ALLOWED:
                problems.append(f"{rel}:{no}: T1 per-control theme override '{name}'; use a theme type variation")
    for path in sorted(src.rglob("*.tscn")):
        rel = path.relative_to(root).as_posix()
        for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            m = RE_TSCN.match(line)
            if m and (rel, m.group(1)) not in ALLOWED:
                problems.append(f"{rel}:{no}: T1 per-control theme override '{m.group(1)}'; use a theme type variation")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    args = parser.parse_args()
    problems = check(args.root)
    for p in problems:
        print(p)
    if not problems:
        print("ui theme check: OK")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
