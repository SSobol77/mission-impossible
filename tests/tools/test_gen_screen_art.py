# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_screen_art.py (campaign map, briefing and hangar art, M8-14)."""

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

import gen_screen_art as art  # noqa: E402


class ScreenArtTest(unittest.TestCase):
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

    def test_map_frame_is_open_for_the_live_map(self) -> None:
        with Image.open(art.OUT / "ui_neu_map_frame.png") as frame:
            width, height = frame.size
            self.assertEqual(frame.convert("RGBA").getpixel((width // 2, height // 2))[3], 0)


if __name__ == "__main__":
    unittest.main()
