# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_landing_gear.py (M8-47): every aircraft has folding or fixed wheels, files are up to date."""

from __future__ import annotations

import json
import struct
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_landing_gear as glg  # noqa: E402


class TestLandingGear(unittest.TestCase):
    def test_every_aircraft_is_in_exactly_one_table(self) -> None:
        folding = {f"{clan}_{glg.IDS.get(kind, kind)}" for team, kind in glg.LAYOUTS for clan in glg.owners(team, kind)}
        fixed = {f"{clan}_{glg.IDS.get(kind, kind)}" for team, kind in glg.FIXED for clan in glg.owners(team, kind)}
        self.assertFalse(folding & fixed)
        self.assertEqual(folding | fixed, {path.stem for path in (ROOT / "content/aircraft").glob("*.tres")})

    def test_committed_files_match_the_generator(self) -> None:
        for (team, kind), layout in glg.LAYOUTS.items():
            gear = glg.build(team, kind, layout)
            self.assertLessEqual(gear.triangles, glg.BUDGET)
            model = glg.model_path(team, kind)
            file = model.with_name(model.stem + "_gear.glb")
            self.assertEqual(file.read_bytes(), gear.glb, f"{file.name} is stale: run tools/gen_landing_gear.py")

    def test_legs_turn_and_shrink_when_they_fold(self) -> None:
        for team, kind in glg.LAYOUTS:
            model = glg.model_path(team, kind)
            data = model.with_name(model.stem + "_gear.glb").read_bytes()
            doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
            names = {node["name"] for node in doc["nodes"]}
            self.assertTrue({"LegLeft", "LegRight"} <= names and names & {"LegNose", "LegTail"}, kind)
            self.assertEqual([a["name"] for a in doc["animations"]], ["gear_up"])
            paths = [channel["target"]["path"] for channel in doc["animations"][0]["channels"]]
            self.assertEqual((paths.count("rotation"), paths.count("scale")), (3, 3), kind)


if __name__ == "__main__":
    unittest.main()
