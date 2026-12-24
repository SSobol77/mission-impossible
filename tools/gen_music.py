#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the adaptive soundtrack (M7-06) procedurally: OGG Vorbis q5, 48 kHz stereo.

Tracks follow `docs/assets/13-audio.md` §3:

- MUS-MENU (90 s loop, full mix), MUS-BRIEF (calm loop, full mix), MUS-WIN / MUS-LOSE (stingers),
- MUS-ACT1..ACT4 and MUS-FINALE: four stems each (`base`, `perc_low`, `perc_high`, `lead`) with the
  same tempo and length, so `AudioStreamSynchronized` can play them in lockstep and the music
  director only changes stem gains (no restart, no gap).

Everything is synthesised from seeded oscillators and noise (additive synthesis, drum models, an
FFT convolution reverb), so the files are own work under the project licence. Every note of a loop
is written onto a circular buffer and the reverb is a circular convolution, so the loop points are
seamless by construction.

Reproducibility: the PCM rendering is deterministic (seeded `numpy.random.Generator`). Vorbis
encoder output depends on the libvorbis build, so `--check` does not re-encode. It verifies
- that the rendered PCM still matches the fingerprints in `tools/gen_music_manifest.json`
  (RMS per second, per stem, with a small tolerance for libm differences),
- that every committed `.ogg` exists and has the SHA-256 recorded when it was encoded,
- the entries in `assets/generated_assets.txt`.
Writing (no `--check`) needs `ffmpeg` with libvorbis.

Usage: python3 tools/gen_music.py [--check] [--only act1,menu]
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import subprocess
import sys
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

RATE = 48000
ROOT = Path(__file__).resolve().parent.parent
MUSIC_DIR = ROOT / "assets" / "audio" / "music"
MANIFEST = ROOT / "tools" / "gen_music_manifest.json"
GENERATED_LIST = ROOT / "assets" / "generated_assets.txt"
COMMAND = "python3 tools/gen_music.py"
STEMS = ("base", "perc_low", "perc_high", "lead")
# Full-mix RMS target and true-peak ceiling of every track (13-audio.md §5 leaves headroom for SFX).
TARGET_RMS_DBFS = -20.0
PEAK_DBFS = -1.5
FINGERPRINT_TOLERANCE = 2e-3
VORBIS_QUALITY = "5"

Stereo = np.ndarray  # shape (2, n), float64

MAJOR = (0, 2, 4, 5, 7, 9, 11)
MINOR = (0, 2, 3, 5, 7, 8, 10)
HARMONIC_MINOR = (0, 2, 3, 5, 7, 8, 11)


def midi_hz(note: float) -> float:
    return 440.0 * 2.0 ** ((note - 69.0) / 12.0)


def db_to_gain(db: float) -> float:
    return 10.0 ** (db / 20.0)


# --- Instruments -------------------------------------------------------------------------------


def _t(count: int) -> np.ndarray:
    return np.arange(count, dtype=np.float64) / RATE


def adsr(count: int, attack_s: float, decay_s: float, sustain: float, release_s: float) -> np.ndarray:
    """Attack, decay to `sustain`, hold, linear release over the last `release_s`."""
    t = _t(count)
    env = np.where(
        t < attack_s,
        t / max(attack_s, 1e-6),
        sustain + (1.0 - sustain) * np.exp(-(t - attack_s) / max(decay_s, 1e-6)),
    )
    release = max(1, int(release_s * RATE))
    if count > release:
        env[-release:] *= np.linspace(1.0, 0.0, release)
    else:
        env *= np.linspace(1.0, 0.0, count)
    return env


def additive(
    count: int,
    freq: float,
    rolloff: float,
    max_hz: float = 7000.0,
    odd_only: bool = False,
    brightness: np.ndarray | None = None,
    vibrato: tuple[float, float] = (0.0, 0.0),
    phase: float = 0.0,
) -> np.ndarray:
    """Band-limited saw/square-like tone: harmonic k has amplitude k^-rolloff.

    `brightness` (0..1 per sample) scales the upper harmonics, like a filter envelope;
    `vibrato` = (rate Hz, depth in semitones).
    """
    t = _t(count)
    rate, depth = vibrato
    if depth > 0.0:
        inst = freq * 2.0 ** (depth / 12.0 * np.sin(2.0 * math.pi * rate * t))
        base_phase = 2.0 * math.pi * np.cumsum(inst) / RATE + phase
    else:
        base_phase = 2.0 * math.pi * freq * t + phase
    out = np.zeros(count)
    k_max = max(1, int(max_hz / freq))
    for k in range(1, k_max + 1):
        if odd_only and k % 2 == 0:
            continue
        amp = k ** -rolloff
        if brightness is not None and k > 1:
            amp = amp * brightness ** (0.35 * (k - 1))
        out += amp * np.sin(k * base_phase)
    return out


