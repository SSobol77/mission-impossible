#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Reads flight logs of the slim version (M8-105, docs/17-flight-physics.md section 11).

Usage: flight_log.py LOG.csv[.gz] ...              facts, frame times and everything the game found by itself
       flight_log.py LOG --from 170 --to 176       the ticks of a span, every --step seconds
"""

from __future__ import annotations

import argparse
import csv
import gzip
import sys
import zlib
from dataclasses import dataclass, field
from pathlib import Path

COLUMNS = (
    "time_s stick_roll stick_pitch speed_kmh height_m climb_ms pitch_deg bank_deg heading_deg pitch_rate "
    "elevator_deg attack_deg stall_left load_g buffet"
).split()


@dataclass
class Log:
    facts: dict[str, str] = field(default_factory=dict)
    ticks: list[dict[str, float]] = field(default_factory=list)
    frames: list[dict[str, float]] = field(default_factory=list)
    events: list[tuple[float, str, float]] = field(default_factory=list)
    keys: list[tuple[float, str, bool]] = field(default_factory=list)


def text_of(path: Path) -> str:
    """The text of a log; a packed one that was cut off gives what can be read."""
    data = path.read_bytes()
    if data[:2] == gzip.compress(b"")[:2]:
        data = zlib.decompressobj(16 + zlib.MAX_WBITS).decompress(data)
    return data.decode("utf-8", "replace")


def parse(text: str) -> Log:
    log = Log()
    names: dict[str, list[str]] = {}
    for line in text.splitlines():
        if line.startswith("#"):
            key, _, value = line[1:].partition(":")
            log.facts[key.strip()] = value.strip()
            continue
        cells = next(csv.reader([line]), [])
        if len(cells) < 2:
            continue
        kind = cells[0]
        if cells[1] == "time_s":
            names[kind] = cells[1:]
        elif kind == "E" and len(cells) == 4:
            log.events.append((float(cells[1]), cells[2], float(cells[3])))
        elif kind == "K" and len(cells) == 4:
            log.keys.append((float(cells[1]), cells[2], cells[3] == "1"))
        elif kind in names and len(cells) == len(names[kind]) + 1:
            row = dict(zip(names[kind], map(float, cells[1:])))
            (log.ticks if kind == "T" else log.frames).append(row)
    return log


def percentile(values: list[float], share: float) -> float:
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(share * len(ordered)))] if ordered else 0.0


def table(rows: list[dict[str, float]], begin: float, end: float, step: float) -> list[str]:
    lines = [" ".join(f"{name[:9]:>9}" for name in COLUMNS)]
    due = begin
    for row in rows:
        if due - 1e-6 <= row["time_s"] <= end:
            lines.append(" ".join(f"{row[name]:9.2f}" for name in COLUMNS))
            due = row["time_s"] + step
    return lines


def summary(log: Log) -> list[str]:
    lines = [f"{key}: {value}" for key, value in log.facts.items()]
    if log.ticks:
        shaken = sum(row["buffet"] > 0.1 for row in log.ticks) / len(log.ticks)
        lines.append(
            f"flight {log.ticks[0]['time_s']:.0f} to {log.ticks[-1]['time_s']:.0f} s, "
            f"highest {max(row['height_m'] for row in log.ticks):.0f} m, shaken {shaken:.1%} of the time"
        )
    times = [row["frame_ms"] for row in log.frames]
    lines.append(f"frames: median {percentile(times, 0.5):.1f} ms, 99 % below {percentile(times, 0.99):.1f} ms")
    counts: dict[str, int] = {}
    for _, what, _ in log.events:
        counts[what] = counts.get(what, 0) + 1
    lines.append("found: " + (", ".join(f"{n}x {what}" for what, n in sorted(counts.items())) or "nothing"))
    for time, what, amount in log.events:
        near = min(log.ticks, key=lambda row: abs(row["time_s"] - time), default=None)
        where = (
            f"  {near['height_m']:.0f} m, {near['speed_kmh']:.0f} km/h, pitch {near['pitch_deg']:.0f}, "
            f"stick {near['stick_pitch']:+.2f}"
            if near
            else ""
        )
        lines.append(f"  {time:8.2f} s  {what:<10} {amount:7.2f}{where}")
    return lines


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--from", dest="begin", type=float)
    parser.add_argument("--to", dest="end", type=float, default=float("inf"))
    parser.add_argument("--step", type=float, default=0.1)
    options = parser.parse_args(arguments)
    for path in options.logs:
        log = parse(text_of(path))
        print(f"== {path.name}")
        if options.begin is None:
            print("\n".join(summary(log)))
        else:
            print("\n".join(table(log.ticks, options.begin, options.end, options.step)))
            for time, action, is_on in log.keys:
                if options.begin <= time <= options.end:
                    print(f"{time:9.3f} key {action} {'down' if is_on else 'up'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
