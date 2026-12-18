# M1 — Flight Prototype
milestone: M1 — Flight Prototype
description: Arcade flight model, altitude bands, camera rig, input sources (touch, gamepad, keyboard) and a first Android debug build. Exit: fighter flyable on test map on Linux and on the Android Studio emulator.

## [M1-01] Data resources: AircraftDef and AltitudeBand
labels: type:feature, area:flight, prio:P0, size:S
depends: M0-05

**Scope**
- `src/data/aircraft_def.gd` (`class_name AircraftDef extends Resource`) with all stats from `docs/04-aircraft-units.md` §1 as typed `@export` fields.
- `AltitudeBand` enum + band heights resource (`LOW=30`, `MID=120`, `HIGH=300` m).
- `content/aircraft/blue_fighter_t1.tres`.

**Acceptance criteria**
- [ ] Resource loads headless; out-of-range values (e.g. `min_speed > max_speed`) rejected by a `validate() -> PackedStringArray` method (unit test).

## [M1-02] ControlIntent and InputSource abstraction
labels: type:feature, area:input, prio:P0, size:S
depends: M0-05

**Scope:** `ControlIntent` per `docs/03-architecture.md` §4.1; abstract `InputSource` with `poll(tick:int) -> ControlIntent`; `NullInputSource`; `ReplayInputSource` reading a recorded intent array.

**Acceptance criteria**
- [ ] Replay of a recorded sequence yields identical intents per tick (unit test).

## [M1-03] FlightModel: kinematic arcade flight
labels: type:feature, area:flight, prio:P0, size:L
depends: M1-01, M1-02

**Scope**
- Speed integration with throttle, turn rate scaled by speed curve, visual bank angle derived from turn rate, heading integration, fixed-tick update.
- Mission bounds: soft push-back zone (last 150 m) + hard clamp; `out_of_bounds_warning` signal.
- Invariants from §4.2 asserted in debug builds.

**Acceptance criteria**
- [ ] Unit tests: speed clamped; turn rate never exceeds def limit; full left input for 360/turn_rate seconds returns heading within 1°.
- [ ] Determinism test: same intents ⇒ same final position (±1e-4).

## [M1-04] Altitude band transitions
labels: type:feature, area:flight, prio:P0, size:M
depends: M1-03

**Scope:** Edge-triggered band change, eased vertical transition over `band_change_time`, pitch visual during transition, no new request accepted during transition; `band_changed(old, new)` signal at transition end. Effective band for hit tests = source band until 50 % of transition, then target band.

**Acceptance criteria**
- [ ] Unit tests for request rejection during transition, effective-band switch at 50 %, clamping at LOW/HIGH.

## [M1-05] Aircraft scene and placeholder model
labels: type:content, area:art, prio:P0, size:S
depends: M1-03

**Scope:** `Aircraft.tscn` (Node3D root, model, `FlightModel` node, collision Area3D, engine audio placeholder). Placeholder low-poly glTF fighter (CC0 or built in Blender) with Blue palette.

**Acceptance criteria**
- [ ] Aircraft banks visually during turns; model under 2,500 tris; license recorded.

## [M1-06] CameraRig: oblique chase camera
labels: type:feature, area:flight, prio:P0, size:M
depends: M1-05

**Scope:** Fixed pitch (configurable 55–65°), distance by band (closer at LOW), yaw follows heading with critically damped spring, look-ahead offset in flight direction, screen shake API (respecting accessibility setting). Runs in `_process` with interpolation of physics state.

**Acceptance criteria**
- [ ] No jitter at 30, 60 and 120 fps render rates with 60 Hz physics (physics interpolation verified visually; video in PR).

## [M1-07] Test map: terrain, sky, lighting
labels: type:content, area:art, prio:P1, size:M
depends: M1-05

**Scope:** 4×4 km test map: low-poly terrain mesh, a river, scattered props (MultiMesh), directional light + sky, map bounds marker, fog for distance.

**Acceptance criteria**
- [ ] Draw calls ≤ 80 on test map; runs 60 fps on Linux iGPU.

## [M1-08] Keyboard and gamepad input sources
labels: type:feature, area:input, prio:P0, size:S
depends: M1-02

**Scope:** InputMap actions per `docs/06-controls-ux.md` §1; `DeviceInputSource` producing `ControlIntent`; dead zone + response curve from `Settings`; hot-plug of gamepads.

**Acceptance criteria**
- [ ] Fly the test map with keyboard and an Xbox/PlayStation-layout gamepad on Linux.

## [M1-09] Touch controls: floating stick and buttons
labels: type:feature, area:input, prio:P0, size:M
depends: M1-02

**Scope:** Multi-touch `TouchInputSource`: floating left stick (appears at touch-down, radius in dp), fire / secondary / altitude / special buttons; safe-area aware layout; size and opacity scale; left-handed mirror; mouse emulation of touch for desktop testing.

**Acceptance criteria**
- [ ] Simultaneous stick + fire + altitude press works (3 touches).
- [ ] Layout correct on 16:9, 19.5:9 and 4:3 aspect ratios (screenshots).

## [M1-10] Android debug export tested on the Android emulator
labels: type:tech, area:platform, prio:P0, size:M
depends: M1-09

**Goal:** De-risk mobile early.

**Scope:** Android export preset (arm64-v8a, landscape, immersive), debug keystore, Android SDK setup documented for Debian/Fedora in `docs/08-build-release.md`; install via `adb`.

**Acceptance criteria**
- [ ] Test map flyable with touch on the Android Studio emulator (MEDIUM phone AVD, `docs/09-testing-qa.md` §6); FPS noted in PR.

## [M1-11] Debug overlay
labels: type:feature, area:ui, prio:P1, size:S
depends: M1-03

**Scope:** Toggle F3 / three-finger tap (debug builds only): FPS, frame time p50/p95 over last 300 frames, draw calls, physics time, speed, heading, band.

**Acceptance criteria**
- [ ] Overlay excluded from release builds (feature tag check).
