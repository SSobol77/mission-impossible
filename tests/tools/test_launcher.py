# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Regression tests for the player launcher. Never touch the real user installation."""
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
import SkyClans as app


class LauncherTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.home = self.root / "player home"
        self.local = self.home / "bin" / app.NAME
        self.repo = self.root / "project"
        self.repo.mkdir()
        for filename in app.PROJECT_FILES:
            (self.repo / filename).write_text("data")
        for directory in app.PROJECT_DIRS:
            (self.repo / directory).mkdir(parents=True)
        self.enterContext(patch.multiple(app, HOME=self.home, LOCAL=self.local))
        self.enterContext(patch.dict(os.environ, {"XDG_CACHE_HOME": str(self.home / "cache")}))

    def test_digest_matches_build_workflow(self):
        ci = (app.ROOT / ".github/workflows/ci.yml").read_text()
        self.assertIn(f'GODOT_SHA512: "{app.ZIP_SHA}"', ci)
        self.assertIn('GODOT_VERSION: "4.8-stable"', ci)

    def test_snapshot_holds_every_extension_of_the_project(self):
        """The extension carries Internet play; the launcher once left it out without an error."""
        copied = set(app.project_files(app.ROOT))
        extensions = list((app.ROOT / "addons").rglob("*.gdextension"))
        self.assertTrue(extensions)
        for extension in extensions:
            self.assertIn(extension, copied)
            for library in re.findall(r'^linux.*= "(.+)"$', extension.read_text(), re.M):
                self.assertIn(extension.parent / library, copied)

    def test_stale_override_and_incompatible_engine_are_skipped(self):
        first = self.root / "old"
        second = self.root / "supported"
        for path in (first, second):
            path.touch(mode=0o755)
        replies = [subprocess.CompletedProcess([], 0, stdout=v)
                   for v in ("4.7.stable.official", "4.8.1.stable.official")]
        with patch.object(app, "candidates", return_value=[self.root / "missing", first, second]), \
                patch.object(subprocess, "run", side_effect=replies) as run:
            self.assertEqual(app.locate(), second)
            self.assertEqual(run.call_count, 2)

    def test_corrupt_archive_cannot_install_or_replace_engine(self):
        (self.home / "Downloads").mkdir(parents=True)
        (self.home / "Downloads" / (app.NAME + ".zip")).write_bytes(b"partial download")
        with self.assertRaisesRegex(RuntimeError, "SHA-512"):
            app.install(offline=True)
        self.assertFalse(self.local.exists())
        self.local.write_bytes(b"existing")
        with self.assertRaises(RuntimeError):
            app.install()
        self.assertEqual(self.local.read_bytes(), b"existing")

    def test_offline_never_downloads(self):
        with patch("urllib.request.urlopen") as network, self.assertRaises(RuntimeError):
            app.install(offline=True)
        network.assert_not_called()

    def test_pointer_without_git_is_reported_before_installation(self):
        (self.repo / "assets/font.ttf").write_bytes(app.POINTER + b"\n")
        with self.assertRaisesRegex(RuntimeError, "Git LFS"):
            app.assets(self.repo, offline=False)

    def test_complete_source_tree_needs_no_git(self):
        with patch.object(subprocess, "run") as run:
            files = app.assets(self.repo, offline=False)
            self.assertIn(self.repo / "icon.svg", files)
            run.assert_not_called()

    def test_default_command_installs_missing_engine_before_windowed_launch(self):
        with patch.object(sys, "argv", ["SkyClans.py", "--repo", str(self.repo)]), \
                patch.dict(os.environ, {"DISPLAY": ":1"}), \
                patch.object(app, "locate", side_effect=[None, self.local]), \
                patch.object(app, "install") as install, \
                patch.object(app, "runtime", return_value=self.root / "copy"), \
                patch.object(app, "run_engine", return_value=False) as run:
            self.assertEqual(app.main(), 0)
            install.assert_called_once_with(offline=False)
            self.assertEqual(run.call_args.args[:3], (self.local, self.root / "copy", []))

    def test_cache_isolation_reuse_and_invalidation(self):
        cache = self.root / "cache"
        cache.mkdir()
        engine = self.root / "godot"
        engine.touch()
        files = app.assets(self.repo, True)

        def imported(_, project, *args, **kwargs):
            (project / "icon.svg.import").write_text("changed by importer")
            (project / ".godot").mkdir()
            (project / ".godot/global_script_class_cache.cfg").touch()
            return False

        with patch.object(app, "run_engine", side_effect=imported) as run:
            first = app.runtime(self.repo, files, engine, cache, cache)
            self.assertEqual((self.repo / "icon.svg.import").read_text(), "data")
            self.assertEqual(app.runtime(self.repo, files, engine, cache, cache), first)
            self.assertEqual(run.call_count, 1)
            (self.repo / "icon.svg").write_text("new logo")
            self.assertNotEqual(app.runtime(self.repo, files, engine, cache, cache), first)
            self.assertEqual(run.call_count, 2)

    def test_failed_import_never_publishes_cache(self):
        cache = self.root / "cache"
        cache.mkdir()
        with patch.object(app, "run_engine", return_value=True), self.assertRaises(RuntimeError):
            app.runtime(self.repo, app.assets(self.repo, True), Path(sys.executable), cache, cache)
        self.assertEqual(list(cache.iterdir()), [])
