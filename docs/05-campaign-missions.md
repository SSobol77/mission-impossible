# 05 — Campaign and Missions

## 1. Campaign structure (Blue campaign, MVP)

4 acts × 5 missions = **20 missions**, plus 1 tutorial (M00) and 4 side missions (M21-M24, M8-34). Each act has its own biome and
unlocks one aircraft tier. Campaign map shows 12 sectors; each completed mission flips 1–2 sectors.

| Act | Biome | Story beat | Unlocks |
|-----|-------|-----------|---------|
| I — Border Skies | Green hills, farmland | Red clan crosses the river; Blue holds the line | Scout T1, Fighter T1, Bomber T1 |
| II — Iron Valley | Industrial valley, rail | Blue counter-attacks Red supply chain | T2 aircraft |
| III — Ash Coast | Coastline, cliffs, port | Amphibious push, Red SAM networks | T3 Scout, T3 Fighter |
| IV — Red Citadel | Mountains, fortress | Final strike on Red HQ | T3 Bomber; ends campaign |

**Act I graph and unlock rules (M5-05, `content/campaign/blue_campaign.tres`).** M00 → M01 →
{M02, M03} → M04 → M05: M02 and M03 open together after M01, M04 needs both, M05 is the act
finale (`CampaignActDef.finale`). Tier-1 aircraft are always unlocked (`AircraftUnlocks`), so a
fresh save can fly every Act I mission; the missions introduce the roles in order (fighter in M00
and M02, scout in M01, all three in M03, bomber recommended in M04). Higher tiers come only from
`CampaignState.unlocked_aircraft`: the first success of M05 adds the three Blue T2 aircraft
(`RewardDef.unlocks`) for Act II. Checked by `tests/unit/campaign/test_campaign_def.gd`.

**Act II graph and unlock rules (M7-03).** After M05 two branches open: M06 (convoy) → M09
(airfield defence) and M07 (night recon) → M08 (steel works strike); M10 (Iron Bridge) needs M08
and M09 and is the act finale. Act II missions offer T1 and T2 aircraft; the bomber missions are
balanced for the T2 bomber that M05 unlocks (the T1 bomber can fail them, see §6). The first
success of M10 unlocks `blue_scout_t3` and `blue_fighter_t3` for Act III.

**Act III graph and unlock rules (M7-04).** M10 → M11 (coastal recon, the SAM lesson) → two
branches: M12 (beach landing) → M13 (storm interception), and M14 (harbour strike); M15 (cliffs
escort) needs M13 and M14 and is the act finale. Act III offers the T3 scout and fighter that M10
unlocks plus the T2 bomber; the first success of M15 unlocks `blue_bomber_t3` for Act IV. On the
campaign map the 16 mission nodes sit on a 5 × 5 grid (columns 0.1-0.9, rows 0.12-0.88 of the map)
so that the 112 × 80 node buttons never overlap on any of the six audited screen shapes
(`tools/probe_layout.sh`, 60/60 clean).

**Act IV graph and campaign end (M7-05).** M15 → M16 (citadel approach recon) → two branches,
M17 (mountain pass convoy) and M18 (last airfield defence); M19 (air defence grid) needs both, and
M20 (Red Citadel) is the act and campaign finale (`CampaignActDef.finale = m20`, no act 5). The 21
mission nodes use free slots of the 5 × 5 map grid. After the first M20 success the act-complete
screen offers "Credits" instead of "Continue" (`ActCompletePanel`, `next_act == null`); it opens
`src/ui/campaign/credits.tscn` (`CreditsScreen`): the epilogue (`CAMPAIGN_EPILOGUE`), then the
roll (design, code, procedural art and audio tools, OFL fonts, engine), which holds 6 s, scrolls
at 60 units/s and ends on the main menu; Skip, Back/Esc/gamepad B and the Android back gesture
leave at once.

**Side missions on the maps with hills (M8-34).** `CampaignMissionDef.optional` marks a mission beside the story: no story
mission may require it (validated), `next_mission` offers it only when no story mission is open, and it does not change
`current_act`. The four fill the last free slots of the 5 × 5 map grid and pay about half of a story mission; the economy curve
(§7) leaves them out, so they are extra money and the balance target stays.

| Mission | Map | Opens after | Type | Aircraft |
|---------|-----|-------------|------|----------|
| M21 Behind the Plateau | Green Plateau | M03 | Strike: 2 depots, flak on the rim, fuel tanks | Bomber T1, T1 fighters |
| M22 Shield of the Plateau | Green Plateau | M05, M21 | Interception: 2 bomber waves, 2 wingmen | Fighter T2, T1 fighters |
| M23 Column in Death Valley | Death Valley | M22 | Convoy hunt: 11 of 16 vehicles | T2 and T1 bomber and fighters |
| M24 Eyes in the Valley | Death Valley | M12 | Recon: 4 photo targets, radar-guided SAM | Scout T3, T2 |

