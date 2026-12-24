# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_drone_models.py (M4-11): Hornet, Static and recon quad within the drone budget."""

from __future__ import annotations

import json
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import check_assets  # noqa: E402
import gen_drone_models as gdm  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def nodes_and_animations(path: Path) -> tuple[list[str], list[str]]:
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    return [n["name"] for n in doc["nodes"]], [a["name"] for a in doc.get("animations", [])]


class TestDroneModels(unittest.TestCase):
    def test_models_stay_within_the_drone_budget(self) -> None:
        for rel in gdm.MODELS:
            tris = sum(check_assets.glb_mesh_triangles(ROOT / rel))
            self.assertGreater(tris, 0, rel)
            self.assertLessEqual(tris, gdm.BUDGET, rel)

    def test_committed_models_match_the_generator(self) -> None:
        for rel, build in gdm.MODELS.items():
            self.assertEqual((ROOT / rel).read_bytes(), build(), f"{rel} is stale: run tools/gen_drone_models.py")

    def test_node_contract(self) -> None:
        for rel in gdm.MODELS:
            nodes, animations = nodes_and_animations(ROOT / rel)
            self.assertIn("Body", nodes, rel)
            if "Propeller" in nodes:
                self.assertIn("prop_spin", animations, rel)
        nodes, _ = nodes_and_animations(ROOT / "assets/drones/red/hornet/dr_red_hornet.glb")
        self.assertIn("Propeller", nodes)

    def test_models_are_listed_as_generated_and_used_by_content(self) -> None:
        listing = (ROOT / "assets/generated_assets.txt").read_text(encoding="utf-8")
        content = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "content/units/drones").glob("*.tres"))
        for rel in gdm.MODELS:
            self.assertIn(rel, listing)
            self.assertIn("res://" + rel, content)


if __name__ == "__main__":
    unittest.main()
