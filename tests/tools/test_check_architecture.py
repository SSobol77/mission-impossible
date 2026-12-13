# SPDX-License-Identifier: GPL-2.0-only
"""Unit tests for tools/check_architecture.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import check_architecture  # noqa: E402


class CheckArchitectureTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> None:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def test_clean_tree_passes(self) -> None:
        self.write("src/core/rng.gd", "extends Node\nfunc x() -> void:\n\tseed(1)\n")
        self.write("src/input/touch.gd", "extends Node\nfunc x() -> bool:\n\treturn Input.is_action_pressed('a')\n")
        self.write("src/flight/model.gd", "class_name FlightModel\nfunc x(g: RandomNumberGenerator) -> int:\n"
                   "\treturn g.randi()  # randi() in comment is fine\n")
        self.assertEqual(check_architecture.check(self.root), [])

    def test_global_random_outside_rng(self) -> None:
        self.write("src/combat/gun.gd", "extends Node\nfunc x() -> float:\n\treturn randf()\n")
        self.assertEqual(check_architecture.check(self.root), ["src/combat/gun.gd:3: R5 global randf() - use Rng.stream(...)"])

    def test_input_outside_allowed(self) -> None:
        self.write("src/flight/model.gd", "extends Node\nvar a: bool = Input.is_key_pressed(KEY_A)\n")
        problems = check_architecture.check(self.root)
        self.assertEqual(len(problems), 1)
        self.assertIn("src/flight/model.gd:2: R3", problems[0])

    def test_core_depends_on_gameplay(self) -> None:
        self.write("src/flight/model.gd", "class_name FlightModel\nextends Node\n")
        self.write("src/core/router.gd", "extends Node\nconst P: String = 'res://src/ui/hud.tscn'\n"
                   "var m: FlightModel\n")
        problems = check_architecture.check(self.root)
        self.assertEqual(len(problems), 2)
        self.assertTrue(problems[0].startswith("src/core/router.gd:2: R1"))
        self.assertTrue(problems[1].startswith("src/core/router.gd:3: R1 core references FlightModel"))

    def test_hash_inside_string_is_not_comment(self) -> None:
        self.write("src/ai/x.gd", "extends Node\nvar s: String = '#' + str(randi())\n")
        self.assertEqual(len(check_architecture.check(self.root)), 1)


if __name__ == "__main__":
    unittest.main()
