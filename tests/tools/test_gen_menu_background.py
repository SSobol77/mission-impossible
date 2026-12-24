# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_menu_background.py (bare metal of the main menu)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import gen_menu_background as skin  # noqa: E402


class MenuBackgroundTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.picture = skin.render()
        cls.pixels = np.asarray(cls.picture).astype(float)

    def test_average_colour_is_the_menu_colour(self) -> None:
        for mean, base in zip(self.pixels.mean(axis=(0, 1)), skin.BASE):
            self.assertAlmostEqual(mean, base, delta=0.5)

    def test_relief_is_visible_but_stays_dark_behind_text(self) -> None:
        luminance = self.pixels @ np.array([0.2126, 0.7152, 0.0722])
        self.assertGreater(luminance.std(), 1.5)
        self.assertLess(luminance.max(), 130.0)


if __name__ == "__main__":
    unittest.main()
