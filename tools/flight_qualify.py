#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Qualification of the real scale flight (M8-84, docs/17-flight-physics.md section 9).

Spreads the aircraft over Godot processes (`tools/flight_qualify.gd`), collects the measured results and writes
manifest.json, results.json, results.csv, junit.xml and, with --telemetry, gzipped CSV files.

  python3 tools/flight_qualify.py --all-aircraft --all-cases --legacy-drones --out build/reports/fdm
  python3 tools/flight_qualify.py --aircraft blue_biplane_t1 --case F07_BANK_TURN --telemetry

Exit code: 0 = every selected case ran and passed, 1 = a case failed, 2 = a case is blocked, undecided or missing,
3 = the tool itself failed. The report is written in every case.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import csv
import gzip
import hashlib
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPECIFICATION = ROOT / "tests/fixtures/flight/fdm_balance_profiles_v1.json"
PROFILES = ROOT / "content/flight/profiles"
CREWED_TOTAL = 30
DRONE_TOTAL = 5
BACKEND = "segment_dynamics_real_scale"
RESULTS = ("PASS", "FAIL", "BLOCKED", "UNDECIDED")


class ToolError(Exception):
    """The qualification could not be carried out."""


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def select(specification: dict, args: argparse.Namespace) -> dict[str, list[str]]:
    """Aircraft id -> ids of the selected cases."""
    crewed = {entry["id"]: entry["required_test_ids"] for entry in specification["aircraft"]}
    drones = {entry["id"]: entry["required_test_ids"] for entry in specification["drones"]}
    if len(crewed) != CREWED_TOTAL or len(drones) != DRONE_TOTAL:
        raise ToolError(f"the specification lists {len(crewed)} aircraft and {len(drones)} drones")
    wanted: dict[str, list[str]] = {}
    if args.all_aircraft:
        wanted.update(crewed)
    if args.legacy_drones:
        wanted.update(drones)
    for name in args.aircraft:
        if name not in crewed and name not in drones:
            raise ToolError(f"unknown aircraft {name}")
        wanted[name] = crewed.get(name) or drones[name]
    if args.case:
        wanted = {key: [t for t in tests if t.split(":")[1].startswith(args.case)] for key, tests in wanted.items()}
        wanted = {key: tests for key, tests in wanted.items() if tests}
    if not wanted:
        raise ToolError("no case is selected")
    return wanted


def check_profiles(specification: dict, folder: Path) -> list[str]:
    """Exactly one profile for every crewed aircraft."""
    expected = {entry["id"] for entry in specification["aircraft"]}
    found = {path.stem for path in folder.glob("*.tres")}
    return [f"profile missing: {name}" for name in sorted(expected - found)] + [
        f"profile without aircraft: {name}" for name in sorted(found - expected)
    ]


def fly(names: list[str], args: argparse.Namespace, folder: Path, part: int) -> tuple[list[dict], str]:
    """Runs one Godot process; returns its results and its error output."""
    lines = folder / f"part{part}.jsonl"
    command = ["godot", "--headless", "--path", str(ROOT), "-s", "tools/flight_qualify.gd", "--"]
    command += ["--ids", ",".join(names), "--out", str(lines), "--substeps", str(args.substeps)]
    command += ["--full-speed-seconds", str(args.full_speed_seconds)]
    if args.case:
        command += ["--case", args.case]
    if args.telemetry:
        command += ["--telemetry", str(folder)]
    try:
        done = subprocess.run(
            command, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=args.timeout, check=False
        )
        log = done.stdout + done.stderr
        if done.returncode != 0:
            log += f"\nexit code {done.returncode}"
    except subprocess.TimeoutExpired:
        log = f"no answer within {args.timeout} s"
    results = []
    if lines.exists():
        for line in lines.read_text(encoding="utf-8").splitlines():
            try:
                results.append(json.loads(line))
            except json.JSONDecodeError:
                log += f"\nunreadable result line: {line[:120]}"
    return results, log


def complete(wanted: dict[str, list[str]], results: list[dict]) -> list[dict]:
    """Results in the order of the specification; a case without one is UNDECIDED, never passed."""
    found = {result["id"]: result for result in results}
    rows = []
    for name, tests in wanted.items():
        for test in tests:
            missing = {
                "id": test,
                "aircraft": name,
                "case": test.split(":")[1],
                "checks": [],
                "result": "UNDECIDED",
                "reason": "the runner gave no result",
            }
            row = found.get(test, missing)
            if row["result"] not in RESULTS:
                row["result"], row["reason"] = "UNDECIDED", f"unknown result {row['result']}"
            rows.append(row)
    return rows


def exit_code(rows: list[dict]) -> int:
    kinds = {row["result"] for row in rows}
    if "FAIL" in kinds:
        return 1
    return 0 if kinds == {"PASS"} else 2


