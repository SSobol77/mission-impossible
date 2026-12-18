# 09 — Testing and QA Strategy

## 1. Test levels

| Level | Tool | Scope | Runs in |
|-------|------|-------|---------|
| Static | gdlint, gdformat, typed-GDScript warnings-as-errors, architecture check | All `src/` | CI on every push |
| Content validation | `tools/validate_content.gd` (headless) | All `.tres` in `content/` + translation keys | CI on every push |
| Unit | gdUnit4 | Pure logic: FlightModel, Health, Objective state machines, economy, save migration, Rng | CI |
| Integration | gdUnit4 scene runner | Weapon → projectile → Health; MissionDirector with mock units; SaveService round trip on disk | CI |
| Mission smoke | `tools/smoke_missions.tscn`: autopilot run, recorded and replayed, mission seed | Every mission loads, runs ≥ 60 s simulated, no errors, replay hash identical | CI on every push (all missions; < 3 min total) |
| Performance | Benchmark scene on device | Budgets in `07-performance-budgets.md` | Manual per milestone, CSV in `perf/` |
| Device / platform | Manual checklist | Android, iOS, Linux matrix | Per milestone exit |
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
and must make the check fail (negative test of the hash).

## 3. Coverage targets

- `src/core`, `src/combat`, `src/mission`, `src/campaign`: ≥ 80 % line coverage of logic classes (excluding pure presentation).
- Every bug fix lands with a regression test.

## 4. Device matrix (minimum before release)

| Platform | Devices |
|----------|---------|
| Android | 1 LOW-tier phone, 1 MEDIUM phone, 1 tablet |
| iOS | 1 iPhone (≥ 12), 1 iPad |
| Linux | Debian 13 (Intel/AMD iGPU, Wayland), Fedora latest (AMD or NVIDIA, Wayland + X11), Steam Deck-class handheld optional |

## 5. Milestone exit checklist (applies to every milestone)

- [ ] All milestone issues closed or explicitly moved with justification.
- [ ] CI green on `main`.
- [ ] No open P0 bugs; P1 bugs triaged.
- [ ] Linux build runs on Debian and Fedora.
- [ ] From M6 on: Android and iOS builds installed and smoke-tested on device.
- [ ] Docs updated where behaviour changed (`docs/` is part of Definition of Done).
