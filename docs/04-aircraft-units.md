# 04 — Aircraft, Weapons and Ground Units

All numbers are **balance baseline v0** for the prototype. They live in `content/**/*.tres`, never
in code. Units: speed m/s (world units = metres), turn rate deg/s, HP abstract.

## 1. Aircraft (Blue T1 baseline; Red = mirrored ±15 % per doctrine)

| Stat | Scout | Fighter | Bomber |
|------|-------|---------|--------|
| Min / cruise / max speed (M8-39) | 46 / 74 / 108 | 40 / 64 / 92 | 32 / 48 / 66 |
| Max turn rate (at cruise) | 96 | 110 | 56 |
| HP / armor | 60 / 0 | 100 / 2 | 220 / 5 |
| Primary | Light MG (6 dmg, 12 rps, 600 m) | Twin MG (8 dmg, 14 rps, 650 m) | Twin MG (or four guns, 20 rps) + 1 or 2 automatic turrets (6 dmg, 8 rps, 500 m, arcs below) |
| Secondary | — | IR missiles ×4 (60 dmg, lock 1.2 s, ±1 band) | Bombs ×8 (120 dmg, 25 m radius, LOW/MID only) |
| Special | Recon Camera (hold 1.5 s within 250 m), Mark (cd 12 s) | Flares ×3 (break lock) | Bomb sight (ground impact preview) |
| Radar range | 1,200 m | 800 m | 600 m |
| Band change time (AI) | 0.9 s | 1.1 s | 1.6 s |
| Climb / dive rate (stick, M8-10) | 105 m/s | 90 m/s | 60 m/s |
| Loop radius (M8-10; at any speed, keeps 75 % of it) | 36 m | 32 m | 34 m |
| Barrel roll (M8-12): duration / radius / shift sideways | 1.2 s / 6 m / 24 m | 1.3 s / 7 m / 22 m | 1.9 s / 8 m / 16 m |

**Every aircraft is different (M8-39).** The owner asked for a lower top speed for all aircraft and for real differences
between them. All speeds are about a quarter lower than before (fastest aircraft: 134 instead of 177.5 m/s), and each
aircraft has its own speed, toughness, damage and weapon stock. *Power* is `AircraftDef.power_scale`: the damage of every
weapon it carries as a share of the weapon's own damage; campaign upgrades multiply it. The hangar bars, the line
"km/h · HP · power" and the flight model read the same definition, so what the hangar shows is what flies.

