# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_border_kit.py (Border Skies kit budgets, Act I map layout, landmark visibility)."""

from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_border_kit as kit  # noqa: E402
import gen_test_map as gtm  # noqa: E402

# Mission layouts, docs/assets/15-mission-maps.md §3.
EXPECTED_LIGHTING = {"m00": "day_clear", "m01": "day_clear", "m02": "day_clear", "m03": "day_clear",
                     "m04": "day_overcast", "m05": "dusk"}


class BorderKitTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.world = kit.world_layout()
        cls.specs = kit.map_specs()

    def test_kit_has_at_least_fifteen_props_within_budget(self) -> None:
        self.assertGreaterEqual(len(kit.PROPS), 15)
        self.assertEqual(len({stem for _, stem, _ in kit.PROPS}), len(kit.PROPS))
        for kind, _stem, builder in kit.PROPS:
            tris = builder().triangle_count()  # type: ignore[operator]
            self.assertGreater(tris, 0, kind)
            self.assertLessEqual(tris, 300, kind)  # art bible §8

    def test_landmarks_and_structures_within_budget(self) -> None:
        for mesh in (kit.castle_hill(), kit.church(), kit.gas_holder(), kit.gate_bridge(8.0, False),
                     kit.gate_bridge(11.0, True)):
            self.assertLessEqual(mesh.triangle_count(), 8000)
        for faction in kit.FACTIONS.values():
            for destroyed in (False, True):
                self.assertLessEqual(kit.depot(faction, destroyed).triangle_count(), 3000)
                hall, chimney = kit.factory(faction, destroyed)
                extra = chimney.triangle_count() if chimney is not None else 0
                self.assertLessEqual(hall.triangle_count() + extra, 3000)
                self.assertLessEqual(kit.airfield(faction, destroyed).triangle_count(), 3000)

    def test_every_prop_kind_is_placed_on_land(self) -> None:
        for kind, _stem, _builder in kit.PROPS:
            self.assertGreater(len(self.world[kind]), 0, kind)
            for x, y, z, _yaw, scale in self.world[kind]:
                self.assertGreater(abs(x - gtm.river_x(z)), 60.0, kind)
                self.assertAlmostEqual(y, kit.terrain_y(x, z), places=6)
                self.assertGreater(scale, 0.0)

    def test_buildings_keep_off_the_roads(self) -> None:
        for kind in ("farmhouses", "barns", "silos", "windmills"):
            for x, _y, z, _yaw, _scale in self.world[kind]:
                self.assertGreater(kit.road_distance(x, z), 10.0, kind)

    def test_terrain_y_matches_mesh_vertices_and_stays_near_the_analytic_height(self) -> None:
        for x, z in ((-1000.0, -1000.0), (0.0, 0.0), (650.0, 1200.0)):
            self.assertAlmostEqual(kit.terrain_y(x, z), gtm.height(x, z), places=6)  # on a vertex
        worst = max(abs(kit.terrain_y(x + 13.0, z + 29.0) - gtm.height(x + 13.0, z + 29.0))
                    for x in range(-2000, 2000, 150) for z in range(-2000, 2000, 150))
        self.assertLess(worst, 4.0)

    def test_maps_cover_act_one_with_the_documented_lighting(self) -> None:
        self.assertEqual({spec.mission: spec.lighting for spec in self.specs}, EXPECTED_LIGHTING)
        for spec in self.specs:
            self.assertIn(spec.lighting, kit.LIGHTING)
            self.assertEqual(spec.landmark.node, "Landmark")

    def test_landmark_is_visible_from_high_band_anywhere(self) -> None:
        # docs/assets/15-mission-maps.md §5: inside the fog range and at least 8 px tall at 1080p.
        for spec in self.specs:
            report = kit.landmark_report(spec)
            self.assertLessEqual(report["distance_m"], report["fog_end_m"], spec.mission)
            self.assertGreaterEqual(report["height_px"], kit.MIN_LANDMARK_PX, spec.mission)

    def test_props_keep_clear_of_landmarks_and_objective_sites(self) -> None:
        for spec in self.specs:
            placed = kit.map_instances(spec, self.world)
            keep_out = [(s.x, s.z, s.clearance) for s in [spec.landmark, *spec.scenery]]
            keep_out += kit.marker_clearances(spec.markers)
            for items in placed.values():
                for x, _y, z, _yaw, _scale in items:
                    for cx, cz, r in keep_out:
                        self.assertGreater(math.hypot(x - cx, z - cz), r, spec.mission)

    def test_bridges_span_the_river_with_the_deck_above_both_banks(self) -> None:
        for site in (kit.FORD_BRIDGE, kit.BRIDGEHEAD_BRIDGE):
            x, z, yaw_deg, deck_y = site
            self.assertAlmostEqual(x, gtm.river_x(z), places=6)
            yaw = math.radians(yaw_deg)
            for side in (-1.0, 1.0):
                ex, ez = x + side * 75.0 * math.cos(yaw), z - side * 75.0 * math.sin(yaw)
                self.assertLess(kit.terrain_y(ex, ez), gtm.WATER_Y + deck_y)
            # The deck axis is perpendicular to the river direction (river_slope, 1).
            dot = math.cos(yaw) * kit.river_slope(z) + (-math.sin(yaw)) * 1.0
            self.assertAlmostEqual(dot, 0.0, places=6)

    def test_maps_keep_the_mission_markers(self) -> None:
        for spec in self.specs:
            scene = kit.map_scene(spec, kit.map_instances(spec, self.world))
            for marker in spec.markers:
                self.assertIn(f'marker_id = &"{marker[2]}"', scene)
            self.assertIn('metadata/biome = "border_skies"', scene)
            self.assertIn(f'metadata/lighting = "{spec.lighting}"', scene)
            self.assertEqual(scene.count("type=\"MultiMeshInstance3D\""), len(kit.PROPS))

    def test_outputs_are_stable(self) -> None:
        self.assertEqual(kit.outputs(), kit.outputs())


if __name__ == "__main__":
    unittest.main()