def pad_note(freq: float, seconds: float, seed: int) -> Stereo:
    """Three detuned saw voices, soft attack, spread across the stereo field."""
    count = int(seconds * RATE)
    rng = np.random.default_rng(seed)
    env = adsr(count, 0.35, 1.2, 0.75, 0.6)
    voices = []
    for cents in (-7.0, 0.0, 6.0):
        f = freq * 2.0 ** (cents / 1200.0)
        voices.append(additive(count, f, 1.4, max_hz=3500.0, phase=float(rng.uniform(0, 2 * math.pi))))
    left = voices[0] * 0.9 + voices[1] * 0.6 + voices[2] * 0.3
    right = voices[0] * 0.3 + voices[1] * 0.6 + voices[2] * 0.9
    return np.stack([left * env, right * env]) * 0.22


def string_note(freq: float, seconds: float, seed: int) -> Stereo:
    """Bowed-string ensemble: slow attack, vibrato, softer top."""
    count = int(seconds * RATE)
    rng = np.random.default_rng(seed)
    env = adsr(count, 0.18, 0.8, 0.85, 0.35)
    a = additive(count, freq * 0.998, 1.6, 5000.0, vibrato=(5.2, 0.08), phase=float(rng.uniform(0, 6.28)))
    b = additive(count, freq * 1.003, 1.6, 5000.0, vibrato=(4.7, 0.09), phase=float(rng.uniform(0, 6.28)))
    return np.stack([(0.7 * a + 0.3 * b) * env, (0.3 * a + 0.7 * b) * env]) * 0.2


def bass_note(freq: float, seconds: float, drive: float = 1.5) -> Stereo:
    count = int(seconds * RATE)
    env = adsr(count, 0.008, 0.35, 0.7, 0.08)
    tone = np.sin(2.0 * math.pi * freq * _t(count)) + 0.35 * np.sin(4.0 * math.pi * freq * _t(count))
    mono = np.tanh(drive * tone) / np.tanh(drive) * env * 0.5
    return np.stack([mono, mono])


def brass_note(freq: float, seconds: float, pan: float = 0.0) -> Stereo:
    """Brass-like lead: the filter envelope opens with the attack (bright 'blat')."""
    count = int(seconds * RATE)
    env = adsr(count, 0.04, 0.5, 0.8, 0.12)
    bright = np.clip(adsr(count, 0.07, 0.4, 0.55, 0.12) * 1.1, 0.0, 1.0)
    tone = additive(count, freq, 1.0, 6000.0, brightness=bright, vibrato=(5.5, 0.05))
    return _pan(tone * env * 0.26, pan)


def lead_note(freq: float, seconds: float, pan: float = 0.0) -> Stereo:
    """Hollow square lead (odd harmonics) with delayed vibrato."""
    count = int(seconds * RATE)
    env = adsr(count, 0.02, 0.3, 0.7, 0.1)
    tone = additive(count, freq, 1.0, 5000.0, odd_only=True, vibrato=(5.8, 0.07))
    return _pan(tone * env * 0.22, pan)


def bell_note(freq: float, seconds: float, pan: float = 0.0) -> Stereo:
    """Inharmonic bell / sonar ping (Act III)."""
    count = int(seconds * RATE)
    t = _t(count)
    out = np.zeros(count)
    for ratio, amp, decay in ((1.0, 1.0, 1.6), (2.76, 0.45, 0.9), (5.4, 0.25, 0.5), (8.93, 0.12, 0.3)):
        out += amp * np.sin(2.0 * math.pi * freq * ratio * t) * np.exp(-t / decay)
    out *= adsr(count, 0.003, 10.0, 1.0, 0.05)
    return _pan(out * 0.2, pan)


def _pan(mono: np.ndarray, pan: float) -> Stereo:
    angle = (pan + 1.0) * math.pi / 4.0
    return np.stack([mono * math.cos(angle), mono * math.sin(angle)])


def _filtered_noise(count: int, seed: int, low_hz: float, high_hz: float) -> np.ndarray:
    noise = np.random.default_rng(seed).uniform(-1.0, 1.0, count)
    spec = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(count, 1.0 / RATE)
    spec[(freqs < low_hz) | (freqs > high_hz)] = 0.0
    out = np.fft.irfft(spec, count)
    return out / (np.max(np.abs(out)) + 1e-12)