| Aircraft (`id`) | Speed min / cruise / max | Turn | HP / armour | Power | Front guns | Turrets | Missiles or bombs | Flares | Radar |
|---|---|---|---|---|---|---|---|---|---|
| `blue_scout_t1` | 46 / 74 / 108 | 96 | 60 / 0 | 1 | light MG | — | — | — | 1200 m |
| `blue_scout_t2` | 50 / 80 / 116 | 94 | 68 / 0 | 0.8 | 2 MG | — | — | — | 1300 m |
| `blue_scout_t3` | 54 / 86 / 126 | 92 | 78 / 1 | 0.9 | 2 MG | — | — | — | 1400 m |
| `blue_stork_t1` | 32 / 56 / 82 | 118 | 50 / 0 | 0.9 | light MG | — | — | — | 1400 m |
| `blue_fighter_t1` | 40 / 64 / 92 | 110 | 100 / 2 | 1 | 2 MG | — | IR ×4 | 3 | 800 m |
| `blue_fighter_t2` | 42 / 68 / 98 | 107 | 118 / 2 | 1.1 | 2 MG | — | IR ×6 | 4 | 850 m |
| `blue_fighter_t3` | 46 / 73 / 107 | 104 | 135 / 3 | 1.2 | 2 MG | — | radar ×4 | 4 | 950 m |
| `blue_biplane_t1` | 30 / 53 / 76 | 142 | 85 / 1 | 0.9 | 2 MG | — | IR ×2 | 4 | 700 m |
| `blue_falcon_t1` | 44 / 72 / 106 | 90 | 115 / 3 | 1 | 6 MG | — | IR ×4 | 2 | 800 m |
| `blue_goshawk_t1` | 38 / 62 / 95 | 124 | 90 / 2 | 1.05 | 2 cannon | — | IR ×3 | 3 | 750 m |
| `blue_bomber_t1` | 32 / 48 / 66 | 56 | 220 / 5 | 1 | 2 MG | back | bombs ×14 | 2 | 600 m |
| `blue_bomber_t2` | 35 / 52 / 72 | 54 | 250 / 5 | 1.1 | 2 MG | back + belly | bombs ×18 | 2 | 600 m |
| `blue_bomber_t3` | 38 / 57 / 80 | 52 | 285 / 5 | 1.2 | 2 MG | back + belly | glide bombs ×10 | 2 | 650 m |
| `blue_condor_t1` | 28 / 43 / 58 | 42 | 460 / 7 | 1 | 2 MG | back 360° + tail | bombs ×20 | 2 | 600 m |
| `red_scout_t1` | 48 / 78 / 114 | 84 | 66 / 1 | 1 | light MG | — | — | — | 1200 m |
| `red_scout_t2` | 52 / 84 / 123 | 82 | 75 / 1 | 0.8 | 2 MG | — | — | — | 1300 m |
| `red_scout_t3` | 56 / 91 / 134 | 80 | 86 / 1 | 0.9 | 2 MG | — | — | — | 1400 m |
| `red_stork_t1` | 32 / 56 / 82 | 118 | 50 / 0 | 0.9 | light MG | — | — | — | 1400 m |
| `red_fighter_t1` | 40 / 67 / 99 | 97 | 112 / 3 | 1 | 2 MG | — | IR ×4 | 3 | 800 m |
| `red_fighter_t2` | 43 / 72 / 106 | 94 | 130 / 3 | 1 | 2 MG | — | IR ×6 | 4 | 850 m |
| `red_fighter_t3` | 47 / 78 / 116 | 91 | 148 / 3 | 1 | 2 MG | — | radar ×4 | 4 | 950 m |
| `red_biplane_t1` | 30 / 53 / 76 | 142 | 85 / 1 | 0.9 | 2 MG | — | IR ×2 | 4 | 700 m |
| `red_falcon_t1` | 44 / 72 / 107 | 90 | 115 / 3 | 1 | 6 MG | — | IR ×4 | 2 | 800 m |
| `red_goshawk_t1` | 38 / 62 / 95 | 124 | 90 / 2 | 1.05 | 2 cannon | — | IR ×3 | 3 | 750 m |
| `red_bomber_t1` | 35 / 51 / 70 | 51 | 190 / 4 | 1 | 2 MG | back | bombs ×14 | 2 | 600 m |
| `red_bomber_t2` | 38 / 55 / 77 | 49 | 215 / 4 | 1 | 2 MG | back + belly | bombs ×18 | 2 | 600 m |
| `red_bomber_t3` | 41 / 61 / 85 | 47 | 245 / 4 | 1 | 2 MG | back + belly | glide bombs ×10 | 2 | 650 m |
| `red_condor_t1` | 28 / 43 / 58 | 42 | 460 / 7 | 1 | 2 MG | back 360° + tail | bombs ×20 | 2 | 600 m |

- The Skylark (M8-29) and the four T1 aircraft of M8-31 share the upgrades of their family (`AircraftDef.upgrade_family`:
  Skylark, Falcon, Goshawk with the Lancer; Stork with the Żubr-2; Condor with the Pelican), so they add nothing to the
  credit curve. They can be chosen in every mission, and each trades one quality for another: the Skylark turns best and is
  slow with two missiles, the Falcon is fast, tough and hits hard but turns wide with two flares, the Goshawk is agile,
  the Stork is slow and sees far, the Condor is the slowest, toughest and carries the most bombs.
