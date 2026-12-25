# 04 — Aircraft, Weapons and Ground Units

All numbers are **balance baseline v0** for the prototype. They live in `content/**/*.tres`, never
in code. Units: speed m/s (world units = metres), turn rate deg/s, HP abstract.

## 1. Aircraft (Blue T1 baseline; Red = mirrored ±15 % per doctrine)

| Stat | Scout | Fighter | Bomber |
|------|-------|---------|--------|
| Min / cruise / max speed | 60 / 95 / 140 | 50 / 80 / 120 | 40 / 60 / 85 |
| Max turn rate (at cruise) | 95 | 110 | 55 |
| HP / armor | 60 / 0 | 100 / 2 | 220 / 5 |
| Primary | Light MG (6 dmg, 12 rps, 600 m) | Twin MG (8 dmg, 14 rps, 650 m) | Twin MG (or four guns, 20 rps) + rear turret auto (6 dmg, 8 rps, 500 m, 120° arc) |
| Secondary | — | IR missiles ×4 (60 dmg, lock 1.2 s, ±1 band) | Bombs ×8 (120 dmg, 25 m radius, LOW/MID only) |
| Special | Recon Camera (hold 1.5 s within 250 m), Mark (cd 12 s) | Flares ×3 (break lock) | Bomb sight (ground impact preview) |
| Radar range | 1,200 m | 800 m | 600 m |
| Band change time (AI) | 0.9 s | 1.1 s | 1.6 s |
| Climb / dive rate (stick, M8-10) | 105 m/s | 90 m/s | 60 m/s |
| Loop radius (M8-10; at any speed, keeps 75 % of it) | 36 m | 32 m | 34 m |
| Barrel roll (M8-12): duration / radius / shift sideways | 1.2 s / 6 m / 24 m | 1.3 s / 7 m / 22 m | 1.9 s / 8 m / 16 m |

**Blue T1 biplane "Skylark" (M8-29, `blue_biplane_t1`):** a second tier-1 fighter the player can pick in the hangar
instead of the Lancer, in every fighter mission of Acts I and II after the tutorial. Slower and lighter, but it turns
tighter: speed 40 / 70 / 105, turn rate 140, HP 85, armour 1, loop radius 26 m, radar 700 m; same guns, missiles and
loadouts. It shares the upgrades of the Lancer (`AircraftDef.upgrade_family`), so it adds nothing to the credit curve.

**Four more tier-1 aircraft (M8-31)**, owned from the start and free to choose in every mission. None is stronger than the
aircraft whose upgrades it shares; each trades one quality for another:

| Aircraft (`id`) | Shares upgrades with | Speed min / cruise / max | Turn rate | HP / armour | Loop radius | Radar | Difference |
|---|---|---|---|---|---|---|---|
| Falcon (`blue_falcon_t1`) | Lancer | 55 / 90 / 135 | 95 | 105 / 2 | 37 m | 800 m | Fast, wide turns |
| Goshawk (`blue_goshawk_t1`) | Lancer | 48 / 78 / 115 | 125 | 92 / 2 | 29 m | 750 m | Agile, climbs well |
| Stork (`blue_stork_t1`) | Żubr-2 | 42 / 75 / 112 | 115 | 55 / 0 | 29 m | 1,300 m | Slow and steady for photographs, sees farther |
| Condor (`blue_condor_t1`) | Pelican | 36 / 54 / 75 | 42 | 290 / 6 | 38 m | 600 m | Slow and heavy: 12 bombs (heavy 16, front guns 6) |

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

**Bomber kit (M4-02):** *Bombs* (`bomb_250`, 8 per sortie): one per secondary press, at most 2/s,
only from LOW/MID (`WeaponDef.release_band_mask`); a press in HIGH is refused with HUD feedback.
A bomb keeps the bomber's ground velocity and falls with `fall_gravity` 30 m/s² (arcade), so it
lands after sqrt(2h/g) (1.4 s from LOW, 2.8 s from MID) at release point + v·t. Blast: 120 damage
at the centre, linear falloff to 0 at 25 m (distance to the target's edge), ground units only,
friendly units spared. *Bomb sight*: the HUD reticle shows that exact impact point with the blast
radius. *Rear turret* (`turret_mg`: 6 dmg, 8 rps, 500 m): automatic, engages the best hostile
aircraft within ±60° of the tail using the AI intercept solution. Bomber special = flares ×2.

**Tiers:** T2 = +10 % speed/HP + one new ability; T3 = +20 % and a signature weapon:
- Scout T3: *Decoy drone* (draws AA fire for 6 s).
- Fighter T3: *Radar missiles* (longer lock, any band).
- Bomber T3: *Guided glide bomb* (steerable after release).

**Roster (M4-08).** `content/aircraft/{blue,red}_{scout,fighter,bomber}_t{1,2,3}.tres` (18). T2/T3
scale min/cruise/max speed and HP of the faction's T1 by ×1.10 / ×1.20 (turn rate, armour and
band time unchanged). Red doctrine on T1: faster and tougher, less agile (fighter: +6 % cruise,
+15 % HP, −14 % turn; Jackal scout the same against the Blue scout); every Red/Blue stat pair stays
within ±15 % (tier rounding of integer HP may add one point). T2 "new ability" in balance v0 is a
weapon upgrade: scout T2 twin MG (instead of the light MG), fighter T2 6 IR missiles + 4 flares,
bomber T2 12 bombs ("larger bay") + rear turret; dedicated T2 abilities may replace these later.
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

**Upgrades** (per aircraft, 3 levels each, data-driven): Engine (+5 % speed/level), Armor
(+10 % HP/level), Weapons (+8 % damage/level). Costs in `economy.tres`.

## 2. Air enemies (AI-flown)

Same `AircraftDef` resources as player aircraft + `AiProfileDef` (reaction time, aim error cone,
aggression, preferred band). Difficulty presets: Recruit / Pilot / Ace.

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
| Light AA gun | 80 | Flak 10 dmg, 4 rps, 500 m | LOW, MID | Static |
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
| Flak | Ground AA | 10 | LOW/MID |
| SAM | Ground | 70 | All bands, radar-linked |
| Tank cannon | Ground | 40 vs ground | — |
