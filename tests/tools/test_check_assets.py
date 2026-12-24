# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/check_assets.py and tools/gen_palette.py."""

from __future__ import annotations

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import check_assets  # noqa: E402
import gen_palette  # noqa: E402


def make_glb(path: Path, triangles: int | list[int]) -> None:
    """Minimal binary glTF whose JSON declares one indexed triangle primitive per mesh."""
    per_mesh = triangles if isinstance(triangles, list) else [triangles]
    accessors: list[dict] = [{"count": 3, "componentType": 5126, "type": "VEC3"}]
    meshes: list[dict] = []
    for tris in per_mesh:
        accessors.append({"count": tris * 3, "componentType": 5123, "type": "SCALAR"})
        meshes.append({"primitives": [{"attributes": {"POSITION": 0}, "indices": len(accessors) - 1}]})
    doc = {"asset": {"version": "2.0"}, "accessors": accessors, "meshes": meshes}
    js = json.dumps(doc).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"glTF" + struct.pack("<II", 2, 12 + len(body)) + body)


class CheckAssetsTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        (self.root / "assets").mkdir()
        (self.root / "ASSETS_LICENSES.md").write_text("| ac_neu_cc0_plane.glb | x | y | CC0-1.0 |\n")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_failed_import_is_reported(self) -> None:
        picture = self.root / "assets/ui/ui_neu_lamp.png"
        picture.parent.mkdir(parents=True)
        picture.write_bytes(b"png")
        (self.root / "assets/generated_assets.txt").write_text("assets/ui/ui_neu_lamp.png | tool\n")
        record = picture.with_name(picture.name + ".import")
        record.write_text('[remap]\nimporter="texture"\nvalid=true\n')
        self.assertEqual(check_assets.check(self.root), [])
        record.write_text('[remap]\nimporter="texture"\nvalid=false\n')
        problems = check_assets.check(self.root)
        self.assertEqual(len(problems), 1)
        self.assertIn("A5", problems[0])

    def test_valid_asset_with_source(self) -> None:
        make_glb(self.root / "assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.glb", 2000)
        src = self.root / "source_assets/aircraft/blue/fighter_t1/ac_blu_fighter_t1.blend"
        src.parent.mkdir(parents=True)
        src.write_bytes(b"blend")
        self.assertEqual(check_assets.check(self.root), [])

    def test_bad_name(self) -> None:
        f = self.root / "assets/ui/icons/MyIcon.png"
        f.parent.mkdir(parents=True)
        f.write_bytes(b"x")
        problems = check_assets.check(self.root)
        self.assertTrue(any("A1" in p for p in problems))

    def test_bad_faction(self) -> None:
        f = self.root / "assets/ui/icons/ui_green_star.png"
        f.parent.mkdir(parents=True)
        f.write_bytes(b"x")
        self.assertTrue(any("A1 faction" in p for p in check_assets.check(self.root)))

    def test_missing_provenance(self) -> None:
        f = self.root / "assets/audio/sfx/weapons/sfx_neu_gun_light_loop.wav"
        f.parent.mkdir(parents=True)
        f.write_bytes(b"x")
        self.assertEqual(len([p for p in check_assets.check(self.root) if "A2" in p]), 1)

    def test_license_entry_counts_as_provenance(self) -> None:
        make_glb(self.root / "assets/aircraft/neutral/ac_neu_cc0_plane.glb", 100)
        self.assertEqual(check_assets.check(self.root), [])

    def test_triangle_budget_exceeded(self) -> None:
        make_glb(self.root / "assets/drones/red/hornet/dr_red_hornet.glb", 401)
        problems = check_assets.check(self.root)
        self.assertIn("A3 401 triangles exceed budget 400", " ".join(problems))

    def test_aircraft_lod1_budget(self) -> None:
        self.assertEqual(check_assets.tri_budget("aircraft/blue/scout_t1/ac_blu_scout_t1_lod1.glb"), 600)
        self.assertEqual(check_assets.tri_budget("aircraft/blue/scout_t1/ac_blu_scout_t1.glb"), 2500)
        make_glb(self.root / "assets/aircraft/neutral/ac_neu_cc0_plane_lod1.glb", 601)
        (self.root / "ASSETS_LICENSES.md").write_text("| ac_neu_cc0_plane_lod1.glb | x | y | CC0-1.0 |\n")
        self.assertIn("A3 601 triangles exceed budget 600", " ".join(check_assets.check(self.root)))

    def test_wreck_chunks(self) -> None:
        (self.root / "ASSETS_LICENSES.md").write_text("| ac_neu_cc0_plane_wreck.glb | x | y | CC0-1.0 |\n")
        wreck = self.root / "assets/aircraft/neutral/ac_neu_cc0_plane_wreck.glb"
        make_glb(wreck, [150, 120, 40])
        self.assertEqual(check_assets.check(self.root), [])
        make_glb(wreck, [151, 20])
        self.assertIn("A4 chunk 1 has 151 triangles, budget 150", " ".join(check_assets.check(self.root)))
        make_glb(wreck, [20])
        self.assertIn("A4 1 wreck chunks, expected 2-4", " ".join(check_assets.check(self.root)))
        make_glb(wreck, [20] * 5)
        self.assertIn("A4 5 wreck chunks", " ".join(check_assets.check(self.root)))

    def test_landmark_override(self) -> None:
        self.assertEqual(check_assets.tri_budget("env/border_skies/landmarks/env_neu_dam.glb"), 8000)
        self.assertEqual(check_assets.tri_budget("env/border_skies/props/env_neu_tree_a.glb"), 300)


class PaletteTest(unittest.TestCase):
    def test_doc_colours_parsed(self) -> None:
        colours = gen_palette.doc_colours()
        self.assertEqual(colours[0], (0x2D, 0x6C, 0xDF))  # Blue primary first
        self.assertIn((0xF2, 0xC2, 0x30), colours)  # objective yellow
        self.assertLessEqual(len(colours), 32)

    def test_render_is_deterministic_png(self) -> None:
        data = gen_palette.render(gen_palette.doc_colours())
        self.assertTrue(data.startswith(b"\x89PNG"))
        self.assertEqual(data, gen_palette.render(gen_palette.doc_colours()))


if __name__ == "__main__":
    unittest.main()