- **Flak (M8-42):** a gun that engages an aircraft ranges in with five rounds (`GroundUnitDef.ranging_rounds`) that pass
  15 m beside it, by turns left and right, and cannot hurt; it starts again when it lost its target. A hit takes 2.5 HP whatever
  the armour (`WeaponDef.ignores_armor`), so toughness alone decides: 20 hits for the Stork, 24 scout T1, 34 biplane, 40 fighter
  T1, 54 fighter T3, 88 bomber T1, 184 Condor.
- Slower aircraft stay longer in the fire from the ground and are caught more easily by missiles. So the flak gun fires
  3 instead of 4 rounds per second, SAM sites 0.16 instead of 0.2 missiles per second, and missiles fly 200 (IR), 215
  (radar) and 190 m/s (SAM) with one second more fuel.

**Same types for both clans (M8-54).** Blue and Red have the same 14 types: 4 scouts, 6 fighters, 4 bombers, with the same
guns, turrets, stores and flares per type. Speed, toughness and agility of the nine clan models follow the doctrine (Red faster,
less agile); the five shared models have the same values. No mission flies the five new Red definitions as enemies yet.

**Arms on the airframe (M8-53).** What the model shows is what fires, in the hangar and in flight, because both build it from the
same `AircraftDef` (`WeaponMounts`):
- `AircraftDef.arms` (`ArmsLayoutDef`, `content/arms/*.tres`, measured on each model by `tools/gen_arms_layouts.py`) holds the
  places of pylons, barrels, turrets and the bomb bay. `AircraftDef.validate()` rejects more stores than pylons and more turrets
  than mounts.
- Every missile hangs on its own pylon and disappears when it is fired. Bombers carry all bombs inside; the doors open for 1.6 s
  when one falls.
- `WeaponDef.barrels` is the number of barrels on the model, and the tracers leave them in turn. The hits are calculated from the
  middle of the aircraft as before.
- `AircraftDef.turrets` (`TurretDef`, `content/turrets/*.tres`) gives each turret an arc: back and belly 160° behind, tail 140°,
  the Condor's back turret 360°. Each has two barrels and turns to its target.

| Front gun | Damage × rate | Range | Carried by |
|---|---|---|---|
| `light_mg` | 6 × 12 | 600 m | scout T1, Stork |
| `twin_mg` | 8 × 14 | 650 m | scouts T2 and T3, fighters, Skylark, bombers |
| `six_mg` | 7 × 21 | 650 m | Falcon |
| `twin_cannon` | 14 × 7 | 600 m | Goshawk |
| `quad_mg` | 8 × 20 | 650 m | bombers with the gun loadout |

**Where the guns sit (M8-55).** The places follow real aircraft of the same kind; no gun lies on or beside a canopy
(`tests/tools/test_gen_arms_layouts.py`). `ArmsLayoutDef.Barrel` says how a barrel leaves the skin: port, blister or ball mount.

