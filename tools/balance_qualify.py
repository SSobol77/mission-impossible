#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Balance qualification (docs/16-balance-qualification.md): flies the mission probes until each criterion is decided.

  tools/balance_qualify.py missions [--only m05,m15] [--cells control,recommended]   sequential test per mission
  tools/balance_qualify.py roles [--only m04,m19] [--seeds 10]                       role aircraft against its rival
  tools/balance_qualify.py difficulty [--only ...] [--flights 12]                    pressure at which the pilot fails
  tools/balance_qualify.py matrix [--only ...] [--flights 8]                         effect of each type per mission kind
  tools/balance_qualify.py duels [--fights 2400]                                     equivalence of the clans in points

Common options: --jobs 4, --fresh N (skip the first N seeds), --csv FILE (one line per flight), --criteria tools/balance_criteria.json.
PROBE_ARGS="-- --slim" in the environment flies the slim version with its own flight physics (M8-83).
Every result is PASS, FAIL or UNDECIDED; UNDECIDED means that the data do not answer the question, not that it is fine.
The exit code is 0 only when everything passed (the matrix has no pass mark and always exits 0).
Matrix: effect = mean over the flights of (time of the fastest type / own time), a lost flight counts 0.
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import os
import shlex
import subprocess
import sys
import tempfile
from collections.abc import Callable, Iterable, Sequence
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT_BIN", "godot")
TYPES = ("scout", "fighter", "bomber")
PASS, FAIL, UNDECIDED = "PASS", "FAIL", "UNDECIDED"
# Neighbouring seeds give correlated flights, so the seeds lie far apart.
SEED_BASE, SEED_STEP = 20260, 7919
# Shares of the aircraft's own hit points and firepower, from easy for the mission to easy for the pilot.
LEVELS = (0.1, 0.125, 0.16, 0.2, 0.25, 0.32, 0.4, 0.5, 0.63, 0.8, 1.0, 1.25, 1.6, 2.0)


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


def staircase(fly: Callable[[float, int], bool], flights: int, start: float = 0.63) -> list[tuple[float, bool]]:
    """Up-down method: a win makes the pilot weaker, a loss stronger, so most flights lie near the level won half of the
    time. Returns level and result of every flight."""
    at = LEVELS.index(start)
    path: list[tuple[float, bool]] = []
    for i in range(flights):
        won = fly(LEVELS[at], i)
        path.append((LEVELS[at], won))
        at = min(max(at + (-1 if won else 1), 0), len(LEVELS) - 1)
    return path


def half_level(flights: Iterable[tuple[float, bool]], slope: float) -> tuple[float, float, float]:
    """Most likely strength at which half of the flights are won and its 90 % likelihood interval. Model: the chance to
    win is a logistic curve of the logarithm of the strength with a common slope, 2 % of the flights are pure chance."""
    data = list(flights)
    scale = [0.05 * 1.03**i for i in range(136)]

    def likelihood(middle: float) -> float:
        total = 0.0
        for level, won in data:
            share = 0.01 + 0.98 / (1 + math.exp(-slope * math.log(level / middle)))
            total += math.log(share if won else 1 - share)
        return total

    values = [likelihood(level) for level in scale]
    best = max(values)
    inside = [level for level, value in zip(scale, values, strict=True) if value >= best - 1.353]
    return scale[values.index(best)], min(inside), max(inside)


def in_band(level: float, low: float, high: float, band_low: float, band_high: float) -> str:
    """PASS: the estimate lies in the band. FAIL: the whole interval lies outside. Else the data do not decide."""
    if band_low <= level <= band_high:
        return PASS
    return FAIL if high < band_low or low > band_high else UNDECIDED


