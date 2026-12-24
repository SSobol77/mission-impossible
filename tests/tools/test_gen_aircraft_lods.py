# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_aircraft_lods.py (M4-10): LOD1 and wreck chunks derived from every LOD0."""

from __future__ import annotations

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import check_assets  # noqa: E402
import gen_aircraft_lods as gal  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def doc_of(glb: bytes) -> dict:
    length = struct.unpack_from("<I", glb, 12)[0]
    return json.loads(glb[20:20 + length])


def per_mesh(glb: bytes) -> list[int]:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "m.glb"
        path.write_bytes(glb)
        return check_assets.glb_mesh_triangles(path)


def span(glb: bytes) -> float:
    doc = doc_of(glb)
    body = next(i for i, n in enumerate(doc["nodes"]) if n["name"] == "Body")
    acc = doc["accessors"][doc["meshes"][doc["nodes"][body]["mesh"]]["primitives"][0]["attributes"]["POSITION"]]
    return acc["max"][0] - acc["min"][0]


class TestAircraftLods(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = gal.outputs()

    def lod0(self, rel: str) -> bytes:
        return (ROOT / rel.replace("_lod1", "").replace("_wreck", "")).read_bytes()

    def test_every_aircraft_gets_lod1_and_wreck(self) -> None:
        self.assertEqual(len(self.outputs), 36)
        for team, tm in gal.TEAMS:
            for role in gal.ROLES:
                for tier in (1, 2, 3):
                    stem = f"assets/aircraft/{team}/{role}_t{tier}/ac_{tm}_{role}_t{tier}"
                    self.assertIn(stem + "_lod1.glb", self.outputs)
                    self.assertIn(stem + "_wreck.glb", self.outputs)

    def test_lod1_budget_nodes_and_span(self) -> None:
        for rel, glb in self.outputs.items():
            if not rel.endswith("_lod1.glb"):
                continue
            with self.subTest(rel):
                self.assertLessEqual(sum(per_mesh(glb)), gal.LOD1_BUDGET)
                lod0 = self.lod0(rel)
                names0 = [n["name"] for n in doc_of(lod0)["nodes"][1:]]
                names1 = [n["name"] for n in doc_of(glb)["nodes"][1:]]
                self.assertEqual(names1, names0)
                anims0 = [a["name"] for a in doc_of(lod0).get("animations", [])]
                self.assertEqual([a["name"] for a in doc_of(glb).get("animations", [])], anims0)
                # The silhouette keeps its wingspan within a few per cent.
                self.assertAlmostEqual(span(glb), span(lod0), delta=0.05 * span(lod0))

    def test_wreck_chunks_budget_charred_and_centred(self) -> None:
        for rel, glb in self.outputs.items():
            if not rel.endswith("_wreck.glb"):
                continue
            with self.subTest(rel):
                counts = per_mesh(glb)
                self.assertTrue(2 <= len(counts) <= 4)
                self.assertTrue(all(0 < c <= gal.CHUNK_BUDGET for c in counts))
                doc = doc_of(glb)
                self.assertEqual([n["name"] for n in doc["nodes"][1:]], [f"Chunk{i + 1}" for i in range(len(counts))])
                for mesh in doc["meshes"]:
                    pos = doc["accessors"][mesh["primitives"][0]["attributes"]["POSITION"]]
                    binary = glb[20 + struct.unpack_from("<I", glb, 12)[0] + 8:]
                    vs = [v[1] for v in gal.read_accessor(doc, binary, mesh["primitives"][0]["attributes"]["TEXCOORD_0"])]
                    # Centred on its node: the bounds straddle the origin.
                    for k in range(3):
                        self.assertAlmostEqual(pos["min"][k] + pos["max"][k], 0.0, delta=0.01)
                    # Charred rows 12-13 of 16: v in [0.75, 0.875].
                    self.assertGreaterEqual(min(vs), 0.75)
                    self.assertLessEqual(max(vs), 0.875)

    def test_cluster_drops_collapsed_triangles_and_keeps_two_sided_faces(self) -> None:
        uv = (0.5, 0.5)
        up = ((0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0), uv)
        down = ((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0), uv)
        sliver = ((0.0, 0.0, 0.0), (0.01, 0.0, 0.0), (0.0, 0.0, 1.0), uv)
        self.assertEqual(len(gal.cluster([up, down, sliver], 0.5)), 2)
        self.assertEqual(len(gal.cluster([up, up], 0.5)), 1)
        self.assertEqual(len(gal.cluster([up], 2.0)), 0)

    def test_simplify_meets_budget(self) -> None:
        uv = (0.5, 0.5)
        tris = [((x, 0.0, z), (x + 0.1, 0.0, z), (x, 0.0, z + 0.1), uv) for x in range(20) for z in range(20)]
        self.assertLessEqual(len(gal.simplify(tris, 100)), 100)
        self.assertEqual(len(gal.simplify(tris, 1000)), 400)

    def test_committed_files_match_generator(self) -> None:
        for rel, glb in self.outputs.items():
            with self.subTest(rel):
                self.assertEqual((ROOT / rel).read_bytes(), glb)


if __name__ == "__main__":
    unittest.main()
