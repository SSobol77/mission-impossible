# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/check_ui_theme.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import check_ui_theme  # noqa: E402


class CheckUiThemeTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> None:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def test_variations_and_comments_pass(self) -> None:
        self.write("src/ui/a.gd", 'extends Label\nfunc _ready() -> void:\n\ttheme_type_variation = &"HudLabel"\n'
                   "\t# add_theme_font_size_override(&\"font_size\", 3) in a comment is fine\n")
        self.write("src/ui/a.tscn", '[node name="A" type="Label"]\ntheme_type_variation = &"HudLabel"\n')
        self.assertEqual(check_ui_theme.check(self.root), [])

    def test_gd_override_is_reported(self) -> None:
        self.write("src/ui/b.gd", 'extends Label\nfunc _ready() -> void:\n\tadd_theme_font_size_override(&"font_size", 30)\n')
        self.assertEqual(
            check_ui_theme.check(self.root),
            ["src/ui/b.gd:3: T1 per-control theme override 'font_size'; use a theme type variation"],
        )

    def test_tscn_override_is_reported(self) -> None:
        self.write("src/ui/c.tscn", '[node name="C" type="Label"]\ntheme_override_font_sizes/font_size = 22\n')
        self.assertEqual(
            check_ui_theme.check(self.root),
            ["src/ui/c.tscn:2: T1 per-control theme override 'font_size'; use a theme type variation"],
        )

    def test_documented_exception_passes(self) -> None:
        self.write("src/ui/hud/mission_hud.gd", 'func x() -> void:\n\t_safe.add_theme_constant_override(&"margin_left", 3)\n')
        self.assertEqual(check_ui_theme.check(self.root), [])

    def test_repository_passes(self) -> None:
        self.assertEqual(check_ui_theme.check(Path(__file__).resolve().parents[2]), [])


if __name__ == "__main__":
    unittest.main()
