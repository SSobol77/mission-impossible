# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Comparison rules of tools/duel_probe.py (M9-08); the duel itself runs as its own CI step."""

import copy
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import duel_probe  # noqa: E402


def _report(role: str, sides: tuple[int, int]) -> dict:
    return {
        "role": role, "error": "", "bytes_per_second": 2300, "largest_packet": 81, "bad_packets": 0,
        "matches": [{"winner": 1, "blue": 2, "red": 1, "own_side": sides[0], "map": "border"},
                    {"winner": 0, "blue": 1, "red": 1, "own_side": sides[1], "map": "border"}],
    }


class DuelProbeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.host = _report("host", (1, 2))
        self.guest = _report("guest", (2, 1))

    def _problems_with(self, **changes: object) -> list[str]:
        guest = copy.deepcopy(self.guest)
        guest.update(changes)
        return duel_probe.compare(self.host, guest)

    def test_equal_reports_pass(self) -> None:
        self.assertEqual(duel_probe.compare(self.host, self.guest), [])

    def test_every_failure_is_reported(self) -> None:
        self.assertEqual(len(duel_probe.compare(self.host, None)), 1)
        self.assertTrue(self._problems_with(error="timeout"))
        self.assertTrue(self._problems_with(largest_packet=201))
        self.assertTrue(self._problems_with(bytes_per_second=5001))
        self.assertTrue(self._problems_with(bad_packets=1))
        self.assertTrue(self._problems_with(matches=self.guest["matches"][:1]))
        for key in ("winner", "blue", "red"):
            other = copy.deepcopy(self.guest)
            other["matches"][1][key] += 1
            self.assertEqual(len(duel_probe.compare(self.host, other)), 1, key)

    def test_sides_must_differ(self) -> None:
        self.guest["matches"][0]["own_side"] = 1
        self.assertEqual(len(duel_probe.compare(self.host, self.guest)), 1)

    def test_maps_must_be_equal(self) -> None:
        self.guest["matches"][1]["map"] = "death_valley"
        self.assertEqual(len(duel_probe.compare(self.host, self.guest)), 1)

    def test_report_is_found_in_a_log(self) -> None:
        self.assertEqual(duel_probe.parse_report('Godot\nduel_peer {"role": "host"}\n'), {"role": "host"})
        self.assertIsNone(duel_probe.parse_report("Godot\n"))
        self.assertTrue(duel_probe.RE_ERROR.search("SCRIPT ERROR: x"))


if __name__ == "__main__":
    unittest.main()
