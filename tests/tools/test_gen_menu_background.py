# SPDX-License-Identifier: GPL-2.0-only
"""Tests of tools/gen_menu_background.py (main menu background)."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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

    def test_committed_picture_matches_and_a_change_is_reported(self) -> None:
        self.assertEqual(skin.check(self.picture), [])
        with tempfile.TemporaryDirectory(dir=ROOT) as folder:
            changed = Path(folder) / "skin.png"
            other = self.picture.copy()
            other.putpixel((5, 5), (255, 255, 255))
            other.save(changed)
            with mock.patch.object(skin, "OUT", changed):
                self.assertEqual(len(skin.check(self.picture)), 1)
            with mock.patch.object(skin, "OUT", Path(folder) / "missing.png"):
                self.assertIn("missing", skin.check(self.picture)[0])


if __name__ == "__main__":
    unittest.main()
