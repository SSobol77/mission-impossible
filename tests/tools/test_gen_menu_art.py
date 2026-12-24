# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_menu_art.py (main menu art cut from the owner's design, M8-13)."""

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

import gen_menu_art as art  # noqa: E402


class MenuArtTest(unittest.TestCase):
    def test_committed_pictures_match_the_sources(self) -> None:
        self.assertEqual(art.check(), [])

    def test_missing_picture_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(art, "OUT", Path(folder)):
            self.assertEqual(len(art.check()), len(art.OUTPUTS))

    def test_background_keeps_the_design_outside_emblem_and_menu(self) -> None:
        with Image.open(art.DESIGN) as design, Image.open(art.OUT / "ui_neu_menu_skin.png") as skin:
            strip = (1300, 100, 1700, 1300)
            a = np.asarray(design.convert("RGB").crop(strip)).astype(int)
            b = np.asarray(skin.crop(strip)).astype(int)
        self.assertLess(np.abs(a - b).mean(), 0.5)

    def test_background_has_no_leftovers_of_texts_and_buttons(self) -> None:
        with Image.open(art.OUT / "ui_neu_menu_skin.png") as skin:
            menu = np.asarray(skin.crop((1740, 230, 2510, 1180)).convert("L"))
        self.assertLess(menu.max(), 160)

    def test_frames_are_empty_and_transparent_outside(self) -> None:
        for name, frame in art.FRAMES.items():
            with Image.open(art.OUT / f"ui_neu_menu_button_{name}.png") as picture:
                self.assertEqual(picture.getpixel((0, 0))[3] // 64, 0, name)
                x, y = frame.box[0] - art.SHADOW, frame.box[1] - art.SHADOW
                box = tuple(v - (x if i % 2 == 0 else y) for i, v in enumerate(frame.text))
                self.assertLess(np.asarray(picture.crop(box).convert("L")).max(), 120, name)


if __name__ == "__main__":
    unittest.main()
