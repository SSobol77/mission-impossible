# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/check_silhouettes.py (M4-07 greyscale silhouette check at 48 px)."""

from __future__ import annotations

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
        # The pre-M4-07 Red fighter was the Blue airframe in Red colours: identical silhouette.
        blue = footprint_of(gpm.blue_fighter_t1_glb())
        body, prop, origin = gpm.build_blue_fighter_t1(gpm.RED_PRIMARY, gpm.RED_ACCENT, gpm.RED_DARK)
        reskin = footprint_of(gpm.build_glb("x", [gpm.Part("Body", body), gpm.Part("Propeller", prop, origin)]))
        a, b = cs.pair_masks(reskin, blue)
        self.assertEqual(cs.iou(a, b), 1.0)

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
