# SPDX-License-Identifier: GPL-2.0-only
"""Tests of tools/gen_blue_aircraft.py (M4-10 Blue roster): node and animation contract per role,
budgets, wingspans and that the committed files match the generator."""

from __future__ import annotations

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import check_assets  # noqa: E402
import check_silhouettes as cs  # noqa: E402
import gen_blue_aircraft as gba  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def gltf_json(glb: bytes) -> dict:
    length = struct.unpack_from("<I", glb, 12)[0]
    return json.loads(glb[20:20 + length])


def mesh_triangles(glb: bytes) -> list[int]:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "m.glb"
        path.write_bytes(glb)
        return check_assets.glb_mesh_triangles(path)


def footprint_span(glb: bytes) -> float:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "m.glb"
        path.write_bytes(glb)
        x0, _z0, x1, _z1 = cs.bounds(cs.load_footprint(path))
        return x1 - x0


class TestBlueRoster(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = gba.outputs()

    def model(self, key: str, suffix: str = "") -> bytes:
        return self.outputs[f"assets/aircraft/blue/{key}/ac_blu_{key}{suffix}.glb"]

    def test_nine_airframes_three_files_each(self) -> None:
        keys = [af.key for af in gba.AIRFRAMES]
        self.assertEqual(keys, [f"{r}_t{t}" for r in ("scout", "fighter", "bomber") for t in (1, 2, 3)])
        self.assertEqual(len(self.outputs), 27)

    def test_lod0_nodes_and_animations_per_role(self) -> None:
        for af in gba.AIRFRAMES:
            with self.subTest(af.key):
                doc = gltf_json(self.model(af.key))
                nodes = {n["name"] for n in doc["nodes"]}
                anims = {a["name"] for a in doc["animations"]}
                self.assertTrue({"Body", "GearL", "GearR", "FlapL", "FlapR", "Socket_Engine"} <= nodes)
                self.assertTrue({"gear_up", "gear_down", "flaps"} <= anims)
                props = any(e.kind == "prop" for e in af.engines)
                self.assertIn("prop_spin" if props else "exhaust_pulse", anims)
                self.assertIn("Propeller" if props else "Exhaust", nodes)
                if af.key.startswith("bomber"):
                    self.assertTrue({"BayDoorL", "BayDoorR", "Socket_Bay"} <= nodes)
                    self.assertTrue({"bay_open", "bay_close"} <= anims)
                else:
                    self.assertTrue({"Socket_Muzzle_L", "Socket_Muzzle_R"} <= nodes)
                if af.key.startswith("scout"):
                    self.assertIn("Socket_Camera", nodes)

    def test_pelicans_have_rear_turret_and_albatross_glide_bomb_pylons(self) -> None:
        for key in ("bomber_t1", "bomber_t2"):
            doc = gltf_json(self.model(key))
            by_name = {n["name"]: n for n in doc["nodes"]}
            gun_index = [n["name"] for n in doc["nodes"]].index("TurretGun")
            self.assertIn(gun_index, by_name["Turret"].get("children", []))
        names = {n["name"] for n in gltf_json(self.model("bomber_t3"))["nodes"]}
        self.assertTrue({"Socket_Pylon_1", "Socket_Pylon_2"} <= names)
        self.assertEqual(sum(1 for n in names if n.startswith("Exhaust")), 4)

    def test_missile_rails_on_jet_fighters(self) -> None:
        rails = {key: sum(1 for n in gltf_json(self.model(key))["nodes"] if n["name"].startswith("Socket_Rail_"))
                 for key in ("fighter_t1", "fighter_t2", "fighter_t3")}
        self.assertEqual(rails, {"fighter_t1": 0, "fighter_t2": 2, "fighter_t3": 4})

    def test_budgets(self) -> None:
        for af in gba.AIRFRAMES:
            with self.subTest(af.key):
                self.assertLessEqual(sum(mesh_triangles(self.model(af.key))), 2500)
                self.assertLessEqual(sum(mesh_triangles(self.model(af.key, "_lod1"))), 600)
                chunks = mesh_triangles(self.model(af.key, "_wreck"))
                self.assertTrue(2 <= len(chunks) <= 4)
                self.assertTrue(all(t <= 150 for t in chunks))
                # LOD1 is a real reduction of LOD0.
                self.assertLess(sum(mesh_triangles(self.model(af.key, "_lod1"))),
                                0.6 * sum(mesh_triangles(self.model(af.key))))

    def test_wingspan_matches_art_bible(self) -> None:
        for af in gba.AIRFRAMES:
            with self.subTest(af.key):
                self.assertAlmostEqual(footprint_span(self.model(af.key, "_lod1")), af.span, delta=0.6)

    def test_single_material(self) -> None:
        for rel, glb in self.outputs.items():
            with self.subTest(rel):
                self.assertEqual(len(gltf_json(glb)["materials"]), 1)

    def test_rest_pose_gear_is_retracted(self) -> None:
        doc = gltf_json(self.model("fighter_t1"))
        gear = next(n for n in doc["nodes"] if n["name"] == "GearL")
        # Rest rotation folds the leg 90 degrees about X.
        self.assertAlmostEqual(abs(gear["rotation"][0]), 0.7071, places=3)

    def test_committed_files_match_generator(self) -> None:
        for rel, glb in self.outputs.items():
            with self.subTest(rel):
                self.assertEqual((ROOT / rel).read_bytes(), glb)


if __name__ == "__main__":
    unittest.main()
