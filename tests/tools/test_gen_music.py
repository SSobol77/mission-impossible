# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/gen_music.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import gen_music  # noqa: E402


class GenMusicTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.act2 = gen_music.render("act2")
        cls.win = gen_music.render("win")

    def test_deterministic(self) -> None:
        again = gen_music.render("act2")
        for rel, buf in self.act2.items():
            np.testing.assert_array_equal(buf, again[rel])

    def test_adaptive_track_has_four_equal_length_stems_on_the_bar_grid(self) -> None:
        self.assertEqual(len(self.act2), 4)
        lengths = {buf.shape for buf in self.act2.values()}
        self.assertEqual(len(lengths), 1)
        channels, samples = lengths.pop()
        self.assertEqual(channels, 2)
        bar_s = 4 * 60.0 / 112.0
        self.assertAlmostEqual(samples / gen_music.RATE, 16 * bar_s, delta=1.0 / gen_music.RATE)
        names = sorted(Path(rel).name for rel in self.act2)
        self.assertEqual(names, sorted(f"mus_act2_stem_{s}.ogg" for s in gen_music.STEMS))

    def test_loops_are_seamless(self) -> None:
        # Circular rendering: the jump from the last to the first sample is an ordinary sample step.
        for rel, buf in self.act2.items():
            steps = np.abs(np.diff(buf, axis=1))
            seam = np.abs(buf[:, 0] - buf[:, -1])
            self.assertLessEqual(float(np.max(seam)), float(np.percentile(steps, 99.9)) + 1e-9, rel)

    def test_no_clipping_and_stems_balanced(self) -> None:
        ceiling = gen_music.db_to_gain(gen_music.PEAK_DBFS)
        for rel, buf in {**self.act2, **self.win}.items():
            self.assertLessEqual(float(np.max(np.abs(buf))), ceiling + 1e-9, rel)
            self.assertGreater(float(np.sqrt(np.mean(buf**2))), 0.002, f"{rel} is nearly silent")

    def test_stinger_is_a_one_shot_of_about_seven_seconds(self) -> None:
        ((rel, buf),) = self.win.items()
        self.assertTrue(rel.startswith("stingers/"))
        self.assertTrue(6.0 <= buf.shape[1] / gen_music.RATE <= 8.0)
        tail = buf[:, -gen_music.RATE // 10 :]
        self.assertLess(float(np.max(np.abs(tail))), 0.05)

    def test_melody_stays_in_the_scale(self) -> None:
        style, _, bars, seed = gen_music.ACT_STYLES["act1"]
        allowed = {(style.key + step) % 12 for step in style.mode}
        for _, _, note in gen_music.melody(style, bars, seed):
            self.assertIn(note % 12, allowed)

    def test_manifest_and_generated_list_cover_every_file(self) -> None:
        manifest = json.loads(gen_music.MANIFEST.read_text(encoding="utf-8"))
        listed = gen_music.GENERATED_LIST.read_text(encoding="utf-8").splitlines()
        for entry in gen_music._generated_entries():
            path = entry.split(" | ")[0]
            self.assertIn(path, manifest)
            self.assertIn(entry, listed)
            self.assertTrue((gen_music.ROOT / path).is_file(), path)
        self.assertEqual(len(manifest), 24)

    def test_fingerprint_tolerates_last_bit_noise_only(self) -> None:
        ((_, buf),) = self.win.items()
        fp = gen_music.fingerprint(buf)
        noisy = buf + 1.0 / 32767.0
        self.assertTrue(gen_music._matches(fp, gen_music.fingerprint(noisy)))
        self.assertFalse(gen_music._matches(fp, gen_music.fingerprint(buf * 1.2)))


if __name__ == "__main__":
    unittest.main()