def effects(flights: dict[str, list[tuple[bool, float]]]) -> dict[str, float]:
    """Effect of each type in one mission, 0 to 1: win share weighted with speed. The unit of time is the median time of
    the won flights of the fastest type; a flight faster than that counts 1. A lost flight counts 0."""
    medians = []
    for rows in flights.values():
        won = sorted(time for success, time in rows if success)
        if won:
            medians.append(won[len(won) // 2])
    if not medians:
        return dict.fromkeys(flights, 0.0)
    best = min(medians)
    return {
        name: sum(min(best / time, 1.0) for success, time in rows if success) / max(len(rows), 1)
        for name, rows in flights.items()
    }


@dataclass
class Runner:
    jobs: int
    csv_path: str = ""
    # A setting tuned on some seeds is confirmed with others: number of seeds to skip.
    fresh: int = 0
    rows: list[dict[str, object]] = field(default_factory=list)

    def fly(self, mission: str, spec: dict[str, str], index: int, **extra: str) -> dict[str, object]:
        """One flight of the scripted pilot; `extra` = further PROBE_ variables without the prefix."""
        route = spec.get("probe") == "route"
        env = {
            "PROBE_MISSION": f"res://content/missions/{mission}/mission.tres",
            "PROBE_AIRCRAFT": spec["aircraft"],
            "PROBE_SEED": str(seed(self.fresh + index)),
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
        row.update(seed=seed(self.fresh + index), aircraft=spec["aircraft"], **{k.lower(): v for k, v in extra.items()})
        self.rows.append(row)
        return row

    def run(self, options: Sequence[str], scene: str, env: dict[str, str], marker: str) -> dict[str, object]:
        with tempfile.TemporaryDirectory(prefix="balance_") as home:
            done = subprocess.run(
                [GODOT, "--headless", *options, "--path", str(ROOT), f"res://tools/{scene}.tscn"]
                + shlex.split(os.environ.get("PROBE_ARGS", "")),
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
    rule = criteria["difficulty"]
    bands = {mission: band for band in rule["bands"] for mission in band["missions"]}

    def one(mission: str) -> tuple[str, str]:
        spec = criteria["missions"][mission]

        def fly(level: float, index: int) -> bool:
            return bool(runner.fly(mission, spec, index, HANDICAP=str(level))["success"])

        level, low, high = half_level(staircase(fly, flights), rule["slope"])
        band = bands[mission]
        verdict = in_band(level, low, high, band["low"], band["high"])
        return verdict, (
            f"{mission} {spec['aircraft']:<17} fails half of the flights at {level:4.0%} [{low:4.0%}-{high:4.0%}] of its "
            f"strength, act {band['act']} {band['low']:.0%}-{band['high']:.0%}  {verdict}"
        )

    out: list[str] = []
    with ThreadPoolExecutor(runner.jobs) as pool:
        for verdict, line in pool.map(one, [m for m in chosen if m in bands]):
            print(line, flush=True)
            out.append(verdict)
    return out


def command_matrix(runner: Runner, criteria: dict, chosen: Iterable[str], flights: int) -> list[str]:
    """Every type of the mission's tier flies the mission; the role's type should have the largest effect of its kind."""
    by_kind: dict[str, dict[str, list[float]]] = {}
    for mission in chosen:
        spec = criteria["missions"][mission]
        tier = spec["aircraft"][-2:]
        cells: list[tuple[str, int]] = [(t, i) for t in TYPES for i in range(flights)]

        def fly(cell: tuple[str, int], name: str = mission, base: dict = spec, level: str = tier) -> tuple[bool, float]:
            aircraft = f"blue_{cell[0]}_{level}"
            own = {**base, "aircraft": aircraft}
            if aircraft != base["aircraft"]:
                own["order"] = base.get("rival_order", "first" if cell[0] == "bomber" else "")
            row = runner.fly(name, own, cell[1])
            return bool(row["success"]), float(str(row["mission_time_s"]))

        with ThreadPoolExecutor(runner.jobs) as pool:
            rows = list(pool.map(fly, cells))
        table = {t: rows[i * flights : (i + 1) * flights] for i, t in enumerate(TYPES)}
        effect = effects(table)
        for name, value in effect.items():
            by_kind.setdefault(spec["kind"], {}).setdefault(name, []).append(value)
        cell_texts = [f"{t} {effect[t]:.2f} ({sum(r[0] for r in table[t])}/{flights})" for t in TYPES]
        print(f"{mission} {spec['kind']:<9} {'  '.join(cell_texts)}  role {spec['aircraft'][5:-3]}", flush=True)
    for kind, values in by_kind.items():
        print(f"{kind:<9} " + "  ".join(f"{t} {sum(v) / len(v):.2f}" for t, v in values.items()))
    means = {t: sum(sum(v[t]) / len(v[t]) for v in by_kind.values()) / len(by_kind) for t in TYPES}
    print("all kinds, equal weights: " + "  ".join(f"{t} {v:.2f}" for t, v in means.items()))
    return []


def command_duels(runner: Runner, criteria: dict, fights: int) -> list[str]:
    rule = criteria["duel"]
    size = 100
    out: list[str] = []
    for pair in criteria["duels"]:

        def block(index: int, names: str = pair) -> dict[str, object]:
            env = {"PROBE_AIRCRAFT": names, "PROBE_SEED": str(1000 + runner.fresh + index), "PROBE_FIGHTS": str(size)}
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
    parser.add_argument("command", choices=("missions", "roles", "difficulty", "matrix", "duels"))
    parser.add_argument("--only", default="", help="comma list of missions")
    parser.add_argument("--cells", default="control,recommended")
    parser.add_argument("--seeds", type=int, default=10)
    parser.add_argument("--flights", type=int, default=12)
    parser.add_argument("--fights", type=int, default=2400)
    parser.add_argument("--jobs", type=int, default=min(os.cpu_count() or 1, 4))
    parser.add_argument("--csv", default="")
    parser.add_argument("--criteria", default=str(ROOT / "tools/balance_criteria.json"))
    parser.add_argument("--fresh", type=int, default=0, help="number of seeds to skip (confirmation after tuning)")
    args = parser.parse_args(argv)
    criteria = json.loads(Path(args.criteria).read_text(encoding="utf-8"))
    chosen = [m for m in args.only.split(",") if m] or list(criteria["missions"])
    unknown = [m for m in chosen if m not in criteria["missions"]]
    if unknown:
        parser.error(f"no criteria for {', '.join(unknown)}")
    runner = Runner(args.jobs, args.csv, args.fresh)
    try:
        if args.command == "missions":
            verdicts = command_missions(runner, criteria, chosen, args.cells.split(","))
        elif args.command == "roles":
            verdicts = command_roles(runner, criteria, chosen, args.seeds)
        elif args.command == "difficulty":
            verdicts = command_difficulty(runner, criteria, chosen, args.flights)
        elif args.command == "matrix":
            verdicts = command_matrix(runner, criteria, chosen, args.flights)
        else:
            verdicts = command_duels(runner, criteria, args.fights)
    finally:
        runner.save()
    if verdicts:
        print("summary: " + ", ".join(f"{verdicts.count(v)} {v}" for v in (PASS, FAIL, UNDECIDED)))
    return 0 if all(v == PASS for v in verdicts) else 1


if __name__ == "__main__":
    sys.exit(main())
