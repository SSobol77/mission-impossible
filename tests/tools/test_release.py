# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""M8-08: tools/release.py keeps every version field in step with project.godot."""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import release  # noqa: E402

FILES = (release.PROJECT, release.PRESETS, release.METAINFO, release.CHANGELOG)


class TestRelease(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        for rel in FILES:
            (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / rel, self.root / rel)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_repository_is_consistent(self) -> None:
        result = subprocess.run(
            [sys.executable, str(ROOT / "tools" / "release.py"), "check"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_version_code_scheme(self) -> None:
        self.assertEqual(release.version_code("1.0.0"), 10000)
        self.assertEqual(release.version_code("1.2.3"), 10203)
        self.assertEqual(release.version_code("0.0.1"), 1)
        with self.assertRaises(ValueError):
            release.version_code("1.100.0")
        with self.assertRaises(ValueError):
            release.version_code("1.0.0-rc1")

    def test_bump_updates_every_field(self) -> None:
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        self.assertEqual(release.check(self.root, "v2.3.4"), [])
        self.assertEqual(release.project_version(self.root), "2.3.4")
        presets = (self.root / release.PRESETS).read_text(encoding="utf-8")
        # Android, Android Slim, Android Release and Android Emulator presets.
        self.assertEqual(presets.count("version/code=20304"), 4)
        metainfo = (self.root / release.METAINFO).read_text(encoding="utf-8")
        self.assertIn('<release version="2.3.4" date="2027-01-15" type="stable">', metainfo)
        changelog = (self.root / release.CHANGELOG).read_text(encoding="utf-8")
        self.assertLess(changelog.index("## [Unreleased]"), changelog.index("## [2.3.4] - 2027-01-15"))

    def test_bump_is_idempotent(self) -> None:
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        before = {rel: (self.root / rel).read_text(encoding="utf-8") for rel in FILES}
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        after = {rel: (self.root / rel).read_text(encoding="utf-8") for rel in FILES}
        self.assertEqual(before, after)

    def test_rebump_moves_the_release_date(self) -> None:
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        release.bump(self.root, "2.3.4", "2027-02-01", "stable")
        self.assertEqual(release.check(self.root, "v2.3.4"), [])
        changelog = (self.root / release.CHANGELOG).read_text(encoding="utf-8")
        self.assertIn("## [2.3.4] - 2027-02-01", changelog)
        self.assertNotIn("2027-01-15", changelog)

    def test_check_catches_drift(self) -> None:
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        self.assertTrue(any("tag v2.3.5" in p for p in release.check(self.root, "v2.3.5")))
        presets = self.root / release.PRESETS
        presets.write_text(
            presets.read_text(encoding="utf-8").replace("version/code=20304", "version/code=1", 1), encoding="utf-8"
        )
        problems = release.check(self.root, None)
        self.assertTrue(any("version/code=1, expected 20304" in p for p in problems), problems)

    def test_check_catches_metainfo_and_changelog_drift(self) -> None:
        release.bump(self.root, "2.3.4", "2027-01-15", "stable")
        metainfo = self.root / release.METAINFO
        metainfo.write_text(
            metainfo.read_text(encoding="utf-8").replace('date="2027-01-15"', 'date="2027-01-16"', 1), encoding="utf-8"
        )
        self.assertTrue(any("release date" in p for p in release.check(self.root, None)))
        changelog = self.root / release.CHANGELOG
        changelog.write_text(
            changelog.read_text(encoding="utf-8").replace("## [2.3.4] - 2027-01-15", "## [2.3.3] - 2027-01-15"),
            encoding="utf-8",
        )
        self.assertTrue(any("CHANGELOG.md: no" in p for p in release.check(self.root, None)))

    def test_notes_return_only_that_section(self) -> None:
        changelog = self.root / release.CHANGELOG
        changelog.write_text(
            "# Changelog\n\n## [Unreleased]\n\n## [2.0.0] - 2027-02-01\n\n### Added\n- New act.\n\n"
            "## [1.0.0] - 2027-01-01\n\n### Added\n- First release.\n\n"
            "[2.0.0]: https://example.invalid/2\n",
            encoding="utf-8",
        )
        self.assertEqual(release.notes(self.root, "2.0.0"), "### Added\n- New act.\n")
        self.assertEqual(release.notes(self.root, "1.0.0"), "### Added\n- First release.\n")
        with self.assertRaises(ValueError):
            release.notes(self.root, "3.0.0")


if __name__ == "__main__":
    unittest.main()