def kick(seed: int, low: float = 45.0, high: float = 130.0) -> np.ndarray:
    count = int(0.45 * RATE)
    t = _t(count)
    freq = low + (high - low) * np.exp(-t / 0.03)
    body = np.sin(2.0 * math.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.16)
    click = _filtered_noise(count, seed, 1500.0, 6000.0) * np.exp(-t / 0.004) * 0.3
    return np.tanh(1.6 * (body + click)) * 0.9


def tom(seed: int, pitch: float) -> np.ndarray:
    """Low war drum / taiko."""
    count = int(0.7 * RATE)
    t = _t(count)
    freq = pitch * (1.0 + 0.6 * np.exp(-t / 0.05))
    body = np.sin(2.0 * math.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.28)
    skin = _filtered_noise(count, seed, 100.0, 1200.0) * np.exp(-t / 0.05) * 0.35
    return (body + skin) * 0.75


def snare(seed: int) -> np.ndarray:
    count = int(0.3 * RATE)
    t = _t(count)
    tone = np.sin(2.0 * math.pi * 190.0 * t) * np.exp(-t / 0.05) * 0.5
    rattle = _filtered_noise(count, seed, 1200.0, 9000.0) * np.exp(-t / 0.08)
    return (tone + rattle) * 0.55


def hat(seed: int, open_hat: bool = False) -> np.ndarray:
    count = int((0.35 if open_hat else 0.09) * RATE)
    t = _t(count)
    decay = 0.12 if open_hat else 0.025
    return _filtered_noise(count, seed, 7000.0, 16000.0) * np.exp(-t / decay) * 0.35


def shaker(seed: int) -> np.ndarray:
    count = int(0.12 * RATE)
    t = _t(count)
    env = np.minimum(t / 0.015, 1.0) * np.exp(-t / 0.04)
    return _filtered_noise(count, seed, 4000.0, 12000.0) * env * 0.25


def clank(seed: int, pitch: float) -> np.ndarray:
    """Metallic hit (Act II industrial): inharmonic partials plus a noise strike."""
    count = int(0.5 * RATE)
    t = _t(count)
    out = np.zeros(count)
    for ratio, amp in ((1.0, 1.0), (1.47, 0.7), (2.09, 0.5), (2.56, 0.35), (3.71, 0.25)):
        out += amp * np.sin(2.0 * math.pi * pitch * ratio * t)
    out *= np.exp(-t / 0.12)
    out += _filtered_noise(count, seed, 2000.0, 10000.0) * np.exp(-t / 0.01) * 0.6
    return out * 0.25


def timpani(seed: int, pitch: float) -> np.ndarray:
    count = int(1.2 * RATE)
    t = _t(count)
    out = np.sin(2.0 * math.pi * pitch * t) + 0.4 * np.sin(2.0 * math.pi * pitch * 1.5 * t)
    out *= np.exp(-t / 0.45)
    out += _filtered_noise(count, seed, 60.0, 600.0) * np.exp(-t / 0.03) * 0.4
    return out * 0.6


# --- Arrangement -------------------------------------------------------------------------------


