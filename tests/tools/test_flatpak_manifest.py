# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Contract of the Flatpak packaging (M8-01, docs/08-build-release.md section 4): manifest permissions,
id consistency between manifest, desktop entry and AppStream metainfo, the staged sources produced by
tools/build_flatpak.sh, and a metainfo release entry for the version in project.godot."""

import re
import shutil
import subprocess
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "packaging" / "flatpak"
APP_ID = "io.github.ssobol77.SkyClans"
MANIFEST = SRC / f"{APP_ID}.yml"
METAINFO = SRC / f"{APP_ID}.metainfo.xml"
DESKTOP = SRC / f"{APP_ID}.desktop"
BUILD_SCRIPT = ROOT / "tools" / "build_flatpak.sh"
# Files tools/build_flatpak.sh adds to the staging dir that are not in packaging/flatpak/.
STAGED_BY_SCRIPT = {"sky-clans.x86_64", "LICENSE", "icon-64.png", "icon-128.png",
                    "icon-256.png", "icon-512.png", "THIRD_PARTY_LICENSES.txt",
                    "libwebrtc_native.linux.template_release.x86_64.so"}
ICON_SIZES = (64, 128, 256, 512)


def _manifest() -> dict:
    with MANIFEST.open(encoding="utf-8") as handle:
        return yaml.safe_load(handle)


def _project_version() -> str:
    text = (ROOT / "project.godot").read_text(encoding="utf-8")
    match = re.search(r'^config/version="([^"]+)"', text, re.MULTILINE)
    assert match is not None, "project.godot has no config/version"
    return match.group(1)


class FlatpakManifestTest(unittest.TestCase):
    def test_permissions_are_the_documented_minimum(self) -> None:
        args = _manifest()["finish-args"]
        self.assertEqual(set(args), {
            "--socket=wayland", "--socket=fallback-x11", "--share=ipc", "--device=dri",
            "--socket=pulseaudio", "--device=input", "--share=network"})
        for arg in args:
            self.assertFalse(arg.startswith("--filesystem"), arg)

    def test_ids_match_across_manifest_desktop_and_metainfo(self) -> None:
        manifest = _manifest()
        self.assertEqual(manifest["id"], APP_ID)
        self.assertEqual(manifest["runtime"], "org.freedesktop.Platform")
        self.assertEqual(manifest["sdk"], "org.freedesktop.Sdk")
        root = ET.parse(METAINFO).getroot()
        self.assertEqual(root.findtext("id"), APP_ID)
        self.assertEqual(root.findtext("launchable"), f"{APP_ID}.desktop")
        self.assertTrue(root.findtext("project_license").startswith("LicenseRef-proprietary="))
        desktop = DESKTOP.read_text(encoding="utf-8")
        self.assertIn(f"Icon={APP_ID}\n", desktop)
        self.assertIn(f"Exec={manifest['command']}\n", desktop)

    def test_every_source_is_in_the_repo_or_staged_by_the_build_script(self) -> None:
        module = _manifest()["modules"][0]
        paths = {source["path"] for source in module["sources"]}
        repo_files = {path.name for path in SRC.iterdir() if path.is_file()}
        self.assertEqual(paths - repo_files - STAGED_BY_SCRIPT, set())
        script = BUILD_SCRIPT.read_text(encoding="utf-8")
        for name in paths & repo_files:
            self.assertIn(name.replace(APP_ID, "$APP_ID"), script.replace(f"{APP_ID}", "$APP_ID"), name)
        for size in ICON_SIZES:
            self.assertIn(f"icon-{size}.png", paths)
        self.assertIn("for size in " + " ".join(str(size) for size in ICON_SIZES), script)

    def test_metainfo_lists_a_release_for_the_project_version(self) -> None:
        root = ET.parse(METAINFO).getroot()
        versions = [release.get("version") for release in root.iter("release")]
        self.assertIn(_project_version(), versions)

    def test_metainfo_rates_player_interaction_without_chat_or_data(self) -> None:
        root = ET.parse(METAINFO).getroot()
        rating = root.find("content_rating")
        self.assertIsNotNone(rating)
        assert rating is not None
        self.assertEqual(rating.get("type"), "oars-1.1")
        ids = {attr.get("id") for attr in rating.iter("content_attribute")}
        # "mild" = players interact in the game without any chat (M9-07).
        levels = {attr.get("id"): attr.text for attr in rating.iter("content_attribute")}
        self.assertEqual(levels.get("social-chat"), "mild")
        self.assertNotIn("social-info", ids)
        self.assertNotIn("money-purchasing", ids)

    @unittest.skipUnless(shutil.which("appstreamcli"), "appstreamcli not installed")
    def test_metainfo_validates(self) -> None:
        result = subprocess.run(["appstreamcli", "validate", "--no-net", str(METAINFO)],
                                capture_output=True, text=True, check=False)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("desktop-file-validate"), "desktop-file-validate not installed")
    def test_desktop_entry_validates(self) -> None:
        result = subprocess.run(["desktop-file-validate", str(DESKTOP)], capture_output=True, text=True,
                                check=False)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