| Aircraft | Front guns | As on |
|---|---|---|
| Skylark (biplane) | two on the cowling ahead of the cockpit | first-war fighters with synchronised guns |
| T1 fighter of the Blue clans | two troughs in the engine cowling, ahead of the windscreen | [La-5](https://en.wikipedia.org/wiki/Lavochkin_La-5) |
| T1 fighter of the Red clans (Hammer) | leading edge, outside the propeller disc: the cockpit is right behind the engine | radial-engined fighters with wing guns |
| Falcon, Goshawk | three guns / one cannon per wing | P-51D, [Spitfire E wing](https://www.historyofwar.org/articles/weapons_spitfire_wings.html) |
| Jet fighters T2, T3; scouts with two guns | blisters low on the sides of the nose, below the cockpit | [MiG-15](https://en.wikipedia.org/wiki/Mikoyan-Gurevich_MiG-15) (cannon in the lower nose) |
| Scouts with one gun | one blister on the left side below the cockpit; the pusher has it low in the nose | light reconnaissance aircraft |
| Bombers, first pair | two short barrels low in the nose | [Pe-2](https://prowlerwww.airvectors.net/avpe2.html) (two fixed guns in the nose; height from the owner's photos) |
| Bombers, second pair ("Four front guns") | one blister on each side below the cockpit | [B-25 with gun packages](https://en.wikipedia.org/wiki/B-25) |
| Condor, first pair | ball mount in the middle of the glazed nose | [PZL.37 Łoś](https://en.wikipedia.org/wiki/PZL.37_%C5%81o%C5%9B), [B-24](https://www.historyofwar.org/articles/weapons_B-24H.html) |

**The Condor is a flying citadel (M8-54):** 460 HP, armour 7, a back turret that reaches every direction, a tail turret, front guns
and 20 bombs (28 at most). It pays with the lowest speed and the widest turn.

**Bomber guns and loadouts (M8-30, M8-33):** every Blue bomber has `twin_mg` in the nose (`primary_weapon_id`), so the fire
button shoots in every loadout. The "Four front guns" loadout trades half of the bombs for `quad_mg` (8 dmg, 20 rps, 650 m)
and three flares (`LoadoutDef.primary_weapon_id`), for missions whose targets fly. AI bombers under escort have the guns but
a profile with `aggression` 0, which never attacks.

**Scout kit (M4-01):** *Recon Camera*: hold special; a photo needs the mission's hold time
(`ReconTargetsDef.photo_time_s`, 1.5 s baseline) continuously within `photo_range_m` (250 m);
leaving the range, releasing the camera or dying restarts it. *Mark* (`MarkDef`,
`content/abilities/mark_scout.tres`): the special press paints the hostile closest to the nose
within ±15° and 700 m (air or ground); it takes ×1.25 raw damage (before armour) from the
scout's team for 10 s; cooldown 12 s from the press; a press with no candidate spends nothing.
One mark per scout; it ends early when the target dies or the scout is destroyed.

**Bomber kit (M4-02):** *Bombs* (`bomb_250`, 14 per sortie of a T1 bomber): one per secondary press, at most 2/s,
only from LOW/MID (`WeaponDef.release_band_mask`); a press in HIGH is refused with HUD feedback.
A bomb keeps the bomber's ground velocity and falls with `fall_gravity` 30 m/s² (arcade), so it
lands after sqrt(2h/g) (1.4 s from LOW, 2.8 s from MID) at release point + v·t. Blast: 120 damage
at the centre, linear falloff to 0 at 25 m (distance to the target's edge), ground units only,
friendly units spared. *Bomb sight*: the HUD reticle shows that exact impact point with the blast
radius. *Rear turret* (`turret_mg`: 6 dmg, 8 rps, 500 m): automatic, engages the best hostile
aircraft within ±80° of its middle direction (behind) using the AI intercept solution; the arcs are in `content/turrets`. Bomber special = flares ×2.

**Tiers (M8-39):** a higher tier is 6-9 % faster and 13-20 % tougher, turns a little wider and sees farther;
T3 also has a signature weapon:
- Scout T3: *Decoy drone* (draws AA fire for 6 s).
- Fighter T3: *Radar missiles* (longer lock, any band).
- Bomber T3: *Guided glide bomb* (steerable after release).

**Roster (M4-08).** `content/aircraft/{blue,red}_{scout,fighter,bomber}_t{1,2,3}.tres` (18). T2/T3
have their own values (table above). Red doctrine: faster and tougher, less agile; every Red/Blue pair stays within
±16 %. T2 "new ability" in balance v0 is a
weapon upgrade: scout T2 twin MG (instead of the light MG), fighter T2 6 IR missiles + 4 flares,
bomber T2 18 bombs ("larger bay") + rear turret; dedicated T2 abilities may replace these later.
T3 signature weapons:
- *Decoy drone* (`DecoyDef`, `content/abilities/decoy_scout*.tres`; scouts have no secondary
  weapon, so the secondary press launches it): 2 per sortie, 1 s cooldown, flies straight on at
  90 % of the scout's speed in its band for 6 s, 30 HP. Enemy AA guns and SAM sites switch to the
  nearest decoy in range (`GroundSite.nearest_decoy`) and stay on it while it flies; missiles
  already guiding keep their target.
- *Radar missile* (`radar_missile`): lock 2.0 s (IR 1.2 s), `band_reach` any, 1,500 m, 70 damage,
  flare resistance 0.8.
- *Guided glide bomb* (`glide_bomb`, `WeaponDef.guided`): 160 damage, 25 m blast, falls at 12 m/s²
  and may be released from any band; after release the carrier's turn input pushes it sideways
  (`steer_accel` 25 m/s², up to 30 m/s), about ±190 m from HIGH. The bomb sight shows the
  unsteered impact.
Tests: `tests/integration/content/test_aircraft_roster.gd`, `tests/integration/combat/test_t3_signature_weapons.gd`.

**Upgrades** (per aircraft, 3 levels each, data-driven): Engine (+4 m/s/level), Armor
(+15 HP/level), Weapons (+10 % damage/level). Costs in `economy.tres`.

## 2. Air enemies (AI-flown)

Same `AircraftDef` resources as player aircraft + `AiProfileDef` (reaction time, aim error cone,
aggression, preferred band). Difficulty presets: Recruit / Pilot / Ace.

**Handicap of the enemy (M8-43).** The definitions of both sides stay comparable, because people fly either of them (duel,
Dogfight). An aircraft that an AI flies against the player uses a copy with 85 % of the speeds and 65 % of the firepower
(`content/ai/tuning/enemy_aircraft.tres`, `AiTuningDef`), e.g. Red fighters reach 84 / 90 / 99 m/s against 92 / 98 / 107 m/s of
the Lancer. The aim error of the presets is 9 / 5.5 / 2.5° (before 7 / 3.5 / 1.2°). Watcher and Hornet drones get the same factors.
Wingmen fly as fast as the player with 65 % of the firepower (`content/ai/tuning/wingman.tres`), or they would win M13 and M18 alone.

**Gunners (M8-54).** Since the Red bombers carry the same turrets as the Blue ones, the gunners of an enemy AI hit with 60 % of the
firepower that is left (`AiTuningDef.turret_factor`). Without it a T1 fighter lost M09 with four of four seeds; with it, it won four of four.

**Radar first (M8-43).** An enemy pilot fires guns and missiles at the player only after 1.5 s (`AiProfileDef.radar_warning_s`) as a
dot on the player's radar and from inside 80 % of its range (`CombatTarget.FAIR_RADAR_SHARE`), shortened by the weather like the
radar itself. Rear turrets keep to the same distance. Before, IR (1,100 m) and radar missiles (1,500 m) outranged the radar of
every fighter and bomber. SAM sites are not aircraft: they announce themselves with the lock warning. Wingmen and other AI
aircraft get no such warning.

**Allied wingmen (M4-06).** `MissionDef.wingmen` (0–2) Blue aircraft of the player's type, flown by
`AiInputSource` in wingman mode (`follow(leader, offset)`, profile `content/ai/wingman.tres`) and owned by
`WingmanSquad` (`src/mission/wingman_squad.gd`). FORMATION replaces PATROL: slot right-behind /
left-behind at `formation_spacing_m` (45 m); steering aims `FORMATION_LOOKAHEAD_S` of leader travel
ahead of the slot, throttle corrects the along-track error around the leader's speed
(`formation_speed_gain`), band follows the leader (level flight: worst slot error ≈ 1.3 m in
`tests/integration/ai/test_wingmen.gd`, budget 50 m). Commands (`WingmanSquad.command_all`):
COVER (engage hostile aircraft within `cover_radius_m` of the leader), ATTACK_TARGET (the leader's
missile lock, else the hostile unit nearest the nose within 30° / 1,500 m; air → INTERCEPT/ATTACK,
ground → GROUND_ATTACK; falls back to COVER when the target dies or none exists) and ENGAGE_GROUND
(strafing runs at LOW on hostile ground units within `ground_search_radius_m` of the leader). EVADE
and RTB keep their priority. Aircraft machine guns (`twin_mg`, `light_mg`) hit ground units from LOW
(`hits_ground`, band reach 0), so HIGH and MID cannot strafe.

## 3. Ground units

| Unit | HP | Weapon | Hits bands | Notes |
|------|----|--------|------------|-------|
| Light AA gun | 80 | Flak 2.5 dmg, 3 rps, 500 m | LOW, MID | Static |
| SAM site | 150 | Missile 70 dmg, lock 2 s, 1,000 m | all | Needs radar station alive for lock < 2 s |
| Radar station | 120 | — | — | Reveals player on enemy radar; boosts SAM |
| Light tank (Blue) / Heavy tank (Red) | 140 / 220 | vs ground | — | Follows lanes, fights at capture points |
| Supply truck | 40 | — | — | Convoys; destroying them slows enemy reinforcements |
| Bridge | 400 | — | — | Destructible chokepoint, bombs only |
| Factory / Depot | 600 | — | — | Strike targets |
| Fuel tank (Red depot) | 150, armour 5 | — | — | `STRUCTURE`, strike target of M04 (5 per depot); bombs 115 dmg after armour, twin MG 3 |
| Supply wagon (Red train) | 70, armour 2 | — | — | `TRUCK` convoy unit of M06 (train of 8 on the rail lane, 13 m/s), M7-03 |
| Bridge span (Red, M10) | 360, armour 10 | — | — | `STRUCTURE`, one of 3 through-truss spans of the iron rail bridge; 2 must fall |
| Production hall / cooling tower (Red steel works, M08) | 420, armour 8 / 300, armour 5 | — | — | `STRUCTURE` strike targets (3 halls primary, tower secondary) |
| Cargo ship (Red harbour, M14) | 220, armour 8 | — | — | `STRUCTURE` at sea level, 66 m; twin MG does the minimum damage, bombs 112: a bomber target (4 per harbour) |
| Patrol boat (Red, M14) | 90, armour 3 | — | — | `TRUCK` convoy unit on a sea lane (9 m/s, `ConvoyVehicle`) |
| Harbour crane (Red, M14) | 220, armour 4 | — | — | `STRUCTURE`, secondary strike target |
| Coastal bunker (Red, M12) | 260, armour 12 | — | — | `STRUCTURE` on the beach dunes; bombs or the T3 fighter's radar missiles |
| Tunnel gate (Red, M17) | 240, armour 6 | — | — | `STRUCTURE` in the mountain pass, secondary target; bombs or radar missiles |
| HQ command block (Red, M20) | 320, armour 6 | — | — | `STRUCTURE` on the citadel plateau, finale stage 2 |
| HQ comms mast (Red, M20) | 200, armour 4 | — | — | `STRUCTURE`, finale stage 2 |
| HQ power hall (Red, M20) | 260, armour 5 | — | — | `STRUCTURE`, finale stage 2 |
| Airfield | 800 | — | — | Spawns enemy fighters until destroyed/disabled |
| HQ | 1,000 | Light AA | LOW, MID | Act finale targets |

Ground battle model: capture points with signed control from -100 (Red) to +100 (Blue), lanes between them, simple
rock-paper-scissors (tanks > trucks, AA > low aircraft, aircraft > tanks). Ground units are
lower fidelity than aircraft: updated at 20 Hz, pooled, LOD'd.

**Implementation (M4-05).** Static ground sites share `GroundSite` (`src/combat/ground_site.gd`: Health,
LOW ground CombatTarget, pooling, rubble swap, turret slew); `AaGun`, `SamSite` and `RadarStation` extend
it and the Spawner places all three from spawn groups (`content/units/red_sam_site.tres`,
`red_radar.tres`, weapon `sam_missile`). `SamSite` locks the nearest hostile aircraft within the
missile range in any band: `lock_time_s` (2 s) while a living Red `RadarStation` is within
`radar_link_range_m` (1,500 m), else `lock_time_without_radar_s` (5 s); a lock holds
`CombatTarget.sam_locks` (HUD "SAM LOCK", lock tone) and missiles launch every `fire_interval()` after
`reaction_time`. `RadarStation` sweeps every 0.25 s and marks hostile aircraft within `radar_range_m`
(1,800 m) as revealed to its team (`CombatTarget.radar_tracks`); AI pilots of that team detect revealed
targets at `AiProfileDef.radar_reveal_factor` (2×) their radar range. Evidence:
`tests/integration/combat/test_sam_radar.gd` (lock 2 s with radar → 5 s after the radar is destroyed).

**Implementation (M4-04).** `GroundBattle` (`src/mission/ground/ground_battle.gd`) runs the lane battle
of a mission with `MissionDef.ground_battle` (`content/ground/*.tres`, `GroundBattleDef`) on the lanes
listed in `MissionDef.ground_lanes`. Blue advances from the lane start, Red from the lane end; waves of
`blue_wave` / `red_wave` spawn every `wave_interval_s` per lane up to `max_units_per_side` (pooled slots,
each with a Health and a LOW-band ground CombatTarget registered in the projectile pool, so aircraft
guns (from LOW, M4-06) and bombs hit them). Per 20 Hz tick each unit keeps or re-acquires (staggered,
`retarget_interval_s`) the nearest enemy within `ground_range_m` and fires `ground_damage` every
`ground_fire_interval_s` with `ground_accuracy`; tanks deal `tank_vs_truck_multiplier` (2×) to trucks;
damage of a tick is applied after all units chose their shots (no first-mover bias). Without an enemy
a unit holds inside any point of its lane its side does not fully own, else moves on at `move_speed`.
Binding and capture use the actual XZ radius. Movement stops at the closest lane position
if one tick would skip a narrow intersection.
Capture: control in [-100, 100] moves by `100 / capture_time_s × min(weight, max_capture_weight)` per
second when only one side is present (trucks weigh 2, tanks 1); contested points do not change. A
destroyed truck delays its side's next wave by `truck_loss_delay_s`. `GroundBattleView` draws one
MultiMesh per side and kind (the `GroundUnitDef.model` of that side's first unit of the kind, baked into one mesh; box hull without a model), interpolated between ticks, culled beyond
`draw_distance_m`. Evidence: a symmetric battle (same wave both sides, 2 lanes × 3 points) keeps the
time-averaged front within 0.5 ± 0.10 for 20 seeds over 5 min (`tests/unit/mission/test_ground_battle.gd`);
the standard asymmetric content (3 light tanks + truck vs 2 heavy tanks + truck) averages ≈ 0.54
(slight Blue edge); `tools/probe_ground_battle.tscn`: 60 units, ≈ 0.25 ms per tick frame on the CI Xeon.

## 4. Weapons implementation rules

- Guns: pooled fast projectiles with real travel time (not hitscan), so lead aiming matters and
  tracers are honest. Spread from `WeaponDef.spread_deg`, seeded RNG.
- A pilot's guns fire along the flight path (M8-12): climb or dive to aim up or down, dive to hit ground targets.
  Aim assist bends a shot by at most 6–7°. An aircraft is hit within 8 m + its radius in height. Guns of AI
  aircraft and turrets swing up to 35° up or down toward the target. AA guns keep the band rules.
- Missiles: pooled, proportional-navigation steering in 2D + band match, fuel time, can be
  decoyed by flares (per missile, P(decoyed) = 1 − `WeaponDef.decoy_resistance`; IR missile baseline
  0.3 → 70 % per flare). IR missile v0: 240 m/s, 90°/s max turn, N = 3.5, 5 s motor, 20° seeker.
- Bombs: ballistic on Y only (band height → ground), impact area damage with falloff.
- All damage goes through `Health.apply_damage(DamageInfo)`.

## 5. Drones (gameplay baseline v0)

Visual specs: `docs/assets/11-art-bible.md` §5. Drones use `AircraftDef` with `is_drone = true`
(no player control, simplified AI, collision radius scaled), pooled in groups.

| Drone | HP | Speed (m/s) | Bands | Behaviour | Counter |
|-------|----|-------------|-------|-----------|---------|
| Target drone (neutral) | 20 | 40 | MID | Fixed circuit | Guns |
| Watcher (Red recon) | 40 | 55 | HIGH | Orbits, reports player position; within 15 s alerts AA/fighters (+25 % enemy accuracy in area) | Shoot down fast; scout radar shows it early |
| Hornet (Red kamikaze) | 15 | 90 | LOW, MID | Swarm of 3–6, pursuit; on contact 25 dmg and self-destructs; can also dive on Blue ground units (60 dmg) | Guns with aim assist, flares do nothing, outrun at max speed, change band |
| Static (Red jammer) | 60 | 35 | MID | Within 300 m: missile lock time ×2, radar shows noise | Guns; priority target |
| Decoy (Blue, Scout T3 ability) | 10 | 70 | player's band | Lives 6 s, attracts AA, SAM and IR missiles with 80 % probability | — |
| Recon quad (Blue ally) | 30 | 25 | LOW | Reveals ground units within 400 m on radar | Protect objective in some missions |

Implementation (M4-11): behaviour values live in a `DroneDef` sub-resource of each drone's
`content/units/drones/*.tres` (`AircraftDef.drone`). `DroneBrain` (src/combat) runs per drone after
its flight step: the Watcher's alert timer (hostile aircraft within `spot_radius_m` for 15 s in a
row; AA guns and AI pilots of its team within `alert_radius_m` divide their aim error by 1.25 until
it dies) and the Hornet's contact test (same band: 25 damage; from LOW over a hostile ground unit:
60; then it destroys itself without kill credit). Jammer and recon effects are passive queries over
the target registry (`DroneEffects`): seekers within 300 m of a hostile Static lock at 2× the lock
time and the player's radar shows noise and half its reach; ground units within 400 m of an allied
recon quad show on the radar at any range. Hornets fly `DroneInputSource` (nearest hostile
aircraft within 1,500 m, else a ground unit within 800 m, else an orbit), assigned by the Spawner.
The decoy's missile lure is `DecoyDef.missile_lure_chance` (0.8), rolled per guiding missile at
launch on the seeded `decoy_lure` stream. Cost: `tools/probe_hornets.tscn` (6 Hornets ≤ 0.5 ms/frame). Campaign use (M7-12): Hornets in M12 (3) and M18 (6), the Static jammer in M13, the recon quad in M17 (`docs/05-campaign-missions.md`); AI profiles `content/ai/red_drone.tres` (Static; Hornets ignore it) and `blue_recon.tres`.

## 6. Weapon list (all)

| Weapon | User | Damage | Notes |
|--------|------|--------|-------|
| Light MG / Twin MG / Turret MG | Scout / Fighter / Bomber | 6 / 8 / 6 per round | Pooled projectiles |
| Unguided rockets (pod of 7) | Fighter alt loadout (T2+), CAS | 35 each, 6 m splash | Ground targets, LOW/MID only |
| IR missile | Fighter | 60 | Lock 1.2 s, ±1 band, flares |
| Radar missile | Fighter T3 | 70 | Lock 2 s, any band, not decoyed by flares, decoy drone works |
| Free-fall bomb 250 | Bomber | 120, 25 m radius | LOW/MID only |
| Guided glide bomb | Bomber T3 | 200, 20 m radius | Steerable after release |
| Flares | Fighter (3), Bomber (2) | — | Break IR locks |
| Decoy drone | Scout T3 | — | See §5 |
| Flak | Ground AA | 2.5 (armour does not count) | LOW/MID |
| SAM | Ground | 70 | All bands, radar-linked |
| Tank cannon | Ground | 40 vs ground | — |