@dataclass
class Track:
    """One loop or stinger; stems are rendered onto circular buffers of `length` samples."""

    name: str
    bpm: float
    bars: int
    loop: bool = True
    stems: dict[str, Stereo] = field(default_factory=dict)
    tail_s: float = 0.0

    @property
    def beat(self) -> float:
        return 60.0 / self.bpm

    @property
    def length(self) -> int:
        return int(round((self.bars * 4 * self.beat + self.tail_s) * RATE))

    def stem(self, name: str) -> Stereo:
        if name not in self.stems:
            self.stems[name] = np.zeros((2, self.length))
        return self.stems[name]

    def add(self, stem: str, beat: float, sound: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
        """Add `sound` (mono or stereo) at `beat`; wraps around the loop point when looping."""
        buf = self.stem(stem)
        snd = _pan(sound, pan) if sound.ndim == 1 else sound
        start = int(round(beat * self.beat * RATE))
        n = snd.shape[1]
        if not self.loop:
            end = min(self.length, start + n)
            buf[:, start:end] += gain * snd[:, : end - start]
            return
        if n > self.length:
            idx = (start + np.arange(n)) % self.length
            np.add.at(buf, (slice(None), idx), gain * snd)
            return
        s = start % self.length
        first = min(n, self.length - s)
        buf[:, s : s + first] += gain * snd[:, :first]
        if first < n:
            buf[:, : n - first] += gain * snd[:, first:]


def scale_note(root: int, mode: tuple[int, ...], degree: int) -> int:
    """MIDI note of a scale degree (0-based, may be negative or beyond one octave)."""
    octave, step = divmod(degree, len(mode))
    return root + 12 * octave + mode[step]


def chord(root: int, mode: tuple[int, ...], degree: int) -> list[int]:
    return [scale_note(root, mode, degree + d) for d in (0, 2, 4)]


def reverb(track: Track, stem: str, wet: float, seconds: float, seed: int, damp_hz: float = 5000.0) -> None:
    """Stereo convolution reverb (decaying, low-passed noise IR); circular for loops."""
    buf = track.stem(stem)
    n = buf.shape[1]
    ir_len = min(n, int(seconds * RATE))
    t = _t(ir_len)
    out = np.empty_like(buf)
    for ch in range(2):
        noise = _filtered_noise(ir_len, seed + ch, 120.0, damp_hz) * np.exp(-t * 6.9 / seconds)
        noise[: int(0.012 * RATE)] = 0.0  # pre-delay
        noise /= np.sqrt(np.sum(noise**2)) + 1e-12
        size = n if track.loop else int(2 ** math.ceil(math.log2(n + ir_len)))
        conv = np.fft.irfft(np.fft.rfft(buf[ch], size) * np.fft.rfft(noise, size), size)[:n]
        out[ch] = buf[ch] + wet * conv
    track.stems[stem] = out


@dataclass
class Style:
    """Musical parameters of one act track."""

    key: int
    mode: tuple[int, ...]
    progression: tuple[int, ...]  # scale degree per bar (repeats over the bars)
    pad: Callable[[float, float, int], Stereo]
    lead: Callable[..., Stereo]
    lead_octave: int
    rhythm: tuple[tuple[float, float], ...]  # (beat in bar, length in beats) of melody notes
    kick_beats: tuple[float, ...]
    snare_beats: tuple[float, ...]
    hat_step: float
    low_extra: Callable[[Track, int, int], None] | None = None
    high_extra: Callable[[Track, int, int], None] | None = None
    reverb_s: float = 1.8
    motif: tuple[int, ...] | None = None  # fixed melody degrees (theme), else generated


def melody(style: Style, bars: int, seed: int) -> list[tuple[float, float, int]]:
    """(beat, length in beats, MIDI note) list: phrase A A' B A over the bars.

    Notes are scale degrees near chord tones with mostly stepwise motion; the last note of a phrase
    lands on the chord root.
    """
    rng = np.random.default_rng(seed)
    phrase_bars = max(1, bars // 4)
    base = 7 * style.lead_octave

    def phrase(start_degree: int, variation: float) -> list[tuple[float, float, int]]:
        notes: list[tuple[float, float, int]] = []
        degree = start_degree
        motif_index = 0
        for bar in range(phrase_bars):
            chord_degree = style.progression[bar % len(style.progression)]
            for i, (beat, length) in enumerate(style.rhythm):
                if style.motif is not None:
                    degree = style.motif[motif_index % len(style.motif)]
                    motif_index += 1
                else:
                    tones = [chord_degree, chord_degree + 2, chord_degree + 4, chord_degree + 7]
                    step = int(rng.choice([-2, -1, -1, 1, 1, 2, 0]))
                    candidate = degree + step
                    if i == 0 or rng.random() < 0.35:
                        candidate = min(tones, key=lambda d: abs(d - candidate))
                    if rng.random() < variation:
                        candidate += int(rng.choice([-1, 1]))
                    degree = int(np.clip(candidate, -3, 9))
                notes.append((bar * 4 + beat, length, degree))
        last_bar = phrase_bars - 1
        root = style.progression[last_bar % len(style.progression)]
        if notes and style.motif is None:
            b, length, d = notes[-1]
            notes[-1] = (b, length, root + (7 if d > 5 else 0))
        return notes

    a = phrase(2, 0.0)
    a2 = [(b, length, d + (1 if i == len(a) // 2 else 0)) for i, (b, length, d) in enumerate(a)]
    bsec = phrase(4, 0.3)
    parts = [a, a2, bsec, a]
    out: list[tuple[float, float, int]] = []
    for p_index, part in enumerate(parts):
        offset = p_index * phrase_bars * 4
        for beat, length, degree in part:
            out.append((offset + beat, length, scale_note(style.key, style.mode, base + degree)))
    return out


def render_act(name: str, style: Style, bpm: float, bars: int, seed: int) -> Track:
    track = Track(name, bpm, bars)
    beat_s = track.beat
    # base: pad chords + bass on the progression.
    for bar in range(bars):
        degree = style.progression[bar % len(style.progression)]
        notes = chord(style.key, style.mode, degree)
        for k, note in enumerate(notes):
            track.add("base", bar * 4, style.pad(midi_hz(note), 4 * beat_s + 0.4, seed + bar * 7 + k), 1.0)
        root = scale_note(style.key - 24, style.mode, degree)
        for beat in (0.0, 1.5, 2.0, 3.0):
            length = 1.4 if beat == 0.0 else 0.9
            track.add("base", bar * 4 + beat, bass_note(midi_hz(root), length * beat_s), 0.9)
    reverb(track, "base", 0.35, style.reverb_s, seed + 1)
    # perc_low: kick + low drums.
    for bar in range(bars):
        for beat in style.kick_beats:
            track.add("perc_low", bar * 4 + beat, kick(seed + bar), 1.0)
        if style.low_extra is not None:
            style.low_extra(track, bar, seed)
    reverb(track, "perc_low", 0.18, 1.0, seed + 2)
    # perc_high: snare, hats, shakers.
    for bar in range(bars):
        for beat in style.snare_beats:
            track.add("perc_high", bar * 4 + beat, snare(seed + bar * 3), 1.4)
        steps = int(round(4 / style.hat_step))
        for s in range(steps):
            accent = 1.6 if s % 2 == 0 else 1.0
            pan = 0.3 if s % 2 == 0 else -0.25
            track.add("perc_high", bar * 4 + s * style.hat_step, hat(seed + bar * 31 + s), accent, pan)
        if style.high_extra is not None:
            style.high_extra(track, bar, seed)
    reverb(track, "perc_high", 0.2, 1.2, seed + 3)
    # lead: phrase melody.
    for i, (beat, length, note) in enumerate(melody(style, bars, seed + 4)):
        pan = -0.2 if i % 2 == 0 else 0.2
        track.add("lead", beat, style.lead(midi_hz(note), length * beat_s + 0.05, pan), 1.0)
    reverb(track, "lead", 0.4, style.reverb_s, seed + 5)
    return track


def _war_drums(track: Track, bar: int, seed: int) -> None:
    for beat, pitch in ((1.5, 70.0), (2.5, 62.0), (3.5, 55.0)):
        track.add("perc_low", bar * 4 + beat, tom(seed + bar + int(pitch), pitch), 0.8, -0.3 if beat < 3 else 0.3)


def _toms_soft(track: Track, bar: int, seed: int) -> None:
    if bar % 2 == 1:
        track.add("perc_low", bar * 4 + 3.0, tom(seed + bar, 90.0), 0.55, 0.25)
        track.add("perc_low", bar * 4 + 3.5, tom(seed + bar + 1, 75.0), 0.55, -0.25)


def _anvils(track: Track, bar: int, seed: int) -> None:
    track.add("perc_high", bar * 4 + 1.75, clank(seed + bar, 410.0), 0.8, 0.4)
    if bar % 2 == 1:
        track.add("perc_high", bar * 4 + 3.25, clank(seed + bar + 9, 610.0), 0.6, -0.4)


def _shakers(track: Track, bar: int, seed: int) -> None:
    for s in range(8):
        track.add("perc_high", bar * 4 + s * 0.5 + 0.25, shaker(seed + bar * 13 + s), 0.7, -0.4)


def _sonar(track: Track, bar: int, seed: int) -> None:
    if bar % 4 == 0:
        track.add("perc_high", bar * 4 + 0.0, bell_note(midi_hz(85), 2.5, 0.5), 0.5)


def _timpani_rolls(track: Track, bar: int, seed: int) -> None:
    track.add("perc_low", bar * 4 + 2.0, timpani(seed + bar, 58.0), 0.7)
    if bar % 4 == 3:
        for s in range(8):
            track.add("perc_low", bar * 4 + 2.0 + s * 0.25, timpani(seed + bar * 5 + s, 58.0), 0.25 + 0.06 * s)


# Main theme motif (scale degrees, used with a 3-note-per-bar rhythm): rising fifth, then steps.
THEME = (0, 4, 7, 6, 4, 5, 4, 2, 0, 4, 7, 9, 8, 7, 4, 7)
THEME_RHYTHM = ((0.0, 1.5), (1.5, 0.5), (2.0, 2.0), (0.0, 1.0), (1.0, 1.0), (2.0, 2.0))

ACT_STYLES: dict[str, tuple[Style, float, int, int]] = {
    # name: (style, bpm, bars, seed)
    "act1": (
        Style(
            key=62, mode=MAJOR, progression=(0, 4, 5, 3), pad=string_note, lead=brass_note, lead_octave=0,
            rhythm=((0.0, 1.0), (1.0, 0.5), (1.5, 0.5), (2.0, 1.5), (3.5, 0.5)),
            kick_beats=(0.0, 2.0), snare_beats=(1.0, 3.0), hat_step=0.5, low_extra=_toms_soft,
        ),
        100.0, 16, 1101,
    ),
    "act2": (
        Style(
            key=52, mode=MINOR, progression=(0, 5, 2, 6), pad=pad_note, lead=lead_note, lead_octave=1,
            rhythm=((0.0, 0.75), (0.75, 0.75), (1.5, 0.5), (2.0, 1.0), (3.0, 0.5), (3.5, 0.5)),
            kick_beats=(0.0, 0.75, 2.0, 2.5), snare_beats=(1.0, 3.0), hat_step=0.25, high_extra=_anvils,
            reverb_s=1.2,
        ),
        112.0, 16, 2201,
    ),
    "act3": (
        Style(
            key=61, mode=MINOR, progression=(0, 3, 5, 4), pad=pad_note, lead=bell_note, lead_octave=0,
            rhythm=((0.0, 1.5), (1.5, 1.0), (2.5, 1.5)),
            kick_beats=(0.0, 2.5), snare_beats=(3.0,), hat_step=1.0, high_extra=_shakers, low_extra=_toms_soft,
            reverb_s=3.0,
        ),
        92.0, 16, 3301,
    ),
    "act4": (
        Style(
            key=50, mode=HARMONIC_MINOR, progression=(0, 5, 3, 4), pad=string_note, lead=brass_note,
            lead_octave=1, rhythm=((0.0, 1.0), (1.0, 1.0), (2.0, 0.5), (2.5, 0.5), (3.0, 1.0)),
            kick_beats=(0.0, 1.0, 2.0, 3.0), snare_beats=(1.0, 3.0), hat_step=0.5, low_extra=_war_drums,
            high_extra=_sonar, reverb_s=2.2,
        ),
        120.0, 16, 4401,
    ),
    "finale": (
        Style(
            key=50, mode=HARMONIC_MINOR, progression=(0, 5, 3, 4), pad=string_note, lead=brass_note,
            lead_octave=1, rhythm=THEME_RHYTHM[:3], kick_beats=(0.0, 1.0, 2.0, 3.0), snare_beats=(1.0, 3.0),
            hat_step=0.25, low_extra=_timpani_rolls, high_extra=_anvils, reverb_s=2.4, motif=THEME,
        ),
        120.0, 16, 5501,
    ),
}


def render_menu() -> Track:
    """MUS-MENU: heroic theme, brass over strings with timpani; 36 bars at 96 BPM = 90 s."""
    style = Style(
        key=62, mode=MAJOR, progression=(0, 5, 3, 4, 0, 3, 4, 4), pad=string_note, lead=brass_note,
        lead_octave=0, rhythm=THEME_RHYTHM[:3], kick_beats=(0.0,), snare_beats=(), hat_step=4.0, motif=THEME,
    )
    track = Track("menu", 96.0, 36)
    beat_s = track.beat
    for bar in range(track.bars):
        degree = style.progression[bar % len(style.progression)]
        for k, note in enumerate(chord(style.key - 12, style.mode, degree)):
            track.add("mix", bar * 4, string_note(midi_hz(note), 4 * beat_s + 0.3, 600 + bar * 3 + k), 0.9)
        root = scale_note(style.key - 24, style.mode, degree)
        track.add("mix", bar * 4, bass_note(midi_hz(root), 3.5 * beat_s, 1.1), 0.7)
        if bar >= 4:
            track.add("mix", bar * 4, timpani(700 + bar, midi_hz(root - 12) * 2.0), 0.5)
            if bar % 4 == 3:
                track.add("mix", bar * 4 + 3.0, timpani(800 + bar, midi_hz(root - 12) * 2.0), 0.35)
    # Theme enters after the 4-bar intro, twice, then an answering phrase an octave lower (strings).
    theme = melody(style, 16, 9)
    for start, octave, inst, gain in ((4, 0, brass_note, 1.0), (20, 0, brass_note, 0.9)):
        for i, (beat, length, note) in enumerate(theme):
            track.add("mix", start * 4 + beat, inst(midi_hz(note + octave), length * beat_s + 0.05, 0.1 * (i % 3 - 1)), gain)
    reverb(track, "mix", 0.4, 2.6, 601)
    return track


def render_brief() -> Track:
    """MUS-BRIEF: calm pads with low, sparse drums; 12 bars at 80 BPM = 36 s."""
    track = Track("brief", 80.0, 12)
    beat_s = track.beat
    progression = (0, 5, 3, 4)
    for bar in range(track.bars):
        degree = progression[bar % 4]
        for k, note in enumerate(chord(57, MINOR, degree)):
            track.add("mix", bar * 4, pad_note(midi_hz(note), 4 * beat_s + 0.5, 900 + bar * 5 + k), 0.8)
        track.add("mix", bar * 4, bass_note(midi_hz(scale_note(33, MINOR, degree)), 3.0 * beat_s, 1.0), 0.6)
        track.add("mix", bar * 4, tom(950 + bar, 60.0), 0.45)
        track.add("mix", bar * 4 + 2.5, tom(960 + bar, 52.0), 0.3)
        track.add("mix", bar * 4 + 1.0, shaker(970 + bar), 0.35)
        track.add("mix", bar * 4 + 3.0, shaker(980 + bar), 0.35)
        if bar % 2 == 1:
            track.add("mix", bar * 4 + 2.0, bell_note(midi_hz(scale_note(69, MINOR, degree + 4)), 2.5, 0.3), 0.45)
    reverb(track, "mix", 0.45, 3.0, 901)
    return track


def render_stinger(win: bool) -> Track:
    """MUS-WIN / MUS-LOSE: one-shot, about 7 s with the reverb tail (not looped)."""
    track = Track("win" if win else "lose", 96.0, 2, loop=False, tail_s=2.0)
    beat_s = track.beat
    if win:
        notes = ((0.0, 0.5, 62), (0.5, 0.5, 66), (1.0, 0.5, 69), (1.5, 2.5, 74))
        harmony = (62, 66, 69, 74)
        inst = brass_note
    else:
        notes = ((0.0, 1.0, 62), (1.0, 1.0, 61), (2.0, 1.0, 58), (3.0, 3.0, 57))
        harmony = (50, 53, 57, 58)
        inst = string_note
    for beat, length, note in notes:
        if inst is brass_note:
            track.add("mix", beat, brass_note(midi_hz(note), length * beat_s + 0.1, 0.0), 1.0)
        else:
            track.add("mix", beat, string_note(midi_hz(note), length * beat_s + 0.1, note), 1.2)
    start = 1.5 if win else 3.0
    for k, note in enumerate(harmony):
        track.add("mix", start, string_note(midi_hz(note - 12), 4.5 * beat_s, 40 + k), 0.8)
    track.add("mix", start, timpani(77, midi_hz(38 if win else 33)), 0.8)
    reverb(track, "mix", 0.45, 2.2, 78)
    return track


def master(track: Track) -> dict[str, np.ndarray]:
    """Scale all stems of a track by one gain: full-mix RMS at the target, peak at most PEAK_DBFS."""
    mix = sum(track.stems.values())
    rms = float(np.sqrt(np.mean(mix**2))) + 1e-12
    peak = float(np.max(np.abs(mix))) + 1e-12
    gain = min(db_to_gain(TARGET_RMS_DBFS) / rms, db_to_gain(PEAK_DBFS) / peak)
    out: dict[str, np.ndarray] = {}
    for name, buf in track.stems.items():
        scaled = buf * gain
        # Stems alone never clip either (a soft knee only above the ceiling).
        ceiling = db_to_gain(PEAK_DBFS)
        over = np.abs(scaled) > ceiling
        if np.any(over):
            scaled[over] = np.sign(scaled[over]) * (ceiling + (1 - ceiling) * np.tanh((np.abs(scaled[over]) - ceiling) / (1 - ceiling)))
        out[name] = scaled
    return out


def to_pcm(buf: np.ndarray) -> bytes:
    """Interleaved signed 16-bit little-endian stereo."""
    ints = np.clip(np.round(buf * 32767.0), -32767, 32767).astype("<i2")
    return ints.T.copy().tobytes()


def fingerprint(buf: np.ndarray) -> list[float]:
    """RMS of each whole second (both channels), rounded: robust against last-bit differences."""
    sec = RATE
    blocks = buf.shape[1] // sec
    out = []
    for b in range(blocks):
        chunk = buf[:, b * sec : (b + 1) * sec]
        out.append(round(float(np.sqrt(np.mean(chunk**2))), 5))
    return out


def file_names() -> dict[str, Callable[[], Track]]:
    """Track id -> renderer (rendering is lazy: --only renders a subset)."""
    tracks: dict[str, Callable[[], Track]] = {"menu": render_menu, "brief": render_brief}
    for name, (style, bpm, bars, seed) in ACT_STYLES.items():
        tracks[name] = lambda name=name, style=style, bpm=bpm, bars=bars, seed=seed: render_act(name, style, bpm, bars, seed)
    tracks["win"] = lambda: render_stinger(True)
    tracks["lose"] = lambda: render_stinger(False)
    return tracks


def output_files(track_id: str) -> list[tuple[str, str]]:
    """(stem key, relative path under assets/audio/music) of a track."""
    if track_id in ACT_STYLES:
        return [(s, f"{track_id}/mus_{track_id}_stem_{s}.ogg") for s in STEMS]
    if track_id in ("win", "lose"):
        return [("mix", f"stingers/mus_{track_id}_stinger.ogg")]
    return [("mix", f"{track_id}/mus_{track_id}_theme.ogg" if track_id == "menu" else f"{track_id}/mus_{track_id}_loop.ogg")]


def render(track_id: str) -> dict[str, np.ndarray]:
    """Mastered stems of a track, keyed by relative output path."""
    track = file_names()[track_id]()
    stems = master(track)
    return {rel: stems[key] for key, rel in output_files(track_id)}


def encode_ogg(buf: np.ndarray, path: Path) -> None:
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        raise SystemExit("gen_music: ffmpeg (with libvorbis) is required to write OGG files")
    path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "2",
        "-i", "-", "-c:a", "libvorbis", "-q:a", VORBIS_QUALITY, "-map_metadata", "-1", "-fflags", "+bitexact",
        "-flags:a", "+bitexact", str(path),
    ]
    subprocess.run(cmd, input=to_pcm(buf), check=True)


def _generated_entries() -> list[str]:
    entries = []
    for track_id in file_names():
        for _, rel in output_files(track_id):
            entries.append(f"assets/audio/music/{rel} | {COMMAND}")
    return entries


def _matches(expected: list[float], actual: list[float]) -> bool:
    return len(expected) == len(actual) and all(abs(a - b) <= FINGERPRINT_TOLERANCE for a, b in zip(expected, actual))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify committed files and manifest are up to date")
    parser.add_argument("--only", default="", help="comma-separated track ids to (re)generate")
    args = parser.parse_args()
    only = {t for t in args.only.split(",") if t}
    manifest: dict[str, dict] = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.is_file() else {}
    listed = GENERATED_LIST.read_text(encoding="utf-8").splitlines()
    expected_entries = _generated_entries()
    missing = [e for e in expected_entries if e not in listed]
    obsolete = [e for e in listed if e.endswith(f"| {COMMAND}") and e not in expected_entries]
    problems: list[str] = []
    for track_id in file_names():
        if only and track_id not in only:
            continue
        rendered = render(track_id)
        for rel, buf in rendered.items():
            path = MUSIC_DIR / rel
            key = f"assets/audio/music/{rel}"
            fp = fingerprint(buf)
            if args.check:
                entry = manifest.get(key)
                if entry is None:
                    problems.append(f"{key}: not in {MANIFEST.relative_to(ROOT)}, run {COMMAND}")
                    continue
                if entry["samples"] != buf.shape[1] or not _matches(entry["rms"], fp):
                    problems.append(f"{key}: rendering differs from the manifest, run {COMMAND}")
                if not path.is_file():
                    problems.append(f"{key}: missing, run {COMMAND}")
                elif hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
                    problems.append(f"{key}: file differs from the manifest hash, run {COMMAND}")
                continue
            encode_ogg(buf, path)
            manifest[key] = {
                "samples": int(buf.shape[1]),
                "seconds": round(buf.shape[1] / RATE, 4),
                "rms": fp,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            }
            print(f"wrote {key} ({path.stat().st_size} bytes, {buf.shape[1] / RATE:.2f} s)")
    if args.check:
        problems += [f"assets/generated_assets.txt: missing entry '{e}'" for e in missing]
        problems += [f"assets/generated_assets.txt: obsolete entry '{e}'" for e in obsolete]
        for p in problems:
            print(p)
        return 1 if problems else 0
    MANIFEST.write_text(json.dumps(dict(sorted(manifest.items())), indent=1) + "\n", encoding="utf-8")
    if missing or obsolete:
        kept = [e for e in listed if e not in obsolete] + missing
        GENERATED_LIST.write_text("\n".join(kept) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
