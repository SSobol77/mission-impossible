# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Verdicts and reports of tools/flight_qualify.py (M8-84); no Godot needed."""

import argparse
import csv
import json
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))

import flight_qualify  # noqa: E402


def options(**changes) -> argparse.Namespace:
    values = {"all_aircraft": False, "legacy_drones": False, "aircraft": [], "case": ""}
    return argparse.Namespace(**{**values, **changes})


def row(test: str, result: str) -> dict:
    checks = [{"name": "speed", "value": 1.0, "lowest": 0.0, "highest": 2.0, "met": result == "PASS"}]
    name, case = test.split(":")
    return {"id": test, "aircraft": name, "case": case, "checks": checks, "result": result, "reason": ""}


class FlightQualifyTest(unittest.TestCase):
    def setUp(self) -> None:
        self.specification = json.loads(flight_qualify.SPECIFICATION.read_text(encoding="utf-8"))

    def test_the_specification_has_530_cases(self) -> None:
        wanted = flight_qualify.select(self.specification, options(all_aircraft=True, legacy_drones=True))
        self.assertEqual(sum(len(tests) for tests in wanted.values()), 530)
        self.assertEqual(len({test for tests in wanted.values() for test in tests}), 530)

    def test_selection(self) -> None:
        one = flight_qualify.select(self.specification, options(aircraft=["blue_biplane_t1"], case="F07"))
        self.assertEqual(one, {"blue_biplane_t1": ["blue_biplane_t1:F07_BANK_TURN"]})
        for wrong in (options(), options(aircraft=["nobody"]), options(all_aircraft=True, case="X01")):
            with self.assertRaises(flight_qualify.ToolError):
                flight_qualify.select(self.specification, wrong)

    def test_every_crewed_aircraft_has_a_profile(self) -> None:
        self.assertEqual(flight_qualify.check_profiles(self.specification, flight_qualify.PROFILES), [])
        with tempfile.TemporaryDirectory() as name:
            (Path(name) / "stranger.tres").touch()
            problems = flight_qualify.check_profiles(self.specification, Path(name))
        self.assertEqual(len(problems), 31)

    def test_a_case_without_result_is_undecided(self) -> None:
        rows = flight_qualify.complete({"a": ["a:F01", "a:F02"]}, [row("a:F01", "PASS")])
        self.assertEqual([entry["result"] for entry in rows], ["PASS", "UNDECIDED"])
        self.assertEqual(flight_qualify.exit_code(rows), 2)

    def test_exit_codes(self) -> None:
        self.assertEqual(flight_qualify.exit_code([row("a:F01", "PASS")]), 0)
        self.assertEqual(flight_qualify.exit_code([row("a:F01", "PASS"), row("a:F02", "FAIL")]), 1)
        self.assertEqual(flight_qualify.exit_code([row("a:F01", "BLOCKED"), row("a:F02", "FAIL")]), 1)
        self.assertEqual(flight_qualify.exit_code([row("a:F01", "BLOCKED")]), 2)
        self.assertEqual(flight_qualify.exit_code([]), 2)

    def test_reports(self) -> None:
        rows = [row("a:F01", "PASS"), row("a:F02", "FAIL"), row("a:F03", "BLOCKED")]
        with tempfile.TemporaryDirectory() as name:
            folder = Path(name)
            flight_qualify.write_reports(folder, rows, {"schema": 1})
            suite = ET.parse(folder / "junit.xml").getroot()
            self.assertEqual((suite.get("tests"), suite.get("failures"), suite.get("errors")), ("3", "1", "1"))
            with (folder / "results.csv").open(encoding="utf-8") as file:
                self.assertEqual([line["result"] for line in csv.DictReader(file)], ["PASS", "FAIL", "BLOCKED"])
            self.assertEqual(json.loads((folder / "results.json").read_text(encoding="utf-8")), rows)


if __name__ == "__main__":
    unittest.main()
