# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of the M8-05 store listing: text limits (docs/store/listing-*.md) and tools/store_assets.py."""

from __future__ import annotations

import shutil
import re
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import store_assets as sa  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


class TestListingText(unittest.TestCase):
    def test_listings_are_within_store_limits(self) -> None:
        self.assertEqual(sa.listing_problems(), [])

    def test_both_languages_have_the_same_fields(self) -> None:
        en = sa.parse_listing(ROOT / "docs/store/listing-en.md")
        pl = sa.parse_listing(ROOT / "docs/store/listing-pl.md")
        self.assertEqual(set(en), set(pl))
        self.assertEqual(set(sa.LISTING_LIMITS) - set(en), set())

    def test_claims_match_the_build(self) -> None:
        # The description promises no ads, purchases or data collection (M8-04) and four languages.
        en = sa.parse_listing(ROOT / "docs/store/listing-en.md")["Description"]
        self.assertIn("No ads, no in-app purchases, no account, no data collection.", en)
        languages = sorted(p.stem for p in (ROOT / "i18n").glob("*.json"))
        self.assertEqual(languages, ["en", "pl", "ru", "zh-Hans"])
        missions = [p for p in (ROOT / "content/missions").glob("m[0-9][0-9]") if p.name != "m00"]
        self.assertEqual(len(missions), 24, "the listing says 20 missions and 4 side missions")
        campaign = (ROOT / "content/campaign/blue_campaign.tres").read_text(encoding="utf-8")
        self.assertEqual(campaign.count("optional = true"), 4, "the listing says 4 side missions")
        roster = (ROOT / "content/campaign/player_roster.tres").read_text(encoding="utf-8")
        self.assertEqual(len(set(re.findall(r"content/aircraft/(blue_\w+)\.tres", roster))), 14, "14 aircraft")

    def test_limits_are_detected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            for locale in sa.LOCALES:
                text = (ROOT / f"docs/store/listing-{locale}.md").read_text(encoding="utf-8")
                text = text.replace("## App Store subtitle\n\n", "## App Store subtitle\n\n" + "x" * 40, 1)
                (Path(tmp) / f"listing-{locale}.md").write_text(text, encoding="utf-8")
            original = sa.LISTING_DIR
            sa.LISTING_DIR = Path(tmp)
            try:
                problems = sa.listing_problems()
            finally:
                sa.LISTING_DIR = original
        self.assertEqual(len(problems), 2)
        self.assertIn("App Store subtitle", problems[0])


class TestScreenshotSets(unittest.TestCase):
    def test_assemble_orders_converts_and_adds_feature_graphic(self) -> None:
        if shutil.which("rsvg-convert") is None:
            self.skipTest("rsvg-convert not installed")
        with tempfile.TemporaryDirectory() as tmp:
            raw, out = Path(tmp) / "raw", Path(tmp) / "out"
            for name, profile in sa.PROFILES.items():
                for locale in sa.LOCALES:
                    folder = raw / name / locale
                    folder.mkdir(parents=True)
                    for stem in [s for _, s in sa.SHOT_ORDER] + [sa.KEY_ART_STILL]:
                        Image.new("RGBA", profile.window, (40, 60, 90, 255)).save(folder / f"{stem}.png")
            self.assertEqual(sa.assemble(raw, out), 0)
            shots = sorted(p.name for p in (out / "play_phone/en").glob("*.png"))
            self.assertEqual(shots, sorted(f"{n}.png" for n, _ in sa.SHOT_ORDER))
            with Image.open(out / "play_feature_graphic_pl.png") as feature:
                self.assertEqual((feature.size, feature.mode), (sa.FEATURE_SIZE, "RGB"))

    def test_wrong_sizes_and_alpha_are_reported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            for name in sa.PROFILES:
                for locale in sa.LOCALES:
                    folder = out / name / locale
                    folder.mkdir(parents=True)
                    for i in range(3):
                        Image.new("RGBA", (2400, 1080)).save(folder / f"0{i}.png")
            problems = sa.shot_problems(out)
        # Alpha everywhere, App Store sizes wrong, Play phone 2400x1080 is wider than 2:1, no feature graphic.
        self.assertTrue(any("mode RGBA" in p for p in problems))
        self.assertTrue(any("App Store needs" in p for p in problems))
        self.assertTrue(any("outside Play limits" in p for p in problems))
        self.assertTrue(any("play_feature_graphic_en.png: missing" in p for p in problems))

    def test_profiles_match_the_capture_script(self) -> None:
        script = (ROOT / "tools/capture_store_screenshots.sh").read_text(encoding="utf-8")
        for name, profile in sa.PROFILES.items():
            line = next((ln for ln in script.splitlines() if ln.strip().startswith(f'"{name} ')), "")
            self.assertIn(f"{profile.window[0]}x{profile.window[1]}", line, name)
            self.assertIn(str(profile.dp_height), line, name)


if __name__ == "__main__":
    unittest.main()
