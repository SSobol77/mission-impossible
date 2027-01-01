# 18. Generated land of the slim version (M8-96 to M8-98)

Scope: `SlimBuild.has_wide_land()`, the slim version on computers. The full version and Android keep their maps and stay bit for bit as they are.
A mission map (6 x 6 km drawn, 4 x 4 km of missions) stands unchanged in the middle of 120 x 120 km (M8-102; 40 x 40 km before) that are worked out while the aircraft flies. What is stored: one picture per biome,
the heights of the map border, and the plan of the roads and railways (0.25 to 0.5 MB of text per biome).

## 1. Invariants

| # | Rule | Checked by |
|---|---|---|
| W1 | The land depends only on the terrain of the map: same map, same land, on every computer and in every replay | `test_wide_land`, record and replay in `smoke_missions -- --slim` |
| W2 | Inside the map (+-3000 m) heights, targets, fire and spawns come from the map alone (`TerrainFloorDef.applies_at`) | `test_wide_land` |
| W3 | At the border the land joins the map without a step: heights, roads, river, railway, canal | `test_wide_land` |
| W4 | Every road starts and ends at a settlement, a camp, a castle, a station, another road or a road of the map; every railway at a station, another railway or the railway of the map; none ends in the open | `test_wide_roads` |
| W5 | Every bridge has a ramp at both ends and lies in the axis of its road or railway | `test_wide_roads` |
| W6 | Vehicles of the land drive on roads only, or stand on the yard of a camp | `test_wide_forces` |
| W7 | Only what the camera sees is drawn: chunks outside the frustum and behind hills are left out | Godot frustum and occlusion culling, §4 |
| W9 | No road runs straight for a kilometre; roads keep to the valleys and the foot of the hills | `test_wide_roads` |
| W10 | The stored plan belongs to this land (fingerprint of places, heights and border roads) | `test_wide_roads`, `gen_wide_roads.gd -- --check` |
| W8 | The height that is drawn, the height that is flown into and the height under a wheel are the same function | `test_wide_land` |

W6 is about the generated land. Vehicles of the missions follow the lanes of their maps (docs/05), which also lead over fields.

Settlements, roads, railways and camps lie in the inner 56 km; no road goes farther out (test). Beyond that there is open country with hills, mountains, woods, rivers, 130 to 260 lakes and waterfalls per
biome, without a settlement, because it would have no road. At the old edge, 28 km from the middle at a corner, an invisible wall held the aircraft; a climb to the ceiling covers 40 to 55 km without the help of docs/17 §4.6.

## 2. Parts

| Part | Task |
|---|---|
| `WideLandDef`, `content/terrain/<biome>.tres` | hills, mountains, water, woods, colours; where the roads, rails and the canal of the map reach its border |
| `content/terrain/rim/<biome>.tres` | heights of the map border, from `tools/gen_wide_rim.gd` |
| `WideGround` | height, water and wood at any point; blends from the border over 1600 m |
| `WidePlaces` | lakes, waterfalls, villages, towns, castles, camps on a 4 km lattice with jitter; the roads, rails, bridges and stations of the plan |
| `WideRoadsDef`, `content/terrain/roads/<biome>.tres` | the plan: lines, bridges, stations, level crossings, columns; from `tools/gen_wide_roads.gd` |
| `tools/wide_road_graph.gd`, `tools/wide_road_planner.gd` | lattice, prices and search; what is joined with what. Tools only, not in the game |
| `WideLayout` | what stands where: houses along the streets, camps, stations, crossings. `WideBuildings` draws it and `WideObstacles` hits it |
| `WideRailway` | bed, sleepers, rails and sidings within 4 km; a train with an engine and 5 cars on each line. Drawing only: trains cannot be hit |
| `WideChunk` | mesh, control picture, trees and occluder of one 2 x 2 km piece at one of four details; runs in worker threads |
| `WideLand` | keeps the chunks around the aircraft, those in the direction of view first |
| `WideBuildings`, `WideTracks` | houses, walls, bridges with towers; ramps, the joints of the roads at the border |
| `WideFloor`, `WideRelief`, `WideSurface`, `WideBed` | ground for flight, targets and wheels |
| `WideObstacles` | houses, towers and bridges that an aircraft can hit |
| `WideForces` | garrisons: 3 anti-aircraft guns, a depot, 3 parked tanks, a column of 5 between the camp and the next settlement |
| `MovingMapPhoto` | the round map of the cockpit photographs the land around the aircraft again whenever it leaves the last picture |

## 3. Roads and railways

They are planned once by a tool, not while the game loads: the search takes 30 to 180 s per biome.

1. **Search.** A* on a lattice of 100 m whose points are shifted by noise, in 16 directions. Metres are the price; climbing, height above the valley and tight turns cost
   extra, a road that exists already costs half. So a road follows the valley, goes around a hill at its foot and joins the others in a fork instead of a right angle.
   Easy climb 10 %, dear up to 20 %. Settlements on two sides of a mountain get a pass road with serpentines when the way around is more than 2.2 times as long.
