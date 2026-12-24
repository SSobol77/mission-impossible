#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Check the language files `i18n/<tag>.json` (M7-08, docs/06-controls-ux.md "Localisation").

Format of one file::

    {"locale": "<BCP 47 tag, equal to the file name>", "name": "<native name>", "strings": {"KEY": "text"}}

Rules (each problem is one line ``<file>: <message>``; exit code 1 on any problem):

- L1 valid UTF-8 JSON object with exactly the members ``locale``, ``name`` and ``strings``;
  no duplicate keys anywhere (JSON parsers silently keep the last one).
- L2 ``locale`` is a well-formed tag (``ll``, ``ll-Scrp``, ``ll-RR``, ``ll-Scrp-RR``) equal to the file stem;
  ``name`` is non-empty.
- L3 keys are UPPER_SNAKE_CASE; texts are non-blank strings without leading/trailing whitespace.
- L4 the reference file ``en.json`` exists; every other file has exactly the same keys (none missing,
  none extra).
- L5 every text has the same printf placeholders (``%s``, ``%d``, ``%.1f``, ``%%``) and the same
  ``{name}`` placeholders as the English text, as a multiset (order may change).

- L6 (M8-09) no literal player-visible text in ``src/ui/**/*.gd``: a string literal containing a letter
  passed to ``UiKit.button/label/stepper`` or assigned to ``.text``. Text goes through ``tr("KEY")``.
  Developer-only screens (``UI_EXEMPT_DIRS``) and the lines in ``UI_ALLOWED`` are exempt.

Usage: python3 tools/check_i18n.py [--dir i18n] [--src src/ui]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DIR = ROOT / "i18n"
REFERENCE = "en"
MEMBERS = {"locale", "name", "strings"}
RE_TAG = re.compile(r"^[a-z]{2,3}(?:-[A-Z][a-z]{3})?(?:-(?:[A-Z]{2}|\d{3}))?$")
RE_KEY = re.compile(r"^[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*$")
# L6: literal text where the player sees it. A letter (any script) inside the first string literal.
RE_UI_LITERAL = re.compile(r'(?:UiKit\.(?:button|label|stepper)\(|\.text\s*\+?=\s*)"([^"\\]*(?:\\.[^"\\]*)*)"')
RE_LETTER = re.compile(r"[^\W\d_]")
DEFAULT_SRC = ROOT / "src" / "ui"
# Debug overlay and layout audit are developer tools, never shown in release builds.
UI_EXEMPT_DIRS = ("debug",)
UI_EXEMPT_FILES = ("layout_audit.gd",)
# Literal text that is the same in every language: the game title and the tier code (T1-T3).
UI_ALLOWED = ('"Skies of Clans v%s"', '"%s · T%d"', '"T%d"')
RE_PLACEHOLDER = re.compile(r"%[-+0 #]*\d*(?:\.\d+)?[sdfixXc%]|\{[A-Za-z_]\w*\}")


class DuplicateKey(ValueError):
    pass


def _no_duplicates(pairs: list[tuple[str, object]]) -> dict[str, object]:
    out: dict[str, object] = {}
    for key, value in pairs:
        if key in out:
            raise DuplicateKey(key)
        out[key] = value
    return out


def placeholders(text: str) -> Counter[str]:
    return Counter(RE_PLACEHOLDER.findall(text))


def load(path: Path) -> tuple[dict[str, object] | None, list[str]]:
    """Parses one file (L1). Returns the object or None with the problems."""
    try:
        raw = path.read_bytes().decode("utf-8")
    except UnicodeDecodeError as err:
        return None, [f"L1 not UTF-8 ({err})"]
    try:
        data = json.loads(raw, object_pairs_hook=_no_duplicates)
    except DuplicateKey as err:
        return None, [f"L1 duplicate key '{err}'"]
    except json.JSONDecodeError as err:
        return None, [f"L1 invalid JSON ({err})"]
    if not isinstance(data, dict):
        return None, ["L1 top level must be an object"]
    if set(data) != MEMBERS:
        return None, [f"L1 members must be exactly {sorted(MEMBERS)}, got {sorted(data)}"]
    if not isinstance(data["strings"], dict):
        return None, ["L1 'strings' must be an object"]
    return data, []


