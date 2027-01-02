# 09 — Testing and QA Strategy

## 1. Test levels

| Level | Tool | Scope | Runs in |
|-------|------|-------|---------|
| Static | gdlint, gdformat, typed-GDScript warnings-as-errors, architecture check | All `src/` | CI on every push |
| Content validation | `tools/validate_content.gd` (headless) | All `.tres` in `content/` + translation keys | CI on every push |
| Unit | gdUnit4 | Pure logic: FlightModel, Health, Objective state machines, economy, save migration, Rng | CI |
| Integration | gdUnit4 scene runner | Weapon → projectile → Health; MissionDirector with mock units; SaveService round trip on disk | CI |
| Mission smoke | `tools/smoke_missions.tscn`: autopilot run, recorded and replayed, mission seed | Every mission loads, runs ≥ 60 s simulated, no errors, replay hash identical | CI on every push (all missions; < 3 min total) |
| Network duel | `tools/duel_probe.py`: two headless games on one machine, AI pilots; over ENet, and with `--internet` by room code over WebRTC | A duel and a rematch end with the same result on both sides, traffic within budget, no errors | CI on every push |
| Signalling service | `npm test` in `server/signal/` (local Workers runtime) | Rooms, limits, expiry, nothing stored | CI on every push |
| Performance | Benchmark scene on the Android Studio emulator (reference AVDs, §6) | Budgets in `07-performance-budgets.md` | Manual per milestone, CSV in `perf/` |
| Device / platform | Manual checklist | Android emulator AVDs, iOS, Linux matrix; physical devices before release (§6) | Per milestone exit |
| Playtest | Structured sessions | Fun, difficulty, readability | M3+ every milestone |

## 2. Determinism tests

The same `mission_seed` and recorded intent stream must produce the same SHA-256 digest after N ticks.
The snapshot includes player position rounded to 1 cm, unit health, pending AI decisions, trigger
and objective progress, queued spawns, lane units, point control, active pool slots and free lists.
RNG streams are sorted by textual name. The recording-only autopilot stream is excluded because
replay supplies its stored intents. This is a regression check on one engine build and platform.
M00 also runs a separate nine-step integration test with staged encounter positions and replayed
inputs through flight, collision and objective updates. It does not test continuous manual navigation.

**Implementation (M3-11).** `tools/smoke_missions.tscn` discovers every
`content/missions/*/mission.tres`, runs it in the real mission scene with the AI autopilot as the
player's `InputSource` (recording every intent), then reloads the mission with the same seed and
replays the recording; the state hash after `SMOKE_SECONDS × 60` ticks must match. Any error or
failed assert logged during either run (captured by a `Logger`) fails the mission. Run headless
with `--fixed-fps 60`, which simulates as fast as the CPU allows without changing the physics
step (`Engine.time_scale` would coarsen it). `SMOKE_PERTURB_POLL=<n>` inverts one replayed input
and must make the check fail (negative test of the hash). `SMOKE_PART=1/4` takes every fourth mission; CI runs the four parts
side by side, each within the 180 s budget. The replay hides the HUD, which the recorded pass has drawn (a fifth of the time).

## 3. Coverage targets

- `src/core`, `src/combat`, `src/mission`, `src/campaign`: ≥ 80 % line coverage of logic classes (excluding pure presentation).
- Every bug fix lands with a regression test.

## 4. Device matrix (minimum before release)

| Platform | Devices |
|----------|---------|
| Android (development, every milestone) | Emulator AVDs of §6: LOW phone, MEDIUM phone, notched phone, 16:10 tablet, 4:3 tablet |
| Android (release gate) | 1 physical phone, MEDIUM tier or lower (§6) |
| iOS | 1 iPhone (≥ 12), 1 iPad |
| Linux | Debian 13 (Intel/AMD iGPU, Wayland), Fedora latest (AMD or NVIDIA, Wayland + X11), Steam Deck-class handheld optional |

Results per release: `docs/qa/v<version>.md` (v1.0.0: [qa/v1.0.0.md](qa/v1.0.0.md)).

## 5. Milestone exit checklist (applies to every milestone)

- [ ] All milestone issues closed or explicitly moved with justification.
- [ ] CI green on `main`.
- [ ] No open P0 bugs; P1 bugs triaged.
- [ ] Linux build runs on Debian and Fedora.
- [ ] From M6 on: Android build installed and smoke-tested on the Android Studio emulator (§6); iOS in the iOS Simulator (§7) and on a device once the Apple account exists.
- [ ] Docs updated where behaviour changed (`docs/` is part of Definition of Done).

## 6. Android emulator as the test and measurement target

