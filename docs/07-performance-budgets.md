# 07 — Performance and Content Budgets

Budgets are **release gates**, measured in Release export builds. During development they are
measured on the Android Studio emulator reference AVDs (`docs/09-testing-qa.md` §6); before the
release they are confirmed once on a physical device, because emulator numbers are proxies.

## 1. Reference devices

| Tier | Example class (emulator AVD during development, `09` §6; physical device before release) | Target |
|------|---------------------------------------------------------|--------|
| LOW | Android, 3–4 GB RAM, Mali-G52 / Adreno 610 class | 30 fps stable, Compatibility or Mobile renderer |
| MEDIUM | Android, 6 GB RAM, Adreno 6xx/7xx mid-range | 60 fps, p95 frame ≤ 20 ms |
| HIGH | Recent flagship Android, iPhone 12 or newer, iPad | 60 fps (120 Hz optional), p95 ≤ 16.7 ms |
| DESKTOP | Linux, integrated Intel/AMD GPU (Mesa) | 60 fps at 1080p |

## 2. Frame budget at 60 fps (16.6 ms, MEDIUM)

| System | Budget (CPU main thread) |
|--------|--------------------------|
| Gameplay scripts (flight, AI, combat, mission) | ≤ 4.0 ms |
| Physics (areas, raycasts) | ≤ 1.5 ms |
| UI/HUD | ≤ 1.0 ms |
| Rendering CPU submit | ≤ 5.0 ms |
| Headroom | ≥ 5.0 ms (thermal throttling reserve) |

## 3. Scene limits (worst case mission)

| Item | Limit |
|------|-------|
| Active aircraft (incl. player) | 16 |
| Active ground units | 60 |
| Active projectiles | 200 (pooled) |
| Draw calls | ≤ 150 (MEDIUM), ≤ 100 (LOW); the map alone ≤ 100 (`tools/probe_map_render.tscn`, M5-11) |
| On-screen triangles | ≤ 150k (MEDIUM), ≤ 70k (LOW) |
| Lights | 1 directional + ≤ 8 omni (no shadows except directional) |
| Particles | GPU particles, ≤ 2,000 total visible (MEDIUM) |

## 4. Asset budgets

| Asset | Budget |
|-------|--------|
| Aircraft model | ≤ 2,500 tris LOD0, ≤ 600 LOD1; 1 material, shared palette texture 256² |
| Ground unit | ≤ 1,500 tris LOD0 |
| Terrain chunk | ≤ 8k tris, splat-mapped, 4 layers max |
| UI textures | atlased, ≤ 2048² per atlas |
| Music | OGG 96–128 kbps |

## 5. Memory and size

| Metric | Budget |
|--------|--------|
| RAM (LOW tier peak) | ≤ 600 MB |
| VRAM (MEDIUM) | ≤ 512 MB (texture streaming enabled) |
| Android AAB download | ≤ 150 MB (no expansion files) |
| iOS IPA | ≤ 200 MB |
| Mission load time (MEDIUM) | ≤ 5 s |
| Cold start to main menu | ≤ 4 s |

## 6. Quality tiers (Settings → Graphics, auto-detected on first run)

| Setting | LOW | MEDIUM | HIGH |
|---------|-----|--------|------|
| Render scale | 0.7 | 0.85 | 1.0 |
| MSAA | off | 2× | 4× |
| Ground (M8-76): anisotropic filtering, relief | off, none | 2×, large | 8×, large and close by |
| Trees of a patch of forest near / far (M8-77) | 18 / 9 | 29 / 12 | 29 / 12 |
| Shadows | off / blob | 1 cascade 1024 | 2 cascades 2048 |
| Trails / particles | reduced | full | full |
| Concurrent FX emitters (`max_fx_emitters`) | 24 | 48 | 96 |
| Missile trails drawn (`max_missile_trails`) | 6 | 12 | 32 |
| Frame cap | 30 | 60 | 60/120 |

