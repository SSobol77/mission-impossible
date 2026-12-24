# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_window_art.py (Multiplayer windows and save slots, M8-15)."""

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

import gen_window_art as art  # noqa: E402


class WindowArtTest(unittest.TestCase):
    def test_committed_pictures_match_the_sources(self) -> None:
        self.assertEqual(art.check(), [])

    def test_missing_pictures_are_reported(self) -> None:
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(art, "OUT", Path(folder)):
            self.assertGreaterEqual(len(art.check()), len(art.ICONS))

    def test_pictograms_have_no_ground(self) -> None:
        for name in art.ICONS:
            with Image.open(art.OUT / f"ui_neu_icon_{name}.png") as picture:
                alpha = np.asarray(picture.convert("RGBA"))[..., 3]
            self.assertGreater(alpha.max(), 200, name)
            self.assertLess(np.median(np.r_[alpha[0], alpha[-1]]), 40, name)

    def test_boxes_have_no_ground(self) -> None:
        with Image.open(art.OUT / "ui_neu_window_box.png") as box:
            width, height = box.size
            self.assertLess(box.getpixel((width // 2, height // 2))[3], 12)

    def test_frames_keep_their_corners(self) -> None:
        pixels = np.arange(200 * 3, dtype=np.float32).reshape(1, 200, 3)
        short = art.shorten(pixels, 30, 40, 1)
        self.assertEqual(short.shape, (1, 30 + art.MIDDLE + 40, 3))
        np.testing.assert_array_equal(short[:, :30], pixels[:, :30])
        np.testing.assert_array_equal(short[:, -40:], pixels[:, -40:])


if __name__ == "__main__":
    unittest.main()
