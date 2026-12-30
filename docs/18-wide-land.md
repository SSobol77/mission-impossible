# 18. Generated land of the slim version (M8-96)

Scope: `SlimBuild.has_wide_land()`, the slim version on computers. The full version, Android and duels keep their maps and stay bit for bit as they are.
A mission map (6 x 6 km drawn, 4 x 4 km of missions) stands unchanged in the middle of 40 x 40 km that are worked out while the aircraft flies. Nothing of it is stored
except one picture per biome and the heights of the map border.

## 1. Invariants

| # | Rule | Checked by |
|---|---|---|
| W1 | The land depends only on the terrain of the map: same map, same land, on every computer and in every replay | `test_wide_land`, record and replay in `smoke_missions -- --slim` |
| W2 | Inside the map (+-3000 m) heights, targets, fire and spawns come from the map alone (`TerrainFloorDef.applies_at`) | `test_wide_land` |
| W3 | At the border the land joins the map without a step: heights, roads, river, railway, canal | `test_wide_land` |
| W4 | Every road and railway starts and ends at a settlement, a camp, a castle or a road of the map; none ends in the open | `test_wide_land` |
| W5 | Every bridge has a ramp at both ends and lies in the axis of its road | `test_wide_land` |
| W6 | Vehicles of the land drive on roads only, or stand on the yard of a camp | `test_wide_forces` |
| W7 | Only what the camera sees is drawn: chunks outside the frustum and behind hills are left out | Godot frustum and occlusion culling, §4 |
| W8 | The height that is drawn, the height that is flown into and the height under a wheel are the same function | `test_wide_land` |

W6 is about the generated land. Vehicles of the missions follow the lanes of their maps (docs/05), which also lead over fields.

## 2. Parts

| Part | Task |
|---|---|
| `WideLandDef`, `content/terrain/<biome>.tres` | hills, mountains, water, woods, colours; where the roads, rails and the canal of the map reach its border |
| `content/terrain/rim/<biome>.tres` | heights of the map border, from `tools/gen_wide_rim.gd` |
| `WideGround` | height, water and wood at any point; blends from the border over 1600 m |
| `WidePlaces` | lakes, waterfalls, villages, towns, castles, camps on a 4 km lattice with jitter; roads, rails, bridges between them |
| `WideChunk` | mesh, control picture, trees and occluder of one 2 x 2 km piece at one of four details; runs in worker threads |
| `WideLand` | keeps the chunks around the aircraft, those in the direction of view first |
| `WideBuildings`, `WideTracks` | houses, walls, bridges with towers; ramps, rails, the joints of the roads at the border |
| `WideFloor`, `WideRelief`, `WideSurface`, `WideBed` | ground for flight, targets and wheels |
| `WideObstacles` | houses, towers and bridges that an aircraft can hit |
| `WideForces` | garrisons: 3 anti-aircraft guns, a depot, 3 parked tanks, a column of 5 between the camp and the next settlement |
| `MovingMapPhoto` | the round map of the cockpit photographs the land around the aircraft again whenever it leaves the last picture |

## 3. Roads

A road is a Bezier curve between two places; bent alternatives are tried when it is steeper than 0.3 or runs through water. Where none fits, A* on a 200 m lattice looks for a way.
A river is crossed at a right angle: 150 m of deck, 80 m of ramp on each side, 8 m above the water. A road end of the map without any neighbour gets a basin with a camp (`WideLandDef.basins`).
Known limit: a few settlements high in the mountains have no road at all. They have no cut-off road either.

## 4. Detail and cost

Four details per chunk: 50, 100, 200 and 400 m squares, chosen by distance with 350 m of hysteresis; view distance 7.5, 9.5 or 11.5 km by quality level. This takes the place of
Nanite, which is a part of Unreal Engine 5 and needs a graphics card far above docs/07 §1. Hills with more than 70 m of relief carry an occluder; `WIDE_NO_OCCLUSION=1` switches it off for a comparison.

Measured on the build machine (4 cores, software OpenGL):

| Value | Result |
|---|---|
| Ground and places when a mission starts | 0.2 to 0.65 s |
| One chunk of the finest detail, worker thread | 50 to 190 ms |
| Main thread per frame, 60 s of flight at 73 m/s | median 0.03 ms, 99 % below 0.7 ms, at most 3.2 ms |
| Land in one view | 24 to 75 draw calls, 16,000 to 41,000 primitives |
| Occlusion | same pictures; saves 7 of 75 draw calls behind a mountain, nothing in open country |
| Added to the package | 9 MB: pictures of six biomes (S3TC, 2 MB each on the graphics card), no meshes |

## 5. Camps

A camp wakes within 4300 m and sleeps beyond 5300 m; at most two are awake. Their units are children of `WideForces`, because the names of units take part in the order of a
mission: beside the units of the mission they would rename those and break the replay. What the player destroyed stays destroyed until the mission ends.

## 6. Tools

```bash
python3 tools/gen_wide_ground.py [--check]                          # ground pictures of the biomes
godot --headless --path . -s tools/gen_wide_rim.gd [-- --check]     # heights of the map borders; run after changing a terrain
PROBE_OUT=/tmp/land xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_wide_land.tscn -- --slim   # pictures and cost
KEYS_START="-3500,-420,268" KEYS="1+Equal" ... res://tools/capture_keys.tscn -- --slim   # a flight that starts far out
```