def write_reports(out: Path, rows: list[dict], manifest: dict) -> None:
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8")
    (out / "results.json").write_text(json.dumps(rows, indent=1) + "\n", encoding="utf-8")
    with (out / "results.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(["id", "result", "check", "value", "lowest", "highest", "met", "reason", "telemetry"])
        for row in rows:
            for check in row["checks"] or [{}]:
                figures = [check.get(key, "") for key in ("name", "value", "lowest", "highest", "met")]
                writer.writerow([row["id"], row["result"], *figures, row["reason"], row.get("telemetry", "")])
    suite = ET.Element("testsuite", name="flight_qualify", tests=str(len(rows)))
    counts = Counter(row["result"] for row in rows)
    suite.set("failures", str(counts["FAIL"]))
    suite.set("errors", str(counts["BLOCKED"] + counts["UNDECIDED"]))
    for row in rows:
        case = ET.SubElement(suite, "testcase", classname=row["aircraft"], name=row["case"])
        if row["result"] == "FAIL":
            ET.SubElement(case, "failure", message=row["reason"])
        elif row["result"] != "PASS":
            ET.SubElement(case, "error", message=f"{row['result']}: {row['reason']}")
    ET.ElementTree(suite).write(out / "junit.xml", encoding="utf-8", xml_declaration=True)


def output_of(command: list[str]) -> str:
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=30, check=False, cwd=ROOT).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--all-aircraft", action="store_true", help="the 30 crewed aircraft")
    parser.add_argument("--legacy-drones", action="store_true", help="the 5 drones (D01 .. D04)")
    parser.add_argument("--aircraft", action="append", default=[], metavar="ID")
    parser.add_argument("--all-cases", action="store_true", help="every required case (default without --case)")
    parser.add_argument("--case", default="", help="one case, such as F07_BANK_TURN or F07")
    parser.add_argument("--substeps", type=int, default=2, choices=(1, 2, 4, 8), help="solver steps per 60 Hz tick")
    parser.add_argument("--seed", type=int, default=0, help="only recorded: the flights contain no random numbers")
    parser.add_argument(
        "--full-speed-seconds", type=int, default=180, help="length of F02 (specification 90 s, owner 180 s)"
    )
    parser.add_argument("--telemetry", action="store_true", help="60 Hz telemetry of every flight, csv.gz")
    parser.add_argument("--jobs", type=int, default=max((os.cpu_count() or 2) - 1, 1))
    parser.add_argument("--timeout", type=int, default=900, help="seconds per process")
    parser.add_argument("--out", type=Path, default=ROOT / "build/reports/flight_qualify")
    args = parser.parse_args()
    if args.case and args.all_cases:
        parser.error("--case and --all-cases exclude each other")
    begin = time.time()
    try:
        if shutil.which("godot") is None:
            raise ToolError("godot is not in PATH")
        specification = json.loads(SPECIFICATION.read_text(encoding="utf-8"))
        wanted = select(specification, args)
        problems = check_profiles(specification, PROFILES)
        args.out.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="flight_qualify_") as name:
            folder = Path(name)
            names = list(wanted)
            jobs = max(min(args.jobs, len(names)), 1)
            parts = [names[i::jobs] for i in range(jobs)]
            with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
                answers = list(pool.map(lambda item: fly(item[1], args, folder, item[0]), enumerate(parts)))
            for file in folder.glob("*.csv"):
                with file.open("rb") as source, gzip.open(args.out / f"{file.name}.gz", "wb") as target:
                    shutil.copyfileobj(source, target)
    except (ToolError, OSError, json.JSONDecodeError, KeyError) as error:
        print(f"flight_qualify: {error}", file=sys.stderr)
        return 3
    rows = complete(wanted, [result for results, _ in answers for result in results])
    (args.out / "godot.log").write_text("\n".join(log for _, log in answers), encoding="utf-8")
    counts = Counter(row["result"] for row in rows)
    manifest = {
        "schema": 1,
        "commit": output_of(["git", "rev-parse", "HEAD"]),
        "changed_files": output_of(["git", "status", "--porcelain"]).splitlines(),
        "backend": BACKEND,
        "godot": output_of(["godot", "--version"]),
        "system": platform.platform(),
        "processor": platform.processor() or platform.machine(),
        "tick_hz": 60,
        "solver_hz": 60 * args.substeps,
        "seed": args.seed,
        "full_speed_seconds": args.full_speed_seconds,
        "configuration": "clean, nominal mass, centre of gravity at the origin, 1.225 kg/m3, no wind",
        "specification_sha256": sha256(SPECIFICATION),
        "profiles_sha256": {path.stem: sha256(path) for path in sorted(PROFILES.glob("*.tres"))},
        "problems": problems,
        "counts": {kind: counts[kind] for kind in RESULTS},
        "seconds": round(time.time() - begin, 1),
    }
    write_reports(args.out, rows, manifest)
    for row in rows:
        if row["result"] != "PASS":
            print(f"{row['result']:9} {row['id']}: {row['reason']}")
    for problem in problems:
        print(problem)
    summary = ", ".join(f"{counts[kind]} {kind}" for kind in RESULTS)
    print(f"{len(rows)} cases in {manifest['seconds']} s: {summary}; report in {args.out}")
    return max(exit_code(rows), 2 if problems else 0) if exit_code(rows) != 1 else 1


if __name__ == "__main__":
    sys.exit(main())
