# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_invalid_fixtures.py (one targeted defect per fixture, committed files fresh)."""

from __future__ import annotations

import difflib
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_invalid_fixtures as gif  # noqa: E402


class TestInvalidFixtures(unittest.TestCase):
    def test_every_rule_and_the_aircraft_check_have_a_fixture(self) -> None:
        names = {path.split("/")[0] for path in gif.fixtures()}
        for rule in ("rule1", "rule2", "rule3", "rule4", "rule5"):
            self.assertTrue(any(n.startswith(rule) for n in names), rule)
        self.assertIn("aircraft_invalid", names)

    def test_each_fixture_changes_only_its_defect_and_the_id(self) -> None:
        template = gif.TEMPLATE.read_text(encoding="utf-8").splitlines()
        fighter = gif.FIGHTER.read_text(encoding="utf-8").splitlines()
        for rel, body in gif.fixtures().items():
            source = fighter if rel.startswith("aircraft") else template
            changed = [
                line for line in difflib.ndiff(source, body.splitlines()) if line.startswith("+ ")
            ]
            # One id line plus one defect line.
            self.assertEqual(len(changed), 2, f"{rel}: {changed}")

    def test_committed_fixtures_are_up_to_date(self) -> None:
        for rel, body in gif.fixtures().items():
            self.assertEqual((gif.OUT / rel).read_text(encoding="utf-8"), body, rel)


if __name__ == "__main__":
    unittest.main()