Hills work as in the Dogfight: `MissionController` hands `flight_floor` to spawned aircraft (`Spawner.terrain`) and wingmen,
rounds and lines of sight use `relief`, and ground units stand at the height of the ground (convoys follow it while they drive).
`tools/gen_terrain_maps.py` generates the map scenes. All four are won by the scripted pilots in CI; M22 is an open
fight, so with other mission seeds (`PROBE_SEED`) the scripted pilot loses about half of the runs.

**Cinematics (M7-11).** Real-time cinematics (`content/cinematics/<id>.tres`, docs/assets/12 §6)
play from the campaign map, once per save slot (`CampaignState.cinematics`), by
`CinematicSchedule`: a new campaign opens with VID-INTRO and VID-ACT1; the map plays the intro of
the current act once; closing the act-complete screen plays the act outro (VID-ACT-END-n), after
which the map shows the next act's intro; after M20 the outro and VID-FINALE play before the
credits. "Cinematics" on the map panel replays every cinematic seen, in story order.

**Multi-stage missions (M7-05).** `ObjectiveDef.Role.STAGE` marks a required step that leads to the
primary objective: it gives no star, and a failed stage fails the mission like a failed primary
(`MissionDirector._check_end`, reason `PRIMARY_FAILED`). Stages chain through triggers
(`ObjectiveStateConditionDef` on the finished stage → `ActivateObjectiveActionDef` for the next
one); the primary may then start inactive. Validation: the first stage must be active at start, an
inactive primary needs stages, at most `MissionDef.MAX_STAGES` (4). The HUD prefixes stage lines
with "» ".

**Hangar stop (M7-05).** `MissionDef.swap_area_marker` (a Blue area, usually the airfield) and
`swap_land_s` (default 3 s) enable an in-flight aircraft swap: landed means inside the area, alive
and in the LOW band; after `swap_land_s` the `AircraftSwap` node (`src/mission/aircraft_swap.gd`)
offers every other aircraft the player owns, recommended ones first (M8-30, campaign upgrades applied), and
the `HangarOverlay` (`src/ui/mission/hangar_overlay.gd`) shows a Hangar button (H / gamepad Back).
The list pauses the mission; choosing swaps `Aircraft.swap_definition()` in place with full HP and
the new loadout, "Take off" resumes without a swap. The player must leave the area before the next
stop. A swap writes an `aircraft_swap` event to the replay log.

**SAM introduction (M11).** M11 is the first mission with a SAM site: a radar-linked SAM locks in
2 s, without a living radar within 1.5 km in 5 s (`SamSite.current_lock_time`). The photo targets
sit on the cliff edge 150 m seaward of each radar; the SAMs stand about 1 km inland, so the recon
pass along the coast stays at the edge of their 1 km reach. The secondary objective is the cape
radar: a radio call explains the radar link 12 s in, another when the radar is down.

## 2. Mission types (templates)

| Type | Primary objective | Best role | Key mechanic |
|------|-------------------|-----------|--------------|
| RECON | Photograph N targets | Scout | Stay in range, avoid AA, HIGH band trade-off |
| INTERCEPT | Destroy N bombers before they reach zone | Fighter | Time pressure, escorts |
| ESCORT | Keep allied bombers alive to target | Fighter | Protect asset, threat prioritisation |
| STRIKE | Destroy static target(s) | Bomber | LOW-band runs vs. AA |
| CAS (close air support) | Help ground forces capture point | Any | Ground battle shifts |
| CONVOY HUNT | Destroy trucks before they exit map | Fighter/Bomber | Moving targets |
| DEFEND | Protect base for T seconds | Fighter | Waves |
| BRIDGE | Destroy bridge | Bomber | Chokepoint, heavy AA |
| FINALE | Multi-stage (recon → strike → survive) | Player choice | Mid-mission aircraft swap at airfield |

## 3. Mission list

| ID | Act | Type | Title (working) | Notes |
|----|-----|------|-----------------|-------|
| M00 | — | Tutorial | First Flight | Controls, bands, guns, one AA gun, one drone |
| M01 | I | RECON | Eyes on the River | Scout only |
| M02 | I | INTERCEPT | Morning Raid | First Red bombers |
| M03 | I | CAS | Hold the Ford | First ground battle |
| M04 | I | STRIKE | Fuel Depot | First bomber mission |
| M05 | I | ESCORT | Bridgehead | Act I finale, AI wingmen; first success unlocks the Blue T2 aircraft |
| M06 | II | CONVOY HUNT | Rail and Road | |
| M07 | II | RECON | Factory Lights | Night variant (lighting) |
| M08 | II | STRIKE | Steel Works | Multiple targets |
| M09 | II | DEFEND | Airfield Alpha | Waves |
| M10 | II | BRIDGE | Iron Bridge | Act II finale |
| M11 | III | RECON | Radar Coast | SAM introduced |
| M12 | III | CAS | Beach Landing | Large ground battle |
| M13 | III | INTERCEPT | Storm Front | Weather (wind, reduced visibility) |
| M14 | III | STRIKE | Harbour | Ships as static targets |
| M15 | III | ESCORT | Cliffs | Act III finale |
| M16 | IV | RECON | Citadel Approach | Six sites, SAMs 1 km behind them |
| M17 | IV | CONVOY HUNT | Mountain Pass | Convoy lane to the citadel gate, tunnel gates |
| M18 | IV | DEFEND | Last Airfield | Three raids with T2/T3 bombers |
| M19 | IV | STRIKE | Air Defence Grid | Night, 4 radars + 4 SAMs |
| M20 | IV | FINALE | Red Citadel | Multi-stage, hangar swap, campaign end |

