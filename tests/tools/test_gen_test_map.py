# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_test_map.py (terrain constraints and determinism)."""

from __future__ import annotations

import random
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_test_map as gtm  # noqa: E402


class TestMapGenerator(unittest.TestCase):
    def test_playable_relief_stays_below_low_band_with_clearance(self) -> None:
        # LOW band is 30 m; keep at least 8 m clearance everywhere in the playable area.
        worst = max(gtm.height(x, z) for x in range(-2000, 2001, 25) for z in range(-2000, 2001, 25))
        self.assertLess(worst, 22.0)

    def test_river_bed_is_below_water_and_land_above(self) -> None:
        for z in range(-2900, 2901, 100):
            self.assertLess(gtm.height(gtm.river_x(z), z), gtm.WATER_Y)
            self.assertGreater(gtm.height(gtm.river_x(z) + 200.0, z), gtm.WATER_Y)

    def test_chunks_respect_terrain_budget(self) -> None:
        mesh = gtm.terrain_chunk(1, 1)
        self.assertEqual(mesh.triangle_count(), gtm.CELLS * gtm.CELLS * 2)
        self.assertLessEqual(mesh.triangle_count(), 8000)

    def test_scatter_is_deterministic_and_avoids_river(self) -> None:
        a = gtm.scatter(random.Random(gtm.SEED))
        b = gtm.scatter(random.Random(gtm.SEED))
        self.assertEqual(a, b)
        for key in ("trees", "rocks", "houses"):
            self.assertGreater(len(a[key]), 0)
            for x, _y, z, _yaw, _scale in a[key]:
                self.assertGreater(abs(x - gtm.river_x(z)), 60.0)
        self.assertEqual(len(a["pylons"]), 4 * int(2 * gtm.HALF_PLAY / gtm.PYLON_SPACING))

    def test_outputs_are_stable(self) -> None:
        self.assertEqual(gtm.outputs(), gtm.outputs())


if __name__ == "__main__":
    unittest.main()
