# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/gen_store_pages.py (M8-08): Skies of Clans legal web pages."""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import gen_store_pages  # noqa: E402


class StorePagesTest(unittest.TestCase):
    def test_committed_pages_match_their_sources(self) -> None:
        self.assertEqual(gen_store_pages.main(["--check"]), 0)

    def test_pages_are_self_contained(self) -> None:
        for path, content in gen_store_pages.build().items():
            with self.subTest(page=path.name):
                self.assertNotIn("<script", content)
                self.assertNotIn("<img", content)
                self.assertNotIn("@import", content)
                self.assertNotRegex(content, r'<link (?!rel="canonical")')
                self.assertNotRegex(content, r"src=")

    def test_each_language_is_a_section_with_its_lang(self) -> None:
        for content in gen_store_pages.build().values():
            self.assertIn('<section id="en" lang="en">', content)
            self.assertIn('<section id="pl" lang="pl">', content)
            self.assertIn("contact@glaeron.com", content)

    def test_review_comments_are_not_published(self) -> None:
        terms = gen_store_pages.render(gen_store_pages.PAGES[1], (gen_store_pages.STORE / "terms-of-use.md").read_text())
        self.assertNotIn("counsel review", terms)
        self.assertIn("© 2027 Glaeron LLC. All rights reserved.", terms)

    def test_no_markdown_left_in_the_html(self) -> None:
        for content in gen_store_pages.build().values():
            text = re.sub(r"<(style|code)>.*?</\1>", "", content, flags=re.DOTALL)
            self.assertNotRegex(text, r"\*\*|\]\(|(?<![\w/])_\w")

    def test_inline_rendering(self) -> None:
        self.assertEqual(
            gen_store_pages.inline("**A** _b_ `c_d` <https://x.y/z> [e](mailto:f@g.h)"),
            '<strong>A</strong> <em>b</em> <code>c_d</code> <a href="https://x.y/z">https://x.y/z</a> '
            '<a href="mailto:f@g.h">e</a>',
        )

    def test_unsupported_markdown_is_an_error(self) -> None:
        page = gen_store_pages.PAGES[0]
        for source in (
            "# T\n\n## English\n\n### Sub\n\n## Polski\n\nx\n",
            "# T\n\n## English\n\n[rel](privacy.md)\n\n## Polski\n\nx\n",
            "# T\n\n## English\n\nx\n",
            "# T\n\n## Deutsch\n\nx\n",
        ):
            with self.subTest(source=source), self.assertRaises(gen_store_pages.PageError):
                gen_store_pages.render(page, source)


if __name__ == "__main__":
    unittest.main()
