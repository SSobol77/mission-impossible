# 09 — Testing and QA Strategy

## 1. Test levels

| Level | Tool | Scope | Runs in |
|-------|------|-------|---------|
| Static | gdlint, gdformat, typed-GDScript warnings-as-errors, architecture check | All `src/` | CI on every push |
| Content validation | `tools/validate_content.gd` (headless) | All `.tres` in `content/` + translation keys | CI on every push |
| Unit | gdUnit4 | Pure logic: FlightModel, Health, Objective state machines, economy, save migration, Rng | CI |
| Integration | gdUnit4 scene runner | Weapon → projectile → Health; MissionDirector with mock units; SaveService round trip on disk | CI |
| Mission smoke | Headless run with `ReplayInputSource` / autopilot, fixed seed | Every mission loads, runs ≥ 60 s simulated, no errors, objectives reachable | CI (nightly for full set, PR for changed missions) |
| Performance | Benchmark scene on device | Budgets in `07-performance-budgets.md` | Manual per milestone, CSV in `perf/` |
| Device / platform | Manual checklist | Android, iOS, Linux matrix | Per milestone exit |
| Playtest | Structured sessions | Fun, difficulty, readability | M3+ every milestone |

## 2. Determinism tests

Same `mission_seed` + same recorded input stream ⇒ identical end state hash (positions rounded to
1 cm, HP, objective states) after N ticks. Guards against accidental use of unseeded randomness,
frame-rate-dependent logic, or dictionary-order dependence.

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
