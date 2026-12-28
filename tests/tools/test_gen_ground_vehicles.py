# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_ground_vehicles.py (M8-65, M8-67): the committed vehicles keep their contract and are all named."""

from __future__ import annotations

import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_ground_vehicles as ggv  # noqa: E402


class TestGroundVehicles(unittest.TestCase):
    def test_the_committed_files_are_fine(self) -> None:
        self.assertEqual(ggv.problems(), [])
        self.assertEqual(len(ggv.VEHICLES), 15)

    def test_every_vehicle_is_named_in_the_licence_list(self) -> None:
        listed = (ROOT / "ASSETS_LICENSES.md").read_text(encoding="utf-8")
        for kind in ggv.VEHICLES:
            for suffix in ("", "_lod1"):
                self.assertIn(f"assets/ground/vehicles/{kind}/gu_neu_{kind}{suffix}.glb", listed)

    def test_a_missing_file_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            shutil.copytree(ROOT / "assets/ground/vehicles", root / "assets/ground/vehicles")
            self.assertEqual(ggv.problems(root), [])
            (root / "assets/ground/vehicles/truck/gu_neu_truck_lod1.glb").unlink()
            self.assertEqual(len(ggv.problems(root)), 1)


if __name__ == "__main__":
    unittest.main()
