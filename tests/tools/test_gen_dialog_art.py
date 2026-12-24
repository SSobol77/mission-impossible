# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_dialog_art.py (pause, results, settings and other windows, M8-17)."""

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

import gen_dialog_art as art  # noqa: E402


class DialogArtTest(unittest.TestCase):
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

    def test_placeholders_of_the_theme_are_empty(self) -> None:
        for name in ("slider_gap", "switch_gap"):
            with Image.open(art.OUT / f"ui_neu_{name}.png") as picture:
                self.assertIsNone(picture.getchannel("A").getbbox(), name)

    def test_touch_buttons_are_round(self) -> None:
        for name in ("touch_button", "touch_fire"):
            with Image.open(art.OUT / f"ui_neu_{name}.png") as picture:
                alpha = picture.getchannel("A")
                self.assertAlmostEqual(picture.width, picture.height, delta=4)
                self.assertEqual(alpha.getpixel((0, 0)), 0, name)
                self.assertGreater(alpha.getpixel((picture.width // 2, picture.height // 8)), 200, name)


if __name__ == "__main__":
    unittest.main()
