#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Two headless games play a duel over ENet on 127.0.0.1 and must report the same results (M9-08).

  duel_probe.py [--limit 25] [--seed 1] [--godot godot]

Both processes run tools/duel_peer.tscn: AI pilots, two matches (the second is the rematch with swapped
sides). Fails on a different winner or score, equal sides, a script error in either log, an early end,
a timeout, or traffic above the budget of docs/12-multiplayer.md section 3.3.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MATCHES = 2
MAX_PACKET_BYTES = 200
MAX_BYTES_PER_SECOND = 5000
RE_ERROR = re.compile(r"SCRIPT ERROR|USER ERROR|Parse Error|push_error", re.IGNORECASE)
REPORT_PREFIX = "duel_peer "


def parse_report(log: str) -> dict | None:
    """The JSON report of one process, or None."""
    for line in log.splitlines():
        if line.startswith(REPORT_PREFIX):
            return json.loads(line[len(REPORT_PREFIX):])
    return None


def compare(host: dict | None, guest: dict | None) -> list[str]:
    """Problems of a finished duel; empty = passed."""
    problems = []
    for name, report in (("host", host), ("guest", guest)):
        if report is None:
            problems.append(f"{name}: no report")
            continue
        if report["error"]:
            problems.append(f"{name}: {report['error']}")
        if len(report["matches"]) != MATCHES:
            problems.append(f"{name}: {len(report['matches'])} of {MATCHES} matches")
        if report.get("largest_packet", 0) > MAX_PACKET_BYTES:
            problems.append(f"{name}: packet of {report['largest_packet']} bytes, budget {MAX_PACKET_BYTES}")
        if report.get("bytes_per_second", 0) > MAX_BYTES_PER_SECOND:
            problems.append(f"{name}: {report['bytes_per_second']} B/s, budget {MAX_BYTES_PER_SECOND}")
        if report.get("bad_packets", 0) > 0:
            problems.append(f"{name}: {report['bad_packets']} bad packets")
    if host is None or guest is None:
        return problems
    for number, (left, right) in enumerate(zip(host["matches"], guest["matches"]), 1):
        for key in ("winner", "blue", "red"):
            if left[key] != right[key]:
                problems.append(f"match {number}: {key} is {left[key]} on the host, {right[key]} on the guest")
        if left["own_side"] == right["own_side"]:
            problems.append(f"match {number}: both sides fly for team {left['own_side']}")
    return problems


def run(godot: str, limit: float, seed: int) -> int:
    timeout = limit * MATCHES + 90
    logs: dict[str, str] = {}
    with tempfile.TemporaryDirectory() as folder:
        processes = {}
        for role in ("host", "guest"):
            env = dict(os.environ, DUEL_ROLE=role, DUEL_SEED=str(seed), DUEL_LIMIT_S=str(limit))
            handle = (Path(folder) / role).open("w", encoding="utf-8")
            processes[role] = (subprocess.Popen(
                [godot, "--headless", "--path", str(ROOT), "res://tools/duel_peer.tscn"],
                env=env, stdout=handle, stderr=subprocess.STDOUT), handle)
        problems = []
        for role, (process, handle) in processes.items():
            try:
                code = process.wait(timeout)
                if code != 0:
                    problems.append(f"{role}: exit code {code}")
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
                problems.append(f"{role}: killed after {timeout:.0f} s")
            handle.close()
            logs[role] = (Path(folder) / role).read_text(encoding="utf-8", errors="replace")
    reports = {role: parse_report(log) for role, log in logs.items()}
    problems += compare(reports["host"], reports["guest"])
    for role, log in logs.items():
        problems += [f"{role}: {line.strip()}" for line in log.splitlines() if RE_ERROR.search(line)]
        print(json.dumps(reports[role]))
    if problems:
        print("duel_probe: FAILED", *problems, sep="\n  ", file=sys.stderr)
        return 1
    print("duel_probe: both sides report the same results")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Two-process network duel")
    parser.add_argument("--limit", type=float, default=25.0, help="time limit of one match in seconds")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    args = parser.parse_args(argv)
    return run(args.godot, args.limit, args.seed)


if __name__ == "__main__":
    sys.exit(main())
