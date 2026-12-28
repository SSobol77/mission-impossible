# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Drawn trees and the structure of the ground (M8-76)."""
from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_ground_detail as ground  # noqa: E402
import gen_trees as trees  # noqa: E402


class TreesTest(unittest.TestCase):
    def test_every_drawing_stands_in_its_cell_with_room_around_it(self) -> None:
        alpha = np.asarray(Image.open(trees.ALBEDO))[..., 3]
        for name in trees.TREES + trees.PLANTS:
            views = trees.TREE_VIEWS if name in trees.TREES else trees.PLANT_VIEWS
            for view in range(len(views)):
                column, row = trees.cell_of(name, view)
                size = trees.CELL
                cell = alpha[row * size:(row + 1) * size, column * size:(column + 1) * size]
                self.assertGreater((cell > 128).mean(), 0.02, (name, view))
                rim = np.concatenate([cell[:3].ravel(), cell[-3:].ravel(), cell[:, :3].ravel(), cell[:, -3:].ravel()])
                self.assertEqual(rim.max(), 0, (name, view))

    def test_the_game_names_the_kinds_in_the_order_of_the_atlas(self) -> None:
        source = (ROOT / "src/mission/tree_look.gd").read_text(encoding="utf-8")
        kinds = re.search(r"enum Kind \{([^}]*)\}", source).group(1)
        self.assertEqual([k.strip().lower() for k in kinds.split(",")], trees.TREES + trees.PLANTS)

    def test_the_shader_uses_the_frames_of_the_drawings(self) -> None:
        shader = (ROOT / "assets/env/trees/env_neu_tree.gdshader").read_text(encoding="utf-8")
        for name in ("TREE_FRAME", "PLANT_FRAME"):
            values = re.search(rf"const vec2 {name} = vec2\(([^)]*)\)", shader).group(1)
            self.assertEqual(tuple(float(v) for v in values.split(",")), getattr(trees, name))

    def test_the_ground_repeats_without_a_seam_and_keeps_its_brightness(self) -> None:
        detail = np.asarray(Image.open(ground.FOLDER / "env_neu_ground_detail.png"), dtype=float)
        for channel in range(4):
            layer = detail[..., channel]
            self.assertAlmostEqual(layer.mean() / 255.0, 0.5, delta=0.02)
            for a, b, c in ((layer[0], layer[-1], layer[1]), (layer[:, 0], layer[:, -1], layer[:, 1])):
                self.assertLess(np.abs(a - b).mean(), np.abs(a - c).mean() * 2.0 + 1.0)


if __name__ == "__main__":
    unittest.main()
