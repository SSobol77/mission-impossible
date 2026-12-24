# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_ash_coast_maps.py (Act III maps M11-M15, M7-04): determinism, coastline and
warped terrain grid, ships on water, marker placement, beach lanes and unit model budgets."""

from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_ash_coast_maps as ac  # noqa: E402

UNIT_BUDGET = 1500  # docs/07 ground unit budget (LOD0)
FLAK_RANGE = 500.0  # content/weapons/flak_gun.tres range_m
EXPECTED_LIGHTING = {"m11": "day_clear", "m12": "day_clear", "m13": "day_overcast", "m14": "dusk",
                     "m15": "day_overcast"}


def _marker(spec, marker_id: str):
    return next(m for m in spec.markers if m[2] == marker_id)


class AshCoastMapsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = ac.outputs()
        cls.specs = {s.mission: s for s in ac.map_specs()}

    def test_generator_is_deterministic(self) -> None:
        again = ac.outputs()
        self.assertEqual(sorted(again), sorted(self.outputs))
        for path, data in self.outputs.items():
            self.assertEqual(again[path], data, path)

    def test_committed_files_match_the_generator(self) -> None:
        for path, data in self.outputs.items():
            committed = ROOT / path
            self.assertTrue(committed.exists(), path)
            self.assertEqual(committed.read_bytes(), data, f"{path}: run tools/gen_ash_coast_maps.py")

    def test_five_act_three_maps_with_their_lighting(self) -> None:
        self.assertEqual({m: s.lighting for m, s in self.specs.items()}, EXPECTED_LIGHTING)
        for mission in self.specs:
            self.assertIn(f"content/missions/{mission}/map.tscn", self.outputs)

    def test_markers_lie_inside_the_playable_area(self) -> None:
        for spec in self.specs.values():
            ids = [m[2] for m in spec.markers]
            self.assertEqual(len(ids), len(set(ids)), spec.mission)
            for marker in spec.markers:
                x, z = marker[4], marker[5]
                self.assertLessEqual(abs(x), ac.HALF_PLAY, f"{spec.mission}/{marker[2]}")
                self.assertLessEqual(abs(z), ac.HALF_PLAY, f"{spec.mission}/{marker[2]}")

    def test_sea_lies_west_of_the_coast_and_land_east(self) -> None:
        for z in range(-2000, 2001, 250):
            cx = ac.coast_x(z)
            self.assertLess(ac.base_height(cx - 150.0, z), ac.SEA_LEVEL, f"sea at z {z}")
            self.assertGreater(ac.base_height(cx + 150.0, z), ac.SEA_LEVEL, f"land at z {z}")

    def test_warped_grid_columns_never_fold(self) -> None:
        us = ac.u_axis()
        for z in ac.z_axis():
            xs = [ac.warp_x(u, z) for u in us]
            for a, b in zip(xs, xs[1:]):
                self.assertGreater(b, a, f"columns fold at z {z}")

    def test_ships_and_patrol_lane_are_on_water(self) -> None:
        for x, z in ac.SHIP_BERTHS:
            self.assertLess(ac.base_height(x, z), ac.SEA_LEVEL, f"berth ({x:.0f}, {z:.0f})")
        for (x0, z0), (x1, z1) in zip(ac.LANE_PATROL, ac.LANE_PATROL[1:]):
            for k in range(21):
                x, z = x0 + (x1 - x0) * k / 20, z0 + (z1 - z0) * k / 20
                self.assertLess(ac.base_height(x, z), ac.SEA_LEVEL, f"patrol lane at ({x:.0f}, {z:.0f})")
        m14 = self.specs["m14"]
        for k in range(1, 5):
            self.assertEqual(_marker(m14, f"ship_{k}")[7]["_y"], f"{ac.SEA_LEVEL:.2f}")

    def test_m14_flak_stays_out_of_bomb_run_reach(self) -> None:
        m14 = self.specs["m14"]
        for marker_id in ("aa_quay", "aa_mole"):
            gun = _marker(m14, marker_id)
            for berth in ac.SHIP_BERTHS:
                self.assertGreater(math.dist((gun[4], gun[5]), berth), FLAK_RANGE, marker_id)

    def test_beach_lanes_run_from_the_beach_inland_through_the_captures(self) -> None:
        m12 = self.specs["m12"]
        self.assertEqual({lane[2] for lane in m12.lanes}, {"lane_beach_north", "lane_beach_south"})
        for lane, point in ((ac.LANE_BEACH_NORTH, ac.CAPTURE_EXIT), (ac.LANE_BEACH_SOUTH, ac.CAPTURE_DUNES)):
            self.assertLess(lane[0][0], lane[-1][0])
            self.assertGreater(ac.base_height(*lane[0]), ac.SEA_LEVEL)
            self.assertLess(lane[0][0], point[0])
            self.assertLess(point[0], lane[-1][0])

    def test_unit_models_have_destroyed_variants_within_budget(self) -> None:
        self.assertEqual(set(ac.UNIT_MODELS), {"cargo_ship", "patrol_boat", "harbour_crane", "coastal_bunker"})
        for name, builder in ac.UNIT_MODELS.items():
            for destroyed in (False, True):
                tris = builder(destroyed).triangle_count()
                self.assertGreater(tris, 0, name)
                self.assertLessEqual(tris, UNIT_BUDGET, name)


if __name__ == "__main__":
    unittest.main()
