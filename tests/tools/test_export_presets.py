# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Contract tests for export_presets.cfg (run: python3 -m unittest discover -s tests/tools).

The presets are edited by hand and by the Godot editor; these tests pin the properties that
docs/08-build-release.md requires so that an editor save cannot silently change them.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _parse_cfg(text: str) -> dict[str, dict[str, str]]:
    """Minimal parser for Godot ConfigFile text: section -> key -> raw value string."""
    sections: dict[str, dict[str, str]] = {}
    current: dict[str, str] | None = None
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith(";"):
            continue
        header = re.fullmatch(r"\[(.+)\]", stripped)
        if header:
            current = sections.setdefault(header.group(1), {})
            continue
        if current is not None and "=" in stripped:
            key, value = stripped.split("=", 1)
            current[key.strip()] = value.strip()
    return sections


def _unquote(value: str) -> str:
    return value[1:-1] if len(value) >= 2 and value[0] == value[-1] == '"' else value


class ExportPresetsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.cfg = _parse_cfg((ROOT / "export_presets.cfg").read_text(encoding="utf-8"))
        cls.project = _parse_cfg((ROOT / "project.godot").read_text(encoding="utf-8"))

    def _preset(self, name: str) -> tuple[dict[str, str], dict[str, str]]:
        for section, values in self.cfg.items():
            if re.fullmatch(r"preset\.\d+", section) and _unquote(values.get("name", "")) == name:
                return values, self.cfg.get(section + ".options", {})
        self.fail(f"preset {name!r} not found")

    def test_android_preset_contract(self) -> None:
        preset, options = self._preset("Android")
        self.assertEqual(_unquote(preset["platform"]), "Android")
        # arm64-v8a only (docs/08 §3); other ABIs would double the APK size.
        self.assertEqual(options["architectures/arm64-v8a"], "true")
        for abi in ("armeabi-v7a", "x86", "x86_64"):
            self.assertEqual(options[f"architectures/{abi}"], "false", abi)
        self.assertEqual(options["screen/immersive_mode"], "true")
        self.assertEqual(options["package/signed"], "true")
        self.assertRegex(_unquote(options["package/unique_name"]), r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$")

    def test_android_presets_are_games(self) -> None:
        # Android 16+ ignores the landscape lock on large screens (tablets) unless the app is a game:
        # 2 = Game in Godot's list; 0 is "Accessibility" and ran in portrait on tablets (QA F2).
        self.assertEqual(self.project["display"]["window/handheld/orientation"], "4")  # sensor landscape
        for name in ("Android", "Android Release", "Android Emulator"):
            _, options = self._preset(name)
            self.assertEqual(options["package/app_category"], "2", name)

    def test_android_release_preset_keeps_mobile_renderer(self) -> None:
        preset, _ = self._preset("Android")
        # The emulator feature tag must not leak into the ARM64 preset (M6-10).
        self.assertNotIn("emulator", _unquote(preset["custom_features"]).split(","))
        rendering = self.project["rendering"]
        self.assertEqual(_unquote(rendering["renderer/rendering_method"]), "mobile")
        self.assertEqual(_unquote(rendering["renderer/rendering_method.mobile"]), "mobile")

    def test_android_emulator_preset_contract(self) -> None:
        # M6-10: x86_64 only, Compatibility renderer through the custom feature tag `emulator`.
        preset, options = self._preset("Android Emulator")
        _, android = self._preset("Android")
        self.assertEqual(_unquote(preset["platform"]), "Android")
        self.assertEqual(_unquote(preset["custom_features"]), "emulator")
        self.assertEqual(preset["runnable"], "false")
        self.assertEqual(options["architectures/x86_64"], "true")
        for abi in ("armeabi-v7a", "arm64-v8a", "x86"):
            self.assertEqual(options[f"architectures/{abi}"], "false", abi)
        self.assertEqual(_unquote(self.project["rendering"]["renderer/rendering_method.emulator"]), "gl_compatibility")
        # Same app identity and version as the device build, so it installs over it on an AVD.
        for key in ("package/unique_name", "version/code", "version/name", "screen/immersive_mode"):
            self.assertEqual(options[key], android[key], key)

    def test_android_release_preset_contract(self) -> None:
        # M6-01: Gradle build, App Bundle, Play target API (docs/08 §3 and §6).
        preset, options = self._preset("Android Release")
        _, debug = self._preset("Android")
        self.assertEqual(_unquote(preset["platform"]), "Android")
        self.assertEqual(options["gradle_build/use_gradle_build"], "true")
        self.assertEqual(options["gradle_build/export_format"], "1")  # 0 = APK, 1 = AAB
        self.assertEqual(_unquote(options["gradle_build/min_sdk"]), "24")
        self.assertGreaterEqual(int(_unquote(options["gradle_build/target_sdk"])), 36)
        self.assertTrue(_unquote(preset["export_path"]).endswith(".aab"))
        self.assertIn("android/*", _unquote(preset["exclude_filter"]))
        self.assertEqual(options["architectures/arm64-v8a"], "true")
        for abi in ("armeabi-v7a", "x86", "x86_64"):
            self.assertEqual(options[f"architectures/{abi}"], "false", abi)
        # The bundle and the debug APK are the same app.
        for key in ("package/unique_name", "package/name", "version/code", "screen/immersive_mode"):
            self.assertEqual(options[key], debug[key], key)

    def test_ios_preset_contract(self) -> None:
        # M6-02: the Xcode project is exported by tools/export_ios.sh; account data is injected there.
        preset, options = self._preset("iOS")
        _, android = self._preset("Android")
        self.assertEqual(_unquote(preset["platform"]), "iOS")
        self.assertEqual(_unquote(options["application/bundle_identifier"]), _unquote(android["package/unique_name"]))
        self.assertEqual(options["application/export_project_only"], "true")
        self.assertEqual(options["application/export_method_release"], "0")  # App Store
        self.assertGreaterEqual(float(_unquote(options["application/min_ios_version"])), 15.0)
        self.assertEqual(options["application/targeted_device_family"], "2")  # iPhone & iPad
        self.assertEqual(options["privacy/tracking_enabled"], "false")
        self.assertIn("android/*", _unquote(preset["exclude_filter"]))
        for key in (
            "application/app_store_team_id",
            "application/provisioning_profile_uuid_debug",
            "application/provisioning_profile_uuid_release",
        ):
            self.assertEqual(_unquote(options[key]), "", f"{key} must stay empty (injected by tools/export_ios.sh)")

    def test_every_preset_ships_the_language_files(self) -> None:
        # i18n/*.json are not Godot resources: without the include filter they are left out of the pack.
        for section, values in self.cfg.items():
            if section.endswith(".options") or "include_filter" not in values:
                continue
            self.assertIn("i18n/*.json", _unquote(values["include_filter"]), section)

    def test_webrtc_extension_ships_on_every_platform_with_its_licences(self) -> None:
        addon = ROOT / "addons" / "webrtc_native"
        libraries = _parse_cfg((addon / "webrtc_native.gdextension").read_text(encoding="utf-8"))["libraries"]
        for target in ("linux.{}.x86_64", "android.{}.arm64", "android.{}.x86_64", "ios.{}.arm64", "ios.{}.x86_64"):
            for build in ("debug", "release"):
                self.assertTrue((addon / _unquote(libraries[target.format(build)])).is_file(), target.format(build))
        for section, values in self.cfg.items():
            if "include_filter" in values:
                self.assertIn("addons/webrtc_native/LICENSE.*", _unquote(values["include_filter"]), section)
                self.assertNotIn("webrtc", _unquote(values["exclude_filter"]), section)
        # The library loads code of these projects; each needs its text.
        for part in ("libdatachannel", "libjuice", "libsrtp", "mbedtls", "plog", "usrsctp", "webrtc-native"):
            self.assertTrue((addon / f"LICENSE.{part}").is_file(), part)

    def test_no_secrets_in_presets(self) -> None:
        for section, values in self.cfg.items():
            for key, value in values.items():
                if key.startswith("keystore/"):
                    self.assertEqual(_unquote(value), "", f"{section}:{key} must stay empty (use env vars)")

    def test_android_version_code_follows_semver(self) -> None:
        version = _unquote(self.project["application"]["config/version"])
        major, minor, patch = (int(part) for part in version.split("."))
        for name in ("Android", "Android Release"):
            _, options = self._preset(name)
            self.assertEqual(int(options["version/code"]), major * 10000 + minor * 100 + patch, name)

    def test_landscape_orientation(self) -> None:
        # 0 = landscape, 4 = sensor landscape (Godot DisplayServer.ScreenOrientation).
        orientation = self.project["display"]["window/handheld/orientation"]
        self.assertIn(orientation, ("0", "4"))


if __name__ == "__main__":
    unittest.main()
