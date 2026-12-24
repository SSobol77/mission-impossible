# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_weapon_models.py (M4-12): weapon and munition models within art-bible budgets."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import check_assets  # noqa: E402
import gen_weapon_models as gwm  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


class TestWeaponModels(unittest.TestCase):
    def test_every_model_has_a_budget_and_stays_within_it(self) -> None:
        names = {Path(rel).stem for rel in gwm.MODELS}
        self.assertEqual(names, set(gwm.BUDGETS))
        for rel in gwm.MODELS:
            path = ROOT / rel
            self.assertTrue(path.is_file(), f"{rel} not generated")
            tris = sum(check_assets.glb_mesh_triangles(path))
            self.assertGreater(tris, 0, rel)
            self.assertLessEqual(tris, gwm.BUDGETS[path.stem], rel)

    def test_committed_models_match_the_generator(self) -> None:
        for rel, build in gwm.MODELS.items():
            self.assertEqual((ROOT / rel).read_bytes(), build(), f"{rel} is stale: run tools/gen_weapon_models.py")

    def test_output_is_deterministic(self) -> None:
        for build in gwm.MODELS.values():
            self.assertEqual(build(), build())

    def test_blue_and_red_variants_differ(self) -> None:
        for kind in ("msl_ir", "msl_rdr"):
            blue = (ROOT / f"assets/weapons/blue/{kind}/wp_blu_{kind}.glb").read_bytes()
            red = (ROOT / f"assets/weapons/red/{kind}/wp_red_{kind}.glb").read_bytes()
            self.assertNotEqual(blue, red, kind)

    def test_models_are_listed_as_generated(self) -> None:
        listing = (ROOT / "assets/generated_assets.txt").read_text(encoding="utf-8")
        for rel in gwm.MODELS:
            self.assertIn(rel, listing)


if __name__ == "__main__":
    unittest.main()
