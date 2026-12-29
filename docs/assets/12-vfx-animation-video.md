# 12 — VFX, Animation and Video

Constraints: GPUParticles3D only (CPUParticles allowed on Compatibility fallback via a
converter switch), ≤ 2,000 visible particles on MEDIUM, all effects pooled (`FxPool`), each
effect defines LOW/MEDIUM/HIGH variants (particle count ×0.4 / ×1 / ×1.5). Effects are
defined as data in `src/fx/fx_catalog.gd` (`FxEffect` of `FxLayer`s, id `fx_*` per `FX-*` below) and
played by `FxPool.play(id, at: Transform3D, scale: float)`; no per-effect `.tscn` scenes (decision
M2-10: one pooled builder keeps tiering, budget and "reduce flashes" uniform). Ground decals are
pooled textured quads (decals do not render in Compatibility). Lifetime ≤ 3 s per layer unless looping.

## 1. Shooting (muzzle and projectile)

| ID | Effect | Description | Duration / count |
|----|--------|-------------|------------------|
| FX-MUZZLE-MG | Machine-gun muzzle flash | 3-quad star flash, random roll, additive, 1 frame on / 1 off at fire rate | 40 ms per shot |
| FX-MUZZLE-CANNON | Tank / AA muzzle blast | Flash + short smoke puff + ground dust ring for tanks | 0.6 s |
| FX-TRACER | Tracer | Stretched billboard 6–10 m long along velocity, faction tinted (cyan / orange), every 3rd round visible | per projectile |
| FX-SHELL-EJECT | Casing ejection | 4–6 tiny particles, HIGH tier only | 0.4 s |
| FX-MSL-LAUNCH | Missile launch | Flash + white smoke burst at rail | 0.5 s |
| FX-MSL-TRAIL | Missile trail | Godot 4.8 native 3D trail, white → grey, width 0.6 → 2.5 m, 2.5 s fade | looping while alive |
| FX-ROCKET-TRAIL | Rocket trail | Short, thin, orange core | looping |
| FX-SAM-TRAIL | SAM trail | Thick, long (4 s) grey trail, launch dust cloud on ground | looping |
| FX-BOMB-RELEASE | Bomb release | Bay door puff, small wobble | 0.3 s |
| FX-FLARE | Flares | 3 bright magenta-white sparks falling with smoke trails, light flash (HIGH: omni light 0.3 s) | 2.5 s |

## 2. Hits and damage states

| ID | Effect | Description |
|----|--------|-------------|
| FX-HIT-METAL | Bullet hit on aircraft/vehicle | Yellow spark burst (12), tiny smoke puff |
| FX-HIT-GROUND | Bullet hit on ground | Dust puffs coloured by terrain swatch, 3 per burst |
| FX-HIT-WATER | Bullet hit on water | White splash columns |
| FX-DMG-HAZE | Hit, < 75 % | Thin grey haze from the engine (M8-66) |
| FX-DMG-SMOKE | Damaged < 50 % | Continuous grey smoke trail from engine socket (native trail + particles), denser with every hit |
| FX-DMG-FIRE | Critical < 25 % | Flame particles + black smoke, flickering orange light on HIGH; below 10 % the full blaze |
| FX-DMG-PLUME | < 75 % | One strip drawn by `src/fx/damage_plume.gdshader`: smoke 16 to 46 m long, flames from 25 % on (5 to 15 m); one draw call per damaged aircraft (M8-66) |
| Paint | any | Never changes: the colour says which clan it is (owner decision, M8-66) |
| FX-SHIELD-NONE | — | No sci-fi shields; damage is always physical-looking |

## 3. Explosions

| ID | Where | Size | Composition |
|----|-------|------|-------------|
| FX-EXP-AIR-S | Air, drone / missile hit | 6 m | Flash sprite, fireball (8 flipbook frames), 12 debris sparks, small smoke puff |
| FX-EXP-AIR-M | Air, fighter / scout destroyed | 14 m | Flash, fireball, smoke ball, 3–4 wreck chunks (real meshes) falling with smoke trails, burning spiral |
| FX-EXP-AIR-L | Air, bomber destroyed | 25 m | Two-stage: wing break-up, then fireball; wreck pieces, long smoke column |
| FX-FLAK-BURST | Air, flak shell | 8 m | Black smoke puff with orange core, persists 2 s (forms visible flak "carpet") |
| FX-EXP-GND-S | Ground, bullet on vehicle kill / small bomb | 8 m | Dirt fountain, fireball, scorch decal |
| FX-EXP-GND-M | Ground, bomb impact | 20 m | Shockwave ring (ground decal expanding), dirt + fire column, crater decal, debris rocks |
| FX-EXP-GND-L | Ground, depot / fuel / ammo | 40 m | Multi-stage: 3 chained blasts over 1.5 s, mushroom smoke, burning remains (looping fire 20 s) |
| FX-EXP-WATER | Water impact | 15 m | Water column, foam ring decal |
| FX-EXP-BRIDGE | Bridge segment collapse | — | Segment animation drop + dust + water splash |
| FX-CRASH | Aircraft hits ground | 18 m | Skid dust line + fireball + wreck mesh stays 30 s |

Each explosion triggers: camera shake by distance (respects accessibility setting), audio event
(13 §2), optional short light flash (HIGH tier), and scorch/crater decal (pooled, max 40, oldest recycled).

## 4. Environmental and ambient FX

Clouds (layered billboards with soft shadows), wind-driven dust on Act II roads, sea foam and
spray (Act III), snow and blowing snow (Act IV), rain + lightning flashes (storm preset), birds
flock (Act I ambient, LOW tier off), contrails at HIGH band (native trails, white, 6 s).

