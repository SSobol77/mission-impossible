# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of the M8-03 app icon set (tools/gen_app_icons.py) and its use by the export presets."""

from __future__ import annotations

import configparser
import subprocess
import sys
import unittest
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import gen_app_icons as gai  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def presets() -> dict[str, dict[str, str]]:
    parser = configparser.RawConfigParser(strict=False)
    parser.read(ROOT / "export_presets.cfg", encoding="utf-8")
    out: dict[str, dict[str, str]] = {}
    for section in parser.sections():
        if section.endswith(".options"):
            name = parser.get(section.removesuffix(".options"), "name").strip('"')
            out[name] = {k: v.strip('"') for k, v in parser.items(section)}
    return out


class TestAppIcons(unittest.TestCase):
    def test_check_passes(self) -> None:
        result = subprocess.run([sys.executable, str(ROOT / "tools/gen_app_icons.py"), "--check"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_store_icons_are_opaque(self) -> None:
        # Apple rejects App Store icons with an alpha channel; Play wants a 32-bit-free 512 px PNG.
        for rel in ("ios/ui_neu_appicon_1024.png", "store/ui_neu_appicon_play_512.png", "android/ui_neu_appicon_192.png"):
            with Image.open(gai.OUT / rel) as image:
                self.assertEqual(image.mode, "RGB", rel)
        self.assertLess((gai.OUT / "store/ui_neu_appicon_play_512.png").stat().st_size, 1024 * 1024)

    def test_adaptive_foreground_stays_in_the_safe_zone(self) -> None:
        with Image.open(gai.OUT / "android/ui_neu_appicon_adaptive_fg_432.png") as image:
            box = image.getchannel("A").getbbox()
        self.assertIsNotNone(box)
        margin = 432 * (1.0 - gai.SAFE_ZONE) / 2.0 - 1.0
        self.assertGreaterEqual(min(box[0], box[1]), margin)
        self.assertLessEqual(max(box[2], box[3]), 432 - margin)

    def test_adaptive_background_is_the_logo_colour(self) -> None:
        with Image.open(gai.OUT / "android/ui_neu_appicon_adaptive_bg_432.png") as image:
            self.assertEqual(image.getcolors(), [(432 * 432, gai.BACKGROUND)])

    def test_export_presets_use_the_icon_set(self) -> None:
        all_presets = presets()
        for name in ("Android", "Android Release"):
            options = all_presets[name]
            for key, rel in (
                ("launcher_icons/main_192x192", "android/ui_neu_appicon_192.png"),
                ("launcher_icons/adaptive_foreground_432x432", "android/ui_neu_appicon_adaptive_fg_432.png"),
                ("launcher_icons/adaptive_background_432x432", "android/ui_neu_appicon_adaptive_bg_432.png"),
                ("launcher_icons/adaptive_monochrome_432x432", "android/ui_neu_appicon_adaptive_mono_432.png"),
            ):
                self.assertEqual(options[key], "res://assets/branding/" + rel, f"{name} {key}")
        self.assertEqual(all_presets["iOS"]["icons/icon_1024x1024"], "res://assets/branding/ios/ui_neu_appicon_1024.png")
        for options in all_presets.values():
            for key, value in options.items():
                if value.startswith("res://assets/branding/"):
                    self.assertTrue((ROOT / value.removeprefix("res://")).is_file(), key)

    def test_flatpak_build_uses_the_committed_linux_icons(self) -> None:
        script = (ROOT / "tools/build_flatpak.sh").read_text(encoding="utf-8")
        self.assertIn("assets/branding/linux/ui_neu_appicon_$size.png", script)
        self.assertNotIn("rsvg-convert", script)


if __name__ == "__main__":
    unittest.main()
