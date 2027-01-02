#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the invalid-content fixtures of the content validator (M3-05).

Each fixture under tests/fixtures/invalid_content/<name>/ is a copy of a valid content file with one
deliberate defect, so the test suite can prove that every rule of docs/05-campaign-missions.md §4
(and AircraftDef.validate()) triggers. Fixtures derive from the committed template mission and the
red fighter, so they follow format changes of those files when regenerated.

Usage:
  gen_invalid_fixtures.py            write the fixtures
  gen_invalid_fixtures.py --check    exit 1 if the committed fixtures are out of date (CI)
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TEMPLATE = ROOT / "content" / "missions" / "_template" / "mission.tres"
FIGHTER = ROOT / "content" / "aircraft" / "red_fighter_t1.tres"
OUT = ROOT / "tests" / "fixtures" / "invalid_content"


def _replace(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f"expected exactly one occurrence of {old!r}")
    return text.replace(old, new)


def _sub_resource(text: str, res_id: str, old: str, new: str) -> str:
    """Replaces `old` inside the [sub_resource ... id="res_id"] block only."""
    pattern = re.compile(rf'(\[sub_resource [^\]]*id="{re.escape(res_id)}"\]\n)(.*?)(?=\n\[|\Z)', re.S)
    match = pattern.search(text)
    if not match or match.group(2).count(old) != 1:
        raise ValueError(f"{res_id}: expected exactly one {old!r}")
    body = match.group(2).replace(old, new)
    return text[: match.start(2)] + body + text[match.end(2) :]


def _mission_id(text: str, fixture: str) -> str:
    return _replace(text, 'id = &"_template"', f'id = &"fixture_{fixture}"')


def fixtures() -> dict[str, str]:
    mission = TEMPLATE.read_text(encoding="utf-8")
    fighter = FIGHTER.read_text(encoding="utf-8")
    out: dict[str, str] = {}
    # Rule 1: the bonus objective becomes a second secondary -> no bonus objective.
    text = _sub_resource(mission, "Objective_bonus", "role = 2", "role = 1")
    out["rule1_no_bonus/mission.tres"] = _mission_id(text, "rule1")
    # Rule 2: the AA group spawns at a marker that the map does not have.
    text = _sub_resource(mission, "Group_aa", 'spawn_marker = &"aa_site_north"', 'spawn_marker = &"aa_site_south"')
    out["rule2_missing_marker/mission.tres"] = _mission_id(text, "rule2")
    # Rule 3: a trigger spawns a group that does not exist.
    text = _sub_resource(mission, "Act_spawn", 'group_id = &"red_wave_2"', 'group_id = &"red_wave_9"')
    out["rule3_missing_group/mission.tres"] = _mission_id(text, "rule3")
    # Rule 4: mission seed 0.
    text = _replace(mission, "mission_seed = 20261213", "mission_seed = 0")
    out["rule4_zero_seed/mission.tres"] = _mission_id(text, "rule4")
    # Rule 5: a title key without translations.
    text = _replace(mission, 'title_key = &"MISSION_TEMPLATE_TITLE"', 'title_key = &"MISSION_FIXTURE_UNTRANSLATED"')
    out["rule5_missing_translation/mission.tres"] = _mission_id(text, "rule5")
    # AircraftDef.validate(): cruise speed above max speed.
    text = _replace(fighter, 'id = &"red_fighter_t1"', 'id = &"fixture_bad_fighter"')
    # The flight profile names its aircraft; a second defect would hide the first one.
    text = _replace(text, 'flight_profile = ExtResource("flight_profile")\n', "")
    out["aircraft_invalid/aircraft.tres"] = re.sub(r"(?m)^cruise_speed = .*$", "cruise_speed = 999.0", text, count=1)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if fixtures are out of date")
    args = parser.parse_args()
    stale: list[str] = []
    for rel, body in fixtures().items():
        path = OUT / rel
        current = path.read_text(encoding="utf-8") if path.exists() else None
        if current == body:
            continue
        if args.check:
            stale.append(rel)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body, encoding="utf-8")
        print(f"wrote {path.relative_to(ROOT)}")
    if stale:
        print("stale fixtures (run tools/gen_invalid_fixtures.py): " + ", ".join(stale), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