## 5. Animations

All in glTF actions; names are contract (code plays them by name).

| Asset | Action names |
|-------|--------------|
| Aircraft (all) | `prop_spin` (loop, speed driven by script) or `exhaust_pulse`; `gear_up`, `gear_down`; `flaps` (blend 0–1); `bay_open`, `bay_close` (bombers); `turret_yaw` / `turret_pitch` (bone driven by script) |
| Drones | `rotor_spin` (quad), `prop_spin`, `blink` (light loop) |
| Tank | Bones `turret`, `gun`; `recoil`; track UV scroll via shader parameter |
| AA gun | Bones `yaw`, `pitch`; `recoil_l`, `recoil_r` |
| SAM | `elevate`, `fire_tube_1..4`, `reload` |
| Radar | `dish_spin` (loop), `dish_collapse` |
| Bridge | `segment_1_fall`, `segment_2_fall`, `segment_3_fall` |
| Pilot (cockpit, HIGH only) | `idle`, `look_left`, `look_right` |

Procedural (code-driven, no keyframes): aircraft bank and pitch, band-change climb, camera shake,
hit flinch (5° roll impulse), wreck tumble.

M4-10 status: the generated airframes (`tools/sky_art.py`) carry `prop_spin` only; jets have no
`exhaust_pulse` yet and no airframe has gear, flap, bay or turret actions. `AircraftVisual` plays
whichever engine loop a model has (`prop_spin` at 6 rev/s × airspeed / cruise, `exhaust_pulse` ×
airspeed / cruise) on LOD0 and LOD1 and accepts models without one.

## 6. Cinematics and video

**Decision:** cinematics are **real-time in-engine** (AnimationPlayer + Camera3D tracks + subtitles),
not pre-rendered video. Reasons: no size cost in AAB/IPA, automatic localisation of subtitles, uses
existing assets, runs at the player's quality tier. Pre-rendered video is used only for the store
trailer.

| ID | Cinematic | Length | Content |
|----|-----------|--------|---------|
| VID-INTRO | Game intro | 60 s | Map table of the two clans → river crossing by Red tanks → Blue squadron takes off |
| VID-ACT1..ACT4 | Act intros | 20–30 s each | Briefing-room map animation + flyover of the act biome |
| VID-ACT-END-1..4 | Act outros | 15 s | Front line moves on campaign map, key landmark destroyed |
| VID-FINALE | Campaign ending | 60 s | Citadel falls, squadron flyby, credits roll |
| VID-TRAILER | Store trailer (pre-rendered) | 30–60 s | Captured with Godot Movie Maker mode (`--write-movie`) at 1080p/60, edited and encoded with ffmpeg to H.264 MP4 for the stores |

All cinematics are skippable (tap/hold 1 s) and replayable from the campaign menu.

**Implementation (M7-11).**

- Data: `CinematicDef` resources in `content/cinematics/` (`intro`, `act_1`..`act_4`, `act_end_1`..`act_end_4`,
  `finale`, `trailer`), generated by `tools/gen_cinematics.py` (`--check` in CI). Each one uses a generated
  mission map (intro M03 ford, act intros M01/M06/M11/M16, outros M05/M10/M15/M19, finale and trailer
  M20), camera shots (marker + offset, smoothstep, FOV), actor groups in formation (shipped aircraft and
  ground unit glTF models along points or a map lane), pooled `FxCatalog` effects and localised lines
  (subtitle or title card; act intros reuse the act title and subtitle keys).
- Player: `CinematicPlayer` bakes the cinematic into one `AnimationPlayer` animation at 10 Hz samples
  (camera and actor transforms, visibility, FOV) plus method tracks for subtitles and effects. It runs
  in the normal 3D pipeline, so render scale, MSAA, shadows and the FX tier follow the active quality
  tier like a mission.
- Deviation: the act intros open with a title card over the flyover instead of a separate
  briefing-room map table; the intro's "map table" is a top-down shot of the border map.
- Act outros show the act's key target destroyed (bridgehead, rail bridge, coastal fortress, citadel
  radar); the front-line move is shown by the campaign map's sector flip right after.
- Frame times: `tools/probe_cinematics.tscn` plays every cinematic and reports mean, p95, worst frame
  and the share of frames over the tier budget (`QualityProfile.p95_budget_ms`). The acceptance run is on
  the Android Studio emulator AVDs (docs/09 §6); software rendering in CI containers only shows that
  every cinematic finishes.
- Trailer: `tools/capture_trailer.sh OUT.mp4 [1920x1080] [60]` captures `trailer` with Movie Maker
  (`tools/capture_cinematic.tscn`, fixed frame rate, tier HIGH) and encodes H.264 High / yuv420p / AAC
  with ffmpeg (`-crf 18 -movflags +faststart`). The MP4 is a store asset and is not committed.
If an in-game pre-rendered clip is ever needed, Godot's `VideoStreamPlayer` supports Ogg Theora
(`.ogv`) only; budget ≤ 10 MB per clip.

## 7. VFX acceptance checklist

- [x] Works in Mobile and Compatibility renderer (gallery checked in Compatibility, M2-10).
- [x] LOW/MEDIUM/HIGH variants; particle count within budget in the 16-aircraft benchmark (MEDIUM peak 926).
- [x] Pooled; no `instantiate()` during combat (probe counts created nodes).
- [ ] Readable on bright terrain and at night.
- [x] Flash intensity respects "reduce flashes" accessibility option.
