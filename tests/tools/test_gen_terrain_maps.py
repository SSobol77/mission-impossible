# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Maps from terrain models (M8-27): relief, flight floor, AA sites and vegetation of the generator."""
from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_terrain_maps as gt  # noqa: E402


class TerrainMapsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.maps = gt.maps()
        for spec in cls.maps:
            spec.grid = gt.vertex_grid(spec)

    def test_flight_floor_clears_the_relief_on_a_gentle_slope(self) -> None:
        for spec in self.maps:
            floor = gt.flight_floor(spec.grid)
            axis = np.arange(-2100.0, 2101.0, 15.0)
            x, z = np.meshgrid(axis, axis)
            clearance = gt.bilinear(floor, x, z, gt.FLOOR_HALF) - gt.bilinear(spec.grid, x, z, gt.HALF)
            self.assertGreater(clearance.min(), 12.0, spec.key)
            steepest = max(np.abs(np.diff(floor, axis=k)).max() for k in (0, 1)) / gt.FLOOR_CELL
            self.assertLess(steepest, 0.3, spec.key)
            # Below the HIGH band (300 m), so every aircraft can still climb and dive over the peaks.
            self.assertLess(floor.max(), 280.0, spec.key)

    def test_ground_heights_follow_the_terrain_below_the_flight_floor(self) -> None:
        for spec in self.maps:
            ground = gt.ground_grid(spec.grid)
            axis = np.arange(-2100.0, 2101.0, 13.0)
            x, z = np.meshgrid(axis, axis)
            here = gt.bilinear(ground, x, z, gt.FLOOR_HALF)
            error = np.abs(here - gt.bilinear(spec.grid, x, z, gt.HALF))
            self.assertLess(np.percentile(error, 99), 3.0, spec.key)
            self.assertGreater((gt.bilinear(gt.flight_floor(spec.grid), x, z, gt.FLOOR_HALF) - here).min(), 12.0, spec.key)

    def test_relief_has_hills_in_the_flying_area(self) -> None:
        for spec in self.maps:
            inner = spec.grid[32:-32, 32:-32]
            self.assertGreater(inner.max() - inner.min(), 80.0, spec.key)

    def test_neighbouring_chunks_share_their_edge(self) -> None:
        self.assertLessEqual(gt.CELLS * gt.CELLS * 2, 8000)
        self.assertEqual(self.maps[0].grid.shape, (gt.CHUNKS * gt.CELLS + 1,) * 2)

    def test_aa_sites_are_level_apart_and_free_of_trees(self) -> None:
        for spec in self.maps:
            sites = gt.aa_sites(spec)
            self.assertEqual(len(sites), 6)
            for k, (x, z) in enumerate(sites):
                self.assertLess(gt.slope_at(spec.grid, x, z), 0.12, spec.key)
                for a, b in sites[:k]:
                    self.assertGreater(math.hypot(x - a, z - b), 500.0)
            for items in gt.scatter(spec).values():
                for px, _y, pz, _yaw, _size in items:
                    self.assertTrue(all(math.hypot(px - x, pz - z) > 44.0 for x, z in sites))


if __name__ == "__main__":
    unittest.main()
