#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Balance qualification (docs/16-balance-qualification.md): flies the mission probes until each criterion is decided.

  tools/balance_qualify.py missions [--only m05,m15] [--cells control,recommended]   sequential test per mission
  tools/balance_qualify.py roles [--only m04,m19] [--seeds 10]                       role aircraft against its rival
  tools/balance_qualify.py difficulty [--only ...] [--flights 12]                    pressure at which the pilot fails
  tools/balance_qualify.py duels [--fights 2400]                                     equivalence of the clans in points

Common options: --jobs 4, --csv FILE (one line per flight), --criteria tools/balance_criteria.json.
Every result is PASS, FAIL or UNDECIDED; UNDECIDED means that the data do not answer the question, not that it is fine.
The exit code is 0 only when everything passed (the difficulty curve has no pass mark and always exits 0).
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import os
import subprocess
import sys
import tempfile
from collections.abc import Callable, Iterable, Sequence
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT_BIN", "godot")
PASS, FAIL, UNDECIDED = "PASS", "FAIL", "UNDECIDED"
# Neighbouring seeds give correlated flights, so the seeds lie far apart.
SEED_BASE, SEED_STEP = 20260, 7919
# Shares of the aircraft's own hit points and firepower, from easy for the mission to easy for the pilot.
LEVELS = (0.1, 0.15, 0.22, 0.33, 0.5, 0.75, 1.0, 1.5, 2.2)


def seed(index: int) -> int:
    return SEED_BASE + index * SEED_STEP


def wilson(wins: int, n: int, z: float = 1.96) -> tuple[float, float]:
    """Wilson score interval of a win share."""
    if n == 0:
        return 0.0, 1.0
    p = wins / n
    centre = (p + z * z / (2 * n)) / (1 + z * z / n)
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return max(centre - half, 0.0), min(centre + half, 1.0)


@dataclass
class Sprt:
    """Wald's sequential probability ratio test of a win share: `good` meets the criterion, `bad` does not."""

    good: float
    bad: float
    alpha: float = 0.05
    beta: float = 0.05
    llr: float = 0.0
    wins: int = 0
    flights: int = 0

    def add(self, won: bool) -> str:
        """Counts one flight and returns PASS, FAIL or UNDECIDED."""
        if won:
            self.wins += 1
            self.llr += math.log(self.good / self.bad)
        else:
            self.llr += math.log((1 - self.good) / (1 - self.bad))
        self.flights += 1
        if self.llr >= math.log((1 - self.beta) / self.alpha):
            return PASS
        if self.llr <= math.log(self.beta / (1 - self.alpha)):
            return FAIL
        return UNDECIDED


def sign_test(better: int, worse: int) -> float:
    """One-sided exact sign test: probability of at least `better` successes when both sides are equal."""
    n = better + worse
    return sum(math.comb(n, k) for k in range(better, n + 1)) / 2**n if n else 1.0


def points_interval(a: int, b: int, draws: int, confidence: float) -> tuple[float, float, float]:
    """Points share of side a (win 1, draw 0.5) and its two-sided normal interval."""
    n = a + b + draws
    mean = (a + 0.5 * draws) / n
    var = (a * (1 - mean) ** 2 + b * mean**2 + draws * (0.5 - mean) ** 2) / n
    z = {0.90: 1.645, 0.95: 1.96, 0.99: 2.576}[confidence]
    half = z * math.sqrt(var / n)
    return mean, mean - half, mean + half


def equivalence(low: float, high: float, zone_low: float, zone_high: float) -> str:
    """Two one-sided tests: PASS inside the zone, FAIL entirely outside of it."""
    if low >= zone_low and high <= zone_high:
        return PASS
    if high < zone_low or low > zone_high:
        return FAIL
    return UNDECIDED


def staircase(fly: Callable[[float, int], bool], flights: int, start: float = 0.5) -> tuple[float, bool]:
    """Up-down method: a win makes the pilot weaker, a loss stronger. Returns the level won half of the time (geometric
    mean of the levels after the first change of direction) and False when the end of the scale was reached."""
    at = LEVELS.index(start)
    path: list[int] = []
    results: list[bool] = []
    for i in range(flights):
        path.append(at)
        results.append(fly(LEVELS[at], i))
        at = min(max(at + (-1 if results[-1] else 1), 0), len(LEVELS) - 1)
    path.append(at)
    turns = [i for i in range(1, len(results)) if results[i] != results[i - 1]]
    used = path[turns[0] :] if turns else path[-1:]
    level = math.exp(sum(math.log(LEVELS[i]) for i in used) / len(used))
    return level, bool(turns)


