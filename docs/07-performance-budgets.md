# 07 — Performance and Content Budgets

Budgets are **release gates**, measured on the reference devices in Release export builds.

## 1. Reference devices

| Tier | Example class (to be confirmed with real devices owned) | Target |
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
| Shadows | off / blob | 1 cascade 1024 | 2 cascades 2048 |
| Trails / particles | reduced | full | full |
| Frame cap | 30 | 60 | 60/120 |

A runtime **tier controller** steps quality down after 3 s of p95 frame time above budget and
never steps up during a mission (avoids oscillation).

## 7. Measurement procedure

1. Release export; enable the in-game perf recorder with the user argument `-- --perf-record` (parsed from `OS.get_cmdline_user_args()`).
2. Run `mission_smoke` benchmark scene (scripted flight through worst-case mission, 120 s, fixed seed).
3. Record p50/p95/p99 frame time, peak RAM; store CSV in `perf/` with device + commit hash.
4. Thermal test: 30 min continuous play, frame-time drift ≤ 20 %.
