#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the core SFX library (M2-11) procedurally: WAV 48 kHz, 16-bit, mono.

Every sound is synthesised from seeded noise and oscillators, so the files are own work
(no third-party samples, no licence obligations beyond the repository's) and byte-reproducible:
`--check` regenerates into memory and compares with the committed files.

Loops carry a RIFF `smpl` chunk with the loop points, so Godot's WAV importer
("Detect From WAV" loop mode) imports them as forward loops.

IDs and variation counts follow `docs/assets/13-audio.md` §2 (SFX-ENG-*, SFX-WIND-SPEED, SFX-GUN-*,
SFX-AA-FLAK, SFX-MSL-*, SFX-FLARE, SFX-BOMB-DROP, SFX-HIT-*, SFX-EXP-AIR/GND-*, warning tones, radio squelch M7-07). Files are named
`sfx_neu_<name>[_<nn>|_loop].wav` (docs/assets/README.md §2) in `assets/audio/sfx/{combat,engines,cockpit,ui}`
(UI sounds SFX-UI-*: M3-12).
Gun loops place shots on a circular buffer, so the loop is seamless without a crossfade.

Usage: python3 tools/gen_sfx.py [--check]
"""

from __future__ import annotations

import argparse
import math
import random
import struct
import sys
from collections.abc import Callable
from pathlib import Path

RATE = 48000
ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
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
    if not isinstance(cutoff_hz, list):
        a = 1.0 - math.exp(-2.0 * math.pi * cutoff_hz / RATE)
        for x in signal:
            y += a * (x - y)
            out.append(y)
        return out
    k = -2.0 * math.pi / RATE
    for x, fc in zip(signal, cutoff_hz):
        y += (1.0 - math.exp(k * fc)) * (x - y)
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


# --- Sound building blocks ----------------------------------------------------------------------


def _shot(count: int, seed: int, crack_hz: float, body_hz: float, thump_hz: float, decay_s: float) -> Samples:
    crack = _mul(_highpass(_noise(count, seed), crack_hz), _env_exp(count, 0.0005, decay_s * 0.45))
    body = _mul(_lowpass(_noise(count, seed + 1), body_hz), _env_exp(count, 0.001, decay_s))
    thump = _mul(_sine(count, thump_hz), _env_exp(count, 0.002, decay_s * 0.8))
    return _mix((0.6, crack), (1.0, body), (0.8, thump))


def _circular_add(out: Samples, sound: Samples, at: int) -> None:
    n = len(out)
    for i, v in enumerate(sound):
        out[(at + i) % n] += v


def _explosion(seconds: float, seed: int, body_hz: float, decay_s: float, sub_hz: float) -> Samples:
    count = _n(seconds)
    crack = _mul(_highpass(_noise(count, seed), 1500.0), _env_exp(count, 0.001, 0.02))
    sweep = [body_hz * (0.35 + 0.65 * math.exp(-i / (0.25 * RATE))) for i in range(count)]
    rumble = _mul(_lowpass(_lowpass(_noise(count, seed + 1), sweep), sweep), _env_exp(count, 0.004, decay_s))
    sub = _mul(_sine(count, sub_hz), _env_exp(count, 0.003, decay_s * 0.5))
    return _mix((0.35, crack), (1.6, rumble), (0.6, sub))


def _crackle(count: int, seed: int, start_s: float, density: float, decay_s: float) -> Samples:
    """Sparse debris clicks after `start_s`, density per second, fading with `decay_s`."""
    rng = random.Random(seed)
    out = [0.0] * count
    click = _mul(_highpass(_noise(_n(0.012), seed + 7), 2000.0), _env_exp(_n(0.012), 0.0005, 0.003))
    t = start_s
    while True:
        t += rng.expovariate(density)
        at = _n(t)
        if at + len(click) >= count:
            break
        gain = rng.uniform(0.3, 1.0) * math.exp(-(t - start_s) / decay_s)
        for i, v in enumerate(click):
            out[at + i] += gain * v
    return out


# --- Engines (loops, 1 s) ----------------------------------------------------------------------


def eng_prop(blade_hz: float, beat_hz: float, roar_hz: float, seed: int) -> Samples:
    """Propeller loop: blade-rate harmonics with chop (whole cycles per second) + engine roar."""
    count = _n(1.0) + _n(0.1)
    tone = _mix(*[(0.8 / k, _sine(count, blade_hz * k, k * 0.7)) for k in range(1, 7)])
    if beat_hz > 0.0:
        # Multi-engine aircraft: a second, slightly detuned blade set beats against the first.
        tone = _mix((1.0, tone), *[(0.6 / k, _sine(count, beat_hz * k, k * 1.3)) for k in range(1, 5)])
    chop = [0.75 + 0.25 * math.sin(2.0 * math.pi * blade_hz * i / RATE) for i in range(count)]
    roar = _lowpass(_lowpass(_noise(count, seed), roar_hz), roar_hz)
    return _normalize(_crossfade_loop(_mix((1.0, _mul(tone, chop)), (2.5, roar)), 0.1), -6.0)


def eng_jet(whine_hz: float, roar_hz: float, seed: int) -> Samples:
    """Jet loop: broadband roar + separate turbine whine layer (integer Hz, 3 Hz vibrato)."""
    count = _n(1.0) + _n(0.1)
    roar = _lowpass(_highpass(_noise(count, seed), 120.0), roar_hz)
    rumble = _lowpass(_lowpass(_noise(count, seed + 1), 180.0), 180.0)
    w = 2.0 * math.pi / RATE
    whine = [math.sin(w * whine_hz * i + 0.6 * math.sin(w * 3.0 * i)) for i in range(count)]
    return _normalize(_crossfade_loop(_mix((1.0, roar), (3.0, rumble), (0.12, whine)), 0.1), -6.0)


def eng_drone(rotor_hz: list[float], seed: int) -> Samples:
    """Drone buzz: bright rotor harmonics (whole cycles per second) + light hiss."""
    count = _n(1.0) + _n(0.1)
    layers: list[tuple[float, Samples]] = []
    for r in rotor_hz:
        layers += [(0.7 / k, _sine(count, r * k, k * 0.9 + r)) for k in range(1, 6)]
    hiss = _lowpass(_highpass(_noise(count, seed), 1500.0), 6000.0)
    return _normalize(_crossfade_loop(_mix(*layers, (0.6, hiss)), 0.1), -8.0)


def wind_speed() -> Samples:
    """Air rush: band-limited noise with a slow 1 Hz swell (whole cycle per loop)."""
    count = _n(2.0) + _n(0.2)
    rush = _lowpass(_highpass(_noise(count, 81), 300.0), 2500.0)
    swell = [0.8 + 0.2 * math.sin(2.0 * math.pi * 0.5 * i / RATE) for i in range(count)]
    return _normalize(_crossfade_loop(_mul(rush, swell), 0.2), -8.0)


# --- Guns ----------------------------------------------------------------------------------------

GUNS: dict[str, dict[str, float]] = {
    # rate: rounds per second of the loop (whole shots per 1 s loop).
    "light": {"rate": 18, "crack": 1400.0, "body": 3000.0, "thump": 150.0, "decay": 0.018, "seed": 100},
    "twin": {"rate": 14, "crack": 900.0, "body": 2200.0, "thump": 110.0, "decay": 0.025, "seed": 200},
    "turret": {"rate": 10, "crack": 700.0, "body": 1600.0, "thump": 80.0, "decay": 0.035, "seed": 300},
}


def gun_start(kind: str, variant: int) -> Samples:
    g = GUNS[kind]
    seed = int(g["seed"]) + variant * 3
    count = _n(0.16)
    shot = _shot(count, seed, g["crack"] * (1.0 + 0.08 * variant), g["body"], g["thump"], g["decay"] * 1.3)
    return _normalize(_fade(shot, 0.0, 0.02), -2.0)


def gun_loop(kind: str) -> Samples:
    g = GUNS[kind]
    count = _n(1.0)
    rate = int(g["rate"])
    out = [0.0] * count
    rng = random.Random(int(g["seed"]) + 50)
    for k in range(rate):
        shot = _shot(_n(0.12), int(g["seed"]) + 10 + k, g["crack"], g["body"], g["thump"], g["decay"])
        at = k * count // rate + rng.randint(0, _n(0.004))
        _circular_add(out, [v * rng.uniform(0.8, 1.0) for v in shot], at)
    return _normalize(out, -3.0)


def gun_tail(kind: str, variant: int) -> Samples:
    """Last shot plus a short, darker echo of the burst."""
    g = GUNS[kind]
    seed = int(g["seed"]) + 30 + variant * 5
    count = _n(0.6)
    shot = _shot(count, seed, g["crack"], g["body"], g["thump"], g["decay"])
    echo = _mul(_lowpass(_noise(count, seed + 2), 900.0 - 150.0 * variant), _env_exp(count, 0.03, 0.15))
    return _normalize(_fade(_mix((1.0, shot), (0.35, echo)), 0.0, 0.05), -3.0)


# --- Flak, missiles, flares ----------------------------------------------------------------------


def flak_shot(variant: int) -> Samples:
    count = _n(0.7)
    seed = 400 + variant * 3
    shot = _shot(count, seed, 600.0, 1400.0 - 100.0 * variant, 55.0 + 4.0 * variant, 0.09)
    boom = _mul(_lowpass(_noise(count, seed + 2), 250.0), _env_exp(count, 0.003, 0.18))
    return _normalize(_fade(_mix((1.0, shot), (1.5, boom)), 0.0, 0.05), -2.0)


def flak_burst(variant: int) -> Samples:
    """Distant airburst: muffled pop with a short debris crackle."""
    count = _n(0.9)
    seed = 420 + variant * 3
    pop = _explosion(0.9, seed, 700.0 + 80.0 * variant, 0.14, 60.0)
    return _normalize(_fade(_mix((1.0, pop), (0.25, _crackle(count, seed, 0.05, 30.0, 0.2))), 0.0, 0.05), -3.0)


def msl_launch(variant: int) -> Samples:
    count = _n(0.9 + 0.1 * variant)
    seed = 500 + variant * 3
    top = 5200.0 - 600.0 * variant
    sweep = [400.0 + top * min(1.0, i / (0.12 * RATE)) * math.exp(-i / (0.6 * RATE)) for i in range(count)]
    roar = _lowpass(_noise(count, seed), sweep)
    pop = _mul(_lowpass(_noise(count, seed + 1), 900.0), _env_exp(count, 0.001, 0.03))
    return _normalize(_fade(_mix((1.0, _mul(roar, _env_exp(count, 0.01, 0.35))), (0.6, pop)), 0.0, 0.05), -3.0)


def msl_fly(variant: int) -> Samples:
    """Flyby whoosh: band sweeps up while approaching and down after passing (Doppler-like)."""
    count = _n(1.4)
    mid = count * (0.45 + 0.1 * variant)
    sweep = [600.0 + 3800.0 * math.exp(-(((i - mid) / (0.22 * RATE)) ** 2)) for i in range(count)]
    noise = _lowpass(_highpass(_noise(count, 520 + variant), 200.0), sweep)
    env = [math.exp(-(((i - mid) / (0.3 * RATE)) ** 2)) for i in range(count)]
    return _normalize(_fade(_mul(noise, env), 0.02, 0.05), -4.0)


def flare(variant: int) -> Samples:
    count = _n(0.35 + 0.05 * variant)
    seed = 600 + variant * 3
    pop = _mul(_lowpass(_noise(count, seed), 1800.0 + 300.0 * variant), _env_exp(count, 0.001, 0.015))
    hiss = _mul(_highpass(_noise(count, seed + 1), 4000.0), _env_exp(count, 0.02, 0.12))
    return _normalize(_fade(_mix((1.0, pop), (0.5, hiss)), 0.0, 0.03), -4.0)


def bomb_drop(variant: int) -> Samples:
    """Bomb leaving its rack: metal clunk, then a whistle that falls and fades."""
    count = _n(0.9)
    seed = 640 + variant * 3
    clunk = _mix(
        (1.0, _mul(_lowpass(_noise(count, seed), 1400.0), _env_exp(count, 0.001, 0.03))),
        (0.8, _mul(_sine(count, 170.0 + 15.0 * variant), _env_exp(count, 0.001, 0.05))),
    )
    phase, whistle = 0.0, []
    for i in range(count):
        t = i / RATE
        phase += 2.0 * math.pi * (1500.0 - 180.0 * variant - 750.0 * t) / RATE
        whistle.append(math.sin(phase) * min(1.0, t / 0.12) * math.exp(-t / 0.35))
    return _normalize(_fade(_mix((1.0, clunk), (0.35, whistle)), 0.0, 0.05), -3.0)


# --- Hits ------------------------------------------------------------------------------------------


def hit_metal(variant: int) -> Samples:
    count = _n(0.16)
    seed = 700 + variant * 3
    f = 1.0 + 0.09 * (variant - 2.5)
    click = _mul(_highpass(_noise(count, seed), 3000.0), _env_exp(count, 0.0005, 0.006))
    ring = _mix(
        (0.6, _sine(count, 2310.0 * f)), (0.4, _sine(count, 3720.0 * f, 1.0)), (0.3, _sine(count, 5130.0 * f, 2.0))
    )
    ring = _mul(ring, _env_exp(count, 0.001, 0.03 + 0.004 * variant))
    return _normalize(_mix((1.0, click), (0.7, ring)), -4.0)


def hit_player(variant: int) -> Samples:
    """Hit on the player: closer and drier, more low end (thud + panel rattle), no long ring."""
    count = _n(0.14)
    seed = 750 + variant * 3
    thud = _mul(_lowpass(_noise(count, seed), 600.0 + 60.0 * variant), _env_exp(count, 0.001, 0.02))
    knock = _mul(_sine(count, 140.0 + 12.0 * variant), _env_exp(count, 0.001, 0.025))
    click = _mul(_highpass(_noise(count, seed + 1), 2500.0), _env_exp(count, 0.0005, 0.004))
    return _normalize(_mix((1.2, thud), (0.8, knock), (0.6, click)), -3.0)


# --- Explosions ------------------------------------------------------------------------------------

EXP_AIR = {"s": (1.2, 1800.0, 0.28, 55.0), "m": (2.0, 1200.0, 0.55, 42.0), "l": (2.8, 900.0, 0.85, 34.0)}
EXP_GND = {"s": (1.4, 1400.0, 0.32, 48.0), "m": (2.2, 1000.0, 0.6, 38.0), "l": (3.0, 750.0, 0.9, 30.0)}


def exp_air(size: str, variant: int) -> Samples:
    seconds, body, decay, sub = EXP_AIR[size]
    seed = 800 + 20 * "sml".index(size) + variant * 3
    boom = _explosion(seconds, seed, body * (1.0 + 0.07 * (variant - 1.5)), decay, sub)
    debris = _crackle(len(boom), seed + 2, 0.15, 12.0, 0.5)
    return _normalize(_fade(_mix((1.0, boom), (0.15, debris)), 0.0, 0.05), -2.0)


def exp_gnd(size: str, variant: int) -> Samples:
    """Ground blast: lower and dirtier than air, dirt/debris crackle; L has secondary cook-offs."""
    seconds, body, decay, sub = EXP_GND[size]
    seed = 900 + 20 * "sml".index(size) + variant * 3
    boom = _explosion(seconds, seed, body * (1.0 + 0.07 * (variant - 1.5)), decay, sub)
    dirt = _mul(_lowpass(_noise(len(boom), seed + 2), 450.0), _env_exp(len(boom), 0.01, decay * 0.7))
    debris = _crackle(len(boom), seed + 3, 0.1, 25.0, 0.7)
    layers: list[tuple[float, Samples]] = [(1.0, boom), (0.8, dirt), (0.25, debris)]
    if size == "l":
        for k, delay in enumerate((0.7 + 0.1 * variant, 1.4 + 0.15 * variant)):
            cook = [0.0] * _n(delay) + _explosion(seconds - delay, seed + 10 + k, 1600.0, 0.18, 60.0)
            layers.append((0.45, cook[: len(boom)]))
    return _normalize(_fade(_mix(*layers), 0.0, 0.05), -2.0)


# --- Cockpit warnings ------------------------------------------------------------------------------


def lock_tone() -> Samples:
    """Own lock progress: short soft 1 kHz beep (played in a rhythm, faster when locked)."""
    return _normalize(_fade(_sine(_n(0.07), 1000.0), 0.004, 0.01), -8.0)


def lock_warn() -> Samples:
    """Being locked: lower, longer 650 Hz pulse with a 3rd harmonic edge."""
    count = _n(0.16)
    tone = _mix((1.0, _sine(count, 650.0)), (0.25, _sine(count, 1950.0)))
    return _normalize(_fade(tone, 0.005, 0.02), -7.0)


def pull_up() -> Samples:
    """Ground or obstacle ahead: two quick rising sweeps 500 -> 1100 Hz (upwards = pull up)."""
    count = _n(0.13)
    phase = 0.0
    sweep: Samples = []
    for i in range(count):
        phase += 2.0 * math.pi * (500.0 + 600.0 * i / count) / RATE
        sweep.append(math.sin(phase) + 0.3 * math.sin(2.0 * phase))
    sweep = _fade(sweep, 0.005, 0.015)
    return _normalize(sweep + [0.0] * _n(0.04) + sweep, -5.0)


def msl_warn_loop() -> Samples:
    """Missile incoming: continuous fast two-tone warble 1600/1150 Hz, 0.4 s loop (4 x 0.1 s)."""
    seg = _n(0.1)
    out: Samples = []
    for k in range(4):
        # Whole cycles per segment keep the joins click-free (160 and 115 cycles).
        out += _sine(seg, 1600.0 if k % 2 == 0 else 1150.0)
    return _normalize(out, -6.0)


def radio_squelch_on() -> Samples:
    """Radio key-up (M7-07): a click, then a short burst of band-limited static (300 Hz-3.4 kHz)."""
    count = _n(0.14)
    click = _mul(_sine(count, 1400.0), _env_exp(count, 0.001, 0.006))
    hiss = _lowpass(_highpass(_noise(count, 1201), 300.0), 3400.0)
    hiss = _mul(hiss, [min(1.0, i / _n(0.01)) * (1.0 if i < _n(0.07) else max(0.0, 1.0 - (i - _n(0.07)) / _n(0.07))) for i in range(count)])
    return _normalize(_fade(_mix((0.6, click), (1.0, hiss)), 0.001, 0.01), -14.0)


def radio_squelch_off() -> Samples:
    """Radio un-key (M7-07): the 'kshh' tail of static with a falling band, ending in a soft click."""
    count = _n(0.22)
    sweep = [3400.0 - 2400.0 * (i / count) for i in range(count)]
    hiss = _lowpass(_highpass(_noise(count, 1202), 300.0), sweep)
    hiss = _mul(hiss, _env_exp(count, 0.005, 0.07))
    tail = [0.0] * (count - _n(0.012)) + _mul(_sine(_n(0.012), 900.0), _env_exp(_n(0.012), 0.001, 0.004))
    return _normalize(_fade(_mix((1.0, hiss), (0.5, tail)), 0.002, 0.02), -15.0)


# --- UI (M3-12, docs/assets/13-audio.md SFX-UI-*) -----------------------------------------------------


def _blip(freq_hz: float, seconds: float, decay_s: float, harmonic: float = 0.0) -> Samples:
    """Short sine blip with optional 2nd harmonic and an exponential decay."""
    count = _n(seconds)
    tone = _mix((1.0, _sine(count, freq_hz)), (harmonic, _sine(count, freq_hz * 2.0)))
    return _fade(_mul(tone, _env_exp(count, 0.002, decay_s)), 0.001, 0.008)


def _sequence(notes: list[tuple[float, float, float]], decay_s: float, harmonic: float = 0.2) -> Samples:
    """Notes (start s, frequency Hz, length s) mixed on one timeline."""
    total = max(start + length for start, _, length in notes)
    out = [0.0] * _n(total)
    for start, freq, length in notes:
        note = _blip(freq, length, decay_s, harmonic)
        at = _n(start)
        for i, v in enumerate(note):
            if at + i < len(out):
                out[at + i] += v
    return out


def ui_tap() -> Samples:
    """Button press: short soft click-blip at 1.4 kHz with a filtered noise tick."""
    click = _mul(_highpass(_noise(_n(0.012), 901), 2500.0), _env_exp(_n(0.012), 0.0005, 0.003))
    return _normalize(_mix((1.0, _blip(1400.0, 0.06, 0.018)), (0.35, click)), -10.0)


def ui_back() -> Samples:
    """Back / cancel: two descending blips."""
    return _normalize(_sequence([(0.0, 1100.0, 0.06), (0.05, 820.0, 0.08)], 0.02), -11.0)


def ui_confirm() -> Samples:
    """Confirm / start: rising major third."""
    return _normalize(_sequence([(0.0, 880.0, 0.08), (0.07, 1108.7, 0.14)], 0.04), -9.0)


def ui_error() -> Samples:
    """Error / not allowed: low buzzy double pulse."""
    count = _n(0.09)
    buzz = _mix((1.0, _sine(count, 220.0)), (0.5, _sine(count, 330.0)), (0.3, _sine(count, 660.0)))
    pulse = _fade(_mul(buzz, _env_exp(count, 0.003, 0.05)), 0.002, 0.01)
    gap = [0.0] * _n(0.04)
    return _normalize(pulse + gap + pulse, -9.0)


def ui_purchase() -> Samples:
    """Purchase: bright coin-like chime (two high partials)."""
    return _normalize(_sequence([(0.0, 1975.5, 0.25), (0.06, 2637.0, 0.24)], 0.08, 0.35), -10.0)


def ui_star(index: int) -> Samples:
    """Star earned: sparkle chime; stars 1..3 step up a fifth-based ladder."""
    base = (1046.5, 1318.5, 1568.0)[index]
    return _normalize(_sequence([(0.0, base, 0.22), (0.03, base * 2.0, 0.2), (0.06, base * 1.5, 0.22)], 0.07), -9.0)


def ui_unlock() -> Samples:
    """Unlock fanfare (~1 s): rising arpeggio C-E-G-C with a held top note."""
    notes = [(0.0, 523.25, 0.18), (0.12, 659.25, 0.18), (0.24, 783.99, 0.18), (0.36, 1046.5, 0.65)]
    held = _sequence(notes, 0.25, 0.3)
    return _normalize(_fade(held, 0.002, 0.12), -8.0)


def ui_toggle() -> Samples:
    """Toggle / checkbox: crisp two-step click."""
    return _normalize(_sequence([(0.0, 1800.0, 0.03), (0.025, 2400.0, 0.04)], 0.01, 0.0), -12.0)


def ui_tick() -> Samples:
    """Count-up / slider step: tiny 2.2 kHz tick."""
    return _normalize(_blip(2200.0, 0.025, 0.006), -14.0)


def ui_open() -> Samples:
    """Panel open: soft upward swoosh (band-limited noise sweep)."""
    count = _n(0.18)
    sweep = [600.0 + 3400.0 * (i / count) for i in range(count)]
    noise = _lowpass(_highpass(_noise(count, 902), 400.0), sweep)
    return _normalize(_fade(_mul(noise, _env_exp(count, 0.06, 0.05)), 0.01, 0.04), -14.0)


def _catalogue() -> dict[str, Callable[[], Samples]]:
    """Relative path under assets/audio/sfx -> generator. Loops end in `_loop.wav`."""
    c: dict[str, Callable[[], Samples]] = {}
    for size, blade, beat, roar in (("s", 60.0, 0.0, 900.0), ("m", 45.0, 0.0, 700.0), ("l", 30.0, 31.0, 450.0)):
        c[f"engines/sfx_neu_eng_prop_{size}_loop.wav"] = lambda b=blade, t=beat, r=roar, s=size: eng_prop(
            b, t, r, 10 + ord(s)
        )
    for size, whine, roar in (("s", 3100.0, 3800.0), ("m", 2600.0, 3000.0), ("l", 2100.0, 2400.0)):
        c[f"engines/sfx_neu_eng_jet_{size}_loop.wav"] = lambda w=whine, r=roar, s=size: eng_jet(w, r, 20 + ord(s))
    c["engines/sfx_neu_eng_drone_quad_loop.wav"] = lambda: eng_drone([180.0, 183.0, 186.0, 189.0], 31)
    c["engines/sfx_neu_eng_drone_prop_loop.wav"] = lambda: eng_drone([120.0], 32)
    c["engines/sfx_neu_wind_speed_loop.wav"] = wind_speed
    for kind in GUNS:
        for v in range(3):
            c[f"combat/sfx_neu_gun_{kind}_start_{v + 1:02d}.wav"] = lambda k=kind, v=v: gun_start(k, v)
        c[f"combat/sfx_neu_gun_{kind}_loop.wav"] = lambda k=kind: gun_loop(k)
        for v in range(2):
            c[f"combat/sfx_neu_gun_{kind}_tail_{v + 1:02d}.wav"] = lambda k=kind, v=v: gun_tail(k, v)
    for v in range(4):
        c[f"combat/sfx_neu_aa_flak_shot_{v + 1:02d}.wav"] = lambda v=v: flak_shot(v)
        c[f"combat/sfx_neu_aa_flak_burst_{v + 1:02d}.wav"] = lambda v=v: flak_burst(v)
    for v in range(3):
        c[f"combat/sfx_neu_msl_launch_{v + 1:02d}.wav"] = lambda v=v: msl_launch(v)
        c[f"combat/sfx_neu_flare_{v + 1:02d}.wav"] = lambda v=v: flare(v)
    for v in range(2):
        c[f"combat/sfx_neu_bomb_drop_{v + 1:02d}.wav"] = lambda v=v: bomb_drop(v)
    for v in range(2):
        c[f"combat/sfx_neu_msl_fly_{v + 1:02d}.wav"] = lambda v=v: msl_fly(v)
    for v in range(6):
        c[f"combat/sfx_neu_hit_metal_{v + 1:02d}.wav"] = lambda v=v: hit_metal(v)
        c[f"combat/sfx_neu_hit_player_{v + 1:02d}.wav"] = lambda v=v: hit_player(v)
    for size, count in (("s", 4), ("m", 4), ("l", 3)):
        for v in range(count):
            c[f"combat/sfx_neu_exp_air_{size}_{v + 1:02d}.wav"] = lambda s=size, v=v: exp_air(s, v)
            c[f"combat/sfx_neu_exp_gnd_{size}_{v + 1:02d}.wav"] = lambda s=size, v=v: exp_gnd(s, v)
    c["cockpit/sfx_neu_lock_tone.wav"] = lock_tone
    c["cockpit/sfx_neu_lock_warn.wav"] = lock_warn
    c["cockpit/sfx_neu_msl_warn_loop.wav"] = msl_warn_loop
    c["cockpit/sfx_neu_pull_up.wav"] = pull_up
    c["cockpit/sfx_neu_radio_squelch_on.wav"] = radio_squelch_on
    c["cockpit/sfx_neu_radio_squelch_off.wav"] = radio_squelch_off
    for name, fn in (
        ("tap", ui_tap), ("back", ui_back), ("confirm", ui_confirm), ("error", ui_error),
        ("purchase", ui_purchase), ("unlock", ui_unlock), ("toggle", ui_toggle), ("tick", ui_tick),
        ("open", ui_open),
    ):
        c[f"ui/sfx_neu_ui_{name}.wav"] = fn
    for v in range(3):
        c[f"ui/sfx_neu_ui_star_{v + 1:02d}.wav"] = lambda v=v: ui_star(v)
    return c


SOUNDS: dict[str, Callable[[], Samples]] = _catalogue()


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
    for name, fn in SOUNDS.items():
        files[SFX_DIR / name] = encode_wav(fn(), name.endswith("_loop.wav"))
    return files


def _generated_entries() -> list[str]:
    return [f"{(SFX_DIR / name).relative_to(ROOT).as_posix()} | {COMMAND}" for name in SOUNDS]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify committed files are up to date")
    args = parser.parse_args()
    files = build_all()
    listed = GENERATED_LIST.read_text(encoding="utf-8").splitlines()
    expected = _generated_entries()
    missing = [e for e in expected if e not in listed]
    # Entries of this generator that no longer correspond to a sound (renamed/removed files).
    obsolete = [e for e in listed if e.endswith(f"| {COMMAND}") and e not in expected]
    if args.check:
        stale = [p for p, data in files.items() if not p.exists() or p.read_bytes() != data]
        for p in stale:
            print(f"{p.relative_to(ROOT)}: out of date, run {COMMAND}")
        for e in missing:
            print(f"assets/generated_assets.txt: missing entry '{e}'")
        for e in obsolete:
            print(f"assets/generated_assets.txt: obsolete entry '{e}'")
        return 1 if stale or missing or obsolete else 0
    for path, data in files.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(f"wrote {path.relative_to(ROOT)} ({len(data)} bytes)")
    if missing or obsolete:
        kept = [e for e in listed if e not in obsolete] + missing
        GENERATED_LIST.write_text("\n".join(kept) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