@dataclass
class Runner:
    jobs: int
    csv_path: str = ""
    rows: list[dict[str, object]] = field(default_factory=list)

    def fly(self, mission: str, spec: dict[str, str], index: int, **extra: str) -> dict[str, object]:
        """One flight of the scripted pilot; `extra` = further PROBE_ variables without the prefix."""
        route = spec.get("probe") == "route"
        env = {
            "PROBE_MISSION": f"res://content/missions/{mission}/mission.tres",
            "PROBE_AIRCRAFT": spec["aircraft"],
            "PROBE_SEED": str(seed(index)),
            "PROBE_JITTER": "1",
            **{f"PROBE_{k}": v for k, v in extra.items()},
        }
        if spec.get("order"):
            env["PROBE_PRIMARY"] = spec["order"]
        if route and env.pop("PROBE_NO_WEAPONS", ""):
            env["PROBE_PILOT"] = "none"
        scene = "probe_mission_route" if route else "probe_mission_roles"
        try:
            row = self.run(["--fixed-fps", "60"], scene, env, '"mission"')
        except RuntimeError as crash:
            # Seen once in some 1,000 starts: the engine itself crashes while it starts. That is not a lost mission.
            print(f"warning: repeated once: {crash}", file=sys.stderr)
            row = self.run(["--fixed-fps", "60"], scene, env, '"mission"')
        row.update(seed=seed(index), aircraft=spec["aircraft"], **{k.lower(): v for k, v in extra.items()})
        self.rows.append(row)
        return row

    def run(self, options: Sequence[str], scene: str, env: dict[str, str], marker: str) -> dict[str, object]:
        with tempfile.TemporaryDirectory(prefix="balance_") as home:
            done = subprocess.run(
                [GODOT, "--headless", *options, "--path", str(ROOT), f"res://tools/{scene}.tscn"],
                env={**os.environ, "XDG_DATA_HOME": home, "XDG_CONFIG_HOME": home, "XDG_CACHE_HOME": home, **env},
                capture_output=True,
                text=True,
                timeout=900,
                check=False,
            )
        for line in done.stdout.splitlines():
            if line.startswith("{") and marker in line:
                return dict(json.loads(line))
        raise RuntimeError(f"{scene} {env} printed no result:\n{(done.stdout + done.stderr)[-1500:]}")

    def save(self) -> None:
        if not self.csv_path or not self.rows:
            return
        names = list(dict.fromkeys(name for row in self.rows for name in row))
        with open(self.csv_path, "w", newline="", encoding="utf-8") as out:
            writer = csv.DictWriter(out, names)
            writer.writeheader()
            writer.writerows(self.rows)


