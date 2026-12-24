# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Unit tests for tools/gen_sfx.py (run: python3 -m unittest discover -s tests/tools)."""

from __future__ import annotations

import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import gen_sfx  # noqa: E402


def _chunks(data: bytes) -> dict[bytes, bytes]:
    assert data[:4] == b"RIFF" and data[8:12] == b"WAVE"
    out: dict[bytes, bytes] = {}
    pos = 12
    while pos < len(data):
        cid = data[pos : pos + 4]
        size = struct.unpack("<I", data[pos + 4 : pos + 8])[0]
        out[cid] = data[pos + 8 : pos + 8 + size]
        pos += 8 + size + (size & 1)
    return out


class GenSfxTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.files = gen_sfx.build_all()

    def test_deterministic(self) -> None:
        again = gen_sfx.build_all()
        self.assertEqual(self.files, again)

    def test_format_48k_16bit_mono_no_clipping(self) -> None:
        for path, data in self.files.items():
            chunks = _chunks(data)
            fmt = struct.unpack("<HHIIHH", chunks[b"fmt "])
            self.assertEqual(fmt, (1, 1, 48000, 96000, 2, 16), path.name)
            pcm = chunks[b"data"]
            peak = max(abs(v) for (v,) in struct.iter_unpack("<h", pcm))
            self.assertLess(peak, 32767, path.name)
            self.assertGreater(peak, 3000, path.name)

    def test_loops_carry_forward_loop_over_whole_file(self) -> None:
        for path, data in self.files.items():
            chunks = _chunks(data)
            is_loop = path.name.endswith("_loop.wav")
            self.assertEqual(b"smpl" in chunks, is_loop, path.name)
            if is_loop:
                frames = len(chunks[b"data"]) // 2
                loop = struct.unpack("<6I", chunks[b"smpl"][36:60])
                self.assertEqual(loop[1], 0)
                self.assertEqual((loop[2], loop[3]), (0, frames - 1))

    def test_loops_are_seamless(self) -> None:
        for path, data in self.files.items():
            if not path.name.endswith("_loop.wav"):
                continue
            samples = [v for (v,) in struct.iter_unpack("<h", _chunks(data)[b"data"])]
            jump = abs(samples[0] - samples[-1])
            typical = sorted(abs(a - b) for a, b in zip(samples, samples[1:]))[int(len(samples) * 0.99)]
            self.assertLessEqual(jump, typical, path.name)

    def test_names_follow_asset_rules(self) -> None:
        for path in self.files:
            self.assertRegex(path.name, r"^sfx_neu_[a-z0-9_]+\.wav$")
            self.assertIn(path.parent.name, ("combat", "engines", "cockpit", "ui"))

    def test_catalogue_size_and_variations(self) -> None:
        names = [p.name for p in self.files]
        self.assertEqual(len(names), 94)
        for prefix, count in (
            ("sfx_neu_hit_metal_", 6),
            ("sfx_neu_hit_player_", 6),
            ("sfx_neu_exp_air_s_", 4),
            ("sfx_neu_exp_gnd_l_", 3),
            ("sfx_neu_aa_flak_burst_", 4),
            ("sfx_neu_gun_twin_start_", 3),
            ("sfx_neu_gun_twin_tail_", 2),
            ("sfx_neu_ui_", 12),
            ("sfx_neu_ui_star_", 3),
        ):
            self.assertEqual(sum(1 for n in names if n.startswith(prefix)), count, prefix)

    def test_ui_sounds_are_short_except_the_fanfare(self) -> None:
        # docs/assets/13-audio.md SFX-UI-*: < 300 ms, the unlock fanfare may be longer.
        for path, data in self.files.items():
            if path.parent.name != "ui":
                continue
            seconds = len(_chunks(data)[b"data"]) / 2 / gen_sfx.RATE
            if path.name == "sfx_neu_ui_unlock.wav":
                self.assertLess(seconds, 1.5)
            else:
                self.assertLessEqual(seconds, 0.3, path.name)

    def test_gun_loops_carry_whole_shots(self) -> None:
        # 1 s loops at the baked rate: the envelope has exactly `rate` attacks per loop.
        for kind, spec in gen_sfx.GUNS.items():
            path = next(p for p in self.files if p.name == f"sfx_neu_gun_{kind}_loop.wav")
            samples = [abs(v) for (v,) in struct.iter_unpack("<h", _chunks(self.files[path])[b"data"])]
            self.assertEqual(len(samples), 48000, kind)
            window = 480
            energy = [max(samples[i : i + window]) for i in range(0, len(samples), window)]
            loud = max(energy) * 0.5
            onsets = sum(1 for a, b in zip([energy[-1]] + energy, energy) if a < loud <= b)
            self.assertEqual(onsets, int(spec["rate"]), kind)


if __name__ == "__main__":
    unittest.main()