Decision (project owner, 2026-12-18): every development-time test and measurement that the backlog
used to require "on a phone" or "on a device" runs on the **Android Studio emulator** on the
owner's Linux machine. Claude may start the emulator there (Remote Control) to run them. Build and
install with `python3 SkyClans.py --android` (`docs/08-build-release.md`); `--opengl` selects the
Compatibility renderer, `--avd NAME` the profile.

Reference AVD profiles (create them in Device Manager; names are used in PRs and `perf/` CSVs):

| AVD name | Purpose | Screen | RAM / cores | Renderer |
|----------|---------|--------|-------------|----------|
| `sc_low_phone` | LOW tier | 720 × 1600 (20:9) | 3 GB / 2 | Compatibility (`--opengl`) |
| `sc_medium_phone` | MEDIUM tier, budgets, HUD cost | 1080 × 2400 (20:9) | 6 GB / 4 | Mobile (Vulkan) |
| `sc_notch_phone` | Safe areas | 1080 × 2340 (19.5:9), Developer options → Simulate a display with a cutout | 6 GB / 4 | Mobile |
| `sc_tablet_1610` | Tablet layout | 1600 × 2560 (16:10) | 6 GB / 4 | Mobile |
| `sc_tablet_43` | iPad-like layout | 1536 × 2048 (4:3) | 6 GB / 4 | Mobile |

Benchmark run and CSV collection on an AVD: `python3 tools/perf_emulator.py --avd <name>`
(CSV in `perf/<avd>/`, see `perf/README.md`).

Layout pass without the emulator (M6-08): `tools/probe_layout.sh` renders every screen at each
AVD shape above (plus 16:9) with the same dp density and a simulated cutout, and fails on layout
issues; the emulator run then only confirms the real safe area and touch feel.

Use x86_64 system images and the tracked **"Android Emulator"** preset (`tools/export_android_emulator.sh`,
x86_64, Compatibility renderer, `docs/08-build-release.md`). On the reference host the Mobile renderer
(Vulkan) crashes the emulator VM, so until that is resolved every AVD above is measured with
Compatibility and the result says so; a 16:9 check uses
`sc_medium_phone` at 1080 × 1920 via `adb shell wm size`.

What an emulator result means:
- Frame times, draw calls and memory are measured with the host CPU and GPU behind the emulator.
  They are **proxies** for the tier, good for regressions and relative comparisons, not absolute
  ARM device numbers. Every PR and CSV records the AVD name, the host CPU/GPU and the commit.
- The emulator does not reproduce thermal throttling, real touch latency, ARM GPU driver bugs,
  battery behaviour or Bluetooth controllers (a host gamepad can be forwarded).
- **The emulator does not replace measurement on a physical device before release.** Before the
  release candidate (M8-07), the budgets of `07-performance-budgets.md` and the device checks
  (safe areas, lifecycle, 30-min thermal run, touch feel) are repeated once on at least one
  physical Android phone of MEDIUM tier or lower, and on an iPhone for the iOS build.

## 7. iOS Simulator (no Apple device or Mac needed)

Apple's iOS Simulator ships only with Xcode on macOS; there is no supported iOS emulator for Linux,
and third-party ones are not used. iPhone and iPad checks without an Apple device therefore run on
the GitHub Actions macOS runner: workflow `test-ios-simulator.yml` (Actions → "Test iOS Simulator"
→ Run workflow).

- `tools/export_ios.sh --simulator` exports the Xcode project (preset `iOS`) and builds it for the
  simulator, ad-hoc signed; no Apple Developer account or secrets. The 4.8 template has libgodot
  for the simulator as x86_64 only and AccessKit as arm64 only, so this build is x86_64 with no-op
  AccessKit stubs (no screen reader). It runs on the Intel image `macos-26-intel`.
- `tools/ios_simulator_smoke.sh <app> <out> iphone ipad` boots the newest available iPhone and
  iPad simulators of the newest iOS runtime and per device: (1) normal start, the app must still be
  running after 25 s, main-menu screenshot; (2) only with `RUN_BENCHMARK=1`: start with
  `-- --benchmark`, screenshots, PerfCapture CSV. CI leaves it off: the simulator draws OpenGL ES on
  the CPU and does not get past loading the mission. The job summary lists the results; the
  artifact `sky-clans-ios-simulator` holds screenshots and logs.
- What it proves: the iOS build starts and stays up in the main menu on
  iPhone and iPad screen shapes. What it does not prove: missions, device frame times, thermals,
  touch feel, TestFlight install, or the Mobile renderer: Godot's simulator library has only the
  Compatibility renderer (OpenGL ES), so `--simulator` exports the project with it. Its CSV is not a
  budget measurement; the iPhone/iPad rows of the release QA matrix still need a device.
