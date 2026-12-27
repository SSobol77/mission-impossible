# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Guns sit where real aircraft carry them (M8-55): never on or beside the canopy, never floating beside the skin."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_arms_layouts as gal  # noqa: E402
from gen_landing_gear import airframe, model_path  # noqa: E402


class GunPlacesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.frames = {key: gal.Airframe(airframe(model_path(*key))) for key in gal.ARMS}

    def test_barrels_stay_below_the_top_of_the_cowling(self) -> None:
        """The cockpit is the highest part of the nose: a barrel above the deck at its muzzle runs over the glass."""
        for key, arms in gal.ARMS.items():
            frame = self.frames[key]
            nose = min(p[2] for tri in frame.tris for p in tri)
            for x, y, z in gal.muzzles(frame, arms)[0]:
                deck = frame.above(0.0, max(z, nose + 0.6))[1]
                self.assertLessEqual(y, deck + 2.0 * arms.barrel[1], f"{key}: gun at {x}, {y}, {z}")

    def test_barrels_are_fixed_in_the_skin(self) -> None:
        """The rear half of every barrel touches the skin or lies inside the airframe."""
        for key, arms in gal.ARMS.items():
            frame = self.frames[key]
            length, radius = arms.barrel
            for x, y, z in gal.muzzles(frame, arms)[0]:
                rear = z + length * 0.95
                heights = frame.along(1, x - 1.7 * radius if x > 0 else x + 1.7 * radius, rear)
                self.assertTrue(heights, f"{key}: nothing behind the gun at {x}")
                self.assertLessEqual(heights[0] - radius, y, f"{key}: gun at {x} hangs under the skin")
                self.assertLessEqual(y, heights[-1] + 1.5 * radius, f"{key}: gun at {x} floats over the skin")

    def test_bombers_carry_their_fixed_guns_low_in_the_nose(self) -> None:
        for key, arms in gal.ARMS.items():
            if arms.bay is None:
                continue
            for _, y, _ in gal.muzzles(self.frames[key], arms)[0]:
                self.assertLess(y, -0.3, f"{key}")

    def test_propeller_fighters_without_a_free_cowling_use_the_wings(self) -> None:
        guns = gal.ARMS[("red", "fighter_t1")].guns
        self.assertTrue(all(gun[0] == "wing" for gun in guns))


if __name__ == "__main__":
    unittest.main()