## 4. Mission data format (`content/missions/<id>/mission.tres`)

```
MissionDef
  id: StringName              # "m03"
  title_key / briefing_key    # translation keys
  map_scene: PackedScene      # content/missions/m03/map.tscn
  mission_seed: int
  allowed_aircraft: Array[AircraftDef]
  recommended_role: Role
  time_limit_s: float         # 0 = none
  player_lives: int           # reserve aircraft, default 1
  objectives: Array[ObjectiveDef]      # exactly 1 primary, 0..2 secondary, 1 bonus
  triggers: Array[TriggerDef]
  spawn_groups: Array[SpawnGroupDef]   # unit def, count, spawn marker, team, ai profile, delay
  rewards: RewardDef                   # base credits, per-star credits, sectors flipped
  weather: WeatherDef                  # start weather (M7-02), null = clear day
```

Classes: `src/data/mission/` (see `docs/03-architecture.md` §4.4). Objectives reference map places by
marker id and mission units by spawn group id; triggers combine conditions (time, area enter,
objective state, unit count) with actions (spawn group, activate objective, message, weather).

Weather (M7-02): `WeatherDef` (`src/data/weather_def.gd`) holds wind (`wind_m_s`, XZ, m/s, at most
25), `visibility_factor` (scales the map's fog distances), `radar_range_factor` (scales radar stations,
AI detection and the HUD radar), `tracer_emphasis` (tracer width multiplier) and a light override
(`light_blend` 0..1 towards the preset's sun, ambient, fog and sky colours). Presets in
`content/weather/`: `clear`, `overcast`, `rain`, `storm`, `fog`, `night`. `MissionDef.weather` sets the
start weather; `SetWeatherActionDef` (`weather` enum incl. NIGHT, or a custom `preset`) blends to a new
one over `transition_s`. At runtime `MissionWeather` (created by `MissionController`, physics priority
-50, before aircraft) owns `WeatherState.active`; gameplay reads `WeatherState.wind_now()`,
`radar_factor()` and `tracer_emphasis_now()` (all calm without a mission). Wind moves aircraft over the
ground (`FlightModel.wind`) and bombs (`BombPool.release_velocity`: carrier velocity plus
`wind * WeaponDef.wind_drift`); the bomb-sight preview uses the same function, so the preview matches
the impact (`tests/integration/combat/test_wind_bombs.gd`). Projectiles and missiles ignore wind.

Moving ground targets (M7-03): a spawn group of `TRUCK` or `TANK` units whose `patrol_marker` is a
`LanePath3D` spawns `ConvoyVehicle`s (`src/combat/convoy_vehicle.tscn`, a `StructureSite` that drives
the lane at `GroundUnitDef.move_speed`, faces its heading and is a moving LOW `CombatTarget`). A
vehicle that reaches the lane end stops there (it has escaped when the end lies in the objective's
fail area). `DestroyTargetsDef.extra_groups` adds more spawn groups to one objective: kills, the
`required` count and the fail-area count are summed over `target_group` and every extra group (M06:
two truck columns and a train count as one convoy; M09: three raid waves).

Validation rules (enforced by `tools/validate_content.gd` in CI):
1. Exactly one primary objective; bonus objective exists.
2. Every referenced marker exists in `map_scene`. Spawn, area, lane and hold references require
   compatible marker types. A hold point must intersect a selected baked lane in XZ.
3. Every trigger references existing objectives/spawn groups.
4. `allowed_aircraft` (the recommended aircraft, best first) is non-empty and `mission_seed != 0`. Camera objectives
   recommend camera-capable aircraft only. The validator checks tutorial group counts and base aircraft compatibility for fixed-band
   ground steps. It does not simulate alternate loadouts or the complete trigger graph.
5. All `*_key` exist with a non-blank text in every shipped language file `i18n/<tag>.json`.

Implementation (M3-05): `tools/content_validator.gd` (`ContentValidator`) checks every `.tres` under
`res://content`: each definition's `validate()` (MissionDef covers rules 1, 3, 4), rule 2 against the
marker ids and geometry read from the map's `PackedScene` state, rule 5 against the language files `i18n/<tag>.json` (M7-08;
every non-empty `*_key` of the file and its embedded sub-resources needs a non-empty text in every
language file). Error lines are `res://path: message (rule N)`. CLI: `tools/validate_content.gd`
(exit 1 on any error), run in CI. Each rule has a one-defect fixture in
`tests/fixtures/invalid_content/`, generated from the template by `tools/gen_invalid_fixtures.py`.

## 5. Mission authoring workflow

1. Copy `content/missions/_template/`.
2. Build map in editor using prefab markers (`SpawnMarker3D`, `AreaMarker3D`, `LanePath3D`, `CapturePoint3D`).
3. Fill `mission.tres`.
4. Run `tools/validate_content.gd`.
5. Add a mission smoke test (scripted autopilot must reach mission end without errors within time budget).

