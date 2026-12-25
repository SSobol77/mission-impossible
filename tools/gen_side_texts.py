#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Texts of a campaign flown for the Red clans (M8-35, src/core/home_side.gd).

The campaign is the same war seen from the other side of the river, so every text that names a clan needs the
other name. `i18n/red/<tag>.json` holds those texts for each language of `i18n/`; `Localization` lays them over
the normal ones while such a campaign is open. They follow from the normal texts by rule, so they are generated:

- the words for Blue and Red change places with their grammatical ending (`WORDS`);
- an aircraft that both clans build takes the name of its counterpart: `AIRCRAFT_BLUE_FIGHTER_T1` gets the text of
  `AIRCRAFT_RED_FIGHTER_T1` and the other way round (the Red campaign shows the Red models);
- a form of the two words that no rule knows is an error, never left in silence.

Usage: python3 tools/gen_side_texts.py [--check]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
I18N = ROOT / "i18n"
OUT = I18N / "red"

EN = {"blue": "red", "blues": "reds"}
PL = {
    "niebieski": "czerwony", "niebieska": "czerwona", "niebieskie": "czerwone", "niebieskiego": "czerwonego",
    "niebieskiej": "czerwonej", "niebieską": "czerwoną", "niebieskim": "czerwonym", "niebieskich": "czerwonych",
    "niebieskimi": "czerwonymi", "niebieskiemu": "czerwonemu", "niebiescy": "czerwoni",
}
RU = {
    "синий": "красный", "синяя": "красная", "синее": "красное", "синие": "красные", "синего": "красного",
    "синей": "красной", "синюю": "красную", "синим": "красным", "синих": "красных", "синими": "красными",
    "синему": "красному", "синем": "красном",
}
WORDS: dict[str, dict[str, str]] = {"en": EN, "pl": PL, "ru": RU}
# Any word that starts like one of the two names; endings outside WORDS are errors (except whole other words).
STEMS = {
    "en": re.compile(r"\b(?:blue|red)(?:s)?\b", re.I),
    "pl": re.compile(r"\b(?:niebiesk|niebiesc|czerwon)\w*", re.I),
    "ru": re.compile(r"\b(?:син(?:и|я|е|ю)|красн)\w*", re.I),
}
# Chinese names the clans with one character in front of a noun; 赤 is the literary red of a place name.
ZH_WORD = re.compile(r"[蓝红](?=[方色港隘])|赤(?=隘)")
ZH_OTHER = re.compile(r"红[外隼]")
ZH = {"蓝": "红", "红": "蓝", "赤": "蓝"}


class UnknownForm(ValueError):
    pass


def _with_case(word: str, like: str) -> str:
    if like.isupper():
        return word.upper()
    return word[0].upper() + word[1:] if like[0].isupper() else word


def swap(text: str, tag: str) -> str:
    """`text` with the names of the two clans exchanged."""
    if tag == "zh-Hans":
        out = ZH_WORD.sub(lambda m: ZH[m.group()], text)
        rest = re.sub(r"[蓝红赤]", "", ZH_WORD.sub("", ZH_OTHER.sub("", text)))
        if len(rest) != len(ZH_WORD.sub("", ZH_OTHER.sub("", text))):
            raise UnknownForm(text)
        return out
    pairs = WORDS[tag] | {red: blue for blue, red in WORDS[tag].items()}

    def other(match: re.Match[str]) -> str:
        word = match.group()
        if word.lower() not in pairs:
            raise UnknownForm(word)
        return _with_case(pairs[word.lower()], word)

    return STEMS[tag].sub(other, text)


def counterpart(key: str, strings: dict[str, str]) -> str:
    """Key of the same aircraft of the other clan, or `key`."""
    for own, other in (("AIRCRAFT_BLUE_", "AIRCRAFT_RED_"), ("AIRCRAFT_RED_", "AIRCRAFT_BLUE_")):
        if key.startswith(own) and other + key[len(own):] in strings:
            return other + key[len(own):]
    return key


def side_texts(strings: dict[str, str], tag: str) -> dict[str, str]:
    """The texts of `strings` that differ in a Red campaign."""
    out = {}
    for key, text in strings.items():
        twin = counterpart(key, strings)
        try:
            changed = strings[twin] if twin != key else swap(text, tag)
        except UnknownForm as error:
            raise UnknownForm(f"{tag} {key}: no rule for '{error}'") from error
        if changed != text:
            out[key] = changed
    return out


def render(path: Path) -> str:
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["locale"] != "zh-Hans" and data["locale"] not in WORDS:
        raise UnknownForm(f"{path.name}: add the words for Blue and Red to tools/gen_side_texts.py")
    texts = side_texts(data["strings"], data["locale"])
    out = {"locale": data["locale"], "name": data["name"], "strings": texts}
    return json.dumps(out, ensure_ascii=False, indent=1) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    status = 0
    for path in sorted(I18N.glob("*.json")):
        target = OUT / path.name
        try:
            text = render(path)
        except UnknownForm as error:
            print(f"side texts: {error}", file=sys.stderr)
            status = 1
            continue
        if not check:
            OUT.mkdir(exist_ok=True)
            target.write_text(text, encoding="utf-8")
            print(f"wrote {target.relative_to(ROOT)}")
        elif not target.is_file() or target.read_text(encoding="utf-8") != text:
            print(f"side texts: {target.relative_to(ROOT)} is out of date, run tools/gen_side_texts.py", file=sys.stderr)
            status = 1
    if check and status == 0:
        print("side texts: OK")
    return status


if __name__ == "__main__":
    sys.exit(main())
