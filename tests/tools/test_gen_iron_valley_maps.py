# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_iron_valley_maps.py (Act II maps M06-M10, M7-03): determinism, terrain shape
along rails/roads and the ravine, marker placement, convoy lanes and unit model budgets."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_iron_valley_maps as iv  # noqa: E402

UNIT_BUDGET = 1500  # docs/07 ground unit budget (LOD0)
EXPECTED_LIGHTING = {"m06": "day_overcast", "m07": "night", "m08": "day_overcast", "m09": "day_clear",
                     "m10": "dusk"}


class IronValleyMapsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = iv.outputs()
        cls.specs = iv.map_specs()

    def test_generator_is_deterministic(self) -> None:
        again = iv.outputs()
        self.assertEqual(sorted(again), sorted(self.outputs))
        for path, data in self.outputs.items():
            self.assertEqual(again[path], data, path)

    def test_committed_files_match_the_generator(self) -> None:
        for path, data in self.outputs.items():
            committed = ROOT / path
            self.assertTrue(committed.exists(), path)
            self.assertEqual(committed.read_bytes(), data, f"{path}: run tools/gen_iron_valley_maps.py")

    def test_five_act_two_maps_with_their_lighting(self) -> None:
        self.assertEqual({s.mission: s.lighting for s in self.specs}, EXPECTED_LIGHTING)
        for spec in self.specs:
            self.assertIn(f"content/missions/{spec.mission}/map.tscn", self.outputs)

    def test_markers_lie_inside_the_playable_area(self) -> None:
        for spec in self.specs:
            ids = [m[2] for m in spec.markers]
            self.assertEqual(len(ids), len(set(ids)), spec.mission)
            for marker in spec.markers:
                x, z = marker[4], marker[5]
                self.assertLessEqual(abs(x), iv.HALF_PLAY, f"{spec.mission}/{marker[2]}")
                self.assertLessEqual(abs(z), iv.HALF_PLAY, f"{spec.mission}/{marker[2]}")

    def test_convoy_lanes_run_east_to_west_inside_the_map(self) -> None:
        for line in (iv.CONVOY_ROAD, iv.CONVOY_RAIL):
            self.assertGreater(line[0][0], line[-1][0])
            for x, z in line:
                self.assertLessEqual(abs(x), iv.HALF_PLAY)
                self.assertLessEqual(abs(z), iv.HALF_PLAY)
        m06 = next(s for s in self.specs if s.mission == "m06")
        self.assertEqual({lane[2] for lane in m06.lanes}, {"lane_convoy_road", "lane_convoy_rail"})

    def test_rails_and_roads_are_flat_enough_for_vehicles(self) -> None:
        for line in iv.RAILS + iv.ROADS:
            for (x0, z0), (x1, z1) in zip(line, line[1:]):
                steps = 20
                prev: float | None = None
                for k in range(1, steps + 1):
                    x = x0 + (x1 - x0) * k / steps
                    z = z0 + (z1 - z0) * k / steps
                    if abs(x) > iv.HALF_PLAY or abs(z) > iv.HALF_PLAY:
                        prev = None  # the decorative ring outside the playable area is not driven
                        continue
                    if abs(z - iv.ravine_centre(x)) < iv.RAVINE_TOP_HALF + 10.0 and x > iv.RAVINE_WEST_END:
                        prev = None  # the bridge carries the track over the ravine
                        continue
                    h = iv.height(x, z)
                    if prev is not None:
                        run = ((x1 - x0) ** 2 + (z1 - z0) ** 2) ** 0.5 / steps
                        self.assertLessEqual(abs(h - prev) / run, 0.08, f"grade at ({x:.0f}, {z:.0f})")
                    prev = h

    def test_ravine_is_cut_below_the_bridge_deck(self) -> None:
        floor = iv.height(iv.RAIL_N_X, iv.ravine_centre(iv.RAIL_N_X))
        self.assertLess(floor, iv.RAIL_Y - iv.RAVINE_DEPTH * 0.8)
        m10 = next(s for s in self.specs if s.mission == "m10")
        spans = [m for m in m10.markers if m[2].startswith("bridge_span_")]
        self.assertEqual(len(spans), 3)
        for marker in spans:
            self.assertEqual(marker[4], iv.RAIL_N_X)
            self.assertEqual(marker[7]["_y"], f"{iv.RAIL_Y:.2f}")

    def test_unit_models_have_destroyed_variants_within_budget(self) -> None:
        for name, builder in iv.UNIT_MODELS.items():
            for destroyed in (False, True):
                tris = builder(destroyed).triangle_count()
                self.assertGreater(tris, 0, name)
                self.assertLessEqual(tris, UNIT_BUDGET, name)
        self.assertLessEqual(iv.bridge_span().triangle_count(), UNIT_BUDGET)
        self.assertLessEqual(iv.bridge_span_destroyed().triangle_count(), UNIT_BUDGET)


if __name__ == "__main__":
    unittest.main()
