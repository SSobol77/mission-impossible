# M4 — Roles & Ground War
milestone: M4 — Roles & Ground War
description: Full scout, fighter and bomber kits, ground battle simulation with capture points, allied AI wingmen, Red faction aircraft. Exit: all three roles playable in a CAS test mission.

## [M4-01] Scout kit: recon camera, mark, long radar
labels: type:feature, area:combat, prio:P0, size:M
depends: M3-09

**Scope:** Final recon camera (hold 1.5 s in range, progress ring, interrupted by leaving range), Mark ability (+25 % damage taken from allies, cooldown), radar range from def.

**Acceptance criteria**
- [ ] Unit tests for camera progress reset and mark damage multiplier.

## [M4-02] Bomber kit: bombs, bomb sight, rear turret
labels: type:feature, area:combat, prio:P0, size:L
depends: M2-02

**Scope:** Ballistic bomb drop from current band with impact preview, area damage with linear falloff, bombs only from LOW/MID; automatic rear turret (120° arc) using AI aim.

**Acceptance criteria**
- [ ] Impact preview within 3 m of actual impact (integration test).
- [ ] Bombs cannot be released in HIGH band (UI feedback shown).

## [M4-03] Hangar: aircraft and loadout selection
labels: type:feature, area:ui, prio:P0, size:M
depends: M3-07

**Scope:** Pre-mission hangar showing allowed aircraft from `MissionDef`, stats bars, 3D preview turntable, loadout variants per `AircraftDef`.

**Acceptance criteria**
- [ ] Only allowed and unlocked aircraft selectable; selection passed to mission.

## [M4-04] Ground battle: lanes, capture points, ground units
labels: type:feature, area:ai, prio:P0, size:L
depends: M3-04

**Scope:** Tanks and trucks follow `LanePath3D` between `CapturePoint3D`; capture ownership 0..100 by unit presence; ground combat at 20 Hz with simple RPS rules (`docs/04-aircraft-units.md` §3); LOD and update throttling.

**Acceptance criteria**
- [ ] Without player intervention, a symmetric battle is a stalemate ±10 % after 5 min over 20 seeds (test).
- [ ] 60 ground units ≤ 1.5 ms/frame on Linux reference.

## [M4-05] SAM site and radar station
labels: type:feature, area:combat, prio:P1, size:M
depends: M2-04, M2-05

**Scope:** SAM lock time depends on linked radar station alive; radar station reveals player on enemy radar; HUD warning for SAM lock.

**Acceptance criteria**
- [ ] Destroying radar increases SAM lock time (integration test).

## [M4-06] Allied AI wingmen and simple commands
labels: type:feature, area:ai, prio:P1, size:M
depends: M2-06

**Scope:** 1–2 wingmen following formation; commands via radial button: Attack my target, Cover me, Engage ground.

**Acceptance criteria**
- [ ] Wingmen keep formation within 50 m in level flight; commands switch AI state.

## [M4-07] Red faction aircraft and ground models
labels: type:content, area:art, prio:P0, size:L
depends: M1-05

**Scope:** Low-poly Red scout, fighter, bomber; Red tank, truck, AA, SAM, radar; within budgets; shared palette texture; LOD1.

**Acceptance criteria**
- [ ] Silhouettes distinguishable from Blue at minimum zoom (greyscale screenshot check).

## [M4-08] Aircraft T1–T3 data for both factions
labels: type:content, area:combat, prio:P0, size:M
depends: M4-01, M4-02

**Scope:** 18 `AircraftDef` resources (2 factions × 3 roles × 3 tiers) per baseline; T3 signature weapons as data flags with implementations: decoy drone, radar missiles, guided glide bomb.

**Acceptance criteria**
- [ ] Content validator passes; each T3 ability has an integration test.

## [M4-09] CAS test mission (all roles)
labels: type:content, area:mission, prio:P0, size:S
depends: M4-03, M4-04

**Acceptance criteria**
- [ ] Mission completable with each of the three roles at Pilot difficulty (smoke test with role-specific autopilot or manual playtest notes).

## [M4-10] Blue aircraft roster models T1–T3
labels: type:content, area:art, prio:P0, size:L
depends: M0-10, M1-05

**Scope:** 9 Blue aircraft per `docs/assets/11-art-bible.md` §4 with LOD1, wreck chunks, damage states and animation actions per `12-vfx-animation-video.md` §5; replace placeholders.

**Acceptance criteria**
- [ ] Art review checklist (11 §10) passed per model; `check_assets.py` clean; turntable GIFs in PR.

## [M4-11] Drone models and drone behaviours
labels: type:feature, area:ai, prio:P1, size:L
depends: M2-06, M0-10

**Scope:** 6 drone models (art bible §5) and gameplay per `docs/04-aircraft-units.md` §5: Watcher alert mechanic, Hornet swarm pursuit and ground dive, Static jammer aura, Decoy lure logic, Recon quad radar reveal, target drone circuit.

**Acceptance criteria**
- [ ] Integration tests: Hornet contact damage + self-destruct; jammer doubles lock time in radius only; decoy attracts missiles at configured probability (seeded, 1,000 trials ±5 %).
- [ ] 6 Hornets ≤ 0.5 ms/frame.

## [M4-12] Weapon and munition models
labels: type:content, area:art, prio:P1, size:M
depends: M0-10

**Scope:** WP-* meshes per art bible §7 (rockets + pod, IR/radar missiles per faction, bombs, glide bomb, SAM missile), mounting sockets on aircraft (`pylon_*`, `rail_*`).

**Acceptance criteria**
- [x] Loadouts visibly change aircraft in hangar and in flight.

_Status (M4-12): `tools/gen_weapon_models.py` writes the nine WP-* meshes of art bible §7 (rocket 72 tris, pod 106,
IR missiles 144, radar missiles 144, bomb 96, glide bomb 132, SAM 168; Blue "+" fins with a cyan band, Red "x" fins
with orange). `WeaponDef.store_model_blue/red` + `max_visible_stores`; `WeaponMounts` hangs the secondary weapon
under the hangar preview and the flying aircraft as one MultiMesh (no shadows, culled at the LOD1 distance), and
hides stores as ammo is spent. Mount points come from `AircraftDef.hardpoints` (model space, mirrored) or from the
model bounds when empty, instead of `pylon_*`/`rail_*` nodes, so the user's sky_art airframes stay untouched.
Missile and bomb pools now draw the real meshes. LOW benchmark draw calls max 85 (budget 150)._
