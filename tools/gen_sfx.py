#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Generate the baseline combat SFX (M2-08) procedurally: WAV 48 kHz, 16-bit, mono.

Every sound is synthesised from seeded noise and oscillators, so the files are own work
(no third-party samples, no licence obligations beyond the repository's) and byte-reproducible:
`--check` regenerates into memory and compares with the committed files.

Loops carry a RIFF `smpl` chunk with the loop points, so Godot's WAV importer
("Detect From WAV" loop mode) imports them as forward loops.

Final, designed sounds replace these in M2-11 (`docs/assets/13-audio.md` §2).

Usage: python3 tools/gen_sfx.py [--check]
"""

from __future__ import annotations

import argparse
import math
import random
import struct
import sys
from pathlib import Path

RATE = 48000
ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio" / "sfx" / "combat"
GENERATED_LIST = ROOT / "assets" / "generated_assets.txt"
COMMAND = "python3 tools/gen_sfx.py"

Samples = list[float]


def _n(seconds: float) -> int:
    return int(round(seconds * RATE))


def _noise(count: int, seed: int) -> Samples:
    rng = random.Random(seed)
    return [rng.random() * 2.0 - 1.0 for _ in range(count)]


def _lowpass(signal: Samples, cutoff_hz: float | list[float]) -> Samples:
    """One-pole low-pass; `cutoff_hz` may be a per-sample list (sweeps)."""
    out: Samples = []
    y = 0.0
    for i, x in enumerate(signal):
        fc = cutoff_hz[i] if isinstance(cutoff_hz, list) else cutoff_hz
        a = 1.0 - math.exp(-2.0 * math.pi * fc / RATE)
        y += a * (x - y)
        out.append(y)
    return out


def _highpass(signal: Samples, cutoff_hz: float) -> Samples:
    low = _lowpass(signal, cutoff_hz)
    return [x - l for x, l in zip(signal, low)]


def _env_exp(count: int, attack_s: float, decay_s: float) -> Samples:
    """Linear attack, exponential decay with time constant `decay_s`."""
    attack = max(1, _n(attack_s))
    return [i / attack if i < attack else math.exp(-(i - attack) / (decay_s * RATE)) for i in range(count)]


def _sine(count: int, freq_hz: float, phase: float = 0.0) -> Samples:
    w = 2.0 * math.pi * freq_hz / RATE
    return [math.sin(phase + w * i) for i in range(count)]


def _fade(signal: Samples, fade_in_s: float, fade_out_s: float) -> Samples:
    count = len(signal)
    fi = max(1, _n(fade_in_s))
    fo = max(1, _n(fade_out_s))
    out = list(signal)
    for i in range(min(fi, count)):
        out[i] *= i / fi
    for i in range(min(fo, count)):
        out[count - 1 - i] *= i / fo
    return out


def _mix(*layers: tuple[float, Samples]) -> Samples:
    count = max(len(s) for _, s in layers)
    out = [0.0] * count
    for gain, s in layers:
        for i, v in enumerate(s):
            out[i] += gain * v
    return out


def _mul(a: Samples, b: Samples) -> Samples:
    return [x * y for x, y in zip(a, b)]


def _normalize(signal: Samples, peak_dbfs: float) -> Samples:
    peak = max(abs(v) for v in signal) or 1.0
    target = 10.0 ** (peak_dbfs / 20.0)
    return [v * target / peak for v in signal]


def _crossfade_loop(signal: Samples, fade_s: float) -> Samples:
    """Makes `signal` seamless: its tail is blended into its head, the tail is dropped."""
    f = _n(fade_s)
    body = signal[: len(signal) - f]
    tail = signal[len(signal) - f :]
    for i in range(f):
        t = i / f
        body[i] = body[i] * t + tail[i] * (1.0 - t)
    return body


# --- Sounds -------------------------------------------------------------------------------------


def gun_twin_shot() -> Samples:
    count = _n(0.09)
    crack = _mul(_highpass(_noise(count, 11), 900.0), _env_exp(count, 0.001, 0.012))
    body = _mul(_lowpass(_noise(count, 12), 2200.0), _env_exp(count, 0.001, 0.025))
    thump = _mul(_sine(count, 110.0), _env_exp(count, 0.002, 0.02))
    return _normalize(_mix((0.6, crack), (1.0, body), (0.8, thump)), -3.0)


def hit_metal() -> Samples:
    count = _n(0.16)
    click = _mul(_highpass(_noise(count, 21), 3000.0), _env_exp(count, 0.0005, 0.006))
    ring = _mix((0.6, _sine(count, 2310.0)), (0.4, _sine(count, 3720.0, 1.0)), (0.3, _sine(count, 5130.0, 2.0)))
    ring = _mul(ring, _env_exp(count, 0.001, 0.035))
    return _normalize(_mix((1.0, click), (0.7, ring)), -4.0)


def _explosion(seconds: float, seed: int, body_hz: float, decay_s: float, sub_hz: float) -> Samples:
    count = _n(seconds)
    crack = _mul(_highpass(_noise(count, seed), 1500.0), _env_exp(count, 0.001, 0.02))
    sweep = [body_hz * (0.35 + 0.65 * math.exp(-i / (0.25 * RATE))) for i in range(count)]
    rumble = _mul(_lowpass(_lowpass(_noise(count, seed + 1), sweep), sweep), _env_exp(count, 0.004, decay_s))
    sub = _mul(_sine(count, sub_hz), _env_exp(count, 0.003, decay_s * 0.5))
    return _normalize(_fade(_mix((0.35, crack), (1.6, rumble), (0.6, sub)), 0.0, 0.05), -2.0)


def exp_air_s() -> Samples:
    return _explosion(1.2, 31, 1800.0, 0.28, 55.0)


def exp_air_m() -> Samples:
    return _explosion(2.0, 41, 1200.0, 0.55, 42.0)


def msl_launch() -> Samples:
    count = _n(0.9)
    sweep = [400.0 + 5200.0 * min(1.0, i / (0.12 * RATE)) * math.exp(-i / (0.6 * RATE)) for i in range(count)]
    roar = _lowpass(_noise(count, 51), sweep)
    env = _env_exp(count, 0.01, 0.35)
    pop = _mul(_lowpass(_noise(count, 52), 900.0), _env_exp(count, 0.001, 0.03))
    return _normalize(_fade(_mix((1.0, _mul(roar, env)), (0.6, pop)), 0.0, 0.05), -3.0)


def flare_pop() -> Samples:
    count = _n(0.35)
    pop = _mul(_lowpass(_noise(count, 61), 1800.0), _env_exp(count, 0.001, 0.015))
    hiss = _mul(_highpass(_noise(count, 62), 4000.0), _env_exp(count, 0.02, 0.12))
    return _normalize(_fade(_mix((1.0, pop), (0.5, hiss)), 0.0, 0.03), -4.0)


def eng_prop_m_loop() -> Samples:
    """1 s loop: 4-blade prop at 45 Hz blade rate (whole cycles) + engine roar."""
    count = _n(1.0) + _n(0.1)
    blade = 45.0
    tone = _mix(*[(0.8 / k, _sine(count, blade * k, k * 0.7)) for k in range(1, 7)])
    # Blade "chop": amplitude modulation at blade rate, whole cycles per loop.
    chop = [0.75 + 0.25 * math.sin(2.0 * math.pi * blade * i / RATE) for i in range(count)]
    roar = _lowpass(_lowpass(_noise(count, 71), 700.0), 700.0)
    loop = _crossfade_loop(_mix((1.0, _mul(tone, chop)), (2.5, roar)), 0.1)
    return _normalize(loop, -6.0)


def lock_tone() -> Samples:
    """Own lock progress: short soft 1 kHz beep (played in a rhythm, faster when locked)."""
    return _normalize(_fade(_sine(_n(0.07), 1000.0), 0.004, 0.01), -8.0)


def lock_warn() -> Samples:
    """Being locked: lower, longer 650 Hz pulse with a 5th harmonic edge."""
    count = _n(0.16)
    tone = _mix((1.0, _sine(count, 650.0)), (0.25, _sine(count, 1950.0)))
    return _normalize(_fade(tone, 0.005, 0.02), -7.0)


def msl_warn_loop() -> Samples:
    """Missile incoming: continuous fast two-tone warble 1600/1150 Hz, 0.4 s loop (4 x 0.1 s)."""
    seg = _n(0.1)
    out: Samples = []
    for k in range(4):
        freq = 1600.0 if k % 2 == 0 else 1150.0
        # Whole cycles per segment keep the joins click-free (160 and 115 cycles).
        out += _sine(seg, freq)
    return _normalize(out, -6.0)


SOUNDS: dict[str, tuple[object, bool]] = {
    "sfx_gun_twin_shot.wav": (gun_twin_shot, False),
    "sfx_hit_metal_01.wav": (hit_metal, False),
    "sfx_exp_air_s_01.wav": (exp_air_s, False),
    "sfx_exp_air_m_01.wav": (exp_air_m, False),
    "sfx_msl_launch_01.wav": (msl_launch, False),
    "sfx_flare_pop_01.wav": (flare_pop, False),
    "sfx_eng_prop_m_loop.wav": (eng_prop_m_loop, True),
    "sfx_lock_tone.wav": (lock_tone, False),
    "sfx_lock_warn.wav": (lock_warn, False),
    "sfx_msl_warn_loop.wav": (msl_warn_loop, True),
}


def encode_wav(samples: Samples, loop: bool) -> bytes:
    pcm = b"".join(struct.pack("<h", max(-32767, min(32767, int(round(v * 32767.0))))) for v in samples)
    fmt = struct.pack("<HHIIHH", 1, 1, RATE, RATE * 2, 2, 16)
    chunks = b"fmt " + struct.pack("<I", len(fmt)) + fmt
    chunks += b"data" + struct.pack("<I", len(pcm)) + pcm
    if loop:
        # smpl chunk: manufacturer, product, period (ns), unity note, pitch fraction, SMPTE format,
        # SMPTE offset, loop count, sampler data; then one loop: id, type 0 (forward), start, end
        # (inclusive sample index), fraction, play count 0 (infinite).
        smpl = struct.pack("<9I", 0, 0, 1_000_000_000 // RATE, 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, len(samples) - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    return b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks


def build_all() -> dict[Path, bytes]:
    files: dict[Path, bytes] = {}
    for name, (fn, loop) in SOUNDS.items():
        files[OUT_DIR / name] = encode_wav(fn(), loop)  # type: ignore[operator]
    return files


def _generated_entries() -> list[str]:
    return [f"{(OUT_DIR / name).relative_to(ROOT).as_posix()} | {COMMAND}" for name in SOUNDS]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify committed files are up to date")
    args = parser.parse_args()
    files = build_all()
    listed = GENERATED_LIST.read_text(encoding="utf-8").splitlines()
    missing = [e for e in _generated_entries() if e not in listed]
    if args.check:
        stale = [p for p, data in files.items() if not p.exists() or p.read_bytes() != data]
        for p in stale:
            print(f"{p.relative_to(ROOT)}: out of date, run {COMMAND}")
        for e in missing:
            print(f"assets/generated_assets.txt: missing entry '{e}'")
        return 1 if stale or missing else 0
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for path, data in files.items():
        path.write_bytes(data)
        print(f"wrote {path.relative_to(ROOT)} ({len(data)} bytes)")
    if missing:
        with GENERATED_LIST.open("a", encoding="utf-8") as fh:
            for e in missing:
                fh.write(e + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
