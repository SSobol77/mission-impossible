# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Texts of a Red campaign (tools/gen_side_texts.py, M8-35)."""

import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_side_texts as side  # noqa: E402


class SwapTest(unittest.TestCase):
    def test_names_change_places_with_their_ending_and_case(self) -> None:
        cases = {
            "en": ("The Reds hold BLUE ground; reduce Bluetooth.", "The Blues hold RED ground; reduce Bluetooth."),
            "pl": ("Czerwoni i niebieskich, niebieską", "Niebiescy i czerwonych, czerwoną"),
            "ru": ("Синих и красная", "Красных и синяя"),
            "zh-Hans": ("红方与蓝色，红外，赤隘口", "蓝方与红色，红外，蓝隘口"),
        }
        for tag, (text, wanted) in cases.items():
            self.assertEqual(side.swap(text, tag), wanted)

    def test_unknown_form_is_an_error(self) -> None:
        for tag, text in {"pl": "zaczerwoniony czerwoność", "ru": "краснота", "zh-Hans": "红旗"}.items():
            with self.assertRaises(side.UnknownForm):
                side.swap(text, tag)

    def test_shared_aircraft_take_the_name_of_their_counterpart(self) -> None:
        strings = {"AIRCRAFT_BLUE_X_T1": "Blue Lancer", "AIRCRAFT_RED_X_T1": "Red Hammer", "AIRCRAFT_BLUE_Y_T1": "Blue Stork"}
        self.assertEqual(
            side.side_texts(strings, "en"),
            {"AIRCRAFT_BLUE_X_T1": "Red Hammer", "AIRCRAFT_RED_X_T1": "Blue Lancer", "AIRCRAFT_BLUE_Y_T1": "Red Stork"},
        )

    def test_committed_files_are_current_and_cover_the_same_missions(self) -> None:
        run = subprocess.run([sys.executable, "tools/gen_side_texts.py", "--check"], cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        for path in (ROOT / "i18n").glob("*.json"):
            red = json.loads((side.OUT / path.name).read_text(encoding="utf-8"))["strings"]
            self.assertIn("MISSION_M20_BRIEFING", red)


if __name__ == "__main__":
    unittest.main()
