# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit coverage of the launcher. Mocked adb responses do not certify a device."""
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
import SkyClans
import tools.android_emulator as android

ENV = {"ANDROID_HOME": "/sdk"}
SERIAL = "emulator-5554"


class EmulatorTests(unittest.TestCase):
    def test_emulator_renderer_only_changes_the_export_copy(self):
        source = (SkyClans.ROOT / "project.godot").read_text()
        default = android.emulator_settings(source, False)
        forced = android.emulator_settings(source, True)
        self.assertIn('renderer/rendering_method.mobile="mobile"', default)
        self.assertIn('renderer/rendering_method.mobile="gl_compatibility"', forced)
        self.assertIn('renderer/rendering_method="gl_compatibility"', forced)
        self.assertEqual(default, source)
        self.assertEqual(forced, android.emulator_settings(forced, True))

    def test_emulator_presets_enable_x86_64_only_in_the_debug_preset(self):
        source = (SkyClans.ROOT / "export_presets.cfg").read_text()
        staged = android.emulator_presets(source)
        self.assertIsNotNone(staged)
        sections = re.split(r"(?m)^(?=\[preset\.)", staged)
        debug = next(s for s in sections if s.startswith("[preset.1.options]"))
        release = next(s for s in sections if s.startswith("[preset.2.options]"))
        self.assertIn("architectures/x86_64=true", debug)
        self.assertIn("architectures/x86_64=false", release)
        # Only the "Android" debug preset changes; the tracked "Android Emulator" preset (M6-10)
        # already ships x86_64.
        self.assertEqual(staged.count("architectures/x86_64=true"), source.count("architectures/x86_64=true") + 1)
        self.assertIsNone(android.emulator_presets(source.replace('name="Android"\n', 'name="Phone"\n')))

    def test_only_query_online_emulators(self):
        with patch.object(android, "command", side_effect=[
            "List of devices attached\nUSB123\tdevice\nemulator-5556\toffline\nemulator-5554\tdevice",
            "Pixel\nOK"
        ]) as cmd:
            self.assertEqual(android.running(ENV), {"Pixel": SERIAL})
            self.assertEqual(cmd.call_args.args[2:], ("-s", SERIAL, "emu", "avd", "name"))

    def test_selection(self):
        with patch.object(android, "command", return_value="Pixel\nA\n"), \
                patch.object(android, "running", return_value={"Pixel": SERIAL}):
            self.assertEqual(android.select(ENV, None), "Pixel")
            self.assertEqual(android.select(ENV, "A"), "A")
            with self.assertRaisesRegex(RuntimeError, "Brak AVD"):
                android.select(ENV, "Unknown")

    def test_no_avd(self):
        with patch.object(android, "command", return_value=""):
            with self.assertRaisesRegex(RuntimeError, "Device Manager"):
                android.select(ENV, None)

    def test_create_only_when_local_image_available(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(android.platform, "machine", return_value="x86_64"), \
                patch.object(android.subprocess, "run") as run, patch.object(android, "command", return_value=""):
            sdk = Path(tmp)
            for path in ("system-images/android-35/google_apis/x86_64/system.img", "cmdline-tools/latest/bin/avdmanager"):
                file = sdk / path
                file.parent.mkdir(parents=True)
                file.touch(mode=0o700)
            run.return_value.returncode = 0
            self.assertEqual(android.select({"ANDROID_HOME": tmp}, None), "SkyClans_API_35")
            self.assertIn("system-images;android-35;google_apis;x86_64", run.call_args.args[0])
            self.assertNotIn("--force", run.call_args.args[0])

    def test_start_then_wait_for_package_service(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(android.subprocess, "Popen") as start, \
                patch.object(android, "running", side_effect=[{}, {"Pixel": SERIAL}, {"Pixel": SERIAL}]), \
                patch.object(android, "command", side_effect=["1", "", "1", "package:/system/a.apk", "29", "x86_64,x86"]), \
                patch.object(android.time, "sleep") as sleep:
            self.assertEqual(android.boot(ENV, "Pixel", Path(tmp) / "avd.log"), SERIAL)
            self.assertEqual(start.call_args.args[0][1:], ["-avd", "Pixel"])
            sleep.assert_called_once()

    def test_reuse_and_reject_32bit(self):
        with patch.object(android, "running", return_value={"Pixel": SERIAL}), \
                patch.object(android.subprocess, "Popen") as start, \
                patch.object(android, "command", side_effect=["1", "package:/a", "29", "x86"]):
            with self.assertRaisesRegex(RuntimeError, "x86_64"):
                android.boot(ENV, "Pixel", None)
            start.assert_not_called()

    def test_timeout(self):
        with patch.object(android, "running", return_value={"Pixel": SERIAL}):
            with self.assertRaisesRegex(RuntimeError, "nie jest gotowy"):
                android.boot(ENV, "Pixel", None, timeout=0)

    def test_never_install_on_phone_or_changed_target(self):
        with patch.object(android, "running", return_value={"Other": SERIAL}), patch.object(android, "command") as cmd:
            for target in ("USB123", SERIAL):
                with self.assertRaises(RuntimeError):
                    android.deploy(ENV, "Pixel", target, "game.apk")
            cmd.assert_not_called()

    def test_targeted_install_and_launch(self):
        with patch.object(android, "running", return_value={"Pixel": SERIAL}), patch.object(android.time, "sleep"), \
                patch.object(android, "command", side_effect=["Success", "Status: ok\nComplete", "1234"]) as cmd:
            android.deploy(ENV, "Pixel", SERIAL, "game.apk")
            for call in cmd.call_args_list:
                self.assertEqual(call.args[2:4], ("-s", SERIAL))
            self.assertEqual(cmd.call_args_list[0].args[4:], ("install", "--no-streaming", "-r", "game.apk"))
            self.assertIn(android.PACKAGE + "/com.godot.game.GodotAppLauncher", cmd.call_args_list[1].args)
            self.assertTrue(cmd.call_args_list[1].kwargs["include_stderr"])

    def test_activity_manager_output_on_stderr(self):
        with patch.object(android.subprocess, "run") as run:
            run.return_value = android.subprocess.CompletedProcess([], 0, "", "Status: ok\n")
            self.assertEqual(android.command(ENV, "adb", "shell", "am", include_stderr=True), "Status: ok")
            self.assertEqual(android.command(ENV, "adb", "devices"), "")

    def test_failures_stop_without_uninstall(self):
        for responses in (["Failure"], ["Success", "Error"], ["Success", "Status: ok", ""]):
            with patch.object(android, "running", return_value={"Pixel": SERIAL}), patch.object(android.time, "sleep"), \
                    patch.object(android, "command", side_effect=responses) as cmd:
                with self.assertRaises(RuntimeError):
                    android.deploy(ENV, "Pixel", SERIAL, "game.apk")
                self.assertEqual(cmd.call_count, len(responses))

    def test_offline_missing_and_corrupt_archive(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(android.Path, "home", return_value=Path(tmp)), \
                patch.dict(android.os.environ, {"XDG_DATA_HOME": tmp}), patch.object(android.urllib.request, "urlopen") as get:
            with self.assertRaisesRegex(RuntimeError, "Brak szablonów"):
                android.templates(Path(tmp), True)
            (Path(tmp) / "Downloads").mkdir()
            (Path(tmp) / "Downloads" / android.TPZ).write_bytes(b"broken")
            with self.assertRaisesRegex(RuntimeError, "SHA-512"):
                android.templates(Path(tmp), True)
            get.assert_not_called()

    def test_cli_pipeline(self):
        with patch.object(sys, "argv", ["SkyClans.py", "--android", "--avd", "Pixel"]), \
                patch.object(android, "toolchain", return_value=(ENV, "signer")), \
                patch.object(android, "select", return_value="Pixel") as select, \
                patch.object(SkyClans, "assets"), patch.object(SkyClans, "locate"), patch.object(SkyClans, "runtime"), \
                patch.object(android, "build", return_value="game.apk"), patch.object(android, "boot", return_value=SERIAL), \
                patch.object(android, "deploy") as deploy:
            self.assertEqual(SkyClans.main(), 0)
            select.assert_called_once_with(ENV, "Pixel")
            deploy.assert_called_once_with(ENV, "Pixel", SERIAL, "game.apk")