def check_file(path: Path, data: dict[str, object]) -> list[str]:
    """Rules L2 and L3 for one parsed file."""
    problems: list[str] = []
    tag = data["locale"]
    if not isinstance(tag, str) or not RE_TAG.match(tag):
        problems.append(f"L2 locale {tag!r} is not a tag like 'pl', 'zh-Hans' or 'pt-BR'")
    elif tag != path.stem:
        problems.append(f"L2 locale '{tag}' must equal the file name '{path.stem}'")
    name = data["name"]
    if not isinstance(name, str) or not name.strip():
        problems.append("L2 'name' (native language name) must be a non-empty string")
    strings = data["strings"]
    assert isinstance(strings, dict)
    for key, text in strings.items():
        if not RE_KEY.match(key):
            problems.append(f"L3 key '{key}' must be UPPER_SNAKE_CASE")
        if not isinstance(text, str) or not text.strip():
            problems.append(f"L3 '{key}' has an empty or non-string text")
        elif text != text.strip():
            problems.append(f"L3 '{key}' has leading or trailing whitespace")
    return problems


def check_against_reference(reference: dict[str, str], strings: dict[str, object]) -> list[str]:
    """Rules L4 and L5 for one non-reference file."""
    problems: list[str] = []
    missing = sorted(set(reference) - set(strings))
    extra = sorted(set(strings) - set(reference))
    if missing:
        problems.append(f"L4 {len(missing)} key(s) missing: {', '.join(missing[:10])}")
    if extra:
        problems.append(f"L4 {len(extra)} key(s) not in {REFERENCE}.json: {', '.join(extra[:10])}")
    for key, text in strings.items():
        if key in reference and isinstance(text, str):
            want = placeholders(reference[key])
            got = placeholders(text)
            if want != got:
                problems.append(
                    f"L5 '{key}' placeholders {sorted(got.elements())} differ from English {sorted(want.elements())}"
                )
    return problems


def check_dir(directory: Path) -> list[str]:
    problems: list[str] = []
    files = sorted(directory.glob("*.json"))
    parsed: dict[str, dict[str, object]] = {}
    for path in files:
        data, errors = load(path)
        if data is not None:
            errors += check_file(path, data)
            parsed[path.stem] = data
        problems += [f"{path.name}: {error}" for error in errors]
    if REFERENCE not in parsed:
        problems.append(f"{REFERENCE}.json: L4 reference language file missing or invalid")
        return problems
    reference_strings = parsed[REFERENCE]["strings"]
    assert isinstance(reference_strings, dict)
    reference = {k: v for k, v in reference_strings.items() if isinstance(v, str)}
    for stem, data in parsed.items():
        if stem == REFERENCE:
            continue
        strings = data["strings"]
        assert isinstance(strings, dict)
        problems += [f"{stem}.json: {error}" for error in check_against_reference(reference, strings)]
    return problems


def check_ui_sources(src: Path, keys: set[str]) -> list[str]:
    """L6: literal player-visible text in GDScript UI code. A literal that is a translation key is fine:
    Controls auto-translate their text. Placeholders and escapes are not text."""
    problems: list[str] = []
    for path in sorted(src.rglob("*.gd")):
        rel = path.relative_to(src)
        if rel.parts[0] in UI_EXEMPT_DIRS or path.name in UI_EXEMPT_FILES:
            continue
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
            code = line.split("#", 1)[0] if line.lstrip().startswith("#") else line
            if not code.strip() or any(allowed in code for allowed in UI_ALLOWED):
                continue
            for match in RE_UI_LITERAL.finditer(code):
                literal = match.group(1)
                if literal in keys:
                    continue
                if RE_LETTER.search(RE_PLACEHOLDER.sub("", re.sub(r"\\[ntr\\\"]", "", literal))):
                    problems.append(f"{path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}:{number}: "
                                    f'L6 literal UI text "{literal}" (use tr("KEY"))')
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check i18n/<tag>.json language files")
    parser.add_argument("--dir", type=Path, default=DEFAULT_DIR)
    parser.add_argument("--src", type=Path, default=DEFAULT_SRC, help="UI sources for rule L6")
    args = parser.parse_args(argv)
    problems = check_dir(args.dir)
    reference_path = args.dir / f"{REFERENCE}.json"
    keys: set[str] = set()
    if reference_path.is_file():
        keys = set(json.loads(reference_path.read_text(encoding="utf-8")).get("strings", {}))
    problems += check_ui_sources(args.src, keys)
    for problem in problems:
        print(f"check_i18n: {problem}", file=sys.stderr)
    if not problems:
        files = sorted(args.dir.glob("*.json"))
        keys = len(json.loads((args.dir / f"{REFERENCE}.json").read_text(encoding="utf-8"))["strings"])
        print(f"check_i18n: {len(files)} language file(s) ({', '.join(f.stem for f in files)}), {keys} keys each")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
