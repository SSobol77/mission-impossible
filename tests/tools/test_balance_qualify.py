# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Statistics of tools/balance_qualify.py (docs/16-balance-qualification.md); no flights."""
import json
import random
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import balance_qualify as bq  # noqa: E402


class BalanceQualifyTest(unittest.TestCase):
    def test_wilson_matches_known_values(self) -> None:
        low, high = bq.wilson(0, 10)
        self.assertAlmostEqual(low, 0.0)
        self.assertAlmostEqual(high, 0.278, places=3)
        low, high = bq.wilson(8, 10)
        self.assertAlmostEqual(low, 0.490, places=3)
        self.assertAlmostEqual(high, 0.943, places=3)
        self.assertEqual(bq.wilson(0, 0), (0.0, 1.0))

    def test_sequential_test_decides_clear_cases_quickly(self) -> None:
        test = bq.Sprt(0.75, 0.50)
        results = [test.add(True) for _ in range(8)]
        self.assertEqual(results[-1], bq.PASS)
        self.assertEqual(results[:-1], [bq.UNDECIDED] * 7)
        test = bq.Sprt(0.75, 0.50)
        self.assertEqual([test.add(False) for _ in range(5)][-1], bq.FAIL)

    def test_sequential_test_keeps_its_error_rates(self) -> None:
        rng = random.Random(1)
        for share, wrong in ((0.75, bq.FAIL), (0.50, bq.PASS)):
            errors = 0
            for _ in range(2000):
                test, verdict = bq.Sprt(0.75, 0.50), bq.UNDECIDED
                while verdict == bq.UNDECIDED:
                    verdict = test.add(rng.random() < share)
                errors += verdict == wrong
            self.assertLess(errors / 2000, 0.06)

    def test_sign_test(self) -> None:
        self.assertAlmostEqual(bq.sign_test(5, 0), 1 / 32)
        self.assertAlmostEqual(bq.sign_test(0, 5), 1.0)
        self.assertAlmostEqual(bq.sign_test(0, 0), 1.0)

    def test_points_count_draws_as_half(self) -> None:
        mean, low, high = bq.points_interval(40, 40, 20, 0.90)
        self.assertAlmostEqual(mean, 0.5)
        self.assertAlmostEqual(high - mean, mean - low)
        self.assertEqual(bq.points_interval(0, 0, 10, 0.95), (0.5, 0.5, 0.5))

    def test_equivalence_has_three_answers(self) -> None:
        self.assertEqual(bq.equivalence(0.48, 0.52, 0.47, 0.53), bq.PASS)
        self.assertEqual(bq.equivalence(0.46, 0.52, 0.47, 0.53), bq.UNDECIDED)
        self.assertEqual(bq.equivalence(0.54, 0.60, 0.47, 0.53), bq.FAIL)

    def test_staircase_finds_the_level_of_a_threshold_pilot(self) -> None:
        level, turned = bq.staircase(lambda strength, _index: strength >= 0.4, 12)
        self.assertTrue(turned)
        self.assertTrue(0.33 <= level <= 0.5)
        level, turned = bq.staircase(lambda _strength, _index: True, 12)
        self.assertAlmostEqual(level, bq.LEVELS[0])
        self.assertFalse(turned)

    def test_criteria_cover_every_campaign_mission(self) -> None:
        criteria = json.loads((bq.ROOT / "tools/balance_criteria.json").read_text(encoding="utf-8"))
        missions = {p.name for p in (bq.ROOT / "content/missions").iterdir() if re.fullmatch(r"m\d\d", p.name)}
        self.assertEqual(set(criteria["missions"]), missions - {"m00"})
        for mission, spec in criteria["missions"].items():
            for name in (spec["aircraft"], spec.get("rival", spec["aircraft"])):
                self.assertTrue((bq.ROOT / f"content/aircraft/{name}.tres").exists(), f"{mission}: {name}")
        for pair in criteria["duels"]:
            for name in pair.split(":"):
                self.assertTrue((bq.ROOT / f"content/aircraft/{name}.tres").exists(), name)


if __name__ == "__main__":
    unittest.main()
