# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Tests of tools/flight_log.py (M8-105)."""

from __future__ import annotations

import gzip
import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import flight_log  # noqa: E402


def header() -> str:
    """The TICK line of the game, so that reader and recorder cannot drift apart."""
    source = (ROOT / "src/flight/flight_recorder.gd").read_text(encoding="utf-8")
    block = re.search(r"const TICK: String = \((.*?)\n\)", source, re.S)
    assert block is not None
    return "".join(re.findall(r'"([^"]*)"', block.group(1)))


def sample() -> str:
    names = header().split(",")[1:]
    rows = []
    for i in range(20):
        values = dict.fromkeys(names, 0.0) | {"time_s": i / 10, "height_m": 100.0 + i, "buffet": 0.5 * (i < 5)}
        rows.append("T," + ",".join(f"{values[name]}" for name in names))
    return "\n".join(
        ["# aircraft: a:b", header(), "F,time_s,frame_ms", *rows, "F,0.5,16.0", "E,0.700,swing,12.50", "T,1.9"]
    )


class FlightLogTest(unittest.TestCase):
    def test_every_column_of_the_table_is_recorded(self) -> None:
        self.assertEqual([], [name for name in flight_log.COLUMNS if name not in header().split(",")])

    def test_facts_events_and_cut_lines(self) -> None:
        log = flight_log.parse(sample())
        self.assertEqual("a:b", log.facts["aircraft"])
        self.assertEqual(20, len(log.ticks))
        self.assertEqual([(0.7, "swing", 12.5)], log.events)
        text = "\n".join(flight_log.summary(log))
        self.assertIn("highest 119 m, shaken 25.0% of the time", text)
        self.assertIn("found: 1x swing", text)

    def test_keys_are_read(self) -> None:
        log = flight_log.parse(sample() + "\nK,0.250,altitude_down,1\nK,0.400,focus,0")
        self.assertEqual([(0.25, "altitude_down", True), (0.4, "focus", False)], log.keys)

    def test_span(self) -> None:
        lines = flight_log.table(flight_log.parse(sample()).ticks, 0.5, 1.0, 0.2)
        self.assertEqual(4, len(lines))

    def test_packed_plain_and_cut_files(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "log.csv.gz"
            packed = gzip.compress(sample().encode())
            path.write_bytes(packed)
            self.assertEqual(sample(), flight_log.text_of(path))
            path.write_bytes(packed[:-12])
            self.assertTrue(flight_log.text_of(path).startswith("# aircraft"))


if __name__ == "__main__":
    unittest.main()
