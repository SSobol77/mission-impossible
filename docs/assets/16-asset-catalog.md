# 16 — Asset Catalogue

Master list. Status values: `spec`, `placeholder`, `wip`, `review`, `approved`, `final` (see README §4).
"Needed by" = first milestone where at least a placeholder must exist; "Final by" = milestone where
final art/audio is required. Issue = backlog item that produces it.

## 1. Aircraft (18 models)

| ID range | Count | Needed by | Final by | Issue | Status |
|----------|-------|-----------|----------|-------|--------|
| AC-BLU-FTR-T1 | 1 | M1 | M4 | M1-05 (placeholder), M4-10 (final) | review (gameplay geometry) |
| AC-BLU-SCT-T1, AC-BLU-BMR-T1 | 2 | M3 / M4 | M4 | M4-10 | review (gameplay geometry) |
| AC-BLU-*-T2, AC-BLU-*-T3 | 6 | M4 | M7 | M4-10 | review (gameplay geometry) |
| AC-RED-*-T1..T3 | 9 | M2 (fighter), M3 (bomber) | M4 | M4-07 | review (gameplay geometry) |

## 2. Drones (6)

| ID | Needed by | Final by | Issue | Status |
|----|-----------|----------|-------|--------|
| DR-NEU-TGT | M3 (tutorial) | M5 | M4-11 | placeholder (`tools/gen_placeholder_models.py`, M3-08) |
| DR-RED-RECON (Watcher) | M3 (M01) | M5 | M4-11 | spec |
| DR-RED-KAMI (Hornet) | M7 (M06) | M7 | M4-11 | spec |
| DR-RED-JAM (Static) | M7 (M11) | M7 | M4-11 | spec |
| DR-BLU-DECOY | M4 (Scout T3) | M7 | M4-11 | placeholder (target-drone airframe in Blue, M4-08); Red decoys reuse the Watcher |
| DR-BLU-RECON | M7 | M7 | M4-11 | spec |

## 3. Ground units and structures (~26)

| ID group | Count | Needed by | Final by | Issue | Status |
|----------|-------|-----------|----------|-------|--------|
| GU-RED-AA | 1 | M2 | M4 | M2-05 (placeholder), M4-07 | spec |
| GU-*-TANK, GU-*-APC, GU-*-TRUCK | 6 | M4 | M5 | M4-07 | placeholder: Red/Blue tank and truck (+ destroyed) generated, M4-07; Red APC generated, M8-59, Blue APC spec |
| GU-RED-SAM, GU-*-RADAR, GU-BLU-AA | 4 | M4 | M7 | M4-07 | placeholder: GU-RED-SAM (4-tube box) and GU-RED-RADAR generated; Blue spec |
| GU-NEU-BRIDGE-ROAD/RAIL | 2 | M5 (M05) / M7 (M10) | M7 | M7-01, M7-03 | rail: placeholder `gu_red_bridge_span` (+ destroyed, one 50 m truss span, 3 per bridge) and the pier landmark `env_neu_iron_bridge_piers` (`tools/gen_iron_valley_maps.py`, M7-03); road: spec |
| GU-RED-WAGON, GU-RED-COOLING-TOWER | 2 | M7 (M06, M08) | M7 | M7-03 | placeholder + destroyed (`tools/gen_iron_valley_maps.py`) |
| GU-*-DEPOT, GU-*-FACTORY, GU-*-AIRFIELD | 6 | M5 | M7 | M5-11, M7-01 | placeholder: all six + destroyed variants generated (`tools/gen_border_kit.py`, M5-11), `content/units/{blue,red}_{depot,factory,airfield}.tres` (STRUCTURE); factory chimney is its own part |
| GU-NEU-SHIP-CARGO/PATROL | 2 | M7 | M7 | M7-01, M7-04 | placeholder `gu_red_cargo_ship` (66 m) and `gu_red_patrol_boat` (22 m), each + `_destroyed`, plus `gu_red_harbour_crane` and `gu_red_coastal_bunker` (+ destroyed) from `tools/gen_ash_coast_maps.py` (M7-04); hulls hide their draft below the sea floor clamp |
| GU-RED-HQ (Citadel) | 1 | M7 | M7 | M7-01, M7-05 | placeholder HQ parts `gu_red_hq_command`, `gu_red_hq_comms`, `gu_red_hq_power` and `gu_red_tunnel_gate` (each + `_destroyed`) from `tools/gen_red_citadel_maps.py` (M7-05); the citadel landmark itself is the user's `env_neu_citadel.glb` (tools/sky_art.py), placed at scale 2 and never rewritten |
| Wreck / rubble variants | ~10 | with parent | with parent | parent issue | spec |

