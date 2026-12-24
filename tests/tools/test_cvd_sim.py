# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/cvd_sim.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import cvd_sim  # noqa: E402


class CvdSimTest(unittest.TestCase):
    def test_colorblind_palette_passes(self) -> None:
        self.assertEqual(cvd_sim.check(), [])

    def test_grey_is_unchanged_by_every_simulation(self) -> None:
        grey = np.array([0.5, 0.5, 0.5])
        for kind in cvd_sim.MACHADO:
            np.testing.assert_allclose(cvd_sim.simulate(grey, kind), grey, atol=0.01)

    def test_red_and_green_collapse_for_deuteranopia(self) -> None:
        red = np.array([0.8, 0.3, 0.1])
        green = np.array([0.45, 0.55, 0.1])
        normal = cvd_sim.delta_e(red, green)
        deutan = cvd_sim.delta_e(cvd_sim.simulate(red, "deuteranopia"), cvd_sim.simulate(green, "deuteranopia"))
        self.assertLess(deutan, normal / 3)

    def test_lab_of_white_and_black(self) -> None:
        np.testing.assert_allclose(cvd_sim.to_lab(np.array([1.0, 1.0, 1.0])), [100.0, 0.0, 0.0], atol=0.5)
        np.testing.assert_allclose(cvd_sim.to_lab(np.array([0.0, 0.0, 0.0])), [0.0, 0.0, 0.0], atol=0.5)

    def test_palettes_are_read_from_the_sources(self) -> None:
        pal = cvd_sim.palettes()
        self.assertEqual(len(pal["colorblind"]), 3)
        self.assertEqual(len(pal["normal"]), 3)


if __name__ == "__main__":
    unittest.main()
