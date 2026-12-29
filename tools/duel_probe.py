#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Two headless games play a duel on 127.0.0.1 and must report the same results (M9-08).

  duel_probe.py [--limit 25] [--seed 1] [--godot godot] [--internet]

Without --internet they use the Wi-Fi link (ENet). With it (M9-09) they meet by room code on the real
signalling service, run locally from server/signal (needs `npm ci` there), and play over WebRTC.

Both processes run tools/duel_peer.tscn: AI pilots, two matches (the second is the rematch with the same
sides). Fails on a different winner or score, equal sides, different maps, a script error in either log, an early end,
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
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MATCHES = 2
MAX_PACKET_BYTES = 200
MAX_BYTES_PER_SECOND = 5000
RE_ERROR = re.compile(r"SCRIPT ERROR|USER ERROR|Parse Error|push_error", re.IGNORECASE)
REPORT_PREFIX = "duel_peer "
RE_ROOM = re.compile(r"^duel_room ([0-9A-Z]{6})$", re.MULTILINE)
RE_SERVICE = re.compile(r"^signal ready (ws://127\.0\.0\.1:\d+)$", re.MULTILINE)
START_TIMEOUT_S = 60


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
        if left["map"] != right["map"]:
            problems.append(f"match {number}: {left['map']} against {right['map']}")
    return problems


def wait_for(pattern: re.Pattern[str], log: Path, process: subprocess.Popen) -> str | None:
    """First group of `pattern` once it appears in the log of a running process, or None."""
    deadline = time.monotonic() + START_TIMEOUT_S
    while time.monotonic() < deadline:
        ended = process.poll() is not None
        match = pattern.search(log.read_text(encoding="utf-8", errors="replace"))
        if match:
            return match.group(1)
        if ended:
            return None
        time.sleep(0.1)
    return None


def play(godot: str, folder: Path, env: dict[str, str], internet: bool, timeout: float,
         slim: bool = False) -> tuple[dict, list[str]]:
    """Runs both games; returns their logs and what went wrong with the processes."""
    processes: dict[str, subprocess.Popen] = {}
    problems = []
    for role in ("host", "guest"):
        own_env = dict(env, DUEL_ROLE=role)
        if internet and role == "guest":
            room = wait_for(RE_ROOM, folder / "host", processes["host"])
            if room is None:
                problems.append("host: no room code")
                processes["host"].kill()
                break
            own_env["DUEL_ROOM"] = room
        with (folder / role).open("w", encoding="utf-8") as handle:
            processes[role] = subprocess.Popen(
                [godot, "--headless", "--path", str(ROOT), "res://tools/duel_peer.tscn",
                 *(["--", "--slim"] if slim else [])],
                env=own_env, stdout=handle, stderr=subprocess.STDOUT)
    for role, process in processes.items():
        try:
            code = process.wait(timeout)
            if code != 0:
                problems.append(f"{role}: exit code {code}")
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            problems.append(f"{role}: killed after {timeout:.0f} s")
    logs = {role: (folder / role).read_text(encoding="utf-8", errors="replace") for role in processes}
    return logs, problems


def run(godot: str, limit: float, seed: int, internet: bool, slim: bool = False) -> int:
    timeout = limit * MATCHES + 90
    env = dict(os.environ, DUEL_SEED=str(seed), DUEL_LIMIT_S=str(limit))
    with tempfile.TemporaryDirectory() as name:
        folder = Path(name)
        if not internet:
            logs, problems = play(godot, folder, env, False, timeout, slim)
        else:
            with (folder / "service").open("w", encoding="utf-8") as handle:
                service = subprocess.Popen(["node", str(ROOT / "server" / "signal" / "local.js")],
                                           stdout=handle, stderr=subprocess.STDOUT)
            try:
                url = wait_for(RE_SERVICE, folder / "service", service)
                if url is None:
                    print((folder / "service").read_text(encoding="utf-8"), file=sys.stderr)
                    print("duel_probe: FAILED, the signalling service did not start", file=sys.stderr)
                    return 1
                env.update(DUEL_INTERNET="1", SKY_CLANS_SIGNAL_URL=url)
                logs, problems = play(godot, folder, env, True, timeout, slim)
            finally:
                service.terminate()
                service.wait()
    reports = {role: parse_report(logs.get(role, "")) for role in ("host", "guest")}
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
    parser.add_argument("--internet", action="store_true", help="room code and WebRTC instead of ENet")
    parser.add_argument("--slim", action="store_true", help="slim version with its flight physics (M8-83)")
    args = parser.parse_args(argv)
    return run(args.godot, args.limit, args.seed, args.internet, args.slim)


if __name__ == "__main__":
    sys.exit(main())
