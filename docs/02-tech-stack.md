# 02 — Tech Stack and Architecture Decision Records

## 1. Stack summary

| Layer | Choice | Version policy |
|-------|--------|----------------|
| Engine | Godot Engine 4.8 (standard build, not .NET); pinned build `4.8.stable.official.6b1d9928d`, Linux zip SHA-512 `3b56f9fe…352193b` | Pin `4.8.x-stable`; upgrade to the first 4.8 patch release when published (tracked in M0-02 follow-up); minor upgrades via ADR |
| Language | GDScript, **statically typed** (warnings as errors for untyped declarations) | — |
| Native code (optional) | GDExtension in C++ (`godot-cpp`) or Rust (`godot-rust/gdext`) | Only after profiling evidence (ADR-006) |
| Renderer | Mobile renderer (Vulkan / Metal), automatic fallback to Compatibility (OpenGL ES 3 / OpenGL 3.3) | — |
| Physics | Godot built-in 3D physics; Areas + raycasts only, no rigid-body flight | — |
| Tests | gdUnit4 (headless CLI) | Latest release compatible with 4.8 |
| Lint / format | gdtoolkit 4.x (`gdlint`, `gdformat`) | Pinned in `requirements-dev.txt` |
| Tooling scripts | Python 3.11+ (stdlib only where possible) | — |
| CI | GitHub Actions: Ubuntu runners (lint, tests, Linux + Android export), macOS runner (iOS export) | — |
| Linux distribution | Flatpak (primary, works on Debian and Fedora), `.tar.gz` portable build (secondary) | — |
| Android | AAB for Play, APK for sideload/testing; Gradle build; JDK 17 | Target API per current Google Play requirement (verify at M6) |
| iOS | Xcode project export, signed on macOS | Requires Apple Developer account |
| 3D assets | Blender 4.x → glTF 2.0 (`.glb`) | — |
| Audio | OGG Vorbis (music, loops), WAV (short SFX) | — |
| Localisation | Godot CSV translations, PL + EN at launch | — |
| Version control | Git + Git LFS for binary assets (`*.glb`, `*.png`, `*.ogg`, `*.wav`) | — |

## 2. Why Godot 4.8 for this game

