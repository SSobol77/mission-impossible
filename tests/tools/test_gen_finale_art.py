# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_finale_art.py (dogfight setup, campaign report, aircraft swap, M8-20)."""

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

import gen_finale_art as art  # noqa: E402


class FinaleArtTest(unittest.TestCase):
    def test_committed_pictures_match_the_sources(self) -> None:
        self.assertEqual(art.check(), [])

    def test_missing_pictures_are_reported(self) -> None:
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(art, "OUT", Path(folder)):
            self.assertGreaterEqual(len(art.check()), len(art.ICONS))

    def test_pictograms_have_no_ground(self) -> None:
        for name in art.ICONS:
            with Image.open(art.OUT / f"ui_neu_icon_{name}.png") as picture:
                alpha = np.asarray(picture.convert("RGBA"))[..., 3]
            self.assertGreater(alpha.max(), 120, name)
            corners = [alpha[0, 0], alpha[0, -1], alpha[-1, 0], alpha[-1, -1]]
            self.assertLess(np.median(corners), 60, name)

    def test_shortened_frames_have_no_seam(self) -> None:
        for name, seam in {"setup_row": 180, "report_box": 300, "game_plate": 106}.items():
            with Image.open(art.OUT / f"ui_neu_{name}.png") as picture:
                pixels = np.asarray(picture.convert("RGB")).astype(float)
            line = pixels[pixels.shape[0] // 2 - 20:pixels.shape[0] // 2 + 20].mean((0, 2))
            self.assertLess(abs(line[seam - 30:seam - 20].mean() - line[seam + 20:seam + 30].mean()), 4, name)


if __name__ == "__main__":
    unittest.main()
