# M5 — Campaign & Progression (Act I)
milestone: M5 — Campaign & Progression (Act I)
description: Save system, campaign state, economy, upgrades, unlocks, campaign map, and the complete Act I (M00–M05). Exit: Act I playable end to end with persistent progress.

## [M5-01] SaveService: atomic JSON, backups, schema migration
labels: type:feature, area:core, prio:P0, size:M
depends: M0-05

**Scope:** Per ADR-010. `save_slot()` writes `slot_N.json.tmp` then renames; previous file kept as `.bak.json`; `schema_version` + migration chain `migrate_v1_to_v2(...)`; 3 slots.

**Acceptance criteria**
- [ ] Unit tests: round trip; truncated file → loads backup; unknown future version → refuses and preserves file; migration test fixture v1→current.

## [M5-02] CampaignState and CampaignService
labels: type:feature, area:campaign, prio:P0, size:M
depends: M5-01, M3-03

**Scope:** State per `docs/03-architecture.md` §4.5; `apply_mission_result()`, `spend_credits()`, `unlock()`; best stars kept (replays never lower stars); credits for repeated missions reduced to 50 % (anti-grind).

**Acceptance criteria**
- [ ] Unit tests for every mutation incl. invalid operations (negative balance rejected).

## [M5-03] Economy and upgrades
labels: type:feature, area:campaign, prio:P0, size:M
depends: M5-02, M4-03

**Scope:** `economy.tres` (rewards, upgrade costs); upgrade UI in hangar (Engine, Armor, Weapons, 3 levels); upgrades applied to runtime stats via modifier layer (never mutating `.tres`).

**Acceptance criteria**
- [x] Upgraded stats visible in hangar and in-flight (debug overlay); defs on disk unchanged (test).

_Status (M5-03, run 71; re-verified 2026-12-22 on develop 42d6805): `content/campaign/economy.tres` + `EconomyDef`
(costs 70/120/200 since M7-10), hangar upgrade rows, `CampaignService.modified_aircraft` duplicates the definition.
`test_hangar.gd::test_campaign_purchases_reach_flight_without_touching_shared_content` checks the upgraded stats in
the hangar preview, in flight and in the debug overlay, and that the `.tres` files keep their SHA-256._

## [M5-04] Campaign map UI and front line
labels: type:feature, area:ui, prio:P0, size:L
depends: M5-02

**Scope:** Stylised map with 12 sectors, mission nodes (locked/available/completed with stars), front-line animation after mission, act header.

**Acceptance criteria**
- [x] Mission availability follows `CampaignDef` prerequisites; works on phone and tablet aspect ratios.

_Status (M5-04, run 72; re-verified 2026-12-22 on develop 42d6805): `test_campaign_def.gd` (prerequisites, front line,
act graphs) and `test_campaign_map.gd` (nodes follow prerequisites, sector flip animates once, phone layout beside /
tablet layout below); `tools/probe_layout.sh` covers the map on 6 screen shapes._

## [M5-05] CampaignDef for Act I and unlock rules
labels: type:content, area:campaign, prio:P0, size:S
depends: M5-04

**Acceptance criteria**
- [ ] Act I graph: M00 → M01 → {M02, M03} → M04 → M05; T1 aircraft unlock per GDD.

## [M5-06] Mission M03 — "Hold the Ford" (CAS)
labels: type:content, area:mission, prio:P0, size:M
depends: M4-04

**Acceptance criteria**
- [ ] Validates, smoke test passes, 3 stars achievable.

## [M5-07] Mission M04 — "Fuel Depot" (strike)
labels: type:content, area:mission, prio:P0, size:M
depends: M4-02

**Acceptance criteria**
- [ ] Validates, smoke test passes, 3 stars achievable.

## [M5-08] Mission M05 — "Bridgehead" (escort, Act I finale)
labels: type:content, area:mission, prio:P0, size:M
depends: M4-06

**Acceptance criteria**
- [ ] Validates, smoke test passes; act-complete screen shown and T2 unlock queued for Act II.

## [M5-09] Main menu, settings screen and continue flow
labels: type:feature, area:ui, prio:P0, size:M
depends: M5-01

**Scope:** Main menu (Continue, Campaign, Settings, Credits), save slot selection, settings tabs (Controls, Graphics, Audio, Language, Accessibility) bound to `Settings`.

**Acceptance criteria**
- [ ] All settings persist across restarts; Continue resumes last campaign map state.

## [M5-10] Act I playtest and balance pass
labels: type:test, area:mission, prio:P1, size:M
depends: M5-06, M5-07, M5-08

**Acceptance criteria**
- [ ] ≥ 3 playtest sessions documented in `docs/playtests/`; balance changes made only in `.tres`.

## [M5-11] Border Skies biome kit and Act I maps art pass
labels: type:content, area:art, prio:P0, size:L
depends: M0-10, M5-05

**Scope:** ENV-BORDER kit (terrain material, 15+ props, dam and castle landmarks, roads, river, farms), applied to maps M00–M05 per `docs/assets/15-mission-maps.md` §3; Blue/Red depot, factory, airfield structures (GU-*-DEPOT/FACTORY/AIRFIELD).

**Acceptance criteria**
- [ ] Map acceptance checklist (15 §5) for all Act I maps; draw-call budget met on the Android Studio emulator (MEDIUM phone AVD).