- Exports natively to Android, iOS and Linux from one project; Linux editor runs natively on
  Debian and Fedora (the developer's workstation).
- 4.8 (stable since 2026-12-10) adds **texture streaming** (lower VRAM, important on low-end
  Android) and **native 3D trails** (contrails, missile smoke without custom meshes).
- MIT license, no royalties, no runtime fee.
- Mature 3D Mobile renderer; Metal backend on Apple platforms.

Risks accepted: x.0 release is fresh → pin 4.8.x, upgrade to the first patch release once out
(issue M0-02 tracks this). If a blocking regression appears, fallback is Godot 4.7.x
(project kept free of 4.8-only APIs until M2 except trails, which are behind an adapter).

## 3. ADRs

### ADR-001 — Pseudo-3D: 3D scene, oblique camera, altitude bands
- **Context:** The game must be readable on 6" phones and controllable by touch.
- **Decision:** Real 3D world and models; gameplay on XZ plane + 3 discrete altitude bands; fixed-pitch chase camera.
- **Alternatives:** (a) 2D sprites with fake depth: cheaper art, poor banking/lighting feel, harder ground/air layering. (b) Free 3D flight: disorienting on touch, complex AI and controls.
- **Amended 2026-12-23 (M8-10, owner feedback):** altitude is continuous and flown with a stick; bands are derived from the height. Aircraft guns use the height difference, everything else still uses bands.
- **Consequences:** Collision and targeting reduce to 2D + band or height checks (cheap, deterministic). Art pipeline is 3D low-poly.

### ADR-002 — Typed GDScript as primary language
- **Decision:** All gameplay in statically typed GDScript. `untyped_declaration`, `unsafe_*` warnings promoted to errors in project settings.
- **Alternatives:** C# (.NET 10 required in 4.8): larger binary, mobile export of C# historically lagged behind GDScript, especially on iOS; extra toolchain on Linux. C++/Rust everywhere: slow iteration.
- **Consequences:** One toolchain, fastest iteration, best editor integration. Hot paths can move to GDExtension later behind the same interfaces.
- **Uncertainty:** C# mobile maturity in 4.8 was not verified in depth; not needed for this decision.

### ADR-003 — Arcade kinematic flight model
- **Decision:** Custom kinematic model in `_physics_process` (fixed 60 Hz): speed, turn rate limited by speed and bank, energy-free arcade model. No `RigidBody3D` for aircraft.
- **Consequences:** Deterministic for a fixed input sequence and seed → enables replay-based tests.

### ADR-004 — Data-driven content via Godot `Resource`
- **Decision:** Aircraft, weapons, ground units, missions and campaign are custom `Resource` classes saved as `.tres`. Missions = `.tscn` map scene + `MissionDef.tres` (objectives, triggers, spawns).
- **Consequences:** Designers edit in the inspector; content validated by a headless validator script in CI.

### ADR-005 — Renderer: Mobile + Compatibility fallback
- **Decision:** `rendering_method = mobile`; enable fallback to OpenGL ES 3 / OpenGL 3.3 for devices without usable Vulkan. All shaders and effects must work in both; anything Mobile-only is optional quality.
- **Software Vulkan counts as no Vulkan (M8-81):** Linux distributions install Mesa's lavapipe, which the engine accepts as a device. On a GeForce G210M (Debian 12, Mesa 22.3.6, LLVM 15, CPU without AVX) the game crashed on it while the menu loaded. The game uses OpenGL there: `VK_LOADER_DRIVERS_DISABLE=*lvp*` in the desktop entry and the Flatpak launcher, `RendererFallback` when the binary is run directly.
- **Consequences:** No SDFGI/volumetric fog; lighting = 1 directional light + baked/ambient. Validated per quality tier.

### ADR-006 — GDExtension only with evidence
- **Decision:** Native code is introduced only when a profiler capture on the MEDIUM reference AVD (or a physical device) shows a script hot path > 2 ms/frame that cannot be fixed algorithmically.
- **Consequences:** Keeps CI simple (no per-ABI native builds) until needed.

### ADR-007 — Linux distribution via Flatpak
- **Decision:** Ship Flatpak (single build runs on Debian, Fedora and others) plus a portable `.tar.gz`. No native `.deb`/`.rpm` in v1.
- **Alternatives:** `.deb` + `.rpm`: two packaging pipelines, distro-specific libs. AppImage: viable secondary option, kept as fallback.
- **Consequences:** Flatpak manifest in `packaging/flatpak/`; Flathub submission optional.

### ADR-008 — iOS build on macOS CI runner
- **Context:** iOS export/signing requires macOS + Xcode; the developer works on Linux.
- **Decision:** iOS builds run on GitHub Actions macOS runner (or a borrowed Mac). Signing secrets stored as GitHub Actions secrets.
- **Risk:** Apple Developer Program account is a hard prerequisite for device testing and TestFlight.

### ADR-009 — Determinism and seeded randomness
- **Decision:** All gameplay randomness goes through `Rng` service seeded per mission (`mission_seed`), never `randf()` global. Physics tick fixed at 60 Hz; rendering interpolates.
- **Consequences:** Replays and automated mission smoke tests are reproducible.

### ADR-010 — Save data format
- **Decision:** JSON in `user://save/slot_N.json` with `schema_version`, written atomically (write `*.tmp`, fsync where available, rename). Corrupt file → load last backup `slot_N.bak.json`.
- **Consequences:** Human-readable, diffable, migration functions per schema version.

### ADR-011 — Crash and error reporting: local logs only (M8-06)
- **Context:** v1.0 is offline, has no accounts and promises no data collection (`docs/store/`, M8-04). An opt-in
  remote reporter (Sentry-style SDK or a self-hosted endpoint) would need a GDExtension or HTTP client, the
  Android `INTERNET` permission, a consent screen, a privacy policy and store data-safety answers that declare
  crash data, plus a server to run and keep — for a free release with a small player base.
- **Decision:** No remote reporting. Godot file logging is on for every platform (`debug/file_logging/*`:
  `user://logs/godot.log`, 5 files kept); release builds write errors, warnings and the engine crash backtrace
  there. Settings has **Copy diagnostic info**: `Diagnostics` (`src/core/diagnostics.gd`) puts a report on the
  clipboard — build, OS, device model, CPU, GPU/API, quality tier, language and the last 40 log lines — with the
  user data and home paths replaced by `user://` and `~`. Players paste it into a GitHub issue themselves.
  Store consoles (Play Console Android vitals, App Store Connect crash reports from users who share analytics
  with developers) give aggregate crash data without any code in the game.
- **Consequences:** No `INTERNET` permission for reporting (local multiplayer requests it since M9-07, ADR-012), no consent screen; privacy answers stay "no data collected".
  Crashes are seen later and only when players report them; revisit for a post-launch update if store crash
  rates (vitals) show a problem that logs cannot explain.

### ADR-012 — Peer-to-peer multiplayer: host-authoritative duel, LAN first (M9-01)
- **Context:** The owner wants two-player matches over Wi-Fi, Bluetooth and the Internet. The game has no server and
  promises no data collection. Full design: [12-multiplayer.md](12-multiplayer.md).
- **Decision:** 1v1 Duel. One player's device hosts and owns HP, score and match state; the guest sends
  `ControlIntent`s and predicts its own aircraft. Links behind one `NetTransport` interface, in this order: ENet on
  the local network, WebRTC with a signalling service, Bluetooth LE if a latency spike passes its gate.
- **Alternatives:** Deterministic lockstep: replay hashes hold only on one build and platform (ADR-009), so Android
  against iOS could diverge. Rollback: needs save and restore of every pool. Dedicated server: running cost.
- **Consequences:** The first build with LAN play requests the Android `INTERNET` permission and the iOS Local
  Network permission, and the store answers and privacy policy change with it (M9-07). This replaces the "No
  `INTERNET` permission" consequence of ADR-011; its decision, no crash or usage reporting, stays. Internet play
  needs a hosted signalling service. Host cheating is accepted: no rankings.
- **Update M9-09 (2026-12-23):** The owner chose Cloudflare for the signalling service: a Worker with Durable Objects,
  free up to 100,000 requests a day. The client side is `webrtc-native` 1.2.2, the WebRTC extension of the
  Godot project; it is the first GDExtension in the project.
- **TURN decision:** Off, although it is needed. The first test between two networks (2026-12-23: phone on mobile data,
  PC on home Wi-Fi, STUN only) found no direct route; the same pair works with the phone on Wi-Fi. The service hands
  out Cloudflare TURN credentials as soon as the owner sets a key, without a client update, but Cloudflare asks for a
  payment card first (1,000 GB a month are free, a relayed duel uses about 1 MB per minute) and the owner has put that
  off. Until then internet duels can fail on mobile data, and the game then suggests changing the network. The success
  rate over more network pairs is still to be measured (M9-12).
