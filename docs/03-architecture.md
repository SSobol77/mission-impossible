# 03 — Runtime Architecture

## 1. Repository layout (target after M0)

```
project.godot
addons/                    # third-party editor/runtime addons (gdUnit4), vendored, pinned
assets/                    # imported art/audio (Git LFS)
  aircraft/ ground/ env/ fx/ ui/ audio/
src/
  core/                    # autoload services, no gameplay knowledge
    rng.gd  clock.gd  save_service.gd  settings.gd  scene_router.gd  event_log.gd
  input/                   # ControlIntent producers: touch, gamepad, keyboard
  flight/                  # FlightModel, AltitudeBand, CameraRig
  combat/                  # weapons, projectiles, Health, Damage, Targeting, Team
  ai/                      # behaviour states, utility scorer, pilot/ground controllers
  mission/                 # MissionDef, Objective*, Trigger*, MissionDirector, Spawner
  net/                     # multiplayer: packet codec, transports, duel session (docs/12-multiplayer.md)
  campaign/                # CampaignDef, progression, economy, front line
  fx/                      # presentation of combat: particle bursts, trails, combat audio
  ui/                      # HUD, menus, campaign map, results
  data/                    # Resource class definitions (AircraftDef, WeaponDef, ...)
content/
  aircraft/*.tres  weapons/*.tres  units/*.tres  missions/<id>/{map.tscn,mission.tres}
  campaign/blue_campaign.tres
i18n/<tag>.json            # one language per file (en, pl, ru, zh-Hans; M7-08), loaded by Localization; tools/check_i18n.py + validate_content
tests/
  unit/  integration/  mission_smoke/  fixtures/invalid_content/
tools/                     # sync_backlog.py, validate_content.gd (+ content_validator.gd), lint.sh, run_tests.sh, export scripts
packaging/flatpak/ packaging/linux/
docs/
```

## 2. Layering rules (invariants)

1. `core/` depends on nothing in `src/` except other `core/` files.
2. `data/` contains only `Resource` definitions, no scene-tree logic.
3. Gameplay modules (`flight`, `combat`, `ai`, `mission`) never read input devices directly;
   they consume `ControlIntent`.
4. `ui/` reads gameplay state through signals and read-only query methods; it never mutates
   gameplay state except via explicit command methods (e.g. `MissionDirector.request_pause()`).
5. No global `randf()/randi()` in gameplay; use `Rng`.
6. `net/` (multiplayer, docs/12) is used only by `net/` and `ui/`; gameplay modules do not know about it.
7. All gameplay mutation happens in `_physics_process` (fixed tick). `_process` is presentation only.

CI enforces 1, 3, 5 and 6 with a grep-based architecture check (issue M0-07).

## 3. Autoload services (`core/`)

