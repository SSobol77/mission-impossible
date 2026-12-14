# SPDX-License-Identifier: GPL-2.0-only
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
            path = f'assets/aircraft/{team}/{stem}/ac_{team[:3]}_{stem}.glb'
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
