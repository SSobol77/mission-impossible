# M3 — Missions & Vertical Slice
milestone: M3 — Missions & Vertical Slice
description: Mission data model, objectives, triggers, spawner, HUD, briefing and results, content validator. Exit: tutorial + M01 + M02 playable start to results on Linux and Android.

## [M3-01] MissionDef, ObjectiveDef, TriggerDef, SpawnGroupDef resources
labels: type:feature, area:mission, prio:P0, size:M
depends: M2-01

**Scope:** Resource classes per `docs/05-campaign-missions.md` §4. Polymorphic objectives: `DestroyTargets`, `ReconTargets`, `ProtectAsset`, `SurviveFor`, `ReachArea`, `EscortUnit`. Trigger conditions: time, area enter, objective state, unit count; actions: spawn group, activate objective, show message, set weather.

**Acceptance criteria**
- [ ] A template mission `.tres` authored in the inspector loads headless.

## [M3-02] Map markers: SpawnMarker3D, AreaMarker3D, LanePath3D, CapturePoint3D
labels: type:feature, area:mission, prio:P0, size:S
depends: M3-01

**Scope:** `@tool` scripts with editor gizmos (coloured by team), unique `marker_id` per map.

**Acceptance criteria**
- [ ] Duplicate `marker_id` in a map produces an editor warning (`_get_configuration_warnings`).

## [M3-03] MissionDirector: tick order, objective and trigger evaluation
labels: type:feature, area:mission, prio:P0, size:L
depends: M3-01, M3-02

**Scope:** Tick order per `docs/03-architecture.md` §4.4; objective state machine (one-way transitions); trigger `max_fires`; mission outcome evaluation; `MissionResult` with stars; seeds `Rng` with `mission_seed`.

**Acceptance criteria**
- [ ] Unit tests: objective transitions cannot go back; trigger fires at most `max_fires`; star computation for all combinations.
- [ ] Integration test: scripted mission completes with expected result.

## [M3-04] Spawner with pooling
labels: type:feature, area:mission, prio:P0, size:M
depends: M3-03

**Scope:** Spawn groups (delay, count, interval, marker, team, AI profile); pooled unit instances per def; despawn returns to pool.

**Acceptance criteria**
- [ ] Spawning 30 ground units causes no frame spike > 4 ms (profiler capture).

## [M3-05] Content validator (headless) in CI
labels: type:test, area:ci, prio:P0, size:M
depends: M3-01

**Scope:** `tools/validate_content.gd` implementing rules 1–5 in `docs/05-campaign-missions.md` §4 plus `AircraftDef.validate()`; runs in `ci.yml`.

**Acceptance criteria**
- [ ] Each rule has a failing fixture under `tests/fixtures/invalid_content/` proving it triggers.

## [M3-06] Mission HUD
labels: type:feature, area:ui, prio:P0, size:L
depends: M3-03

**Scope:** HUD per `docs/06-controls-ux.md` §2: objective tracker, timer, stars preview, HP, band, ammo/missiles, radar/minimap, off-screen indicators, lock warning, radio message box with subtitles. Signal-driven, no per-frame polling of gameplay nodes except radar (10 Hz).

**Acceptance criteria**
- [ ] HUD ≤ 1 ms/frame on the Android Studio emulator (MEDIUM phone AVD); safe-area correct on an emulated notched phone (display cutout AVD).

## [M3-07] Briefing, pause and results screens
labels: type:feature, area:ui, prio:P0, size:M
depends: M3-03

**Scope:** Briefing (map preview, objectives, recommended aircraft), pause menu (resume, restart, settings, quit with confirm), results (outcome, stars with reasons, kills, time, credits). Android back button = pause/back.

**Acceptance criteria**
- [ ] Full flow Main Menu → Briefing → Mission → Results → Main Menu works with touch, gamepad and keyboard.

## [M3-08] Mission M00 — Tutorial "First Flight"
labels: type:content, area:mission, prio:P0, size:M
depends: M3-06, M3-07

**Scope:** Step-by-step prompts: steer, throttle, band change, guns on a drone, destroy one AA gun from LOW band; prompts adapt to active input device.

**Acceptance criteria**
- [ ] Completed by a first-time player without external help (1 playtest note in PR).

## [M3-09] Mission M01 — "Eyes on the River" (recon) using temporary recon camera
labels: type:content, area:mission, prio:P0, size:M
depends: M3-08

**Scope:** Minimal recon camera implementation (hold within range) sufficient for the slice; full scout kit comes in M4-01.

**Acceptance criteria**
- [ ] Mission validates, has smoke test, completable at Pilot difficulty.

## [M3-10] Mission M02 — "Morning Raid" (intercept)
labels: type:content, area:mission, prio:P0, size:M
depends: M3-08

**Acceptance criteria**
- [ ] AI bomber waves with escorts; fail if 3 bombers reach zone; smoke test passes.

## [M3-11] Mission smoke-test harness
labels: type:test, area:ci, prio:P0, size:M
depends: M3-03

**Scope:** Headless runner loading each mission with an autopilot `InputSource`, simulating ≥ 60 s at max time scale, failing on any error/assert; determinism hash check for a recorded replay.

**Acceptance criteria**
- [ ] Runs in CI for M00–M02 in < 3 min total.

## [M3-12] UI kit: theme, fonts, HUD components, icon set v1, UI sounds
labels: type:content, area:ui, prio:P0, size:L
depends: M3-06

**Scope:** `theme_main.tres`, fonts per `docs/assets/14-ui.md` §2 (verify Polish glyphs), HUD components UI-HUD-* (§4) as reusable scenes, icon set v1 (§5) as SVG, SFX-UI-* sounds.

**Acceptance criteria**
- [ ] HUD and menus use only the theme (no per-control overrides except documented).
- [ ] Icons legible at 32 dp; ally/enemy distinguishable in greyscale.
