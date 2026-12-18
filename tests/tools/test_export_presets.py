# SPDX-License-Identifier: GPL-2.0-only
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

    def test_no_secrets_in_presets(self) -> None:
        for section, values in self.cfg.items():
            for key, value in values.items():
                if key.startswith("keystore/"):
                    self.assertEqual(_unquote(value), "", f"{section}:{key} must stay empty (use env vars)")

    def test_android_version_code_follows_semver(self) -> None:
        _, options = self._preset("Android")
        version = _unquote(self.project["application"]["config/version"])
        major, minor, patch = (int(part) for part in version.split("."))
        self.assertEqual(int(options["version/code"]), major * 10000 + minor * 100 + patch)

    def test_landscape_orientation(self) -> None:
        # 0 = landscape, 4 = sensor landscape (Godot DisplayServer.ScreenOrientation).
        orientation = self.project["display"]["window/handheld/orientation"]
        self.assertIn(orientation, ("0", "4"))


if __name__ == "__main__":
    unittest.main()
