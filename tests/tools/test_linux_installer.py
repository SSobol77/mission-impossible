# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of the portable Linux installer (M8-02): packaging/linux/install.sh installs into the
user's home only (data dir, desktop entry, icon, ~/.local/bin link), the desktop entry points at the
installed binary, a second run upgrades in place, and uninstall.sh removes exactly what was
installed while keeping saves (removed only with --purge) and files it did not create."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PKG = ROOT / "packaging" / "linux"
APP_ID = "io.github.ssobol77.SkyClans"
WEBRTC_LIB = "libwebrtc_native.linux.template_release.x86_64.so"


def _tree(path: Path) -> set[str]:
    return {str(p.relative_to(path)) for p in path.rglob("*")} if path.exists() else set()


class LinuxInstallerTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="sc-install-"))
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.pkg = self.tmp / "sky-clans-1.0.0-linux-x86_64"
        self.pkg.mkdir()
        for name in ("install.sh", "uninstall.sh", "sky-clans.desktop"):
            shutil.copy2(PKG / name, self.pkg / name)
        (self.pkg / "sky-clans.x86_64").write_text("#!/bin/sh\necho sky clans\n")
        (self.pkg / "sky-clans.x86_64").chmod(0o755)
        for name in (WEBRTC_LIB, "THIRD_PARTY_LICENSES.txt"):
            (self.pkg / name).write_text(name)
        shutil.copy2(ROOT / "icon.svg", self.pkg / "icon.svg")
        shutil.copy2(ROOT / "LICENSE", self.pkg / "LICENSE")
        (self.pkg / "README.txt").write_text("readme\n")
        self.env = {"HOME": str(self.home), "PATH": os.environ.get("PATH", "/usr/bin:/bin")}

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _run(self, *cmd: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(list(cmd), env=self.env, capture_output=True, text=True, check=False)

    def test_install_then_uninstall_leaves_home_as_it_was(self) -> None:
        keep = self.home / ".local" / "share" / "applications" / "other.desktop"
        keep.parent.mkdir(parents=True)
        keep.write_text("[Desktop Entry]\n")
        before = _tree(self.home)
        result = self._run("sh", str(self.pkg / "install.sh"))
        self.assertEqual(result.returncode, 0, result.stderr)
        share = self.home / ".local" / "share"
        prefix = share / "sky-clans"
        self.assertTrue(os.access(prefix / "sky-clans.x86_64", os.X_OK))
        # Godot loads extensions from the folder of the binary.
        self.assertTrue((prefix / WEBRTC_LIB).is_file())
        self.assertTrue((share / "icons" / "hicolor" / "scalable" / "apps" / f"{APP_ID}.svg").is_file())
        link = self.home / ".local" / "bin" / "sky-clans"
        self.assertEqual(os.readlink(link), str(prefix / "sky-clans.x86_64"))
        desktop = (share / "applications" / f"{APP_ID}.desktop").read_text()
        self.assertIn(f'Exec=env "VK_LOADER_DRIVERS_DISABLE=*lvp*" "{prefix}/sky-clans.x86_64"\n', desktop)
        self.assertIn(f"Icon={APP_ID}", desktop)
        self.assertNotIn("@", desktop)
        manifest = (prefix / "installed-files.txt").read_text().splitlines()
        self.assertTrue(all(line.startswith(str(self.home)) for line in manifest))
        # Saves written by the game must survive a normal uninstall.
        saves = share / "godot" / "app_userdata" / "Sky Clans"
        saves.mkdir(parents=True)
        (saves / "slot_1.json").write_text("{}")
        result = self._run(str(prefix / "uninstall.sh"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(_tree(self.home) - before, {
            ".local/share/godot", ".local/share/godot/app_userdata", ".local/share/godot/app_userdata/Sky Clans",
            ".local/share/godot/app_userdata/Sky Clans/slot_1.json"})
        self.assertTrue(keep.is_file())

    def test_reinstall_upgrades_in_place_and_purge_removes_saves(self) -> None:
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)
        (self.pkg / "README.txt").unlink()
        # The flight log of the game (M8-108) outlives an upgrade and goes with the uninstall.
        log = self.home / ".local" / "share" / "sky-clans" / "flight_log.csv.gz"
        log.write_text("T")
        result = self._run("sh", str(self.pkg / "install.sh"))
        self.assertEqual(result.returncode, 0, result.stderr)
        prefix = self.home / ".local" / "share" / "sky-clans"
        self.assertFalse((prefix / "README.txt").exists())
        self.assertTrue(log.is_file())
        saves = self.home / ".local" / "share" / "godot" / "app_userdata" / "Sky Clans"
        saves.mkdir(parents=True)
        result = self._run(str(prefix / "uninstall.sh"), "--purge")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(saves.exists())
        self.assertFalse((self.home / ".local" / "share" / "godot").exists())
        self.assertFalse(prefix.exists())
        self.assertFalse((self.home / ".local" / "bin").exists())

    def test_existing_launcher_name_is_not_overwritten(self) -> None:
        bin_dir = self.home / ".local" / "bin"
        bin_dir.mkdir(parents=True)
        (bin_dir / "sky-clans").write_text("mine\n")
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)
        self.assertEqual((bin_dir / "sky-clans").read_text(), "mine\n")
        prefix = self.home / ".local" / "share" / "sky-clans"
        self.assertEqual(self._run(str(prefix / "uninstall.sh")).returncode, 0)
        self.assertEqual((bin_dir / "sky-clans").read_text(), "mine\n")

    def test_xdg_data_home_is_respected(self) -> None:
        self.env["XDG_DATA_HOME"] = str(self.home / "data")
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)
        self.assertTrue((self.home / "data" / "sky-clans" / "sky-clans.x86_64").is_file())
        self.assertTrue((self.home / "data" / "applications" / f"{APP_ID}.desktop").is_file())

    def test_missing_payload_fails_without_installing(self) -> None:
        (self.pkg / "sky-clans.x86_64").unlink()
        result = self._run("sh", str(self.pkg / "install.sh"))
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.home / ".local").exists())

    def test_running_game_is_not_replaced(self) -> None:
        # The game reads its data from the binary by path, so a new file under a running game makes it crash.
        prefix = self.home / ".local" / "share" / "sky-clans"
        prefix.mkdir(parents=True)
        binary = prefix / "sky-clans.x86_64"
        shutil.copy2("/bin/sleep", binary)
        before = binary.read_bytes()
        with subprocess.Popen([str(binary), "30"]) as game:
            try:
                result = self._run("sh", str(self.pkg / "install.sh"))
            finally:
                game.kill()
        self.assertEqual(result.returncode, 1)
        self.assertIn("close it first", result.stderr)
        self.assertEqual(binary.read_bytes(), before)
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)

    @unittest.skipUnless(shutil.which("desktop-file-validate"), "desktop-file-validate not installed")
    def test_desktop_entry_validates(self) -> None:
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)
        path = self.home / ".local" / "share" / "applications" / f"{APP_ID}.desktop"
        result = subprocess.run(["desktop-file-validate", str(path)], capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_slim_version_installs_next_to_the_full_game(self) -> None:
        self.assertEqual(self._run("sh", str(self.pkg / "install.sh")).returncode, 0)
        full = _tree(self.home)
        slim = self.tmp / "slim"
        slim.mkdir()
        for name in ("install.sh", "uninstall.sh", "sky-clans.desktop"):
            text = subprocess.run(
                ["sed", "-f", str(PKG / "slim.sed"), str(PKG / name)], capture_output=True, text=True, check=True
            ).stdout
            target = slim / name.replace("sky-clans", "sky-clans-lite")
            target.write_text(text)
            target.chmod(0o755)
        (slim / "sky-clans-lite.x86_64").write_text("#!/bin/sh\n")
        for name in (WEBRTC_LIB, "THIRD_PARTY_LICENSES.txt", "icon.svg", "LICENSE"):
            shutil.copy2(self.pkg / name, slim / name)
        result = self._run("sh", str(slim / "install.sh"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(full < _tree(self.home))
        share = self.home / ".local" / "share"
        desktop = (share / "applications" / f"{APP_ID}Lite.desktop").read_text()
        self.assertIn("Name=Skies of Clans Lite\n", desktop)
        self.assertIn("/sky-clans-lite/sky-clans-lite.x86_64", desktop)
        for saves in ("Sky Clans", "Sky Clans Lite"):
            (share / "godot" / "app_userdata" / saves).mkdir(parents=True)
        result = self._run(str(share / "sky-clans-lite" / "uninstall.sh"), "--purge")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            _tree(self.home) - full,
            {".local/share/godot", ".local/share/godot/app_userdata", ".local/share/godot/app_userdata/Sky Clans"},
        )


if __name__ == "__main__":
    unittest.main()
