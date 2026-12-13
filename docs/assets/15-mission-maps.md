# 15 — Mission Maps

## 1. Map construction rules

- Map = `content/missions/<id>/map.tscn`: terrain chunks (1 km², ≤ 8k tris each), props via
  MultiMesh, spline roads/rivers/rails, markers (`SpawnMarker3D`, `AreaMarker3D`, `LanePath3D`,
  `CapturePoint3D`), bounds (`MapBounds`), lighting preset, ambience.
- Playable area 3×3 km to 6×6 km; outside it 1 km of decorative terrain fading into fog.
- Grid for design sketches: 500 m cells, columns A–L (west → east), rows 1–12 (north → south).
- Each map has one **landmark** visible from the HIGH band for orientation.
- Terrain relief is moderate: hills ≤ 80 m so the LOW band (30 m) can use valleys for cover
  (line-of-sight blocking for AA/SAM uses height samples, not physics).
- Flight space is obstacle-free above 60 m; tall landmarks (chimneys, towers, cliffs) only
  collide in the LOW band and are marked on radar.

## 2. Biomes

| Biome | Acts | Terrain palette | Props | Landmarks |
|-------|------|-----------------|-------|-----------|
| Border Skies | I | Fields `#93A35A`, forest `#6E8B3D`, river | Farms, windmills, hay bales, poplar rows, wooden bridges | Stone dam, old castle hill |
| Iron Valley | II | Grey-brown earth, slag heaps, rails | Factories, chimneys, cranes, rail yards, pylons | Steel works, iron rail bridge |
| Ash Coast | III | Sand, cliffs, dark sea | Harbour cranes, bunkers, lighthouses, piers, ships | Lighthouse cape, port |
| Red Citadel | IV | Rock, snow, pine | Fortifications, SAM pits, tunnels, radar domes | Citadel fortress on a peak |

## 3. Mission layouts

| ID | Size | Light | Player spawn | Primary objective layout | Threats | Landmark |
|----|------|-------|--------------|--------------------------|---------|----------|
| M00 | 3×3 km | day_clear | South airfield | Target drones circuit (C–F 3–6), one AA gun at H8 | None hostile except 1 AA | Dam |
| M01 | 4×4 km | day_clear | South edge | 4 recon targets along the river ford line | 3 AA, 1 Watcher drone | Castle hill |
| M02 | 4×4 km | day_clear | Centre over Blue town | Red bomber waves from north edge toward town (zone F8) | Bombers + escorts | Town church tower |
| M03 | 5×5 km | day_clear | West | Capture point at river ford, lanes N→S both sides | Red tanks, AA, 2 fighters | Ford with ruined bridge |
| M04 | 4×4 km | day_overcast | South | Fuel depot cluster (5 tanks) in valley J3 | AA ring, 1 SAM-less flak line | Depot tanks |
| M05 | 5×5 km | dusk | Escorting 3 Blue bombers from S | Bombers path to bridgehead at north | Fighters waves, AA | Bridgehead |
| M06 | 5×5 km | day_overcast | East | Convoy routes: rail + road, exits west | Escorts, Hornet swarm | Rail bridge |
| M07 | 4×4 km | night | South | Photograph 5 lit factory targets | AA with searchlights, Watcher | Steel works chimneys |
| M08 | 5×5 km | day_overcast | South | 3 production halls + cooling tower | Heavy AA, 1 SAM | Cooling tower |
| M09 | 4×4 km | day_clear | Over own airfield | Defend airfield (waves from 3 directions) | Bombers, Hornets, fighters | Airfield tower |
| M10 | 5×5 km | dusk | South | Iron rail bridge (3 segments) | Flak carpet, fighters | Iron bridge |
| M11 | 6×6 km | day_clear | Sea side (west) | Photograph radar sites along cliffs | First SAMs + radar network, Jammer | Lighthouse cape |
| M12 | 6×6 km | day_clear | Sea | Support beach landing: 3 capture points | Bunkers, AA, tanks | Beach + bunkers |
| M13 | 5×5 km | storm | Centre | Intercept bombers in storm, wind drift | Bombers, escorts, low visibility | Lighthouse (light beam) |
| M14 | 5×5 km | dusk | Sea | Harbour: 4 ships + 2 cranes | SAM, AA, patrol boats | Port cranes |
| M15 | 6×6 km | day_overcast | South-west | Escort landing craft & bombers along cliffs | Fighters, SAM, Hornets | Cliff fortress |
| M16 | 6×6 km | day_clear | South valley | Recon citadel approach (6 sites) | Dense SAM, Watchers, Jammers | Citadel on horizon |
| M17 | 5×5 km | day_clear (snow) | South | Convoy in mountain pass, tunnels hide trucks | AA in passes, Hornets | Tunnel gates |
| M18 | 5×5 km | dusk | Own airfield | Defend last airfield, final Red push | All types | Airfield |
| M19 | 6×6 km | night | South | Destroy air defence grid: 4 radars, 6 SAMs | SAM network, Jammers | Radar domes |
| M20 | 6×6 km | dusk → night | Airfield | Multi-stage: recon → strike HQ parts → survive counter-attack; aircraft swap at airfield | Everything | Red Citadel |

## 4. Example sketch — M01 "Eyes on the River" (500 m grid)

```
     A  B  C  D  E  F  G  H
  1  .  .  ^  ^  .  .  ~  .     ^ hills   ~ river   T recon target
  2  .  T  ^  .  .  ~  ~  .     a AA gun  W Watcher drone patrol
  3  .  .  .  .  ~  ~  T  .     C castle hill (landmark)
  4  .  a  .  ~  ~  .  .  a
  5  .  .  ~  T  .  .  C  .
  6  .  ~  ~  .  .  a  .  .
  7  W> ~  .  .  .  .  T  .
  8  ~  .  .  .  P  .  .  .     P player spawn (MID band, heading north)
```

Design intent: targets D5 and G3 are covered by AA at F6/H4; the player learns to photograph
from HIGH (safe from AA, but range 250 m requires diving to MID briefly) and to use the hills at
C1–C2 for cover in LOW.

## 5. Map acceptance checklist

- [ ] Validator passes (markers, bounds, objectives).
- [ ] Draw calls / tris within budget from the worst camera position.
- [ ] Landmark visible from HIGH band at any point of the playable area.
- [ ] Every objective reachable within the time limit by the slowest allowed aircraft.
- [ ] Smoke test passes.
