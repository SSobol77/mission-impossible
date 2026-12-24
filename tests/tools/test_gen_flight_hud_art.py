# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_flight_hud_art.py (flight controls and mission HUD, M8-19)."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import gen_flight_hud_art as art  # noqa: E402


def alpha_of(name: str) -> np.ndarray:
    with Image.open(art.OUT / f"ui_neu_hud_{name}.png") as picture:
        return np.asarray(picture.convert("RGBA"))[..., 3]


class FlightHudArtTest(unittest.TestCase):
    def test_committed_pictures_match_the_source(self) -> None:
        self.assertEqual(art.check(), [])

    def test_missing_pictures_are_reported(self) -> None:
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(art, "OUT", Path(folder)):
            self.assertGreater(len(art.check()), 15)

    def test_metal_plates_are_round_and_solid(self) -> None:
        for name in ("touch_fire", "touch_button", "touch_pause", "touch_knob"):
            alpha = alpha_of(name)
            self.assertEqual(alpha.shape[0], alpha.shape[1], name)
            self.assertEqual(alpha[0, 0], 0, name)
            middle = alpha.shape[0] // 2
            self.assertGreater(alpha[middle, middle], 250, name)

    def test_the_landscape_shows_through_the_stick(self) -> None:
        alpha = alpha_of("stick_base")
        middle = alpha.shape[0] // 2
        self.assertEqual(alpha[0, 0], 0)
        self.assertLess(alpha[middle + 40, middle + 40], 170)


if __name__ == "__main__":
    unittest.main()