The numbers live in `content/platform/quality_tiers.tres` (`QualityTable` with one `QualityProfile`
per tier) and are applied by the `Quality` autoload (M6-03):

- **Where they apply.** Render scale, MSAA and anisotropic filtering go to the root viewport (the 2D HUD always renders at
  full resolution). Shadows and cascades go to every `DirectionalLight3D` when it enters the tree,
  so maps are authored for HIGH and rewritten on load. The shadow atlas size goes to
  `RenderingServer`. The frame cap is `Engine.max_fps = min(graphics/frame_cap, profile max_fps)`.
- **Choosing the tier.** `graphics/quality_tier` = `low`/`medium`/`high` is the user override in
  Settings → Graphics. `auto` (the default) uses `graphics/detected_tier`.
- **The Compatibility renderer** (OpenGL fallback) caps every tier at MEDIUM, including a user
  override of HIGH.
- **First-run detection** (`QualityDetector`) runs once per GPU adapter and is persisted with the
  adapter name (`graphics/detected_adapter`), so a run under a software rasteriser cannot pin a real
  GPU to LOW. Rules, in order:
  1. LOW if the GPU name matches a low-end pattern (old Mali/Adreno/PowerVR, GeForce 8 to 300 under both Linux drivers, llvmpipe, SwiftShader),
     memory is under 3 GB, or the CPU benchmark (a fixed flight-like script workload) takes more
     than 40 ms;
  2. HIGH if the GPU name matches a high-end pattern, memory is at least 6 GB and the benchmark
     takes 15 ms or less;
  3. MEDIUM otherwise;
  4. the Compatibility cap above.
- **Calibration.** The patterns and thresholds are first estimates: the benchmark takes about 9 ms
  on a 2.3 GHz desktop core. They must be checked against the reference AVDs with the M6-05
  benchmark.
- **Headless runs** (tests, CI simulations) skip detection, ignore a stored result, and use MEDIUM
  for `auto`.
- **Tools pin a tier** with `Quality.set_session_tier()`, which is never saved. The map render probe
  pins HIGH, the worst case (`PROBE_TIER` changes it).

Act I map cost per tier (`tools/probe_map_render.tscn`, worst of 8 poses, desktop GL):

| Tier | Draw calls | Primitives |
|------|-----------|------------|
| HIGH (2 splits) | 40–46 | 57.6k–60.1k |
| MEDIUM (1 cascade) | 34–40 | 55.4k–58.0k |
| LOW (no shadows) | 28–34 | 53.3k–55.8k |

A runtime **tier controller** steps quality down after two 3 s windows in a row with p95 frame time above budget and
never steps up during a mission (avoids oscillation). It lowers the tier through
`Quality.step_down()`, which is never saved, and `Quality.reset_runtime()` clears it when the
mission ends.

How the controller works (M6-04):

- `TierController` collects frame times in consecutive 3 s windows.
- When the p95 (nearest rank) of two windows in a row is above the active profile's `p95_budget_ms`,
  it signals one step down and starts over. One burst of slow frames is not enough. The budget is the §1 target plus 10 % for v-sync jitter: LOW
  36.7 ms, MEDIUM 22 ms, HIGH 18.4 ms.
- The first 2 s of a mission, and the 2 s after a step (shader recompilation), are ignored.
- A shader pipeline compiled during play restarts the window and its warm-up. With an empty shader
  cache the first shots froze the game for about 1 s and 15-20 slow frames followed, which dropped
  every first start on Linux to LOW (QA F1). OpenGL does not report compilations; there the
  two-window rule covers it.