| Autoload | Responsibility | Key API |
|----------|----------------|---------|
| `Rng` | Seeded, stream-split RNG | `seed_mission(seed:int)`, `stream(name:StringName) -> RandomNumberGenerator` |
| `GameClock` | Pause, time scale, mission time | `mission_time_s`, `set_paused(bool)` |
| `SaveService` | Atomic JSON save/load, migration | `load_slot(i) -> SaveData`, `save_slot(i, data) -> Error` |
| `Settings` | User settings (`user://settings.cfg`) | `get_value`, `set_value`, `settings_changed` signal; applies `general/language` (a language tag or `auto`: `Localization.resolve` matches the OS locale, else English); `general/last_slot` = slot Continue resumes |
| `Localization` (static class, M7-08) | Language files `res://i18n/<tag>.json` | `locales()` (English first), `display_name(tag)` (native name), `resolve(value, os_locale)` (exact tag, then same language with a compatible script; zh_TW/HK/MO do not get Simplified Chinese), `ensure_loaded(dir)` builds one `Translation` per file with English text for keys a file lacks |
| `Accessibility` (static class, M7-09) | Presentation options pushed by `Settings.apply_accessibility()` | `colorblind`, `pick(normal, role)` (Okabe-Ito colour per role when colour-blind mode is on), `shapes_enabled()`, `set_text_scale()` (scales the project theme's font sizes from remembered base sizes; cap 48 px; map nodes fixed) |
| `Diagnostics` (static class, M8-06, ADR-011) | Local-only error reporting: Godot file log `user://logs/godot.log` (on for every platform, 5 files) and a path-scrubbed diagnostic report for bug reports; nothing is sent over the network | `collect(tier)`, `report(info, log_text)`, `tail(text, n)`, `scrub(text)`, `copy_report(tier)` (Settings → Copy diagnostic info) |
| `Quality` | Graphics quality tier (docs/07 §6): first-run detection, user override, Compatibility cap at MEDIUM; applies render scale, MSAA, directional shadows and the frame cap (`min(graphics/frame_cap, tier cap)`, not in headless runs) | `current_tier()`, `current_profile()`, `tier_changed` signal, `step_down()` / `reset_runtime()` (runtime controller), `set_session_tier()` (tools) |
| `HomeSide` (static class, M8-35) | The clan the war is shown from; presentation only (docs/05 "Side of a campaign") | `apply(side)`, `of(scene_params)`, `shown(team)`, `look(aircraft_def)`, `paint(model)` |
| `SceneRouter` | Scene transitions, loading screen, async load | `goto(scene_path, params:Dictionary)` |
| `Music` | Adaptive music (M7-06, docs/assets/13 §3): stem decks on the Music bus, bar-quantised intensity levels, track crossfades, stingers | `play_menu`, `play_briefing`, `play_mission(track)`, `set_intensity(0..1)`, `play_stinger(win)` |
| `AudioDirector` | Bus layout (docs/assets/13 §5), volume settings, shared pool of 24 voices with priorities and loop virtualisation | `play_3d`, `play_2d`, `create_loop() -> AudioLoop`, `release_loop`, `report()` |
| `UiScale` (`src/ui/`) | UI scale by physical screen size (M6-08): root `content_scale_factor` = `clamp(660 dp × (viewport height / 1080) / screen height in dp, 1, 2)`, so phones get ≥ 48 dp touch targets and readable text; desktop windows stay at 1 (the `--touch` preview emulates a 380 dp phone) | `factor`, `factor_for(dp, viewport_h)`, `emulate(dp)` (tools), `factor_changed` signal |
| `MenuNavigator` (`src/ui/`) | Arrow navigation in menus (M8-23): sets the neighbours of the focused control just before Godot moves the focus, by `MenuFocus` (pure geometry); restores a lost focus | none, works on every screen |
| `EventLog` | Ring buffer of gameplay events for debugging/telemetry (local only) | `record(category, data)`, `entries()`, `dump_to(path)` (named `record` to avoid shadowing the built-in `log()`) |

## 4. Core gameplay contracts

### 4.1 ControlIntent (input → gameplay)
```gdscript
class_name ControlIntent extends RefCounted
var steer: Vector2          # x: turn (-1..1), y: throttle delta (-1..1)
var fire_primary: bool
var fire_secondary: bool
var pitch: float            # elevator: +1 = stick back (climb) .. -1 = stick forward (dive), 0 = hold the height
var yaw: float              # rudder: -1 = left .. +1 = right (pilots only)
var assist: bool            # the flight assistant flies what the stick asks for; false = the stick is ailerons and elevator
var by_hand: bool           # slim version: nothing is trimmed for the pilot either (docs/17 §4)
var trim: float             # trim wheel, only with by_hand
var engine_switch: bool     # slim version: stop or start the engines (edge-triggered)
var next_target: bool       # aim at the next target (edge-triggered)
var altitude_request: int   # AI pilots: -1 / +1 = one whole band down / up (edge-triggered)
var special: bool           # role ability (camera / flares / bomb release)
```
Produced once per physics tick by the active `InputSource` (touch, gamepad, keyboard, AI, replay).
AI pilots and the replay system implement the **same** interface → AI and tests reuse the flight code.
Replay record: `[steer.x, steer.y, buttons, altitude_request, pitch, yaw]`; assistant off and next target are in the buttons (bits 64 and 128; 8, 16 and 32 were the loop and the rolls before M8-78). Records of four (before M8-10) or five values still play. With `by_hand` (bit 256) a seventh value holds the trim (M8-83); bit 512 is the switch of the engine (M8-86).

### 4.2 FlightModel
- Inputs: `AircraftDef`, `ControlIntent`, `delta` (fixed).
- State: `position: Vector3`, `heading: float`, `speed: float`, `bank: float`, `band: AltitudeBand`, `band_transition: float`, `vertical_speed`, `anchor_height`, with a pilot also `pitch`, `roll_rate` and `pull_rate`. `FlightMotion` holds the complete state (`FlightMotion.of(flight)`, `set_motion(motion)`): models with equal state and intents stay equal.
- Pilots in the slim version on computers (M8-83): `SegmentDynamics`, a rigid body with six degrees of freedom, takes the place of the point mass; `FlightMotion.segments` carries its state. Engine and propeller are its `PowerPlant`; AI aircraft there get the limits of `FlightEnvelope` (M8-86). Contract, levels and validation: [17-flight-physics.md](17-flight-physics.md).
- The slim version on computers puts 120 x 120 km of generated land around every mission map (M8-96): `src/mission/wide/`, contract [18-wide-land.md](18-wide-land.md). `TerrainFloorDef.applies_at` keeps it out of the rules inside the map.
- `CloudSky` (`src/mission/sky/`, M8-99) draws sky and clouds over that land and lights it, contract [19-clouds-and-light.md](19-clouds-and-light.md). Presentation only.
- Invariants: `speed` inside `speed_limits()` (AI: `def.min_speed .. def.max_speed`); `|turn_rate| <= def.max_turn_rate * f(speed)`; a requested band change starts only when `band_transition == 0`; the height stays between the heights of `min_band` and `max_band` for AI; aircraft stays inside mission bounds (soft push-back + warning, then hard clamp).

- Collisions (M8-36). Data: `CollisionMapDef` (`collision.tres` beside every `map.tscn`, written by `tools/gen_collision_maps.gd` from the map's meshes) holds `ground` (the surface), `flight_floor` (lowest height for guarded aircraft, clear of hills, buildings and tall trees) and the obstacles: `ObstacleShapeDef` rasters (lowest and highest solid height per cell) with their places. Run the tool again after a change to a map or a prop; CI checks it.
  - `FlightModel.guard` true (AI, automatic pull-up): `floor_height()` follows `flight_floor`, invariant height >= floor. With `keeps_band` (AI) the aircraft returns to the height of its band behind the hill. `guard` false (pilot): it can descend to `surface_at()` = ground + `BELLY`; `impact` is the speed towards the surface at the contact, and the aircraft bounces off.
  - `ObstacleField` (one per sandbox or duel world): obstacles of the map plus standing ground units (`add_site`) in 64 m buckets; `hits(point, margin)`. A destroyed unit is no obstacle.
  - `CrashDetector` (`Aircraft.set_collisions(obstacles)`, null = none) runs once per physics tick after the flight step. Body inside something solid, or `impact` >= 16 m/s: destroyed (`DamageInfo.Type.COLLISION`, no attacker). A wing tip or a softer touch costs HP at most every 0.6 s (`grazed`). `must_pull_up()`: the present path ends in something solid within 2.4 s; HUD banner and `ThreatAudio` warn.
  - Only an `InputSource` with `is_human()` crashes, and only with `controls/ground_assist` off, so replays and probes keep the guarded flight. Between two aircraft there is no collision. Cost: `tools/probe_collisions.tscn`, budget 0.2 ms per tick.

### 4.3 Combat
- `Team.Faction` enum (`src/data/team.gd`): `BLUE`, `RED`, `NEUTRAL`. Friendly fire off by default (setting per mission).
- `Health` component (`src/combat/health.gd`, child `Health` of every unit scene; `Aircraft` configures it from `AircraftDef.max_hp/armor/team`): `apply_damage(DamageInfo) -> float` returns HP removed; armor is a flat reduction with a minimum of `MIN_DAMAGE` = 1 per accepted hit; non-positive/NaN damage ignored; friendly fire (same non-NEUTRAL team) ignored unless `friendly_fire` (mission setting); NEUTRAL sources (environment) always apply. Signals `damaged(applied, info)`, `died(killer)`, `revived`. HP stays in [0, max_hp]; `died` emitted exactly once per life (dead flag set before signals, so re-entrant hits are ignored); `revive()` starts a new life (respawn).
- `DamageInfo` (`src/combat/damage_info.gd`): `amount`, `type` (`BULLET`, `EXPLOSIVE`, `MISSILE`), `source_team`, `source_node()` (weak reference: null once the shooter is freed).
- Altitude (M8-10): `pitch` sets the climb rate (`climb_rate`, first-order lag `climb_response_time`, soft level-off at the limits); `band` follows the height (`AltitudeBandsDef.band_at`, 5 m hysteresis). `altitude_request` starts an eased transition from the current height to the height of the next band; the stick takes over from it. Turn rate follows the stick with `turn_response_time`.
- **Physics of a pilot's aircraft (M8-78, `AirframeDynamics`, `FlightModel.set_piloted(true)`; null for AI, whose simple flight above stays):** a point mass with a flight path and a roll attitude. Lift acts along the aircraft's own up: trimmed for straight flight, the elevator adds up to `def.turn_rate_limit(speed)`. It fades below `min_speed` (stall: the nose drops) and above the ceiling, where the engine has no power either. Weight, thrust (throttle; holds min / cruise / max speed in level flight) and drag (speed squared plus the pull) change the speed, between 0.35 x `min_speed` and 1.35 x `max_speed`. Ailerons roll with `def.roll_rate`, the rudder yaws up to 12 deg/s. Nothing is scripted: loops, rolls, split-S or Immelmann follow from the controls; `loops_flown` and `rolls_flown` only count them for the training.
- **Flight assistant (`ControlIntent.assist`):** an autopilot on the same ailerons and elevator, so it can do nothing the pilot cannot: the stick asks for a turn (coordinated bank up to 86 deg) and a climb (up to 55 deg), released it levels the wings and holds the height, the engine holds the speed. Without it the controls belong to the pilot (M8-80); the autopilot (`is_automatic`) takes them only (a) at the edge of the area when the distance left is what the turn back needs (`_way_out`), until the aircraft flies parallel to the edge or, with a released stick, away from it with level wings, and (b) with `guard`, in a dive that sinks faster than 5 m/s and would end below the floor. Level flight at the floor is no dive: `_above_floor` only adds elevator. The warning at the edge comes 3 s before (a). `FlightAssist` (`src/input/`) decides from the setting `controls/flight_assist`, the key and the training.
- Attitude is stored as heading, pitch (-90..90) and bank after every step, so a restored `FlightMotion` continues exactly. `def.max_turn_rate` limits the turns of AI aircraft as well as the pull of a pilot.
- Fixed guns fire along the flight path (`nose()`, `path_elevation()`); seekers and gunsight work while it is within 68 deg of the horizon (`can_aim()`); bombs are blocked while the aircraft is on its back (`is_overturned()`).
- Camera BEHIND (`CameraRig`) follows the three-dimensional flight path; its horizon is carried along over the top of a loop and levels out when the aircraft flies upright.
- **One target (M8-79, `TargetSelector`, `Aircraft.targeting`, pilots only):** the hostile nearest to the nose (cone 40 deg, near ones first) is the target of guns, gunsight and seeker. It changes only when another one stays clearly nearer to the nose for 0.35 s, or on `next_target`; it is dropped when destroyed, out of reach or far off the nose for 1 s. `TargetMarks` frames it strongly, `SightLabel` names it.
- Flight stick and mouse (M8-24): `DeviceInputSource` adds `JoystickLayout.throttle()` (lever) and `MouseStick.deflection()` to the actions; `InputActions.bind_devices()` binds each device by its layout and the settings. `FlightPointer` (`src/ui/sandbox/`) feeds pointer events to `MouseStick`.
- Hit rules: missiles hit targets in the same band ±1. Rounds of aircraft guns (`WeaponDef.max_elevation_deg` > 0) fly in three dimensions: they hit an aircraft when the height difference is within its radius + `hit_height_m`, a ground unit when they come down on it, and end where they reach the ground (`ProjectilePool.ground_struck`, dust). Other air weapons need the same band; bombs hit ground only; AA hits `LOW`/`MID` (guns) or any band (SAM).
- Projectiles are pooled (`ProjectilePool`, `src/combat/projectile_pool.gd`): struct-of-arrays simulation pre-allocated to `capacity`, no node per round and no `instantiate()` while firing; full pool drops the round (`dropped_count`). Each tick a round sweeps its segment against every registered `CombatTarget` in the target's moving frame (relative motion, `swept_circle_hit`), so no tunnelling at any closing speed; rounds skip their shooter, dead targets and friendlies (unless the target's `friendly_fire`), and obey `WeaponDef` band rules (`target_band_mask` absolute, `band_reach` relative, `hits_air`/`hits_ground`). Pool runs after units (`process_physics_priority` 100). Tracers: one `MultiMeshInstance3D`, instance per slot, physics-interpolated.
- `CombatTarget` (`src/combat/combat_target.gd`): per-unit hit record (`health`, `radius`, `band`, previous/current XZ position), refreshed by the unit after its flight step (`Aircraft.combat_target`).
- Guns: `GunController` (`src/combat/gun_controller.gd`) per mounted gun — fire-rate accumulator (exact cadence, no banked burst after release), ammo, aim assist (muzzle aims along the intercept direction when it lies within `WeaponDef.aim_assist_cone_deg` of the nose; Settings `controls/aim_assist`), auto-fire only with a hostile, hittable target in that cone and in range (`controls/auto_fire`), lead indicator (`lead_point`, best target within 35° and 1.5 × range). Shooter snapshot: `MuzzleState` (with climb and elevation of the flight path). A pilot's gun (`follows_path`, M8-12) fires along the flight path, and aim assist bends the shot by at most its cone in any direction; AI aircraft and turrets fly or stand level and swing the barrel up to `max_elevation_deg` toward the target instead. Math in `AimSolver` (intercept time/direction with inherited shooter velocity, cone target pick). Spread uses `Rng.stream(&"weapons")`.
- Gunsight (M8-10): `GunSight` (`src/combat/gun_sight.gd`) picks the target ahead and tells how far the nose is off the lead direction and whether a round fired now would hit (`READY`, `OFF_AXIS`, `FAR`, `CLIMB`, `DIVE`), `CLIMB`/`DIVE` measured against the flight path (M8-12); `HudGunsight` draws it in missions, Dogfight and duels; from behind the ring stands at the distance of the target (M8-79), so it lies over the place the rounds reach.
- Missiles: `MissileLauncher` (secondary; ammo, 1 launch per trigger press while locked, cadence) with `LockOnTracker` (best hittable hostile within `seeker_cone_deg` and range; progress resets when the candidate changes or leaves the cone; lock after `lock_time`). `MissilePool` (`src/combat/missile_pool.gd`): pre-allocated, proportional navigation in XZ at constant speed (turn rate = N × LOS rate, clamped to `max_turn_rate`), follows the target's band within `band_reach`, damages only its guided target (swept relative-motion test), burns out after `fuel_time`. Flares (`Aircraft` special ability `flares`, edge-triggered, `special_charges`): each missile guiding on the unit is decoyed with probability `1 - decoy_resistance` (seeded `Rng.stream(&"flares")`). Threat counters on `CombatTarget` (`locks`, `incoming_missiles`, `threat_changed`) drive lock/missile warnings and AI evasion.
- Scout Mark (M4-01): `MarkAbility` (`src/combat/mark_ability.gd`, data `MarkDef` on `AircraftDef.mark`) runs in the aircraft's weapon step on the special press edge (the same held input drives the recon camera). The effect is state on the target's `Health` (`set_mark(multiplier, team)`): raw damage from the marking team is multiplied before armour; the ability owns the duration and clears the mark on expiry, target death or owner death; `revive()` clears it too.
- Bomber kit (M4-02): `BombPool` (`src/combat/bomb_pool.gd`, node in the flight sandbox next to the other pools) — pre-allocated, closed-form ballistics (ground velocity kept, `fall_gravity`), impact resolved sub-tick exactly at `predict_impact`, area damage with linear falloff to ground targets from the bound ProjectilePool registry, `bomb_impact` signal (CombatFx: FX-EXP-GND-M + sound). `BombBay` (secondary weapon of kind BOMB) handles press edge, cadence, ammo and the release-band rule (`rejected(reason)` → `Aircraft.bomb_rejected`). `TurretController` wraps a GunController aimed by `AimSolver` within the rear arc. HUD: `HudBombSight` draws `Aircraft.bomb_impact_preview()`.
- T3 signature weapons (M4-08): `DecoyLauncher` (`src/combat/decoy_launcher.gd`, data `DecoyDef` on `AircraftDef.decoy`) pre-builds one top-level `Decoy` node per charge under the aircraft; a launched decoy registers a CombatTarget with `is_decoy` in the ProjectilePool, flies straight for its lifetime and unregisters on expiry or death. AA guns and SAM sites prefer decoys (`GroundSite.nearest_decoy`). Guided glide bombs are BombPool slots whose `WeaponDef.guided` adds a sideways offset to the closed-form path; the carrier passes its turn input each tick through `BombPool.steer_guided(shooter, input)` (aircraft run before the pool). Radar missiles are data only (`band_reach` any).
- Ground AA: `AaGun` (`src/combat/aa_gun.tscn`, `GroundUnitDef` in `content/units/`): nearest valid hostile aircraft in range and in a band the weapon's `target_band_mask` allows (flak: LOW/MID — HIGH is immune, also enforced per round by the pool), yaw limited by `traverse_speed`, fires within `fire_tolerance_deg` of the lead solution after `reaction_time`, per-round aim error by `Difficulty.Level` (`aim_error_deg[3]`, `Rng.stream(&"aa")`). The first `ranging_rounds` at a new target pass beside it and cannot hit aircraft (M8-42). Death swaps model for pre-built rubble + scorch decal (no instantiation). Physics priority 50: after aircraft, before pools.
- Static ground sites (M4-05): `GroundSite` base (`src/combat/ground_site.gd`) for `AaGun`, `SamSite` (missiles into the MissilePool, radar-linked lock time) and `RadarStation` (group `radar_stations`, reveals hostile aircraft via `CombatTarget.radar_tracks`); since M5-07 `StructureSite` (`src/combat/structure_site.tscn`, group `structures`) for unarmed `STRUCTURE` units: one shared scene that instantiates `GroundUnitDef.model` and `rubble_model` when the pooled site is created; since M7-03 `ConvoyVehicle` (`src/combat/convoy_vehicle.tscn`), a `StructureSite` for `TRUCK`/`TANK` spawn groups that drives its group's `LanePath3D` (`patrol_marker`) as a moving LOW target (M7-04: also patrol boats on a sea lane at sea level). Spawner and CombatFx work on `GroundSite`. Rules: docs/04-aircraft-units.md §3.
- Ground contact of vehicles (M8-65): `GroundSurface` (`src/mission/ground/ground_surface.gd`) reads the terrain meshes and bridge decks of the mission map once and answers height, water and pose. `LaneBed` samples a lane before the mission starts, so that `GroundBattleView`, `ConvoyVehicle` and the cinematics place a vehicle on the ground, tilted with the slope, without a ray per frame. `GroundSite` settles the same way; `GroundUnitDef.floats` (ships, bridge spans) keeps the height of its marker. It is presentation: the battle still counts in metres along the lane. Contract in `tests/integration/mission/test_ground_contact.gd`: no lane point and no ground unit of any mission stands in water, above or in the ground.
- Looks of a unit (M8-65): `GroundUnitDef.more_models` / `far_models`; slot index modulo `look_count()` picks the model, one MultiMesh layer per look, near and far. `VehiclePaint` gives the shared models the camouflage of the clan shown (Red campaign included).
- Ground battle (M4-04): `GroundBattle` (`src/mission/ground/`, created by `MissionController` when `MissionDef.ground_battle` is set) — pooled struct-of-arrays lane battle at `GroundBattleDef.tick_hz` (20 Hz) with its own seeded RNG (`Rng.derive_seed(mission_seed, &"ground_battle")`), physics priority 120. Each tick removes externally destroyed slots before decisions and applies simultaneous damage after decisions. Units are `CombatTarget`s (LOW, `is_ground`) in the ProjectilePool registry; `GroundBattleView` is presentation only (MultiMesh per side/kind, interpolation, distance culling). Rules: docs/04-aircraft-units.md §3.
- Seen battle (M8-69): `GroundBattle.shot_fired` and `GroundBattleView.vehicle_wrecked` drive `BattleFx` (shells, muzzle blasts, impacts, explosions) and `WreckFires` (one MultiMesh of smoke columns). Presentation only: neither changes the battle nor draws from a game random stream. Up to 18 wrecks stay beside the lanes; destroyed ground sites burn as well.
- Woods (M8-71, M8-77): `WoodsDef` (`woods.tres` beside a map, 10 bytes per tree or patch) is shown by `MapWoods.add_to(map)`, which also draws the scattered plants of the map and paints the shade mask of the ground shaders (global shader parameters `woods_mask`, `woods_place`; reset when the woods leave the tree), and passed to `ObstacleField` so that trees are solid in missions, Dogfight and duels alike.
- `WeaponDef` (`src/data/weapon_def.gd`, `content/weapons/*.tres`): damage, damage type, fire rate, range, projectile speed (added to shooter velocity), spread (seeded `Rng` stream), hit radius, ammo (0 = unlimited), band rules.

### 4.3.1 AI pilots
- `AiInputSource` (`src/ai/ai_input_source.gd`) implements `InputSource`: AI flies the same `FlightModel`, guns and missiles as the player. Tuning in `AiProfileDef` (`content/ai/fighter_recruit|pilot|ace.tres`: reaction time, aim error, detection factor × radar range, aggression, fire cone, missiles on/off, turn effort, flare chance, evade duration, break-off HP, preferred band, patrol radius).
- States `PATROL`, `INTERCEPT`, `ATTACK`, `EVADE`, `RTB`; utility scores every 0.25 s (EVADE 1.0 on incoming missile, RTB 0.95 below break-off HP, ATTACK 0.5 + 0.4·aggression within 1.6 × gun range, INTERCEPT 0.35 + 0.3·aggression with a detected target, PATROL 0.2; +0.05 hysteresis); a switch takes effect after `reaction_time`.
- Target: nearest alive hostile aircraft within detection range, kept while within 1.25 × that range. Gun fires when the intercept direction (+ per-decision aim error) is within the fire cone, in range and band; missiles when the launcher is locked on the same target. Evasion: full break turn, band step, flares by seeded roll. All randomness from an injected `Rng` stream.
- Fairness (M8-43): the player's `CombatTarget` has `is_player` and `radar_range`; `AiInputSource` and `TurretController` fire at it only inside `is_fair_from(distance)`, pilots also only after `radar_warning_s` on the radar. `Spawner` and `DogfightDirector` give enemy aircraft a definition weakened by `AiTuningDef`. The probes fly the player with `content/ai/scripted_pilot.tres`, whose skill does not change with the enemy presets.
- Budget: 12 AI fighters ≤ 2 ms per physics frame on the Linux reference (`tools/probe_ai_cost.tscn`, CI runs it with 2× headroom).

### 4.3.2 Death and respawn
- `Aircraft` connects to its `Health.died`: on death it stops flight and weapons (`_physics_process` returns early), hides `Model`, restarts the one-shot `Explosion` particles at the last pose and emits `destroyed(killer)`. Its `CombatTarget` reports `is_alive() == false`, so guns, missiles and AI ignore the wreck.
- `Aircraft.respawn(ground_pos, heading)`: `Health.revive()` + `rearm()` (gun, missiles, flares) + input source reset + `place()` (no interpolation from the wreck).
- `CombatSession` (`src/mission/combat_session.gd`; owned by the sandbox now, by `MissionDirector` later): `start(player, spawn_pos, heading)` gives `reserve_lives` (default 2). Player death with lives left → `player_died(lives_left)`, respawn after `respawn_delay` (2 s gameplay time, counted in `_physics_process`) → `player_respawned(lives_left)`. Death with 0 lives → `player_died(0)` + `game_over`, no respawn. Every unit registered with `register_unit(unit, health)` reports its death as `kill_recorded(killer_id, victim_id, by_player)`, an `EventLog` `combat` entry and a kill-feed line `killer>victim` (last 5); `player_kills` counts kills credited to the player. Ids are `definition.id` or the node name; `environment` for no killer.

### 4.3.3 Combat presentation (VFX/SFX baseline, M2-08)
- `src/fx/` is presentation only: it listens to gameplay signals and reads state in `_process`, never mutates gameplay.
- `RenderWarmup` compiles the shaders of all pooled effects, units and the damage material at scene start (`docs/07` §6).
- `CombatFx` (one per scene): `bind_pools(ProjectilePool, MissilePool)`, `watch_aircraft(aircraft)` and `watch_ground_unit(aa_gun)` map events to effects and sounds — `projectile_hit` → FX-HIT-METAL + SFX-HIT-METAL (≤ 1 per 60 ms) or SFX-HIT-PLAYER (never limited) when the target is the player, `missile_hit` → FX/SFX-EXP-AIR-S, `missile_expired`/`missile_decoyed` → SFX-MSL-FLY, `Aircraft.destroyed` → EXP-AIR-M (bombers L), `MissileLauncher.launched` → MSL-LAUNCH, `flares_released` → FLARE, AA gun rounds → SFX-AA-FLAK-SHOT (≤ 1 per 0.15 s per gun), `flak_burst` → FLAK-BURST, AA gun destroyed → EXP-GND-S.
- Aircraft model presentation (M4-10): `AircraftVisual` (`src/flight/aircraft_visual.gd`, owned by `Aircraft`, `_ready`/`_process` only) adds `AircraftDef.model_lod1` as child `ModelLOD1` of `Model` with visibility ranges split at `lod1_distance` (±10 m margin), plays `prop_spin` / `exhaust_pulse` on both LODs at a rate proportional to airspeed / cruise speed. The paint never changes with damage (M8-66); `DamageFx` shows it in stages: haze below 75 %, smoke below 50 %, fire below 25 %, blaze below 10 %. `WreckPool` (`src/fx/wreck_pool.gd`, child `Wrecks` of `CombatFx`): `watch_aircraft` prewarms one copy of `AircraftDef.wreck_scene`; `Aircraft.destroyed` throws its `Chunk*` meshes from the aircraft pose (60 % of its velocity, scatter from `Rng.stream(&"fx_wreck")`, gravity, tumble) and parks them after 3 s; a death while every copy is airborne gets no wreck.
- Audio (M2-11): every sound goes through the `AudioDirector` autoload (`src/core/`): 24 voices total (one `AudioStreamPlayer3D` + one `AudioStreamPlayer` per slot, created at startup). Priorities PLAYER > THREAT > EXPLOSION > WORLD > AMBIENCE. A one-shot that finds no free voice replaces the least important voice of lower priority, or a same-priority one-shot ≥ 9 dB quieter at the listener; otherwise it is dropped. One-shots estimated below −48 dB at the listener are culled. Loops (`AudioLoop`: engines, gun bursts, wind, missile warning) are virtualised: each frame the wanted loops are ranked by priority, then estimated level (inverse-square, 50 m unit size, no near boost, 1,200 m cut-off) and at most 10 get voices. One-shot lifetime is computed from stream length / pitch, so counters are deterministic in headless runs. `SfxBank` (`src/fx/`) maps sound IDs of docs/assets/13 §2 to file variations (no immediate repeat, `sfx` Rng stream), bus, priority, base volume and pitch jitter.
- VFX library (M2-10): effects are data, defined in code by `FxCatalog` (16 effects, ids `fx_*` mirror docs/assets/12 `FX-*`) as `FxEffect` = list of `FxLayer` (amount, lifetime ≤ 3 s, colours, speed, size, cone, gravity, delay, flash flag, HIGH-only flag) + optional ground mark, camera shake and light flash. `FxTier` LOW/MEDIUM/HIGH scales particle counts ×0.4/×1/×1.5 (min 1); "reduce flashes" drops flash layers and lights.
- `FxPool` (child of `CombatFx`) builds every instance at load or on quality change (`pool_size` per effect, one `GPUParticles3D` per enabled layer, `OmniLight3D` on HIGH only) and reuses them round-robin: no `instantiate()`/`add_child` in combat (checked by `tools/probe_particles.tscn` via `node_added`). Chained layers (e.g. FX-EXP-GND-L 3 blasts at 0/0.6/1.2 s) are scheduled in `advance()`. Ground marks (scorch, crater, foam) are 40 recycled textured quads because decals do not render in Compatibility. Shake is emitted with distance falloff from the listener to `CameraRig.add_shake`.
- `FxBudget`: every play is reserved with its full particle count for its duration; hard cap `max_particles` = 2,000, non-essential effects refused above 75 %; continuous damage smoke/fire (`DamageFx`, < 50 % / < 25 % HP) is held via `hold/unhold`. Flak rounds emit `ProjectilePool.flak_burst` at end of range → FX-FLAK-BURST; AA guns die with FX-EXP-GND-S + scorch; bombers die with FX-EXP-AIR-L. `CombatFx` follows `Settings` (fx quality, reduce flashes) unless `follow_settings` is false (tests).
- `tools/fx_gallery.tscn` shows all effects on a grid with tier and reduce-flashes toggles (keys 1/2/3/F; `FX_GALLERY_AUTO=1` cycles tiers).
- Missile smoke: one `TrailAdapter` (wrapper of Godot 4.8 `Trail3D`) per `MissilePool` slot, started on launch, stopped (fades 2.5 s) on release. Tracers: `ProjectilePool` draws every 3rd round, 8 m, tinted by faction (Blue cyan, Red orange).
- Aircraft scene: `MuzzleFlash` shows one rendered frame per fired round; `Audio` (`AircraftAudio`) owns the engine loop (ID from role/tier/drone; pitch 0.8–1.3 by engine load = 70 % speed + 30 % smoothed throttle, `FlightModel.throttle`; +4 dB at full throttle vs. slowing), the gun as start transient → loop (pitch = fire rate / baked loop rate) → tail after 0.12 s without rounds, and, for the player (`player_aircraft` group, PLAYER priority), the wind layer by speed. Player only: `ThreatAudio` — own lock beeps (0.30 s locking, 0.10 s locked), being locked 650 Hz pulse every 0.45 s, missile incoming continuous warble (overrides the lock warning); THREAT priority on the `SFX` bus so voice ducking never lowers warnings.
- Radio (M7-07): `RadioChatter` (`src/mission/`) maps mission signals to lines of `content/audio/radio_chatter.tres` (cooldowns, busy-radio rule, urgent lines); the HUD radio box plays squelch + optional voice on the Voice bus (radio band-pass chain) and shows subtitles unless `accessibility/subtitles` is off (docs/assets/13 §4).
- Sounds are generated by `tools/gen_sfx.py` (own work, reproducible, `--check` in CI; loops carry a WAV `smpl` loop, gun loops are built on a circular buffer). Buses: `default_bus_layout.tres`, generated by `tools/gen_bus_layout.gd` from `AudioDirector.ensure_buses()`.
- Debug overlay shows `AudioDirector.report()` (voices in use / 24, audible loops, peak, dropped, stolen, culled). `tools/probe_particles.tscn` also runs the audio of the 16-aircraft fight and fails if the voice count ever exceeds 24.

### 4.3.4 Dogfight sandbox (M2-09)
- Scene `src/mission/dogfight_sandbox.tscn` = `flight_sandbox.tscn` + `DogfightDirector` + `CombatHud`. Main menu → "Dogfight" → setup panel (map, difficulty, enemy fighters 1–8, AA guns 0–6) → `SceneRouter.goto(scene, {"dogfight": params})`.
- `DogfightConfig` (`content/missions/test_flight/dogfight.tres`): defaults, enemy aircraft, AA unit, AI profile per difficulty, list of maps, enemy respawn delay 6 s, `player_autopilot` (video capture, soak). `with_params` clamps menu/scene parameters.
- `SkirmishMapDef` (M8-27, `content/maps/<map>/skirmish.tres`): name, picture, scene path (loaded only for the chosen map), spawns, arena centre and AA sites with terrain heights. The director hands the scene to the sandbox before the sandbox becomes ready.
- `TerrainFloorDef` (M8-27, `content/maps/<map>/flight_floor.tres`, map metadata `flight_floor`): lowest flight height on a 60 m grid = relief + 24 m, widened to a slope of 22 %. `FlightModel.terrain` raises `floor_height()` to it, for guarded aircraft (§4.2), and lifts the aircraft early by looking ahead. Invariant: height >= floor at every tick. The four side missions (M8-34) and duels on these maps (M9-13) use it too. Since M8-36 every map has such a floor in its `collision.tres`.
- Relief (M8-32, `content/maps/<map>/relief.tres`, map metadata `relief`, also a `TerrainFloorDef`): the ground on a 30 m grid. `ProjectilePool.relief` is the one reference for everything that shoots (`Aircraft.relief()`, `GroundSite.sees()`, `BombPool`); `MissilePool` and `CombatFx` get their own. Rounds, missiles and bombs end at the slope; `BombBay.impact_preview` and the bomb use the same `BombPool.landing_time`. A target counts for aim assist, seekers, the mark, AA guns and AI fire only if `TerrainFloorDef.hides()` is false for the straight line to it. `CombatTarget.ground_height` is the height of a ground unit. Invariant: `relief == null` (story missions, Border Fields) runs the code of flat maps, so their replays are unchanged. Not covered: the AI does not seek cover by itself, and trees stop nothing.
- `DogfightDirector` spawns everything at load (registers targets, `CombatSession`, `CombatFx`), difficulty selects the AI profile and the AA aim error; destroyed enemy fighters re-enter after the delay. AA guns do not respawn.
- `AircraftDef.model_scene` selects the airframe model. Red T1 aircraft (Hammer, Jackal, Bison) have their own placeholder models since M4-07; `GroundUnitDef.model` is the ground unit visual (origin on the ground, `Turret` yaw pivot), baked into one mesh per `GroundBattleView` layer.
- `CombatHud` (M8-21, dogfight and `test_flight.tscn`): enemies, guns, lives and kills on the objective panel, flight time, kill feed, shot-down/game-over banner, and the shared `PilotHud`, gunsight and `OffscreenIndicators`; with touch controls also radar and status panel. `ThreatMarkers.place()` puts a unit's marker at its ground position at the player's height (aircraft in HIGH are above the camera from above).
- `FlightRecorder` (M8-105, slim version on computers, not headless) is a child of `FlightSandbox`, runs after everything else in tick and frame, reads only, and writes `flight_log*.csv.gz` into the folder of the game, or `user://flight_logs` when that cannot be written (docs/17 §11).
- `CameraRig` (M8-21) has two views, `ABOVE` (fixed-pitch chase camera) and `BEHIND` (tail camera with the horizon); `set_view()` blends between them. `SandboxMenu` and `DuelHud` take the view from `FlightView.chosen()` (M8-22: behind unless the player chose otherwise, on every device); `SandboxMenu` reports a change with `view_changed`. The simulation never reads it.

### 4.4 Mission system
- `MissionDef` (Resource): id, title key, briefing key, map scene, `mission_seed`, allowed aircraft, objectives[], triggers[], spawn groups[], time limit, rewards.
- `Objective` (Resource, polymorphic): `DestroyTargets`, `ReconTargets`, `ProtectAsset`, `SurviveFor`, `ReachArea`, `EscortUnit`, `HoldPoint` (M4-09). State machine: `INACTIVE → ACTIVE → COMPLETED | FAILED`. Transitions are one-way.
- Data classes (M3-01, `src/data/mission/`): `MissionDef`, `SpawnGroupDef`, `RewardDef`; abstract `ObjectiveDef` (`role` PRIMARY/SECONDARY/BONUS/STAGE (M7-05: a required step before the primary, no star, fails the mission when it fails), `active_at_start`, `hidden_until_active`, `time_limit_s`, enum `State`) with `DestroyTargetsDef`, `ReconTargetsDef`, `ProtectAssetDef`, `SurviveForDef`, `ReachAreaDef`, `EscortUnitDef`; `TriggerDef` (conditions, `require_all`, actions, `max_fires`, edge-triggered re-arm) with abstract `TriggerConditionDef` (`TimeConditionDef`, `AreaEnterConditionDef`, `ObjectiveStateConditionDef`, `UnitCountConditionDef`) and `TriggerActionDef` (`SpawnGroupActionDef`, `ActivateObjectiveActionDef`, `ShowMessageActionDef`, `SetWeatherActionDef`; weather presets `WeatherDef`, applied by `MissionWeather` / `WeatherState`, M7-02, docs/05 §4). Map places are referenced by `marker_id` (M3-02), units of a mission by spawn group id. Every class has `validate()`; `MissionDef.validate()` covers rules 1, 3, 4 of docs/05 §4, `validate_markers(ids)` rule 2. Template: `content/missions/_template/mission.tres`.
- Tutorial objective (M3-08): `TutorialDef` holds ordered `TutorialStepDef`s (`prompt_key`, `check`: STEER_LEFT/RIGHT, THROTTLE_UP/DOWN, REACH_BAND, FIRE_PRIMARY, DESTROY_GROUP; `hold_s`, `band`/`any_band`, `target_group`, `required`, `spawn_group` started when the step begins); `step_gap_s` pause between steps. `ObjectiveRuntime` keeps the step state; groups a step asks for are spawned by the director (`pending_spawns`). Input checks read `MissionWorld.player_intent()` (the player's last `ControlIntent`, `Aircraft.last_intent`), never devices. A DESTROY_GROUP kill made outside the required band is not credited and the target is spawned again. The HUD shows the current step via `InputDevice.prompt(key)` (`src/input/input_device.gd`: active device from the last meaningful input event; `<key>_KEY|_PAD|_TOUCH` translation variants, base key as fallback).
- Map markers (M3-02, `src/mission/markers/`, `@tool`): `SpawnMarker3D` (facing = heading, `spread_radius` slots, start band), `AreaMarker3D` (circle or yawed box on the ground plane, all bands), `CapturePoint3D` (radius, capture time, initial owner), `LanePath3D` (`Path3D`: baked world points, `position_at(distance)`, optional loop); all but the lane extend `MapMarker3D`. Each has `marker_id` (unique per map) and `team`; in the editor they draw a team-coloured internal visual (never saved) and `_get_configuration_warnings()` reports empty or duplicate ids. `MapMarkers` collects markers (`ids`, `by_id`, `duplicates`) and reads ids from a `PackedScene`'s `SceneState` without instantiating it (`ids_in_packed_scene`, for the content validator). The test map carries the markers used by the template mission.
- `Trigger`: condition (time, area enter, objective state, unit count) → actions (spawn group, activate objective, message, weather). Each trigger fires at most `max_fires` times.
- `MissionDirector` evaluates triggers and objectives once per tick in a defined order: inputs → AI → flight → combat → objectives → triggers → UI signals.
- Mission result: `MissionResult { outcome, stars, kills, time_s, credits }` → `CampaignState`.
- Hangar stop (M7-05): with `MissionDef.swap_area_marker`, `MissionController` adds an `AircraftSwap` node (`src/mission/aircraft_swap.gd`, ticks after the director): landed (inside the area, alive, LOW band) for `swap_land_s` makes a swap available; `swap(def)` applies the campaign upgrades and calls `Aircraft.swap_definition(def)`, which rebuilds flight model, health, weapons, bomb bay, turret, flares, abilities and visual in place (same node, `CombatTarget` and position) and emits `definition_changed` (the HUD rebinds radar range and ability sounds). The UI is `HangarOverlay` (`src/ui/mission/hangar_overlay.gd`, CanvasLayer 45 in `mission_sandbox.tscn`), which pauses through `GameClock` while its list is open; input action `hangar` (H, gamepad Back).
- Implementation (M3-03, `src/mission/`): `MissionDirector.start(mission, world)` seeds `Rng` with `mission_seed` before the controller creates wingman pilots, spawns `spawn_at_start` groups and activates `active_at_start` objectives; `tick(delta)` (from `_physics_process`, skipped while `GameClock` is paused) runs objectives → triggers → end check and only emits signals (`objective_state_changed`, `objective_progress_changed`, `trigger_fired`, `spawn_requested`, `message_requested`, `weather_requested`, `mission_finished`). The world is reached only through the abstract `MissionWorld` (queries: player state, marker positions/areas, unit counts per marker/group/team; one command: `spawn_group`), implemented by the mission scene with the Spawner (M3-04) and by `tests/support/fake_mission_world.gd` in tests. `ObjectiveRuntime` holds the one-way state machine (allowed: INACTIVE→ACTIVE, INACTIVE→FAILED at mission end, ACTIVE→COMPLETED|FAILED) and per-kind evaluation: DestroyTargets (marker units + group, `required`; optional `fail_area_marker` + `fail_count`: fails once that many distinct group units have been inside the area, counted by `MissionWorld.group_entered_area`, M3-10), ReconTargets (continuous `photo_time_s` within `photo_range_m`, timer resets when leaving), ProtectAsset (fails below `min_survivors`, completes after `duration_s` or at mission end when 0), SurviveFor (duration; `no_losses` fails on any aircraft lost after activation), ReachArea (player in area, optional band), EscortUnit (arrivals vs. survivors), HoldPoint (M4-09: `team` owns the ground battle capture point `capture_marker` for `hold_s` without interruption, via the non-abstract `MissionWorld.capture_owner(marker_id)`, NEUTRAL in worlds without a ground battle; `SceneMissionWorld` maps the marker to `GroundBattle.point_index()`; a mission with a HoldPoint must have `ground_battle`); objective `time_limit_s` fails it. `TriggerRuntime` is edge-triggered with `max_fires`. End check: out of lives → failure; primary failed → failure; primary completed → success; mission `time_limit_s` reached → failure. At the end ACTIVE objectives take `final_state()` and INACTIVE ones fail. Stars: 0 on failure, else 1 + 1 (all secondaries, also when none) + 1 (bonus). Credits: `RewardDef.credits_for(stars, kills)` on success, kill credits only on failure. Every transition, trigger and the result go to `EventLog` (`mission` category).
- Spawner (M3-04, `src/mission/spawner.gd`): `prewarm(groups)` instantiates at load time one pool per unit def, sized by the sum of the counts of all groups using it (aircraft and AA guns so far; other ground kinds arrive with M4). Parked instances are hidden, `PROCESS_MODE_DISABLED`, silent (`activation_changed` stops engine/gun/wind loops) and not registered with the `ProjectilePool`; `CombatSession` and `CombatFx` watch each instance once, at creation. `request(group)` schedules `delay_s`, then one unit per `interval_s` (0 = all at once); units due at request time spawn immediately. Placement: `SpawnMarker3D.slot_position(i, count)`, the marker's heading and band (other marker kinds: centre, heading, MID). Aircraft get a fresh `AiInputSource` (group `ai_profile`, `Rng` stream `spawn_<group>_<i>`, patrol centre = the group's `patrol_marker` if set (M3-10: bombers fly to their target zone), else spawn position or `ai_patrol_center`). `advance(delta)` (physics priority -10, before units) spawns due units and returns destroyed aircraft to their pool after `wreck_time_s`; destroyed ground units stay as rubble. An empty pool instantiates in play and counts a `pool_miss` (warning). Counting: `group_spawned` = all ever spawned; alive counts = active living units; units count for the marker they were spawned at. A group's team must equal its unit def's team (`SpawnGroupDef.validate`). `SceneMissionWorld` implements `MissionWorld` on Spawner + player `Aircraft` + `CombatSession` (losses = player deaths, out of lives = game over, kills = player kills; the player counts for `team_alive` with an empty group and for area checks of its team). Budget evidence: `tools/probe_spawner.tscn` (30 AA guns spawned in one tick, slowest frame ≤ 4 ms).

### 4.5 Campaign state
`CampaignState` (serialised into save): completed missions + stars, credits, unlocked aircraft, upgrade levels, front-line sector ownership, seen cinematics (`cinematics`, M7-11; optional, older saves have none), settings version. All mutations through `CampaignService` methods that validate (e.g. cannot spend more credits than owned).

**Campaign transactions (M5-02).** The main menu opens the slot chosen in the slot picker,
or the last played slot through Continue (M5-09). Briefing, hangar and retry pass one CampaignService instance in the scene
parameters. Standalone missions omit it. A missing slot starts empty. A failed load
leaves the active session untouched. A mutation writes the candidate to SaveService
before replacing live state. Callers receive independent snapshots.

The stars dictionary stores the best successful rating by mission ID. On victory the
reward sectors change to blue. After the first victory all later payouts for that mission
are halved, rounding down. Failures earn only the director's kill credits and never
change ownership. MissionResult.credits retains the gross amount for replay logs.
The results screen displays campaign_credits after settlement or reports the save error.
A settled result object cannot pay twice. Balances are capped at 2^53 − 1 for JSON.
Aircraft IDs are unique. Upgrade levels are integers from 0 to 3 keyed by upgrade ID.

**Economy (M5-03).** Mission RewardDef resources set gross rewards. The shared
`content/campaign/economy.tres` sets the replay percentage, costs and gains.
Upgrade keys are `aircraft_id/track`. Each purchase deducts credits and advances
a level in one transaction. Engine adds 5 m/s to maximum speed, Armor adds 15 HP
and Weapons adds 10% of baseline game power per level. Prices are 70, 120 and
200 credits (M7-10 credit curve, `EconomyCurve`, docs/05 §7). The hangar and flight apply the same modifiers after loadout selection.

**Cinematics (M7-11).** `CinematicDef` (`src/data/cinematic/`: shots, actors, lines, events; every
position is a map marker id + offset, checked by `validate()`) is generated by `tools/gen_cinematics.py`
into `content/cinematics/`. `CinematicPlayer` (`src/mission/cinematic/`, presentation only) loads
the map, weather, camera, actor models and an `FxPool` and bakes everything into one Animation of an
`AnimationPlayer` (camera position/rotation/FOV, actor position/rotation/visibility, method tracks
for subtitles and effects, immediate callbacks). `CinematicScreen` (`src/ui/cinematic/`) plays a
queue of ids with subtitles and hold-to-skip, records them as seen (`CampaignService.mark_cinematic_seen`)
and opens the next screen. `CinematicSchedule` (`src/campaign/`) decides when they play.

**Campaign map (M5-04).** `content/campaign/blue_campaign.tres` is a `CampaignDef`
(`src/campaign/`): four `CampaignActDef`s, twelve `CampaignSectorDef` polygons in map
space (0..1, north up; neighbours share corner points exactly) with their initial owner,
and `CampaignMissionDef` nodes (mission id, `mission_path`, act, map position,
`requires`). A mission is COMPLETED when `CampaignState.stars` has it, AVAILABLE when
every prerequisite is completed, else LOCKED. Sector owner = saved `sectors` entry, else
the initial owner. The front line is every polygon edge shared by two sectors of
different owners (`front_edges`). `validate()` checks 12 unique sectors, known and
acyclic prerequisites, a first mission without prerequisites, existing missions whose
`MissionDef.id` equals the node id, and reward sectors that exist on the map.
`CampaignService.take_last_flipped()` returns, once, the sectors the last applied result
turned Blue; the map blends them from Red to Blue and cross-fades the front line.
Since M5-08 `apply_mission_result(result, sectors, unlocks)` also adds `RewardDef.unlocks` (AircraftDef
ids, at most 3) to `unlocked_aircraft` on the first success only, in the same save commit;
`take_last_unlocked()` and `take_first_completion()` report it once, and the map opens the
act-complete screen when `CampaignDef.act_finished_by(id)` names an act (`CampaignActDef.finale`,
validated to be a mission of that act).
`src/ui/campaign/campaign_map.tscn` reads the session from the scene parameters (else it
opens `general/last_slot`, slot 1 when none). Briefing Back, pause Quit and results Continue return to the map when a
session is present (`CampaignMap.exit_path/exit_params`), else to the main menu.
The act-complete screen of the last act (M7-05, `campaign.act(n + 1) == null`) leads to the credits
(`src/ui/campaign/credits.tscn`, `CreditsScreen`: epilogue and scrolling roll, then the main menu).
Only runtime copies change. The debug overlay shows the effective stats.

**Save slots (M5-01).** The SaveService autoload accepts slot numbers 1–3. Pass a nonempty
JSON-compatible campaign dictionary in SaveData. Version 1 placed campaign fields next to
`schema_version`. Version 2 nests them under `campaign`. Migration takes place in memory and
the next explicit save keeps the previous file as the backup. JSON numbers load as floats.
Callers must validate campaign rules and convert integer fields before applying them.
A null load exposes `last_error`, including ERR_UNAVAILABLE for newer schemas. Check
`recovered` after a successful load to detect backup recovery. Writes are synchronous,
single-writer, with flush, readback and same-directory rename. Godot FileAccess exposes
no explicit fsync, so power-loss durability depends on the platform.

**Loadouts and unlocks (M4-03).** `AircraftDef.loadouts: Array[LoadoutDef]` (`content/loadouts/*.tres`):
secondary weapon id + ammo and special charges (`-1` keeps the base value). `AircraftDef.with_loadout(id)` returns a
duplicated definition with the loadout applied (or the definition itself when the id is empty/unknown), so content
resources are never mutated. `AircraftUnlocks` (`src/campaign/`) applies the campaign roster: tier ≤ 1 is always unlocked, higher tiers come from the `unlocked_aircraft` scene param.

## 5. Scene structure of a mission

```
MissionRoot (Node3D, mission_root.gd)
├── World (map.tscn instance: terrain, props, nav lanes, capture points)
├── Units (spawned aircraft + ground units)
├── Projectiles (pool)
├── CameraRig
├── MissionDirector
└── HUD (CanvasLayer)
```

Implementation (M3-06): `src/mission/mission_sandbox.tscn` inherits the flight sandbox
(`FlightSandbox`: map, player `Aircraft`, `ProjectilePool`, `MissilePool`, `CombatSession`, `CombatFx`,
`ThreatAudio`, `CameraRig`) and adds `MissionController` and `MissionHud`. The controller takes the
mission from `SceneRouter.current_params["mission"]` (path or MissionDef) or its export, swaps in the
mission's map before the sandbox is ready, creates and prewarms the `Spawner` (units are children of
the sandbox), places the player on `spawn_blue_player` (marker heading and band), starts the session
with `player_lives`, and runs a `MissionDirector` (physics priority 200, after units and pools) on a
`SceneMissionWorld`. Signals: `mission_ready`, `mission_finished(result)`.

