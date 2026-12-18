# M6 — Mobile Platforms & Performance
milestone: M6 — Mobile Platforms & Performance
description: Android AAB and iOS IPA pipelines, quality tiers, performance budgets measured on the Android Studio emulator reference AVDs, mobile lifecycle handling. Exit: signed builds from CI, budgets met on the reference AVDs.

## [M6-01] Android release pipeline (AAB + APK) in CI
labels: type:tech, area:platform, prio:P0, size:M
depends: M1-10, M0-06

**Scope:** `build-android.yml`: JDK 17, Android SDK/NDK versions required by Godot 4.8 (verify in official docs, pin), Gradle build, signing from secrets, versionCode derivation. Target API level per current Google Play requirement (verify at implementation time).

**Acceptance criteria**
- [ ] Signed AAB uploaded to Play Console internal testing track (manual step documented).
- [ ] No secrets in logs or repository.

## [M6-02] iOS pipeline on macOS runner
labels: type:tech, area:platform, prio:P0, size:L
depends: M0-06

**Prerequisite:** Apple Developer Program account (owner action).

**Scope:** `build-ios.yml` on `macos-latest`: export Xcode project, import certificate and provisioning profile into temporary keychain, `xcodebuild archive` + export IPA, optional TestFlight upload via App Store Connect API key.

**Acceptance criteria**
- [ ] IPA installs on a physical iPhone via TestFlight; temporary keychain deleted at job end.

## [M6-03] Quality tiers and auto-detection
labels: type:feature, area:platform, prio:P0, size:M
depends: M3-06

**Scope:** LOW/MEDIUM/HIGH per `docs/07-performance-budgets.md` §6; first-run detection (renderer in use, GPU name heuristics, short benchmark); user override in settings.

**Acceptance criteria**
- [ ] Compatibility renderer always starts at ≤ MEDIUM; setting persisted.

## [M6-04] Runtime tier controller (dynamic quality step-down)
labels: type:feature, area:platform, prio:P1, size:S
depends: M6-03

**Acceptance criteria**
- [ ] Steps down after 3 s of p95 over budget; never steps up within a mission (unit test with synthetic frame times).

## [M6-05] Performance benchmark scene and recording
labels: type:test, area:platform, prio:P0, size:M
depends: M3-11

**Scope:** Worst-case scripted benchmark (16 aircraft, 60 ground units, 200 projectiles), `--perf-record` user arg writing CSV (p50/p95/p99 frame time, peak memory, draw calls) to `user://perf/`.

**Acceptance criteria**
- [ ] CSVs for all reference emulator AVDs (`docs/09-testing-qa.md` §6) committed in `perf/` with AVD profile, host + commit hash.

## [M6-06] Optimisation pass to meet budgets
labels: type:tech, area:platform, prio:P0, size:L
depends: M6-05

**Scope:** Act on benchmark data: MultiMesh for props, LODs, visibility ranges, texture streaming settings, script hot paths. GDExtension only per ADR-006 with profiler evidence.

**Acceptance criteria**
- [ ] All budgets in `docs/07-performance-budgets.md` met on the MEDIUM phone AVD; LOW phone AVD at stable 30 fps.

## [M6-07] Mobile lifecycle: pause, audio focus, thermal and battery
labels: type:feature, area:platform, prio:P0, size:M
depends: M3-07

**Scope:** Auto-pause on `NOTIFICATION_APPLICATION_PAUSED` / focus out; resume to pause menu; optional 30 fps battery saver; keep-screen-on only during missions.

**Acceptance criteria**
- [ ] Incoming call / app switch during mission never loses progress (manual test on the Android Studio emulator: emulated call via Extended controls, Home/Overview switch; iOS once an Apple device is available).
- [ ] 30-min endurance run on the emulator: frame-time drift ≤ 20 % (the emulator does not throttle thermally; real thermal drift is part of the pre-release physical device pass).

## [M6-08] Tablet and aspect-ratio layout pass
labels: type:feature, area:ui, prio:P1, size:M
depends: M5-04

**Acceptance criteria**
- [ ] All screens verified on Android Studio emulator AVDs with 4:3, 16:10 tablet, 16:9 and 20:9 phone screens; screenshots in PR.

## [M6-09] Gamepad support on mobile
labels: type:feature, area:input, prio:P2, size:S
depends: M1-08

**Acceptance criteria**
- [ ] Gamepad works on the Android Studio emulator (host controller forwarded to the AVD); touch UI hides while gamepad active.

## [M6-10] Android emulator export with Compatibility renderer
labels: type:tech, area:platform, prio:P1, size:S
depends: —

**Scope:** Add an x86_64 Android emulator export preset that selects the Compatibility renderer, without changing the ARM64 Android release/debug preset.

**Acceptance criteria**
- [ ] Emulator preset exports x86_64 and selects Compatibility; standard Android preset remains ARM64 and Mobile.
- [ ] APK launches on the API 37 emulator, reaches the main menu, and accepts touch input in a mission.

## [M6-11] Combine touch joystick and radar
labels: type:feature, area:ui, prio:P1, size:S
depends: M1-09

**Scope:** Combine the touch joystick and mission radar as a compact bottom-left control with concentric rings; adapt the layout to safe areas and viewport size.

**Acceptance criteria**
- [ ] Radar remains readable around the joystick; the joystick accepts touch and does not intercept unrelated HUD interaction.
- [ ] Combined control stays inside safe areas across phone and tablet aspect ratios (emulator AVDs, display cutout on), including handedness mirroring.
- [ ] Tests cover layout bounds, joystick intents and radar refresh/heading updates.
