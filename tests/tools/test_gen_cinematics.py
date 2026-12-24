# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_cinematics.py (M7-11): the committed cinematics match the generator, the set
and lengths follow docs/assets/12 §6, every text key exists in every language file, every map
marker a cinematic uses exists in its map, and shots cover the whole cinematic without gaps."""

from __future__ import annotations

import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_cinematics as gc  # noqa: E402

LENGTHS = {"intro": (60, 60), "finale": (60, 60), "trailer": (30, 60)}
LOCALES = ("en", "pl", "ru", "zh-Hans")


def _map_markers(mission: str) -> set[str]:
    text = (ROOT / "content" / "missions" / mission / "map.tscn").read_text(encoding="utf-8")
    return set(re.findall(r'marker_id = &"([^"]+)"', text))


class GenCinematicsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.cinematics = {c.id: c for c in gc.cinematics()}

    def test_committed_files_are_up_to_date(self) -> None:
        self.assertEqual(gc.main(["--check"]), 0)

    def test_set_and_lengths_follow_the_spec(self) -> None:
        expected = {"intro", "finale", "trailer"} | {f"act_{n}" for n in range(1, 5)} | {
            f"act_end_{n}" for n in range(1, 5)}
        self.assertEqual(set(self.cinematics), expected)
        for cid, c in self.cinematics.items():
            low, high = LENGTHS.get(cid, (15, 15) if cid.startswith("act_end") else (20, 30))
            self.assertTrue(low <= c.length <= high, f"{cid}: {c.length} s")

    def test_text_keys_exist_in_every_language(self) -> None:
        for locale in LOCALES:
            strings = json.loads((ROOT / "i18n" / f"{locale}.json").read_text(encoding="utf-8"))["strings"]
            for c in self.cinematics.values():
                keys = [c.title_key] + [ln.text_key for ln in c.lines] + [ln.speaker_key for ln in c.lines if ln.speaker_key]
                for key in keys:
                    self.assertIn(key, strings, f"{locale}: {c.id} {key}")

    def test_markers_exist_in_the_maps(self) -> None:
        for c in self.cinematics.values():
            known = _map_markers(c.mission)
            used = {s.from_marker for s in c.shots} | {s.to_marker for s in c.shots} | {
                s.look_marker for s in c.shots} | {s.look_to_marker for s in c.shots} | {e.marker for e in c.events}
            for a in c.actors:
                used |= {m for m, _ in a.points}
                if a.lane:
                    used.add(a.lane)
            self.assertFalse(used - known, f"{c.id}: {sorted(used - known)}")

    def test_shots_cover_the_cinematic_and_timed_items_fit(self) -> None:
        for c in self.cinematics.values():
            t = 0.0
            for s in c.shots:
                self.assertAlmostEqual(s.start, t, msg=c.id)
                t = s.start + s.duration
            self.assertAlmostEqual(t, c.length, msg=c.id)
            for item_end in [a.start + a.duration for a in c.actors] + [ln.start + ln.duration for ln in c.lines]:
                self.assertLessEqual(item_end, c.length + 1e-6, c.id)
            for e in c.events:
                self.assertLessEqual(e.time, c.length, c.id)

    def test_models_and_effects_are_known(self) -> None:
        for c in self.cinematics.values():
            for a in c.actors:
                self.assertTrue((ROOT / gc.MODELS[a.model].removeprefix("res://")).exists(), a.model)
            for e in c.events:
                self.assertTrue(e.effect.startswith("fx_"), e.effect)


if __name__ == "__main__":
    unittest.main()