## 4. Weapons / munitions (10)

WP-NEU-ROCKET, WP-BLU/RED-MSL-IR, WP-BLU/RED-MSL-RDR, WP-NEU-BOMB-250, WP-BLU-BOMB-GLIDE,
WP-RED-SAM-MSL (+ tracer/particle-only items). Needed by M2 (missiles), M4 (bombs), M7 (T3).
Issue: M4-12. Status: spec.

## 5. Environment

| ID | Content | Needed by | Final by | Issue |
|----|---------|-----------|----------|-------|
| ENV-TEST | Test map kit | M1 | — | M1-07 |
| ENV-BORDER | Border Skies kit: 16 props, road network with the southern runway, castle hill, church, gated bridge (intact/ruined), gas holder; dam from `tools/sky_art.py` (`tools/gen_border_kit.py`, M5-11) | M3 | M5 | M5-11 |
| ENV-IRON, ENV-ASH, ENV-CITADEL | Biome kits | M7 | M7 | M7-01 |
| ENV-SHARED | Sky presets, clouds, water shader, decals (scorch, crater, foam) | M2 | M6 | M2-10 |

## 6. VFX (~35 effects)

FX-MUZZLE-*, FX-TRACER, FX-MSL-*, FX-FLARE, FX-HIT-*, FX-DMG-*, FX-EXP-AIR-S/M/L, FX-FLAK-BURST,
FX-EXP-GND-S/M/L, FX-EXP-WATER, FX-EXP-BRIDGE, FX-CRASH, ambient FX (12 §4).
Core combat set needed by M2 (M2-08 placeholder, M2-10 final library); ambient by M7.

## 7. Audio (~110 SFX files, 7 music tracks × 4 stems, ~300 voice lines PL+EN)

| Group | Needed by | Final by | Issue |
|-------|-----------|----------|-------|
| Engines, guns, hits, explosions, warnings | M2 | M6 | M2-08 (placeholder), M2-11 (final) |
| UI SFX | M3 | M5 | M3-12 |
| Ambience | M5 | M7 | M7-06 |
| Music menu + Act I | M5 | M5 | M7-06 (earliest track in M5) |
| Music Acts II–IV, finale | M7 | M7 | M7-06 |
| Voice PL + EN | M7 | M7 | M7-07 |

## 8. UI

| Group | Needed by | Final by | Issue |
|-------|-----------|----------|-------|
| Theme, fonts, HUD components | M3 | M6 | M3-12 |
| Icon set (~45 icons) | M3 | M7 | M3-12 |
| Campaign map art | M5 | M7 | M5-04 |
| App icons, store art | M8 | M8 | M8-03, M8-05 |

## 9. Cinematics

VID-INTRO, VID-ACT1..4, VID-ACT-END-1..4, VID-FINALE (real-time), VID-TRAILER (pre-rendered).
Needed by M7, issue M7-11.

## 10. Totals (planning estimate)

| Category | Items |
|----------|-------|
| 3D models (aircraft, drones, ground, weapons, landmarks) | ~70 |
| Environment props | ~70 (4 biomes × 15+, plus shared) |
| VFX scenes | ~35 |
| SFX files | ~110 |
| Music stems | 28 + 4 stingers/menu |
| Voice lines | ~300 (2 languages) |
| UI icons / screens | ~45 / 12 |
| Cinematics | 10 + trailer |
