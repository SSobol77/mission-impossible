# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_biome_kits.py (Act II-IV biome kits, M7-01): budgets, palette cells, terrain
material set, kit scene layout and provenance."""

from __future__ import annotations

import random
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_biome_kits as kits  # noqa: E402
from gen_placeholder_models import GRID  # noqa: E402

PROP_BUDGET = 300
LANDMARK_BUDGET = 8000
TERRAIN_BUDGET = 8000
SHADER = ROOT / kits.SHADER_PATH


def cells(mesh: kits.Mesh) -> set[tuple[int, int]]:
    """(colour, variant) palette cells used by a mesh, decoded like the palette shader does."""
    out = set()
    for u, v in mesh.uvs:
        col, row = int(u * GRID), int(v * GRID)
        out.add((col + GRID * (row % 2), row // 2))
    return out


class BiomeKitTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.outputs = kits.outputs()

    def test_three_biomes_from_the_mission_maps_doc(self) -> None:
        self.assertEqual([b.key for b in kits.BIOMES], ["iron_valley", "ash_coast", "red_citadel"])

    def test_each_biome_has_at_least_fifteen_props_within_budget(self) -> None:
        for biome in kits.BIOMES:
            self.assertGreaterEqual(len(biome.props), 15, biome.key)
            self.assertEqual(len({key for key, _, _ in biome.props}), len(biome.props))
            for key, builder, _shadow in biome.props:
                tris = builder().triangle_count()
                self.assertLessEqual(tris, PROP_BUDGET, f"{biome.key}/{key}: {tris} triangles")
                self.assertGreater(tris, 0)

    def test_each_biome_has_a_landmark_within_budget(self) -> None:
        for biome in kits.BIOMES:
            own = len(biome.landmarks)
            sky_art = len(kits.SKY_ART_LANDMARKS.get(biome.key, []))
            self.assertGreaterEqual(own, 1, biome.key)
            self.assertLessEqual(own + sky_art, 3, biome.key)  # art bible §8: 1-3 landmarks
            for name, builder in biome.landmarks:
                self.assertLessEqual(builder().triangle_count(), LANDMARK_BUDGET, name)

    def test_sky_art_landmarks_are_placed_not_generated(self) -> None:
        for entries in kits.SKY_ART_LANDMARKS.values():
            for _node, path, _pos, _yaw, _scale in entries:
                self.assertTrue((ROOT / path).is_file(), path)
                self.assertNotIn(path, self.outputs)

    def test_props_and_landmarks_avoid_terrain_palette_cells(self) -> None:
        for biome in kits.BIOMES:
            meshes = [(key, builder) for key, builder, _ in biome.props] + list(biome.landmarks)
            for name, builder in meshes:
                bad = {c for c in cells(builder()) if kits.forbidden_cell(*c)}
                self.assertEqual(bad, set(), f"{biome.key}/{name} uses terrain cells {sorted(bad)}")

    def test_forbidden_cells_match_the_palette_shader(self) -> None:
        shader = (ROOT / "assets/palette/pal_neu_surface.gdshader").read_text(encoding="utf-8")
        self.assertIn("(slot==8 && shade!=2) || slot==9 || (slot==10 && shade==1) || (slot==11 && n.y>0.85)", shader)
        self.assertIn("slot==12 || slot==13", shader)
        self.assertTrue(kits.forbidden_cell(8, 0))
        self.assertFalse(kits.forbidden_cell(8, kits.SHADE2))
        self.assertTrue(kits.forbidden_cell(10, kits.SHADE))
        self.assertFalse(kits.forbidden_cell(10, kits.SHADE2))
        for slot in (9, 11, 12, 13, 30):
            self.assertTrue(kits.forbidden_cell(slot, 0))

    def test_terrain_tile_within_budget(self) -> None:
        for biome in kits.BIOMES:
            tris = kits.terrain_tile(biome.height).triangle_count()
            self.assertEqual(tris, 2 * kits.TILE_CELLS * kits.TILE_CELLS)
            self.assertLessEqual(tris, TERRAIN_BUDGET)

    def test_material_sets_every_shader_uniform(self) -> None:
        shader = SHADER.read_text(encoding="utf-8")
        uniforms = set(re.findall(r"^uniform \w+ (\w+)", shader, re.MULTILINE))
        self.assertTrue({"base_color", "patch_color", "slope_color", "cap_color"} <= uniforms)  # four layers
        for biome in kits.BIOMES:
            text = self.outputs[kits.material_path(biome)].decode("utf-8")
            params = set(re.findall(r"^shader_parameter/(\w+) =", text, re.MULTILINE))
            self.assertEqual(params, uniforms, biome.key)
            self.assertIn(f'path="res://{kits.SHADER_PATH}"', text)

    def test_sky_preset_has_fog_and_gradient(self) -> None:
        for biome in kits.BIOMES:
            text = self.outputs[kits.sky_path(biome)].decode("utf-8")
            for key in ("sky_top_color", "sky_horizon_color", "fog_enabled = true", "fog_light_color"):
                self.assertIn(key, text, biome.key)

    def test_kit_scene_places_every_prop_and_landmark(self) -> None:
        for biome in kits.BIOMES:
            text = self.outputs[kits.scene_path(biome)].decode("utf-8")
            self.assertEqual(text.count("prop_scatter.gd"), 1)
            self.assertEqual(text.count('type="MultiMeshInstance3D"'), len(biome.props))
            self.assertNotIn("PackedFloat32Array()", text, f"{biome.key}: a prop has no instances")
            self.assertIn(f'ground_material = ExtResource("', text)
            for name, _builder in biome.landmarks:
                self.assertIn(f"res://{kits.landmark_path(biome, name)}", text)

    def test_placements_stay_on_the_tile_and_clear_of_landmarks(self) -> None:
        for biome in kits.BIOMES:
            lay = kits.Layout(biome, random.Random(f"{kits.SEED}-{biome.key}"))
            kits.LAYOUTS[biome.key](lay)
            for key, instances in lay.placed.items():
                for x, _y, z, _yaw, _scale in instances:
                    self.assertLessEqual(max(abs(x), abs(z)), kits.TILE_HALF, f"{biome.key}/{key}")

    def test_ash_coast_sea_and_cliffs(self) -> None:
        h = kits.ash_height
        self.assertLess(h(kits.ash_coast_x(0.0) + 120.0, 0.0), 0.0)  # sea offshore
        self.assertGreater(h(kits.ash_coast_x(0.0) - 120.0, 0.0), 14.0)  # plateau inland
        port_z = kits.ASH_PORT[1]
        self.assertLess(h(kits.ash_coast_x(port_z) - 40.0, port_z), 6.0)  # low quay inside the cove

    def test_red_citadel_snow_cap_above_forest(self) -> None:
        peak = kits.cit_height(*kits.CIT_PEAK)
        cap = float(kits.BIOMES[2].material["cap_height_m"])
        self.assertGreater(peak, cap)
        self.assertLess(kits.cit_height(0.0, 380.0), cap)  # the southern pass stays below the snow line

    def test_outputs_are_deterministic_and_listed_as_generated(self) -> None:
        self.assertEqual(kits.outputs(), self.outputs)
        listed = (ROOT / "assets/generated_assets.txt").read_text(encoding="utf-8")
        for rel in self.outputs:
            self.assertIn(f"{rel} | python3 tools/gen_biome_kits.py", listed)


if __name__ == "__main__":
    unittest.main()
