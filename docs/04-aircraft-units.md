# 04 — Aircraft, Weapons and Ground Units

All numbers are **balance baseline v0** for the prototype. They live in `content/**/*.tres`, never
in code. Units: speed m/s (world units = metres), turn rate deg/s, HP abstract.

## 1. Aircraft (Blue T1 baseline; Red = mirrored ±15 % per doctrine)

| Stat | Scout | Fighter | Bomber |
|------|-------|---------|--------|
| Min / cruise / max speed | 60 / 95 / 140 | 50 / 80 / 120 | 40 / 60 / 85 |
| Max turn rate (at cruise) | 95 | 110 | 55 |
| HP / armor | 60 / 0 | 100 / 2 | 220 / 5 |
| Primary | Light MG (6 dmg, 12 rps, 600 m) | Twin MG (8 dmg, 14 rps, 650 m) | — (rear turret auto, 6 dmg, 8 rps, 500 m, 120° arc) |
| Secondary | — | IR missiles ×4 (60 dmg, lock 1.2 s, ±1 band) | Bombs ×8 (120 dmg, 25 m radius, LOW/MID only) |
| Special | Recon Camera (hold 1.5 s within 250 m), Mark (cd 12 s) | Flares ×3 (break lock) | Bomb sight (ground impact preview) |
| Radar range | 1,200 m | 800 m | 600 m |
| Band change time | 0.9 s | 1.1 s | 1.6 s |

**Tiers:** T2 = +10 % speed/HP + one new ability; T3 = +20 % and a signature weapon:
- Scout T3: *Decoy drone* (draws AA fire for 6 s).
- Fighter T3: *Radar missiles* (longer lock, any band).
- Bomber T3: *Guided glide bomb* (steerable after release).

**Upgrades** (per aircraft, 3 levels each, data-driven): Engine (+5 % speed/level), Armor
(+10 % HP/level), Weapons (+8 % damage/level). Costs in `economy.tres`.

## 2. Air enemies (AI-flown)

Same `AircraftDef` resources as player aircraft + `AiProfileDef` (reaction time, aim error cone,
aggression, preferred band). Difficulty presets: Recruit / Pilot / Ace.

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
| Airfield | 800 | — | — | Spawns enemy fighters until destroyed/disabled |
| HQ | 1,000 | Light AA | LOW, MID | Act finale targets |

Ground battle model: capture points with ownership 0..100, lanes between them, simple
rock-paper-scissors (tanks > trucks, AA > low aircraft, aircraft > tanks). Ground units are
lower fidelity than aircraft: updated at 20 Hz, pooled, LOD'd.

## 4. Weapons implementation rules

- Guns: pooled fast projectiles with real travel time (not hitscan), so lead aiming matters and
  tracers are honest. Spread from `WeaponDef.spread_deg`, seeded RNG.
- Missiles: pooled, proportional-navigation steering in 2D + band match, fuel time, can be
  decoyed by flares (probability from `WeaponDef.decoy_resistance`).
- Bombs: ballistic on Y only (band height → ground), impact area damage with falloff.
- All damage goes through `Health.apply_damage(DamageInfo)`.
