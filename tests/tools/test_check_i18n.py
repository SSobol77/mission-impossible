# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/check_i18n.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import check_i18n  # noqa: E402

EN = {"locale": "en", "name": "English", "strings": {"MENU_PLAY": "Play", "SCORE": "Score %d (%s)", "HI": "Hi {name}"}}


class CheckI18nTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.write("en", EN)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, stem: str, data: object) -> None:
        text = data if isinstance(data, str) else json.dumps(data, ensure_ascii=False)
        (self.dir / f"{stem}.json").write_text(text, encoding="utf-8")

    def problems(self) -> list[str]:
        return check_i18n.check_dir(self.dir)

    def test_repository_files_pass(self) -> None:
        self.assertEqual(check_i18n.check_dir(check_i18n.DEFAULT_DIR), [])

    def test_valid_translation_passes(self) -> None:
        self.write("zh-Hans", {"locale": "zh-Hans", "name": "简体中文",
                               "strings": {"MENU_PLAY": "开始", "SCORE": "（%s）得分 %d", "HI": "你好 {name}"}})
        self.assertEqual(self.problems(), [])

    def test_duplicate_key_is_reported(self) -> None:
        self.write("pl", '{"locale": "pl", "name": "Polski", "strings": {"MENU_PLAY": "Graj", "MENU_PLAY": "Gra"}}')
        self.assertIn("pl.json: L1 duplicate key 'MENU_PLAY'", self.problems())

    def test_invalid_json_and_members(self) -> None:
        self.write("pl", "{not json")
        self.write("ru", {"locale": "ru", "strings": {}})
        problems = self.problems()
        self.assertTrue(any(p.startswith("pl.json: L1 invalid JSON") for p in problems))
        self.assertTrue(any(p.startswith("ru.json: L1 members") for p in problems))

    def test_tag_must_match_file_name(self) -> None:
        self.write("de", {"locale": "fr", "name": "Deutsch", "strings": EN["strings"]})
        self.write("pt_BR", {"locale": "pt_BR", "name": "Português", "strings": EN["strings"]})
        problems = self.problems()
        self.assertIn("de.json: L2 locale 'fr' must equal the file name 'de'", problems)
        self.assertTrue(any(p.startswith("pt_BR.json: L2 locale 'pt_BR' is not a tag") for p in problems))

    def test_keys_texts_and_name(self) -> None:
        strings = dict(EN["strings"], bad_key="x")
        strings["MENU_PLAY"] = " Graj"
        strings["SCORE"] = ""
        self.write("en", {"locale": "en", "name": "", "strings": strings})
        problems = self.problems()
        self.assertIn("en.json: L2 'name' (native language name) must be a non-empty string", problems)
        self.assertIn("en.json: L3 key 'bad_key' must be UPPER_SNAKE_CASE", problems)
        self.assertIn("en.json: L3 'MENU_PLAY' has leading or trailing whitespace", problems)
        self.assertIn("en.json: L3 'SCORE' has an empty or non-string text", problems)

    def test_missing_and_extra_keys(self) -> None:
        self.write("pl", {"locale": "pl", "name": "Polski",
                          "strings": {"MENU_PLAY": "Graj", "HI": "Cześć {name}", "EXTRA": "x"}})
        problems = self.problems()
        self.assertIn("pl.json: L4 1 key(s) missing: SCORE", problems)
        self.assertIn("pl.json: L4 1 key(s) not in en.json: EXTRA", problems)

    def test_placeholders_must_match(self) -> None:
        self.write("ru", {"locale": "ru", "name": "Русский",
                          "strings": {"MENU_PLAY": "Играть", "SCORE": "Счёт %s", "HI": "Привет {imie}"}})
        problems = self.problems()
        self.assertTrue(any(p.startswith("ru.json: L5 'SCORE'") for p in problems))
        self.assertTrue(any(p.startswith("ru.json: L5 'HI'") for p in problems))

    def test_reference_is_required(self) -> None:
        (self.dir / "en.json").unlink()
        self.assertIn("en.json: L4 reference language file missing or invalid", self.problems())

    def test_placeholder_parser(self) -> None:
        self.assertEqual(sorted(check_i18n.placeholders("%d%% of %.1f {x} %s").elements()), ["%%", "%.1f", "%d", "%s", "{x}"])


if __name__ == "__main__":
    unittest.main()


class UiLiteralTest(unittest.TestCase):
    """L6 (M8-09): no literal player-visible text in src/ui."""

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.src = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _write(self, rel: str, body: str) -> None:
        path = self.src / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body, encoding="utf-8")

    def test_repository_ui_has_no_literal_text(self) -> None:
        keys = set(json.loads((check_i18n.DEFAULT_DIR / "en.json").read_text(encoding="utf-8"))["strings"])
        self.assertEqual(check_i18n.check_ui_sources(check_i18n.DEFAULT_SRC, keys), [])

    def test_literal_text_is_reported(self) -> None:
        self._write(
            "mission/screen.gd",
            'var b: Button = UiKit.button("Retry", retry)\n'
            '_label.text = "Kills %d" % kills\n'
            'title.text += "Пауза"\n',
        )
        problems = check_i18n.check_ui_sources(self.src, set())
        self.assertEqual(len(problems), 3, problems)
        self.assertTrue(all("L6" in p for p in problems))

    def test_keys_placeholders_symbols_and_exemptions_pass(self) -> None:
        self._write(
            "mission/screen.gd",
            'UiKit.label("MENU_SLOTS")\n'
            '_label.text = "%s\\n%s   %d"\n'
            'UiKit.stepper("<", step)\n'
            'UiKit.label(tr("RESULT_RETRY"))\n'
            '# UiKit.button("Commented out")\n'
            '_version.text = "Skies of Clans v%s" % version\n',
        )
        self._write("debug/overlay.gd", '_label.text = "FPS %d"\n')
        self.assertEqual(check_i18n.check_ui_sources(self.src, {"MENU_SLOTS"}), [])
