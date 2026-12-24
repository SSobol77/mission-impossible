# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Validate actual scene bindings and glTF contracts without starting the renderer."""
import itertools
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
import check_silhouettes as silhouettes
from sky_art import ROLES, SPANS


class SkyArtTests(unittest.TestCase):
    def test_bindings(self):
        for team, role, tier in itertools.product(SPANS, ROLES, (1, 2, 3)):
            stem = f'{role}_t{tier}'
            data = (ROOT / f'content/aircraft/{team}_{stem}.tres').read_text()
            # The Blue T1 fighter has a third-party model (M8-16, ASSETS_LICENSES.md).
            model = f'{stem}_la' if (team, stem) == ('blue', 'fighter_t1') else stem
            path = f'assets/aircraft/{team}/{model}/ac_{team[:3]}_{model}.glb'
            key = re.search(r'model_scene = ExtResource\("([^"]+)"\)', data)[1]
            self.assertIn(f'path="res://{path}" id="{key}"', data)
            buf = (ROOT / path).read_bytes()
            doc = json.loads(buf[20:20+int.from_bytes(buf[12:16], 'little')])
            self.assertEqual(len(doc['materials']), 1)
            props = [i for i,n in enumerate(doc['nodes']) if n['name'].startswith('Propeller')]
            expected = 0 if tier == 3 or (tier == 2 and role == 'fighter') else 1
            if tier < 3 and role == 'bomber':
                expected = 4 if team == 'red' and tier == 2 else 2
            if (team, role, tier) == ('red','scout',2):
                expected = 2
            self.assertEqual(len(props), expected, path)
            if props:
                spin = doc['animations'][0]
                self.assertEqual(spin['name'], 'prop_spin')
                self.assertEqual([c['target']['node'] for c in spin['channels']], props)

    def test_same_team_roles_at_equal_screen_size(self):
        for team, tier in itertools.product(SPANS, (1, 2, 3)):
            masks = []
            for role in ROLES:
                path = next((ROOT / f'assets/aircraft/{team}/{role}_t{tier}').glob('*.glb'))
                tris = silhouettes.load_footprint(path)
                masks.append(silhouettes.pair_masks(tris, tris)[0])
            for a,b in itertools.combinations(masks, 2):
                self.assertLess(silhouettes.iou(a,b), .8, (team,tier))

    def test_wing_shell_has_one_cap_and_smooth_unit_normals(self):
        import math
        import gen_placeholder_models as g
        from sky_art import wing_shell

        for side in (-1, 1):
            def section(f):
                return (side*f, 0, 0), (side*f, 0, 1), .2
            mesh = g.Mesh()
            wing_shell(g, mesh, section, [0, .5, 1], [20, 19], 19, side)
            self.assertEqual(mesh.triangle_count(), 28)
            for normal in mesh.normals:
                self.assertAlmostEqual(math.hypot(*normal), 1.0, places=5)
            self.assertTrue(all(n[0]*side > .99 for n in mesh.normals[-12:]))
            for i in range(0, len(mesh.positions), 3):
                xs = [p[0] for p in mesh.positions[i:i+3]]
                self.assertFalse(all(abs(x) == .5 for x in xs))

    def test_tree_budget_and_material(self):
        import gen_test_map as terrain
        import gen_placeholder_models as g
        tree = terrain.poplar()
        self.assertLessEqual(tree.triangle_count(), 48)
        self.assertEqual(set(tree.uvs), {g.palette_uv(29), g.palette_uv(31)})
        self.assertGreater(max(p[1] for p in tree.positions), 12.0)
        self.assertLess(min(p[1] for p in tree.positions), 0.0)

    def test_map_lighting_is_consistent_across_missions(self):
        for mission in ('test_flight', 'm00', 'm01', 'm02', 'm03'):
            scene = (ROOT / 'content/missions' / mission / 'map.tscn').read_text()
            self.assertIn('tonemap_mode = 3\n', scene)
            self.assertIn('light_color = Color(1, 0.904, 0.755, 1)', scene)
            self.assertIn('shadow_enabled = true', scene)
            self.assertIn('fog_depth_begin = 640.0', scene)