2. **Shape.** Hermite curves through the points, then up to 62 m of wander with bends of about half a kilometre; not beside water, bridges and slopes above 22 %.
3. **Water.** A river is crossed at a right angle: 150 m of deck, 80 m of ramp on each side (railway: 200 m), 8 m above the water.
4. **Railway.** The same search with 4.5 % of easy climb and wide turns, between stations beside villages and towns. A track crosses a road at a wide angle on a level crossing with a keeper's
   house. The bed evens out what is left of the climb.
5. **Settlements.** A curved ring street and the roads that enter; houses stand along them and face them.
6. **Avenues.** A tree every 17 m on both sides of a country road. In the woods a road needs none.

A road end of the map without any neighbour gets a basin with a camp (`WideLandDef.basins`).
Known limit: up to three stretches of 100 m per biome climb 36 to 42 %, on the only way to a lonely settlement in the mountains.

## 4. Detail and cost

Four details per chunk: 50, 100, 200 and 400 m squares, chosen by distance with 350 m of hysteresis; view distance 7.5, 9.5 or 11.5 km by quality level. This takes the place of
Nanite, which is a part of Unreal Engine 5 and needs a graphics card far above docs/07 §1. Hills with more than 70 m of relief carry an occluder; `WIDE_NO_OCCLUSION=1` switches it off for a comparison.

Measured on the build machine (4 cores, software OpenGL):

| Value | Result |
|---|---|
| Ground and places when a mission starts | 0.2 to 0.65 s |
| One chunk of the finest detail, worker thread | 50 to 190 ms |
| Slowest frame of the main thread in each second, 50 s of flight at 73 m/s, no window | median 0.7 ms, at most 3.9 ms |
| Land in one view | 17 to 109 draw calls, 15,000 to 104,000 primitives |
| Occlusion | same pictures; saves 7 of 75 draw calls behind a mountain, nothing in open country |
| Added to the package | 9 MB: pictures of six biomes (S3TC, 2 MB each on the graphics card), no meshes |

## 5. Camps

A camp wakes within 4300 m and sleeps beyond 5300 m; at most two are awake. Their units are children of `WideForces`, because the names of units take part in the order of a
mission: beside the units of the mission they would rename those and break the replay. What the player destroyed stays destroyed until the mission ends.

## 6. Tools

```bash
python3 tools/gen_wide_ground.py [--check]                          # ground pictures of the biomes
godot --headless --path . -s tools/gen_wide_rim.gd [-- --check]     # heights of the map borders; run after changing a terrain
godot --headless --path . -s tools/gen_wide_roads.gd [-- ash_coast ...] | -- --check   # roads and railways; run after changing a terrain, a rim or content/terrain/<biome>.tres
python3 tools/gen_railway_models.py [--check]                       # station, crossing, train
PROBE_OUT=/tmp/land xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_wide_land.tscn -- --slim   # pictures and cost
KEYS_START="-3500,-420,268" KEYS="1+Equal" ... res://tools/capture_keys.tscn -- --slim   # a flight that starts far out
```

## 7. Dogfight, test flight and duels

Both are a `FlightSandbox`, so the land goes on around their maps as around those of the missions. Green Plateau and Death Valley are drawn from the maps of the dogfight itself. The Border
Fields of the full version (`content/missions/test_flight/map.tscn`) have no roads that could go on: the slim version takes the map of M00 there, the same ground with the roads, farms and
the airfield of the campaign (`SkirmishMapDef.wide_map_path`, `FlightSandbox.wide_map_path`).

A dogfight follows the player: more than 3000 m from the middle of the map the enemies patrol where the player is, and a destroyed one comes back as far ahead of the player as the two sides
stand apart at the start (`DogfightDirector.return_place`). The camps of §5 stand in the land of both modes and shoot.

**Duels (M8-100)** take the same scenes, land, clouds and flying area of 120 x 120 km. `DuelGame` owns the `WideLand` and streams its chunks while the lobby waits, so that the link is never held up; `DuelWorld` gives
its `WideGround` to both aircraft, the pools and the guest's prediction. The land follows from its seed, so nothing of it is sent. No camps shoot in a duel: they would need replicated units.
`NetCodec.SEGMENT_REVISION` 7 refuses earlier slim versions. Since M8-101 a duel begins at the height of its map (docs/17 §10).

## 8. View from height (M8-100)

`WideAir` opens the view above 800 m; below nothing changes.

| | low | at 12 km |
|---|---|---|
| Chunks are drawn up to | 7.5 / 9.5 / 11.5 km by quality | 2.2 times as far |
| End of the haze, far plane of the camera | 0.9 times that | 7 times as far (about 70 km) |
| Clouds are drawn up to | 26 km | 72 km |

- Detail follows the way from the eye to the chunk, not the distance on the map, so from high up nearly all chunks are FAR or HORIZON and houses, trees and rails are left out.
- `WideBackdrop` is the land behind the last chunk: one mesh of 160 x 160 km from the same `WideGround`, worked out in worker threads when the aircraft passes 700 m, and again around the aircraft whenever that is 22 km away from its middle; one draw call. Around the
  camera it sinks below the chunks.
- Measured from M00 at 11 900 m: 225 chunks, 7 (looking ahead) to 115 (looking down) draw calls, at most 57 000 triangles.
