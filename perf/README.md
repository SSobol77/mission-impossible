# Performance recordings (M6-05)

One CSV per benchmark run, written by `PerfCapture` (`src/mission/perf_capture.gd`) and
annotated with the machine that ran it. Layout: `perf/<avd or host>/<mission>_<yyyymmdd-hhmmss>.csv`.

| Column group | Columns |
|--------------|---------|
| What ran | `label` (mission id), `device`, `os`, `adapter`, `renderer`, `tier`, `viewport`, `engine` |
| Frame time | `frames`, `duration_s`, `p50_ms`, `p95_ms`, `p99_ms`, `max_ms`, `mean_fps` |
| Memory | `peak_static_mb` (script/engine heap), `peak_video_mb` |
| Rendering | `max_draw_calls`, `mean_draw_calls`, `max_primitives` |
| Load | `peak_aircraft`, `peak_ground_units`, `peak_projectiles` |
| Where | `avd`, `serial`, `host_cpu`, `host_gpu`, `commit` (added by the collector) |

How to record (procedure: `docs/07-performance-budgets.md` §7, AVDs: `docs/09-testing-qa.md` §6):

```bash
# Android Studio emulator, debug build installed with `python3 SkyClans.py --android`
python3 tools/perf_emulator.py --avd sc_medium_phone
# Desktop (exported build or editor binary)
godot --path . -- --benchmark          # CSV in ~/.local/share/godot/app_userdata/Sky Clans/perf/
```

Emulator and desktop figures are proxies for a tier. They do not replace the pre-release
measurement on a physical device.

`desktop_llvmpipe/` is a software-rendered reference (xvfb + llvmpipe on a 2.3 GHz Xeon, tier LOW).
It shows that the pipeline works; its frame times say nothing about phones.