def decide(runner: Runner, mission: str, spec: dict[str, str], cell: str, test: Sprt, cap: int, batch: int) -> str:
    """Flies one cell until the test decides. Flights are counted in seed order, so batches do not bias the test."""
    extra = {"NO_WEAPONS": "1"} if cell == "control" else {}
    times: list[float] = []
    verdict = UNDECIDED
    while verdict == UNDECIDED and test.flights < cap:
        size = min(batch, cap - test.flights)
        with ThreadPoolExecutor(size) as pool:
            first = test.flights
            rows = list(pool.map(lambda i: runner.fly(mission, spec, i, **extra), range(first, first + size)))
        for row in rows:
            verdict = test.add(bool(row["success"]) != (cell == "control"))
            times.append(float(str(row["mission_time_s"])))
            if verdict != UNDECIDED:
                break
    wins = test.flights - test.wins if cell == "control" else test.wins
    low, high = wilson(wins, test.flights)
    median = sorted(times)[len(times) // 2]
    print(
        f"{mission} {cell:<11} {spec['aircraft']:<17} won {wins:>2}/{test.flights:<2} [{low:4.0%}-{high:4.0%}] "
        f"median {median:4.0f} s  {verdict}",
        flush=True,
    )
    return verdict


def command_missions(runner: Runner, criteria: dict, chosen: Iterable[str], cells: Sequence[str]) -> list[str]:
    batch = 4
    jobs: list[tuple[str, dict[str, str], str, Sprt]] = []
    for mission in chosen:
        spec = criteria["missions"][mission]
        for cell in cells:
            share = spec.get(cell, criteria[cell])
            good, bad = share["good"], share["bad"]
            if cell == "control":
                # The control run passes when it loses: test the share of defeats.
                good, bad = 1 - good, 1 - bad
            jobs.append((mission, spec, cell, Sprt(good, bad, criteria["alpha"], criteria["beta"])))
    with ThreadPoolExecutor(max(runner.jobs // batch, 1)) as pool:
        return list(pool.map(lambda j: decide(runner, *j, criteria["max_flights"], batch), jobs))


def command_roles(runner: Runner, criteria: dict, chosen: Iterable[str], seeds: int) -> list[str]:
    """The aircraft of the mission's role must win the mission faster than its rival with the same seeds."""
    out: list[str] = []
    for mission in chosen:
        spec = criteria["missions"][mission]
        if "rival" not in spec:
            continue
        # Each aircraft flies the target order that suits it, as a player would.
        rival = {**spec, "aircraft": spec["rival"], "order": spec["rival_order"]}
        flights = [(side, i) for i in range(seeds) for side in (spec, rival)]
        with ThreadPoolExecutor(runner.jobs) as pool:
            rows = list(pool.map(lambda f: runner.fly(mission, f[0], f[1]), flights))
        # A lost mission is slower than every won one.
        score = [float(str(r["mission_time_s"])) if r["success"] else math.inf for r in rows]
        pairs = list(zip(score[0::2], score[1::2], strict=True))
        better = sum(a < b for a, b in pairs)
        worse = sum(a > b for a, b in pairs)
        verdict = UNDECIDED
        if sign_test(better, worse) <= criteria["alpha"]:
            verdict = PASS
        elif sign_test(worse, better) <= criteria["alpha"]:
            verdict = FAIL
        wins = [sum(math.isfinite(s) for s in side) for side in (score[0::2], score[1::2])]
        print(
            f"{mission} {spec['aircraft']} won {wins[0]}/{seeds}, {spec['rival']} won {wins[1]}/{seeds}; "
            f"faster with {better}, slower with {worse} of {seeds} seeds, p={sign_test(better, worse):.3f}  {verdict}",
            flush=True,
        )
        out.append(verdict)
    return out


def command_difficulty(runner: Runner, criteria: dict, chosen: Iterable[str], flights: int) -> list[str]:
    def one(mission: str) -> str:
        spec = criteria["missions"][mission]

        def fly(level: float, index: int) -> bool:
            return bool(runner.fly(mission, spec, index, HANDICAP=str(level))["success"])

        level, turned = staircase(fly, flights)
        note = "" if turned else " (end of the scale)"
        return f"{mission} {spec['aircraft']:<17} fails half of the flights at {level:4.0%} of its strength{note}"

    with ThreadPoolExecutor(runner.jobs) as pool:
        for line in pool.map(one, chosen):
            print(line, flush=True)
    return []


def command_duels(runner: Runner, criteria: dict, fights: int) -> list[str]:
    rule = criteria["duel"]
    size = 100
    out: list[str] = []
    for pair in criteria["duels"]:

        def block(index: int, names: str = pair) -> dict[str, object]:
            env = {"PROBE_AIRCRAFT": names, "PROBE_SEED": str(1000 + index), "PROBE_FIGHTS": str(size)}
            return runner.run([], "probe_ai_duel", env, '"duel"')

        with ThreadPoolExecutor(runner.jobs) as pool:
            rows = list(pool.map(block, range(max(fights // size, 1))))
        runner.rows.extend(rows)
        a, b, draws = (sum(int(str(r[k])) for r in rows) for k in ("a_wins", "b_wins", "draws"))
        mean, low, high = points_interval(a, b, draws, rule["confidence"])
        verdict = equivalence(low, high, rule["low"], rule["high"])
        print(
            f"{pair} {a}-{b}, {draws} draws: {mean:.1%} of the points [{low:.1%}-{high:.1%}]  {verdict}", flush=True
        )
        out.append(verdict)
    return out


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=("missions", "roles", "difficulty", "duels"))
    parser.add_argument("--only", default="", help="comma list of missions")
    parser.add_argument("--cells", default="control,recommended")
    parser.add_argument("--seeds", type=int, default=10)
    parser.add_argument("--flights", type=int, default=12)
    parser.add_argument("--fights", type=int, default=2400)
    parser.add_argument("--jobs", type=int, default=min(os.cpu_count() or 1, 4))
    parser.add_argument("--csv", default="")
    parser.add_argument("--criteria", default=str(ROOT / "tools/balance_criteria.json"))
    args = parser.parse_args(argv)
    criteria = json.loads(Path(args.criteria).read_text(encoding="utf-8"))
    chosen = [m for m in args.only.split(",") if m] or list(criteria["missions"])
    unknown = [m for m in chosen if m not in criteria["missions"]]
    if unknown:
        parser.error(f"no criteria for {', '.join(unknown)}")
    runner = Runner(args.jobs, args.csv)
    try:
        if args.command == "missions":
            verdicts = command_missions(runner, criteria, chosen, args.cells.split(","))
        elif args.command == "roles":
            verdicts = command_roles(runner, criteria, chosen, args.seeds)
        elif args.command == "difficulty":
            verdicts = command_difficulty(runner, criteria, chosen, args.flights)
        else:
            verdicts = command_duels(runner, criteria, args.fights)
    finally:
        runner.save()
    if verdicts:
        print("summary: " + ", ".join(f"{verdicts.count(v)} {v}" for v in (PASS, FAIL, UNDECIDED)))
    return 0 if all(v == PASS for v in verdicts) else 1


if __name__ == "__main__":
    sys.exit(main())
