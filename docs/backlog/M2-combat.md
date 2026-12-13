# M2 — Combat Core
milestone: M2 — Combat Core
description: Teams, health and damage, guns, missiles, AA, enemy fighter AI, death and respawn in a sandbox. Exit: dogfight sandbox playable.

## [M2-01] Team, Health and DamageInfo
labels: type:feature, area:combat, prio:P0, size:S
depends: M1-03

**Scope:** Per `docs/03-architecture.md` §4.3. `Health.apply_damage(DamageInfo) -> float` (returns applied damage), armor flat reduction (min 1 damage), friendly-fire setting, `damaged` and `died(killer)` signals.

**Acceptance criteria**
- [ ] Unit tests: HP never < 0; `died` emitted exactly once even with simultaneous hits; friendly fire ignored when disabled.

## [M2-02] WeaponDef and projectile pool
labels: type:feature, area:combat, prio:P0, size:M
depends: M2-01

**Scope:** `WeaponDef` resource (damage, rate, range, speed, spread, ammo, bands it can hit). `ProjectilePool` pre-allocating N projectiles, MultiMesh or pooled nodes for tracers, swept-segment hit detection against target circles in XZ + band rule.

**Acceptance criteria**
- [ ] No `instantiate()` during firing (verified by test counting node additions).
- [ ] Fast projectile cannot tunnel through a target at max relative speed (unit test).

## [M2-03] Guns and aim assist cone
labels: type:feature, area:combat, prio:P0, size:M
depends: M2-02

**Scope:** Gun mount on aircraft, fire rate, seeded spread, lead indicator computing intercept point, optional aim assist (rotate muzzle up to N° toward target in cone) controlled by Settings, auto-fire assist.

**Acceptance criteria**
- [ ] Lead indicator math unit-tested against analytic intercept solution.
- [ ] Auto-fire triggers only with a valid target in cone.

## [M2-04] IR missiles, lock-on and flares
labels: type:feature, area:combat, prio:P0, size:M
depends: M2-02

**Scope:** Lock-on progress while target in seeker cone for `lock_time`; missile with proportional navigation in XZ, ±1 band, fuel timeout; flares break lock with `decoy_resistance` probability (seeded); lock-warning signal for target.

**Acceptance criteria**
- [ ] Missile hits a non-manoeuvring target (integration test, fixed seed).
- [ ] Flares statistically decoy at configured rate ±5 % over 1,000 seeded trials (unit test).

## [M2-05] Ground AA gun unit
labels: type:feature, area:combat, prio:P0, size:M
depends: M2-03

**Scope:** `GroundUnitDef` resource; AA turret with traverse speed, lead aim with error from difficulty; hits LOW/MID only; destroyable with debris + scorch decal.

**Acceptance criteria**
- [ ] AA cannot hit an aircraft in HIGH band (integration test).

## [M2-06] AI pilot: behaviour states and utility scoring
labels: type:feature, area:ai, prio:P0, size:L
depends: M2-03, M2-04

**Scope:** `AiInputSource` implementing `InputSource` (same flight code as player). States: Patrol, Intercept, Attack, Evade, RTB; utility scorer chooses state every 0.25 s; pursuit steering with lead; evasion when locked; band choice by `AiProfileDef`. Difficulty presets Recruit/Pilot/Ace.

**Acceptance criteria**
- [ ] AI fighter engages and damages a stationary-circling dummy within 60 s (seeded integration test).
- [ ] 12 AI fighters cost ≤ 2 ms/frame on Linux reference (profiler capture in PR).

## [M2-07] Death, explosion and respawn flow in sandbox
labels: type:feature, area:combat, prio:P0, size:S
depends: M2-01

**Scope:** Player death → explosion VFX → 2 s → respawn at spawn marker if reserve lives > 0; AI kills counted; kill feed message.

**Acceptance criteria**
- [ ] Respawn restores HP/ammo; lives decrement; game-over signal at 0 lives.

## [M2-08] Combat VFX and SFX baseline
labels: type:content, area:audio, prio:P1, size:M
depends: M2-03

**Scope:** Muzzle flash, tracers, hit sparks, explosion (GPU particles), missile smoke and contrails using Godot 4.8 native 3D trails behind a `TrailAdapter`; gun, explosion, lock-warning and engine SFX (CC0, licenses recorded).

**Acceptance criteria**
- [ ] Particles stay under budget (≤ 2,000 visible) in 12-aircraft sandbox.

## [M2-09] Dogfight sandbox scene
labels: type:feature, area:combat, prio:P0, size:S
depends: M2-05, M2-06, M2-07

**Scope:** Debug scene: player fighter vs. configurable number of AI fighters and AA guns; difficulty selector.

**Acceptance criteria**
- [ ] Playable on Linux and Android debug build; short gameplay video attached to PR.

## [M2-10] VFX library: combat effects and FxPool
labels: type:content, area:art, prio:P0, size:L
depends: M2-08

**Scope:** Final versions of FX-MUZZLE-*, FX-TRACER, FX-MSL-*, FX-FLARE, FX-HIT-*, FX-DMG-*, FX-EXP-AIR-S/M/L, FX-FLAK-BURST, FX-EXP-GND-S/M/L, FX-EXP-WATER, FX-CRASH per `docs/assets/12-vfx-animation-video.md` §1–§3, with LOW/MEDIUM/HIGH variants; `FxPool` with `play(id, transform, scale)`; scorch/crater decal pool (max 40); camera shake by distance; ENV-SHARED decals.

**Acceptance criteria**
- [ ] Gallery scene showing every effect with tier switcher (video in PR).
- [ ] 16-aircraft benchmark stays within particle budget; no `instantiate()` during combat.
- [ ] All effects render in Compatibility renderer.

## [M2-11] Core SFX library and audio buses
labels: type:content, area:audio, prio:P0, size:M
depends: M2-08

**Scope:** SFX-ENG-*, SFX-GUN-*, SFX-AA-FLAK, SFX-MSL-*, SFX-FLARE, SFX-HIT-*, SFX-EXP-*, warning tones per `docs/assets/13-audio.md` §2; bus layout and ducking per §5; `AudioDirector` with voice limit 24 and priorities; engine pitch by throttle.

**Acceptance criteria**
- [ ] Lock/missile warnings distinguishable blind (playtest note).
- [ ] No clipping in benchmark; voice count never exceeds 24 (debug overlay).