## 6. Failure modes and handling

| Failure | Detection | Handling |
|---------|-----------|----------|
| Save file corrupt / partial | JSON parse error, schema check | Load `.bak`, else new save + user notice; never crash |
| Content error (missing ref in `.tres`) | `validate_content` in CI; runtime `assert` in debug | Fail CI; in release log + skip broken spawn group |
| Frame-time spike on low-end | Perf overlay, frame-time histogram | Dynamic quality step-down (tier controller) |
| Vulkan unavailable | Engine fallback | Compatibility renderer; quality tier forced ≤ MEDIUM |
| Only a software Vulkan driver (Linux, lavapipe) | `RendererFallback` in the boot scene: Vulkan device of type CPU | The game starts again with the Compatibility renderer (M8-81); the desktop entry and the Flatpak launcher hide the driver beforehand. A renderer given on the command line is kept |
| App backgrounded mid-mission (mobile) | `NOTIFICATION_APPLICATION_PAUSED` / `FOCUS_OUT` | `PauseMenu.auto_pause()` opens the pause menu (GameClock paused, mission state kept in memory; returning lands in the menu, never in combat); `AudioDirector` mutes Master until `NOTIFICATION_APPLICATION_RESUMED`. Campaign progress is only written at mission end (atomic save), so if the OS kills the app in the background, the mission in progress is lost but the campaign file is never corrupted (M6-07) |
| Thermal throttling | Frame time trend | Optional 30 fps cap, quality step-down |

## 7. Observability

- Debug overlay (autoload `DebugOverlay`, `src/ui/debug/`; F3 / 3-finger tap on empty screen, debug builds only — it frees itself without the `debug` feature tag, checked by `tools/export_linux.sh`): FPS, frame time p50/p95 over 300 frames, draw calls, primitives, nodes, physics/process time, player speed/heading/band; active projectiles and AI count join with M2/M4.
- `EventLog` dump to `user://logs/` on crash/assert in debug builds.
- No network telemetry in MVP (privacy, store compliance). Crash reporting is a separate decision at M8.