- `RenderWarmup` (`src/fx/render_warmup.gd`, started by `MissionController` and `DogfightDirector`)
  removes that freeze: it draws one microscopic proxy per distinct effect, projectile, trail, wreck,
  parked unit and damage material in the first 8 frames, so their shaders compile while the loading
  screen is still up. Debian 13, Intel UHD, empty shader cache: the first explosion took 974 ms
  (Vulkan) and 1056 ms (OpenGL) before, 20 ms after. The first mission start with an empty cache
  loads about 2 s longer; later starts are unchanged. A new effect or material that only appears in
  combat must hang below the sandbox at setup or be passed to `RenderWarmup.start`.
- There is no step-up path.
- `QualityGovernor` is a child of `MissionController`. It measures real frame times in `_process`
  and skips paused frames, restarting the window after a pause. It stops when the results appear,
  and resets the step-down when the mission scene exits.
- Each step is written to `EventLog` (`quality`: new tier and window p95).
- The governor is off in headless runs.
- The window length and warm-up are in `content/platform/quality_tiers.tres`
  (`step_down_window_s`, `step_down_warmup_s`, `step_down_windows`).

### 6.1 Draw-call findings and rules (M6-06)

`tools/probe_draw_breakdown.tscn` flies the benchmark and, every 5 s, freezes the scene and hides
one category at a time (map, aircraft, ground, missiles, projectiles, fx, ui) to see how many draw
calls disappear. Before M6-06 the benchmark peaked at 249 draw calls on LOW (xvfb + llvmpipe):

- **HUD, about 95.** Godot issues one draw call per polygon or wide-line command
  (`draw_colored_polygon`, `draw_polyline` or `draw_arc` with a width, unfilled `draw_rect`). The
  radar alone cost 44.
- **Finished effects, up to 80.** A visible `GPUParticles3D` is drawn even after its one-shot
  burst has ended, and a visible `Trail3D` is drawn with no points left. All 307 pooled emitters
  and all 32 missile trails stayed visible once used.
- **Damage smoke and fire**: 2 emitters per aircraft, always visible.
- **Ground marks**: 40 separate quads.

Rules that follow (apply them to new code):

1. A HUD widget collects its shapes in a `TriangleBatch` (`src/ui/hud/triangle_batch.gd`) and
   submits them as one `canvas_item_add_triangle_array` command; text stays separate.
2. Pooled presentation nodes are hidden while idle: `FxPool` shows an instance on play and hides it
   at 2 × the effect duration; `DamageFx` shows an emitter while it emits and for one lifetime
   after; `TrailAdapter` is hidden until `start()` and by `clear()`, and `MissilePool` clears a
   trail when its fade-out ends.
3. Caps per tier in `QualityProfile`: `max_fx_emitters` (FxBudget refuses a burst over the cap,
   cosmetic bursts already at 75 %) and `max_missile_trails` (further missiles fly without a
   trail). `CombatFx` applies both and follows `Quality.tier_changed`.
4. Many copies of one mesh are one `MultiMeshInstance3D` (ground marks: one per mark kind).

Result on the benchmark (xvfb + llvmpipe, `perf/desktop_llvmpipe/`):

The view from behind (M8-21) sees to the horizon: 159-212 draw calls on LOW in the first 30 s of the benchmark, against 130-139 from above
(xvfb + llvmpipe). Since M8-22 phones use it in missions too, because the view from above shows threats too late. Measured with
the touch HUD over the first 60 s of the benchmark: LOW mean 138, max 218 from behind; LOW mean 105, max 113 from above; MEDIUM mean
157, max 255 from behind. The HUD alone is about 75 in both views. This is over the budgets of §3; the frame times on a real
phone decide whether the HUD pictures have to move into one atlas. The view button switches to the cheaper view from above.

| Run | Tier | Mean draw calls | Max draw calls |
|-----|------|-----------------|----------------|
| Before (M6-05) | LOW | 126 | 249 |
| After (M6-06) | LOW | 62 | 98 |
| After, breakdown probe | MEDIUM | 94 | 125 |

LOW now spends about 30 on the HUD, 20 on the map and up to 14 on effects. The probe disables the
runtime governor so that the requested tier is measured. These are software-renderer counts; the
frame-time budgets still have to be confirmed on the phone AVDs (§7).

