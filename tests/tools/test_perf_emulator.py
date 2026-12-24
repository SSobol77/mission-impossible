# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/perf_emulator.py helpers (M6-05)."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import perf_emulator  # noqa: E402


class PerfEmulatorTest(unittest.TestCase):
    def test_only_running_emulators_are_selected(self) -> None:
        output = "List of devices attached\nemulator-5554\tdevice\nR58N12\tdevice\nemulator-5556\toffline\n"
        self.assertEqual(perf_emulator.emulator_serials(output), ["emulator-5554"])

    def test_avd_name_skips_console_ok(self) -> None:
        self.assertEqual(perf_emulator.avd_name("sc_medium_phone\r\nOK\r\n"), "sc_medium_phone")
        self.assertEqual(perf_emulator.avd_name("OK\n"), "unknown_avd")

    def test_only_capture_csvs_are_listed(self) -> None:
        listing = "record.flag benchmark_20261218-230520.csv m03_20261218-231000.csv notes.txt"
        self.assertEqual(
            perf_emulator.benchmark_csvs(listing),
            ["benchmark_20261218-230520.csv", "m03_20261218-231000.csv"],
        )

    def test_annotate_appends_host_columns(self) -> None:
        text = 'label,adapter,p95_ms\nbenchmark,"Adreno, v2",21.5\n'
        out = perf_emulator.annotate_csv(text, {"avd": "sc_medium_phone", "commit": "abc123"})
        lines = out.strip().split("\n")
        self.assertEqual(lines[0], "label,adapter,p95_ms,avd,serial,host_cpu,host_gpu,commit")
        self.assertEqual(lines[1], 'benchmark,"Adreno, v2",21.5,sc_medium_phone,,,,abc123')

    def test_annotate_rejects_empty_input(self) -> None:
        with self.assertRaises(ValueError):
            perf_emulator.annotate_csv("", {})


if __name__ == "__main__":
    unittest.main()
