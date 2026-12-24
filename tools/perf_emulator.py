#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Run the performance benchmark (M6-05) on an Android Studio emulator and collect its CSV.

The game must already be installed on the emulator (``python3 SkyClans.py --android``, debug
build: ``run-as`` needs a debuggable package). Steps:

1. write ``files/perf/benchmark.flag`` in the app's private storage (``run-as``);
2. start the app; BenchmarkLauncher sees the flag, flies the benchmark mission on autopilot,
   PerfCapture writes ``files/perf/benchmark_<stamp>.csv`` after 120 s and the app quits;
3. copy the new CSV to ``perf/<avd>/`` and append the AVD name, host CPU, host GPU and the
   commit hash, so every row says what was measured (docs/09-testing-qa.md §6).

Usage:
    python3 tools/perf_emulator.py [--serial emulator-5554] [--avd sc_medium_phone] [--timeout 400]
    python3 tools/perf_emulator.py --pull-only    # collect CSVs already on the emulator

Emulator figures are proxies for a tier; they do not replace the pre-release physical device pass.
"""

from __future__ import annotations

import argparse
import csv
import io
import os
import platform
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

PACKAGE = "com.glaeron.skyclans"
ACTIVITY = PACKAGE + "/com.godot.game.GodotAppLauncher"
REMOTE_DIR = "files/perf"
EXTRA_COLUMNS = ("avd", "serial", "host_cpu", "host_gpu", "commit")
ROOT = Path(__file__).resolve().parent.parent


def adb_binary() -> str:
    home = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if home:
        candidate = Path(home) / "platform-tools" / "adb"
        if candidate.exists():
            return str(candidate)
    found = shutil.which("adb")
    if not found:
        raise SystemExit("perf_emulator: adb not found (set ANDROID_HOME or add platform-tools to PATH)")
    return found


def run(cmd: list[str], timeout: float = 60.0, check: bool = True) -> str:
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    if check and result.returncode != 0:
        raise RuntimeError(f"{' '.join(cmd)} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def emulator_serials(devices_output: str) -> list[str]:
    """Serials of running emulators in `adb devices` output (physical devices are ignored)."""
    serials = []
    for line in devices_output.splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[1] == "device" and re.fullmatch(r"emulator-\d+", parts[0]):
            serials.append(parts[0])
    return serials


def avd_name(emu_output: str) -> str:
    """First line of `adb emu avd name` (the rest is the console's OK)."""
    for line in emu_output.splitlines():
        line = line.strip()
        if line and line != "OK":
            return line
    return "unknown_avd"


def benchmark_csvs(listing: str) -> list[str]:
    return sorted(name for name in listing.split() if re.fullmatch(r"[A-Za-z0-9_]+_\d{8}-\d{6}\.csv", name))


def annotate_csv(text: str, extra: dict[str, str]) -> str:
    """Appends the EXTRA_COLUMNS to the header and to every data row."""
    rows = list(csv.reader(io.StringIO(text)))
    if not rows:
        raise ValueError("empty CSV")
    out = io.StringIO()
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow(rows[0] + list(EXTRA_COLUMNS))
    for row in rows[1:]:
        if row:
            writer.writerow(row + [extra.get(column, "") for column in EXTRA_COLUMNS])
    return out.getvalue()


def host_cpu() -> str:
    try:
        for line in Path("/proc/cpuinfo").read_text(encoding="utf-8").splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    except OSError:
        pass
    return platform.processor() or platform.machine()


def host_gpu() -> str:
    try:
        output = run(["glxinfo", "-B"], timeout=10, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    match = re.search(r"OpenGL renderer string:\s*(.+)", output)
    return match.group(1).strip() if match else "unknown"


def commit_hash() -> str:
    try:
        return run(["git", "-C", str(ROOT), "rev-parse", "--short=12", "HEAD"], timeout=10).strip()
    except (OSError, RuntimeError, subprocess.TimeoutExpired):
        return "unknown"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--serial", help="emulator serial (default: the only running emulator)")
    parser.add_argument("--avd", help="AVD name recorded in the CSV (default: asked from the emulator)")
    parser.add_argument("--timeout", type=float, default=400.0, help="seconds to wait for the CSV")
    parser.add_argument("--pull-only", action="store_true", help="only collect CSVs already on the emulator")
    parser.add_argument("--out", type=Path, default=ROOT / "perf", help="output directory (default: perf/)")
    args = parser.parse_args(argv)

    adb = adb_binary()
    serials = emulator_serials(run([adb, "devices"]))
    serial = args.serial or (serials[0] if len(serials) == 1 else "")
    if not serial or serial not in serials:
        print(f"perf_emulator: choose one running emulator with --serial (found: {serials or 'none'})")
        return 2
    device = [adb, "-s", serial]
    avd = args.avd or avd_name(run(device + ["emu", "avd", "name"], check=False))
    remote = device + ["shell", "run-as", PACKAGE]

    run(remote + ["mkdir", "-p", REMOTE_DIR])
    before = set(benchmark_csvs(run(remote + ["ls", REMOTE_DIR], check=False)))
    if not args.pull_only:
        run(remote + ["touch", f"{REMOTE_DIR}/benchmark.flag"])
        print(f"perf_emulator: starting the benchmark on {avd} ({serial}); about 2-3 minutes", flush=True)
        run(device + ["shell", "am", "start", "-W", "-S", "-n", ACTIVITY], timeout=120)
        deadline = time.monotonic() + args.timeout
        while time.monotonic() < deadline:
            time.sleep(5)
            if set(benchmark_csvs(run(remote + ["ls", REMOTE_DIR], check=False))) - before:
                break
        else:
            print(f"perf_emulator: no CSV after {args.timeout:.0f} s; see `adb -s {serial} logcat -d | grep -i godot`")
            return 1
    new = sorted(set(benchmark_csvs(run(remote + ["ls", REMOTE_DIR], check=False))) - (set() if args.pull_only else before))
    extra = {"avd": avd, "serial": serial, "host_cpu": host_cpu(), "host_gpu": host_gpu(), "commit": commit_hash()}
    target_dir = args.out / re.sub(r"[^A-Za-z0-9_.-]", "_", avd)
    target_dir.mkdir(parents=True, exist_ok=True)
    for name in new:
        text = run(device + ["exec-out", "run-as", PACKAGE, "cat", f"{REMOTE_DIR}/{name}"])
        target = target_dir / name
        target.write_text(annotate_csv(text, extra), encoding="utf-8")
        print(f"perf_emulator: {target.relative_to(ROOT) if target.is_relative_to(ROOT) else target}")
    if not new:
        print("perf_emulator: no new CSV")
    return 0 if new else 1


if __name__ == "__main__":
    sys.exit(main())