### 6.2 Slim version (M8-82)

A separate product for hardware below §1, from the same code. `SlimBuild.is_active()` is true with the export feature `slim` or the argument `-- --slim`.

| Part | Slim version | Where |
|------|--------------|-------|
| Ground | one 4096 px picture per terrain, baked from the full shader | `SlimGround`, `tools/bake_slim_ground.tscn`, `assets/env/slim/` |
| Shaders | ground, photo ground, surfaces and trees get simple code when the game starts; water does not move | `SlimBuild.lighten_shaders()` |
| Woods | 6 + 4 trees per patch, no bushes | `MapWoods` |
| Models | simpler model at 0.3 of the usual distance (aircraft), from 60 m (ground units) | `Aircraft`, `GroundBattleView` |
| Settings | first run always LOW from `content/platform/quality_slim.tres`: 3D scale 0.5, 30 fps, 10 emitters | `Quality` |
| Renderer, sound | Compatibility (OpenGL); 60 ms output latency | `project.godot` (`.slim` overrides) |

Run `tools/bake_slim_ground.tscn` again after a change of a terrain or its ground shader. Missions are the same. Pilots on computers fly another physics (M8-83, docs/17-flight-physics.md); its cost is in §6.3.
Around the maps the land is generated in worker threads (M8-96); its cost is in [18-wide-land.md](18-wide-land.md) §4. Clouds have three levels of cost of their own (M8-99), [19-clouds-and-light.md](19-clouds-and-light.md) §5.

Benchmark mission, LOW, 960x540, software rendering (relative numbers only, no old card was measured): 43 ms per frame against 73 to 77 ms, primitives
80k against 119k. Draw calls stay at 172 to 191, above the budget of 100; the flight instruments take 88 of them (288 before the batching, which the
full version uses too).

### 6.3 Flight of the slim version (M8-83 to M8-86)

One `FlightModel.step()` of one aircraft in the development container (`blue_fighter_t1`, 20,000 ticks, relative numbers only):

| Flight | Time |
|---|---|
| Pilot, M8-78 (full version) | 17 us |
| AI, full version / slim version with its limits (M8-86) | 6 us / 7 us |
| Pilot, segments with engine and propeller (M8-86) | 53 us |

Only pilots fly the segments: one aircraft, two in a duel. That is 0.05 to 0.15 ms per tick of 16.6 ms here. No old computer was measured.

## 7. Measurement procedure

1. Release export (or the debug APK on the emulator). Recording: the user argument
   `-- --perf-record` records every mission, `-- --benchmark` runs the benchmark and quits; on
   Android the files `files/perf/record.flag` / `files/perf/benchmark.flag` in the app's storage
   do the same (`tools/perf_emulator.py` sets them through `adb run-as`).
2. The benchmark (M6-05) is `content/missions/benchmark/mission.tres`, flown by the AI autopilot
   with a fixed seed:
   - the M03 ford map;
   - 16 aircraft (the player, 2 wingmen, 5 Blue and 8 Red fighters);
   - 8 AA guns;
   - the ground battle at its cap of 60 units.
   `PerfCapture` skips the first 30 frames and paused frames, then records 120 s
   (`--perf-seconds=N` changes it).
3. Record p50/p95/p99 frame time, peak RAM, draw calls and the peak unit counts (`perf/README.md`); store CSV in `perf/` with AVD name (or physical device), host CPU/GPU + commit hash.
   Measured peak of the benchmark: 16 aircraft, 60 ground units and about 120 active projectiles.
   The 200-projectile cap of §3 is a pool limit that organic combat does not reach; it is not
   forced, because that would measure a situation that never occurs in a mission.
4. Endurance test: 30 min continuous play, frame-time drift ≤ 20 %. On the emulator this checks leaks and drift only; thermal throttling is checked in the pre-release physical device pass.
