#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Enforce layering invariants from docs/03-architecture.md §2 on src/**/*.gd.

Rules
  R1  src/core/ must not depend on gameplay/UI modules (paths or their class_names).
  R3  Input devices (`Input.` singleton) are read only in src/input/ and src/ui/.
  R5  No global randomness (randf, randi, randfn, randf_range, randi_range, randomize, seed)
      outside src/core/rng.gd; use Rng.stream(...) instead. Method calls on a
      RandomNumberGenerator (`gen.randi()`) are allowed.
  R6  src/net/ (multiplayer) is used only by src/net/ and src/ui/ (docs/12-multiplayer.md §4).

Output: one line per violation, `path:line: Rn message`. Exit 1 if any violation.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

GAMEPLAY_MODULES = ("input", "flight", "combat", "ai", "mission", "campaign", "ui", "net")
INPUT_ALLOWED = ("src/input/", "src/ui/")
RNG_ALLOWED = ("src/core/rng.gd",)
NET_ALLOWED = ("src/net/", "src/ui/")

RE_CLASS_NAME = re.compile(r"^\s*class_name\s+([A-Za-z_]\w*)", re.M)
RE_INPUT = re.compile(r"(?<![\w.])Input\.")
RE_GLOBAL_RAND = re.compile(r"(?<![\w.])(randf_range|randi_range|randfn|randf|randi|randomize|seed)\s*\(")
RE_NET_PATH = re.compile(r"res://src/net/")
RE_GAMEPLAY_PATH = re.compile(r"res://src/(" + "|".join(GAMEPLAY_MODULES) + r")/")


def strip_comment(line: str) -> str:
    """Remove a trailing `#` comment, ignoring `#` inside string literals."""
    quote = ""
    i = 0
    while i < len(line):
        ch = line[i]
        if quote:
            if ch == "\\":
                i += 2
                continue
            if ch == quote:
                quote = ""
        elif ch in ("'", '"'):
            quote = ch
        elif ch == "#":
            return line[:i]
        i += 1
    return line


def gameplay_class_names(src: Path) -> dict[str, str]:
    names: dict[str, str] = {}
    for module in GAMEPLAY_MODULES:
        base = src / module
        if not base.is_dir():
            continue
        for path in base.rglob("*.gd"):
            for match in RE_CLASS_NAME.finditer(path.read_text(encoding="utf-8")):
                names[match.group(1)] = module
    return names


def check(root: Path) -> list[str]:
    src = root / "src"
    if not src.is_dir():
        return []
    gameplay_names = gameplay_class_names(src)
    name_pattern = (
        re.compile(r"(?<![\w.])(" + "|".join(sorted(map(re.escape, gameplay_names))) + r")(?!\w)")
        if gameplay_names else None
    )
    net_names = [name for name, module in gameplay_names.items() if module == "net"]
    net_pattern = (
        re.compile(r"(?<![\w.])(" + "|".join(sorted(map(re.escape, net_names))) + r")(?!\w)") if net_names else None
    )
    problems: list[str] = []
    for path in sorted(src.rglob("*.gd")):
        rel = path.relative_to(root).as_posix()
        in_core = rel.startswith("src/core/")
        input_ok = rel.startswith(INPUT_ALLOWED)
        rng_ok = rel in RNG_ALLOWED
        net_ok = in_core or rel.startswith(NET_ALLOWED)  # core is covered by R1
        for lineno, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
            line = strip_comment(raw)
            if not line.strip():
                continue
            if in_core:
                m = RE_GAMEPLAY_PATH.search(line)
                if m:
                    problems.append(f"{rel}:{lineno}: R1 core depends on src/{m.group(1)}/")
                elif name_pattern:
                    n = name_pattern.search(line)
                    if n:
                        problems.append(
                            f"{rel}:{lineno}: R1 core references {n.group(1)} from src/{gameplay_names[n.group(1)]}/")
            if not input_ok and RE_INPUT.search(line):
                problems.append(f"{rel}:{lineno}: R3 Input read outside src/input/ or src/ui/")
            if not net_ok and (RE_NET_PATH.search(line) or (net_pattern and net_pattern.search(line))):
                problems.append(f"{rel}:{lineno}: R6 src/net/ used outside src/net/ and src/ui/")
            if not rng_ok:
                r = RE_GLOBAL_RAND.search(line)
                if r:
                    problems.append(f"{rel}:{lineno}: R5 global {r.group(1)}() - use Rng.stream(...)")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    args = parser.parse_args()
    problems = check(args.root)
    for p in problems:
        print(p)
    if problems:
        print(f"architecture check: {len(problems)} violation(s)", file=sys.stderr)
        return 1
    print("architecture check: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