## 6. Implemented missions (M3-M7)

| ID | Content | Notes |
|----|---------|-------|
| M00 | `content/missions/m00/` | Tutorial objective (`TutorialDef`, 9 steps), target drone, final ground step at LOW, device-specific prompts. Main menu **Mission** opens it until the campaign map exists. |
| M01 | `content/missions/m01/` | Scout T1 only. `ReconTargetsDef` on 4 fords (250 m, 1.5 s, `requires_camera`): the photo timer runs only while the scout holds its special (`Aircraft.camera_active()`; since M4-01 the HUD shows the camera progress ring and the scout can Mark the AA guns). 3 AA guns next to fords 2-4, Watcher drone (bonus: shoot it down; since M4-11 it raises an alert after 15 s of spotting the scout: AA aim +25 % nearby). |
| M02 | `content/missions/m02/` | Fighter T1, 3 lives, 7 min. Six Red Bison bombers (190 HP, armour 4, no guns, max MID) leave the north edge every 18 s and fly to `area_town` (`SpawnGroupDef.patrol_marker`). Primary `DestroyTargetsDef` on the bomber group with `fail_area_marker = area_town`, `fail_count = 3`: it fails once three distinct bombers have been inside the town area, even if they are shot down there afterwards (`MissionWorld.group_entered_area`, HUD shows `n/3 over target`). Escort pair 1 at start (bonus: shoot both down), pair 2 after 90 s. |
| M03 | `content/missions/m03/` | CAS, first ground battle (M4-09). Scout, fighter or bomber T1 (hangar choice), 2 AI wingmen, 3 lives, 10 min. One ground battle lane (`lane_ford`, `battle_standard`) from the Blue staging area south-east of the river across the ford to the Red rear on the west bank; the ford capture point starts Red-owned and Red reaches it first. Primary `HoldPointDef`: Blue must own `capture_ford` for 30 s without interruption (the count restarts when the point is lost). Secondary: two AA guns on the west bank 600 m behind the ford (outside flak range of the ford itself). Bonus: one Red fighter (Pilot AI) that Red scrambles 120 s after the AA guns are destroyed (M5-06: a fixed arrival at 180 s came after the ford was usually held, so 3 stars were not reachable; the AA kill now opens the bonus). `tools/probe_mission_roles.tscn` reaches 3 stars with the scout run and succeeds with all three roles. Without the player the Red column holds the ford until the time limit. |
| M04 | `content/missions/m04/` | STRIKE, first bomber mission (M5-07). Bomber T1 (recommended) or fighter T1, 3 lives, 8 min, no wingmen. Five Red fuel tanks (`red_fuel_tank`, a `STRUCTURE` unit: 150 HP, armour 5, unarmed; spawned as `StructureSite`) in the north-west valley on the west bank. Primary `DestroyTargetsDef` on the depot group. Secondary: the AA ring, three flak guns 600 m out from the depot (beyond flak reach of the tanks themselves, covering the approaches). Bonus: the flak line, two guns on the east bank covering the river route. The mission ends with the primary, so 3 stars need both gun groups down first. Intended bomber approach: cross the ring in the HIGH band (out of flak reach) and descend to MID only for the bomb run. Rewards flip `sector_a1`. |
| M05 | `content/missions/m05/` | ESCORT, Act I finale (M5-08). Fighter T1 (recommended), scout or bomber T1, 2 AI wingmen, 3 lives, 6 min. Three Blue bombers (`blue_bomber_t1`, `red_bomber` AI profile, team Blue) take off 20 s after the start from the southern airfield and fly to `area_bridgehead` (north). Primary `EscortUnitDef`: 2 of 3 bombers reach the bridgehead (fails when two are lost). Secondary: two flak guns at the river crossing, about 370 m west of the bomber track. Bonus: Red wave 1 (2 fighters from the north-east at 20 s); wave 2 (3 fighters from the west at 45 s). Both waves hunt the nearest Blue aircraft (no patrol marker). Rewards flip `sector_b2` and `sector_b3`; the first success unlocks `blue_scout_t2`, `blue_fighter_t2` and `blue_bomber_t2` (`RewardDef.unlocks`) and completes Act I (act-complete screen). |
| M06 | `content/missions/m06/` | CONVOY HUNT, Act II (M7-03), Iron Valley. Fighter T2 (recommended), bomber T2, fighter or bomber T1, 3 lives, 8 min, overcast light without wind. Two truck columns (6 `red_truck` each, at 0 s and 110 s) drive the road lane and a train of 8 `red_supply_wagon`s (70 HP, armour 2, 13 m/s) the rail lane, both from the east edge to `area_exit_west`. Primary `DestroyTargetsDef` on `trucks_a` + extra groups `train`, `trucks_b`: 12 of the 20 vehicles; fails when 9 have reached the exit area. Secondary: 2 + 2 AA guns along the routes. Bonus: 2 Red fighters at 90 s. Rewards flip `sector_c3`. |
| M07 | `content/missions/m07/` | RECON at night (M7-03). Scout T2 or T1 only, 1 life, 8 min, `night` weather; the five targets carry work lights (OmniLights in the map). Primary `ReconTargetsDef` on the furnace, mill, sidings, rail bridge and north depot. AA at the works, yard and bridge; bonus: the Watcher. `tools/probe_mission_route.tscn` succeeds (2 stars, about 47 s, no losses). |
| M08 | `content/missions/m08/` | STRIKE (M7-03). Bomber T2 (recommended), bomber T1 or fighter T2, 3 lives, 9 min, overcast with wind. Primary: three `red_production_hall`s (420 HP, armour 8) in the steel works. Secondary: the `red_cooling_tower` (300 HP). Bonus: the SAM site north of the works (radar-linked). AA ring of three gun pairs 760 m out. Bomb runs must allow for wind drift (the scripted bomber crabs into the wind, `StrikeInputSource.wind_corrected_heading`). |
| M09 | `content/missions/m09/` | DEFEND (M7-03). Fighter T2 (recommended) or T1, 2 AI wingmen, 3 lives, 7 min. Three raid waves (3 bombers each; north at 15 s, east at 110 s, west with T2 bombers at 205 s), each with a 2-fighter escort, fly to `area_airfield`; the Blue airfield is a team-0 unit. Primary on `raid_north` + `raid_east` + `raid_west`, fails when 3 bombers have been over the airfield. Bonus: all escorts down. |
| M10 | `content/missions/m10/` | BRIDGE, Act II finale (M7-03), dusk. Bomber T2 (recommended), fighter T2, bomber or fighter T1, 2 AI wingmen, 3 lives, 9 min. The iron rail bridge over the ravine is three `red_bridge_span` units (360 HP, armour 10) on `bridge_span_1..3`; primary `DestroyTargetsDef` with `target_markers`, 2 of 3 spans. Secondary: the approach AA pair; bonus: Red wave 1 (2 fighters at 60 s); wave 2 (T2 fighters) at 150 s; flak pairs on both banks and at the depot. Rewards flip `sector_c2`; the first success unlocks the Blue T3 scout and fighter and completes Act II. |
| M11 | `content/missions/m11/` | RECON, Act III opener (M7-04), Ash Coast, clear day. Scout T3 (recommended) or T2, 2 lives, 9 min. Primary `ReconTargetsDef` on four cliff-edge targets (250 m, 1.5 s) in front of the cape, south, harbour and north radar sites. Secondary: the cape radar (`radar_down`), which slows the cape SAM's lock from 2 s to 5 s. SAMs at the cape and harbour stand 1 km inland; flak pairs south and north. Bonus: the Watcher drone. |
| M12 | `content/missions/m12/` | CAS, beach landing (M7-04). Fighter T3 (recommended), bomber T2, scout T3 or fighter T2, 2 AI wingmen, 3 lives, 10 min. Ground battle `battle_beach` on two lanes from the beach inland (Blue: 3 light tanks + truck per wave; Red: 2 heavy tanks + truck). Primary `HoldPointDef`: hold `capture_beach_exit` for 40 s. Secondary: hold `capture_dunes` for 20 s. Bonus: the three coastal bunkers (`red_coastal_bunker`, 260 HP, armour 12). Both points sit mid-lane, where the Red column wins without air support. Red T2 fighters arrive at 150 s; a swarm of 3 Hornets (M7-12) at 160 s from the east pursues the player or dives on the Blue columns (60 damage each). Rewards flip `sector_c1`. |
| M13 | `content/missions/m13/` | DEFEND in a storm (M7-04), overcast, `storm` weather (wind, short visibility). Fighter T3 or T2, 2 AI wingmen, 3 lives, 7 min. Three raids of 3 Red T2 bombers (north at 15 s, east at 110 s, south at 205 s), each with a 2-fighter escort (T3 in the south raid), fly to the Blue beachhead depot (team 0). A Static jammer drone (M7-12) leaves the east at 40 s and circles the beachhead: missile locks within 300 m of it take twice as long. Primary on all three raid groups, fails when 4 bombers have been over `area_beachhead`. Bonus: all escorts down. |
| M14 | `content/missions/m14/` | STRIKE on shipping (M7-04), dusk. Bomber T2 only (guns cannot hurt the ships' armour), 3 lives, 9 min. Four `red_cargo_ship`s (220 HP, armour 8, ships as static targets at sea level) at the harbour berths; primary `DestroyTargetsDef` with `target_markers` `ship_1..4`. Secondary: the two harbour cranes. Bonus: two `red_patrol_boat`s (`ConvoyVehicle`s on the sea lane `lane_patrol`, from 20 s). The harbour SAM covers the berths from 800-900 m inland (radar-linked); the flak pairs stand more than 500 m from every berth, so a bomber that crosses HIGH and descends only for the run is out of their reach. |
| M15 | `content/missions/m15/` | ESCORT, Act III finale (M7-04), overcast. Fighter T3 (recommended), fighter T2 or scout T3, 2 AI wingmen, 3 lives, 7 min. Three Blue T2 bombers take off at 20 s in the south-west and fly along the coast to `area_fortress` in the north; primary `EscortUnitDef`, 2 of 3 must arrive. Secondary: the cape SAM at the start of the track; the harbour SAM covers its end from inland. Bonus: Red wave 1 (3 T2 fighters from the west at 15 s); wave 2 (2 T3 fighters from the north-east at 40 s; 3 before M8-12, when guns began to need aiming in height). Rewards flip `sector_b1`; the first success unlocks `blue_bomber_t3` and completes Act III. |
| M16 | `content/missions/m16/` | RECON, Act IV opener (M7-05), Red Citadel, clear day. Scout T3 (recommended) or T2, 2 lives, 10 min. Primary `ReconTargetsDef` on six sites (250 m, 1.5 s, camera): valley road, barracks camp, fuel depot, eastern pass, western radar, citadel gate. The two SAMs stand > 1 km behind every site (as in M11); flak pairs at the camp, depot and gate. Secondary: the western radar. Bonus: the Watcher drone. Two T2 fighters at 180 s. |
| M17 | `content/missions/m17/` | CONVOY HUNT (M7-05), clear day. Bomber T3, fighter T3, bomber T2 or fighter T2, 2 AI wingmen, 3 lives, 8 min. Two convoys of 6 trucks (0 s and 100 s) drive `lane_convoy` from the east edge through the eastern pass to the citadel gate; primary: destroy 8 of 12, fails when 5 reach `area_gate`. Secondary: the two `red_tunnel_gate`s in the pass. Bonus: two T3 fighters at 90 s. A Blue recon quadcopter (M7-12) takes off with the player and circles the pass, showing trucks within 400 m on the radar; the pass flak can shoot it down. Flips `sector_h3`. |
| M18 | `content/missions/m18/` | DEFEND, the last airfield (M7-05), dusk. Fighter T3 or T2, 2 AI wingmen, 3 lives, 8 min. Raids of 3 Red bombers from the north (T2, 15 s), east (T2, 120 s) and west (T3, 225 s), each with a 2-fighter escort (the west escort flies the ace profile), to the Blue airfield; 6 Hornets (M7-12) come with the west raid and dive on the airfield; primary on all raid groups, fails when 3 bombers reach the airfield area. Secondary: the airfield stands to the end (`ProtectAssetDef`, no duration). Bonus: all escorts. |
| M19 | `content/missions/m19/` | STRIKE at night (M7-05), `night` weather. Bomber T3 (recommended), fighter T3 or bomber T2, 2 AI wingmen, 3 lives, 10 min. Primary: the four grid radars (west and east ridges, north, citadel). Secondary: the four SAM sites, each beside a radar (M7-10 removed the two citadel-gate SAMs; the map keeps their markers). Bonus: the Watcher. Two T3 night fighters at 150 s. Flips `sector_h2`. |
| M20 | `content/missions/m20/` | FINALE, Red Citadel (M7-05), dusk. Bomber T3 (recommended), scout T3 or fighter T3, 2 AI wingmen, 3 lives, 15 min, hangar stop on `area_airfield`. Stage 1 `recon`: fly over the three HQ buildings (300 m, 1.5 s, no camera needed). Stage 2 `strike` (activated by stage 1): destroy `red_hq_command`, `red_hq_comms` and `red_hq_power` on the citadel plateau. Primary `hold` (activated by stage 2, which also launches the counter-attack: 3 T2 bombers + 2 T2 fighters at once, 3 more bombers 60 s later): the airfield stands for 150 s. Secondary: the two flank SAMs (> 1 km from the HQ, no radar: the grid fell in M19, so they lock in 5 s). Bonus: the counter-attack bombers. Two T2 fighters patrol the citadel from 120 s; flak pairs stand > 500 m from the HQ. Flips `sector_h1`; completing it ends the campaign (credits). |
**Free choice of aircraft (M8-30).** `allowed_aircraft` recommends, it does not limit: the hangar offers every aircraft
the player owns (`content/campaign/player_roster.tres`: tier 1 always, higher tiers once unlocked), marks and preselects the
first owned aircraft of `allowed_aircraft`, and leaves the choice to the player. So that every mission can be won with every
type: aircraft without the scout's camera carry a camera pod that photographs by itself in range, slower than the scout
(`ReconTargetsDef.pod_rate`, 0.75); bombers have front guns and a loadout with four of them, preselected when the primary objective is to
shoot down aircraft (`MissionDef.needs_air_kills()`); wingmen fly the recommended type when the player's is not recommended.

The player's aircraft is the mission's first recommended aircraft unless the `aircraft` SceneRouter param
(hangar, M4) names another one of the roster (`MissionController.player_aircraft`, applied before the
aircraft node is ready). Completability evidence: `tools/probe_mission_route.tscn` flies a scripted,
skill-free route (`WaypointInputSource`) and must end in success; M01 at the HIGH band succeeds in
about 24 s with full HP, while the same route at MID or LOW is shot down by the AA (the intended
HIGH-band trade-off). For interception missions the probe is informational: the stock AI fighter
pilot waits halfway between the town and the bomber spawn and fights whatever it meets first, so in
M02 it ties itself up with the escorts and the bombers breach the town (`PROBE_PILOT=none` holds
neutral input). M02's win and fail paths are covered by `tests/integration/mission/test_m02_raid.gd`;
balance needs a human playtest (bombers take about 48 twin-MG hits, 4 damage each after armour).

CAS missions are checked per role by `tools/probe_mission_roles.tscn` (M4-09): each allowed aircraft
flies the mission with `StrikeInputSource`, a deterministic ground-attack pilot (guns for scout and
fighter with the default aim assist and auto fire, the scout taps Mark; bombs for the bomber, released
on the bomb sight with lead). Guns attack the AA first, the bomber the Red tanks near the ford first
(a head-on bomb run at flak is fatal at Pilot difficulty). After a pass the pilot turns towards the
own rear; flares answer incoming missiles; while a hostile aircraft is within 1.2 km the stock AI
fighter pilot flies instead (not for the bomber, which keeps bombing); wingmen are ordered to engage
ground targets and to cover while fighters are near. Result at Pilot difficulty (mission seed
20261216): fighter 194 s, scout 200 s (2 aircraft lost), bomber 214 s (2 aircraft lost), all
successful. Control runs: `PROBE_NO_WEAPONS=1` (same flying, no guns, no auto fire, no bombs) and
`PROBE_PILOT=none` in the route probe both fail, so the win comes from the player's attacks. The
margins (2 of 3 reserve lives for scout and bomber) need a human playtest.

Since M5-07 the probe's bomber crosses flak cover in the HIGH band and descends to MID only within
450 m of its target (`StrikeInputSource.transit_band` / `run_in_m`); `PROBE_PRIMARY=first|last`
orders the primary objective's sites before / after every other site. M04 at Pilot difficulty
(mission seed 20261218): default order bomber 348 s, 2 stars (2 aircraft lost), fighter 80 s, 2
stars; `PROBE_PRIMARY=first` bomber 309 s, 1 star (1 lost); `PROBE_PRIMARY=last` fighter 88 s,
**3 stars**, no losses. The bomber cannot take the gun groups with bombs inside the time limit
(`PROBE_PRIMARY=last` bomber times out): the gun groups are the fighter's job or a skilled bomb run.
M03 (with M5-06) after the transit change: fighter 194 s 2 stars, scout 200 s 3 stars (2 lost), bomber 208 s 1 star (no losses; 2 lost before).
Bomber margins and the fighter's speed against the depot need a human playtest.

For escort missions (M5-08) the role probe loiters over the first living escorted unit and counts
hostile aircraft within 1.2 km of any escorted unit as a threat. M05 at Pilot difficulty (seed
20261219): fighter 73 s 2 stars (1 lost), scout 73 s 3 stars (1 lost), bomber 73 s 2 stars (1 lost),
all successful. Control `PROBE_NO_WEAPONS=1`: fighter and scout fail (two bombers lost), the bomber
still succeeds (the Red fighters chase the player's bomber). Escort balance needs a human playtest.

**Act II probe results and playtest notes (M7-03, Pilot difficulty, `tools/probe_mission_roles.tscn`
and `probe_mission_route.tscn`; the T2 runs are CI steps):**

| Mission | Scripted result | Playtest notes (human check still open) |
|---------|-----------------|-----------------------------------------|
| M06 | Fighter T2: success in 73 s, no loss. Bomber T2 (`PROBE_PRIMARY=first`): success, 1 loss. Fighter T1 succeeds; bomber T1 runs out of lives (6 releases). | The train arrives at 40 s and the second truck column at 110 s: check that a human can switch between road and rail in time; the T1 bomber is too slow for moving targets, which is intended (Act II assumes the T2 unlock). |
| M07 | Scripted night route: success in 47 s, 2 stars, no loss. | Check that the work lights read as targets on a phone screen at night and that the AA is visible enough to avoid. |
| M08 | Bomber T2 and T1 (`first`): success, 12 releases, 1-2 losses. Fighter T2 (default order, AA first): success, 2 stars. Fighter T2 straight at the halls dies in the AA ring. | Wind drift: the scripted bomber crabs into the wind; check that a human reads the bomb-sight preview in wind. |
| M09 | Informational only (as M02): the stock AI fighter defends itself instead of chasing bombers, so the raids get through. | Needs a human run: 9 bombers in three waves, 3 may reach the airfield; tune `fail_count` or wave intervals after the playtest. |
| M10 | Bomber T2 (`first`): success, 8 releases, 3 losses. Fighter T2: success, 3 stars. Bomber T1 runs out of lives. | The finale is hard by design (4 flak pairs, 2 fighter waves); check that 2 wingmen make the T2 bomber run survivable for a human. |

**Act III probe results and playtest notes (M7-04, Pilot difficulty; the M11 route and the M12,
M14 and M15 runs listed as CI are CI steps).** Since M7-04 a control run (`PROBE_NO_WEAPONS=1`)
also gives the wingmen no orders, so it measures a player who contributes nothing; before, the
wingmen still attacked the probe's targets on command.

| Mission | Scripted result | Control (no player) | Playtest notes (human check still open) |
|---------|-----------------|---------------------|-----------------------------------------|
| M11 | Scripted route in the HIGH band (CI): success in 50 s, 2 stars, no loss; MID band: success in 40 s, 1 loss. | - | Check that the SAM lock warning and the radar radio call teach the radar link before the first SAM shot. |
| M12 | Fighter T3 (CI) 225 s 3 stars; bomber T2 (CI) 222 s 2 stars; fighter T2 217 s 3 stars; scout T3 427 s 3 stars. | Fails: Red holds both points until the time limit (front 0.0). | Check that the two lanes are readable and that a human can split time between them. |
| M13 | Informational only (as M02 and M09): fails in role and control runs. | Fails. | Needs a human run: 9 bombers in three storm raids, 4 may reach the beachhead; tune after the playtest. |
| M14 | Bomber T2 (CI, `PROBE_PRIMARY=first`): success in 147 s, 1 star, 1 loss; default order: 212 s, 2 stars. | Fails (out of lives, nothing sunk). | Check the bomb-sight over water and whether the SAM is avoidable for a human. |
| M15 | Fighter T3 (CI): success in 92 s, 3 stars, 8 kills. Fighter T2 and scout T3 fail (two bombers lost about 60 s in). | Fails with every aircraft (two bombers lost at about 59 s). | The scripted escort is weak; check with a human that the T2 fighter and the scout can win it, otherwise ease wave 2 (M8-12 took one fighter out of it). |

**Act IV probe results and playtest notes (M7-05, Pilot difficulty; the M16 route and the M17 run
are CI steps).** M7-05 also fixed the strike autopilot for glide bombs: the bombs follow the
carrier's turn input, and the probe used to turn away right after the release, steering every bomb
off target (0 kills in M14 and M17). `StrikeInputSource` now holds wings level while its glide
bombs fall (`guided_bombs_falling()`); the T3 bomber then scores 11 kills in M17. The finale's
stages and the hangar swap are covered by `tests/integration/mission/test_act_four_missions.gd`.

| Mission | Scripted result | Control (no player) | Playtest notes (human check still open) |
|---------|-----------------|---------------------|-----------------------------------------|
| M16 | Scripted route in the HIGH band (CI): success in 76 s, 1 star, no loss. | - | Check that the six sites read as a route and that the SAM warnings stay silent on the photo pass. |
| M17 | Fighter T3 (CI): success in 156 s, 2 stars, 11 kills. Bombers T3 and T2: 11 kills but 5 trucks escape. | Fails (out of lives at 70 s). | Check whether a human bomber can stop the convoy; otherwise slow the trucks or lower the requirement. |
| M18 | Informational only (as M09 and M13): the probe has no interception pilot; fails in role and control runs (raids reach the field at about 80 s). | Fails. | Needs a human run with wingmen; ease the first raid if the field falls before the second. |
| M19 | Bombers T3/T2 and fighter T3 lose all lives to the SAM grid (M7-10 with 4 SAMs: fighter T3 8 kills, bomber T3 4 kills). | Fails. | Needs a human run (#78, `docs/development/playtest_notes_m7.md`); next step if it fails: SAMs > 500 m from the radars. |
| M20 | All roles lose all lives (bomber T3: HQ destroyed, then lost to the counter-attack and the citadel patrol; 5 kills). The probe cannot use the hangar swap. | Fails. | Needs a human run of the whole finale: recon with the scout, swap to the bomber, swap to the fighter for the hold. |

## 7. Economy curve (M7-10)

Balance target (issue #78): a player can buy every upgrade by the end of Act IV only with at
least 70 % of the stars. `EconomyCurve` (`src/campaign/economy_curve.gd`) models it from the
shipped content, and `tests/integration/campaign/test_economy_curve.gd` keeps it true when
rewards or prices change.

- Cost side: every level of every track (engine, armour, weapons) of every Blue airframe the
  campaign gives the player: the tier-1 aircraft plus each `RewardDef.unlocks` entry (9 airframes).
  Aircraft that share the upgrades of another one (`upgrade_family`: the biplane, Falcon, Goshawk, Stork and Condor) are not counted.
  With `economy.tres` costs 70, 120 and 200 that is 9 x 3 x 390 = 10,530 credits.
- Income side: first completions only. Per mission: `base_credits + stars x per_star_credits +
  kills x per_kill_credits`, with stars at the star share being tested (3 stars x share) and kills
  at `expected_kill_fraction` (0.6) of the mission's Red units. Replays pay `replay_percent` (50 %)
  and are a catch-up for a player who is short of credits, so the curve leaves them out.
- `target_star_fraction` (0.7) and `expected_kill_fraction` live in `content/campaign/economy.tres`.
  `EconomyCurve.break_even_star_fraction()` must stay within 0.69 to 0.701 of the target.
- Report: `godot --headless --path . -s tools/economy_report.gd` prints the income at the end of
  each act for 50, 67, 70, 85 and 100 % of the stars. Current values: Act IV 10,535 at 70 %,
  10,356 at 67 %, 12,317 at 100 %; break-even 0.70.
- Playtest notes and the autopilot runs of the hard missions: `docs/development/playtest_notes_m7.md`.
