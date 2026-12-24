# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_red_citadel_maps.py (Act IV maps M16-M20, M7-05): determinism, a play area low
enough for the absolute altitude bands, marker placement, SAM and flak stand-off distances, the
convoy lane and unit model budgets; the user's citadel model is placed but never written."""

from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_red_citadel_maps as rc  # noqa: E402

UNIT_BUDGET = 1500  # docs/07 ground unit budget (LOD0)
HQ_BUDGET = 8000  # tools/check_assets.py budget for assets/ground/red/hq/
FLAK_RANGE = 500.0  # content/weapons/flak_gun.tres range_m
SAM_RANGE = 1000.0  # content/weapons/sam_missile.tres range_m
LOW_BAND = 30.0  # content/flight/altitude_bands.tres low_height
EXPECTED_LIGHTING = {"m16": "day_clear", "m17": "day_clear", "m18": "dusk", "m19": "night", "m20": "dusk"}


def _marker(spec, marker_id: str):
    return next(m for m in spec.markers if m[2] == marker_id)


class RedCitadelMapsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = rc.outputs()
        cls.specs = {s.mission: s for s in rc.map_specs()}

    def test_generator_is_deterministic(self) -> None:
        again = rc.outputs()
        self.assertEqual(sorted(again), sorted(self.outputs))
        for path, data in self.outputs.items():
            self.assertEqual(again[path], data, path)

    def test_committed_files_match_the_generator(self) -> None:
        for path, data in self.outputs.items():
            committed = ROOT / path
            self.assertTrue(committed.exists(), path)
            self.assertEqual(committed.read_bytes(), data, f"{path}: run tools/gen_red_citadel_maps.py")

    def test_user_citadel_model_is_placed_but_never_written(self) -> None:
        self.assertNotIn(rc.CITADEL_GLB, self.outputs)
        self.assertTrue((ROOT / rc.CITADEL_GLB).exists())
        for mission in self.specs:
            self.assertIn(f"res://{rc.CITADEL_GLB}", self.outputs[f"content/missions/{mission}/map.tscn"].decode())

    def test_five_act_four_maps_with_their_lighting(self) -> None:
        self.assertEqual({m: s.lighting for m, s in self.specs.items()}, EXPECTED_LIGHTING)
        for mission in self.specs:
            self.assertIn(f"content/missions/{mission}/map.tscn", self.outputs)

    def test_markers_lie_inside_the_playable_area(self) -> None:
        for spec in self.specs.values():
            ids = [m[2] for m in spec.markers]
            self.assertEqual(len(ids), len(set(ids)), spec.mission)
            for marker in spec.markers:
                x, z = marker[4], marker[5]
                self.assertLessEqual(abs(x), rc.HALF_PLAY, f"{spec.mission}/{marker[2]}")
                self.assertLessEqual(abs(z), rc.HALF_PLAY, f"{spec.mission}/{marker[2]}")

    def test_valley_citadel_and_airfield_stay_below_the_low_band(self) -> None:
        for x, z in (rc.CITADEL, rc.AIRFIELD, rc.GATE, rc.HQ_COMMAND, rc.HQ_COMMS, rc.HQ_POWER, (0.0, 0.0)):
            self.assertLess(rc.base_height(x, z), LOW_BAND, f"({x:.0f}, {z:.0f})")
        for z in range(-1600, 1801, 200):  # the valley floor between the ridges
            self.assertLess(rc.base_height(0.0, z), LOW_BAND, f"valley at z {z}")
        self.assertGreater(rc.base_height(rc.RIDGE_X, -1000.0), LOW_BAND)  # ridges rise above it
        self.assertLess(rc.base_height(rc.RIDGE_X, rc.PASS_EAST_Z), LOW_BAND)  # but not in the pass

    def test_convoy_lane_runs_from_the_east_edge_through_the_pass_to_the_gate(self) -> None:
        m17 = self.specs["m17"]
        self.assertEqual([lane[2] for lane in m17.lanes], ["lane_convoy"])
        lane = rc.CONVOY_LANE
        self.assertGreaterEqual(lane[0][0], rc.HALF_PLAY - 60.0)
        self.assertEqual(lane[-1], rc.GATE)
        gate = _marker(m17, "area_gate")
        self.assertEqual((gate[4], gate[5]), rc.GATE)
        for (x0, z0), (x1, z1) in zip(lane, lane[1:]):
            for k in range(21):
                x, z = x0 + (x1 - x0) * k / 20, z0 + (z1 - z0) * k / 20
                self.assertLess(rc.bed(x, z), LOW_BAND, f"lane at ({x:.0f}, {z:.0f})")

    def test_m16_sams_stand_beyond_missile_range_of_the_photo_sites(self) -> None:
        m16 = self.specs["m16"]
        sams = [_marker(m16, i) for i in ("sam_west", "sam_east")]
        for name, site in rc.RECON_SITES:
            for sam in sams:
                self.assertGreater(math.dist((sam[4], sam[5]), site), SAM_RANGE, f"{sam[2]} / {name}")

    def test_m20_hq_is_outside_sam_and_flak_reach(self) -> None:
        m20 = self.specs["m20"]
        for _name, hq in rc.HQ_TARGETS:
            for marker_id, reach in (("sam_gate_west", SAM_RANGE), ("sam_gate_east", SAM_RANGE),
                                     ("aa_west", FLAK_RANGE), ("aa_east", FLAK_RANGE)):
                unit = _marker(m20, marker_id)
                self.assertGreater(math.dist((unit[4], unit[5]), hq), reach, marker_id)
        self.assertEqual(_marker(m20, "area_airfield")[3], 0)  # Blue area: the hangar stop

    def test_unit_models_have_destroyed_variants_within_budget(self) -> None:
        self.assertEqual(set(rc.UNIT_MODELS), {"hq/gu_red_hq_command", "hq/gu_red_hq_comms", "hq/gu_red_hq_power",
                                               "tunnel_gate/gu_red_tunnel_gate"})
        for name, builder in rc.UNIT_MODELS.items():
            budget = HQ_BUDGET if name.startswith("hq/") else UNIT_BUDGET
            for destroyed in (False, True):
                tris = builder(destroyed).triangle_count()
                self.assertGreater(tris, 0, name)
                self.assertLessEqual(tris, min(budget, UNIT_BUDGET), name)


if __name__ == "__main__":
    unittest.main()
