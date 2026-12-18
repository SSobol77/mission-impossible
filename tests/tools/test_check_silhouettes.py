# SPDX-License-Identifier: GPL-2.0-only
"""Tests of tools/check_silhouettes.py (M4-07 greyscale silhouette check at 48 px)."""

from __future__ import annotations

import math
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import check_silhouettes as cs  # noqa: E402
import gen_placeholder_models as gpm  # noqa: E402


def footprint_of(glb: bytes) -> list[cs.Tri]:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "m.glb"
        path.write_bytes(glb)
        return cs.load_footprint(path)


class TestSilhouettes(unittest.TestCase):
    def test_committed_red_models_differ_from_blue(self) -> None:
        for red_rel, blue_rel in cs.PAIRS:
            red, blue = cs.pair_masks(cs.load_footprint(cs.ROOT / red_rel), cs.load_footprint(cs.ROOT / blue_rel))
            with self.subTest(red=red_rel):
                self.assertLess(cs.iou(red, blue), cs.MAX_IOU)
                # Each silhouette is substantial at 48 px, not a speck.
                self.assertGreater(red.count(), 60)
                self.assertGreater(blue.count(), 60)

    def test_reskinned_airframe_fails(self) -> None:
        # The pre-M4-07 Red fighter was the Blue airframe in Red colours: the colours (palette UVs) do
        # not enter the footprint, so a re-skinned airframe is identical.
        body, prop, origin = gpm.build_red_fighter_t1()
        blue = footprint_of(gpm.build_glb("x", [gpm.Part("Body", body), gpm.Part("Propeller", prop, origin)]))
        reskin = footprint_of(gpm.build_glb("y", [gpm.Part("Body", body), gpm.Part("Propeller", prop, origin)]))
        a, b = cs.pair_masks(reskin, blue)
        self.assertEqual(cs.iou(a, b), 1.0)

    def test_node_rotation_and_hierarchy_are_applied(self) -> None:
        # A 1 x 4 m plank hinged at x = 2 and rotated 90 degrees about Y lies along X, not Z.
        plank = gpm.Mesh()
        gpm.box(plank, (-0.5, 0.0, -2.0), (0.5, 0.1, 2.0), gpm.METAL_DARK)
        half = math.sqrt(0.5)
        glb = gpm.build_glb("h", [gpm.Part("Root", None, (2.0, 0.0, 0.0)),
                                  gpm.Part("Plank", plank, (0.0, 0.0, 0.0), parent="Root",
                                           rotation=(0.0, half, 0.0, half))])
        x0, z0, x1, z1 = cs.bounds(footprint_of(glb))
        self.assertAlmostEqual(x0, 0.0, places=4)
        self.assertAlmostEqual(x1, 4.0, places=4)
        self.assertAlmostEqual(z1 - z0, 1.0, places=4)

    def test_rasterised_box_covers_its_area(self) -> None:
        mesh = gpm.Mesh()
        gpm.box(mesh, (-2.0, 0.0, -4.0), (2.0, 1.0, 4.0), gpm.METAL_DARK)
        tris = footprint_of(gpm.build_glb("box", [gpm.Part("Hull", mesh)]))
        mask = cs.rasterise(tris, 8.0 / (cs.SIZE_PX - 2))
        # 4 x 8 m box at 46 px per 8 m: 23 x 46 px, centred.
        self.assertAlmostEqual(mask.count(), 23 * 46, delta=2 * (23 + 46))

    def test_sheet_is_a_valid_png(self) -> None:
        mesh = gpm.Mesh()
        gpm.box(mesh, (-1.0, 0.0, -1.0), (1.0, 1.0, 1.0), gpm.METAL_DARK)
        tris = footprint_of(gpm.build_glb("box", [gpm.Part("Hull", mesh)]))
        masks = cs.pair_masks(tris, tris)
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "sheet.png"
            cs.write_sheet(out, [masks])
            self.assertEqual(out.read_bytes()[:8], b"\x89PNG\r\n\x1a\n")


if __name__ == "__main__":
    unittest.main()
