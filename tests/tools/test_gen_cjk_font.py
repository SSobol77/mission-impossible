# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/gen_cjk_font.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import gen_cjk_font  # noqa: E402


class GenCjkFontTest(unittest.TestCase):
    def test_committed_subset_covers_every_language_file(self) -> None:
        self.assertEqual(gen_cjk_font.check(), [])

    def test_gb2312_level1_has_3755_hanzi(self) -> None:
        chars = gen_cjk_font.gb2312_level1()
        self.assertEqual(len(chars), 3755)
        self.assertIn(ord("啊"), chars)
        self.assertIn(ord("座"), chars)
        self.assertTrue(all(0x4E00 <= c <= 0x9FFF for c in chars))

    def test_needed_chars_exclude_what_inter_draws(self) -> None:
        needed = gen_cjk_font.needed_codepoints()
        self.assertNotIn(ord("A"), needed)
        self.assertNotIn(ord("ł"), needed)
        self.assertNotIn(ord("Ж"), needed)
        self.assertIn(ord("战"), needed)

    def test_subset_includes_punctuation_ranges(self) -> None:
        points = gen_cjk_font.subset_codepoints()
        self.assertIn(0x3002, points)  # 。
        self.assertIn(0xFF0C, points)  # ，


if __name__ == "__main__":
    unittest.main()
