# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Lowest height of aircraft that keep clear of the ground by themselves (AI, autopilot) over the generated land
## (M8-96). Over the authored map its own grid holds; outside the highest ground within half a kilometre decides, so
## that an aircraft climbs before it reaches a mountain.
class_name WideFloor
extends TerrainFloorDef

const CLEARANCE: float = 18.0
## Steepest way up: ground this far away counts, less by what the aircraft climbs on the way.
const SLOPE: float = 0.24
const RINGS: PackedFloat32Array = [170.0, 420.0]

var _ground: WideGround
var _map: TerrainFloorDef
var _box: Rect2


func _init(ground: WideGround, map: TerrainFloorDef) -> void:
	_ground = ground
	_map = map
	cell_size = map.cell_size
	columns = map.columns
	heights = map.heights
	origin = map.origin
	_box = Rect2(origin, Vector2(columns - 1, heights.size() / columns - 1) * cell_size)


func height_at(x: float, z: float) -> float:
	var inside: float = _map.height_at(x, z)
	var at: Vector2 = Vector2(x, z)
	if _box.has_point(at):
		return inside
	var out: float = at.distance_to(at.clamp(_box.position, _box.end))
	var highest: float = maxf(_ground.height_at(x, z), inside - CLEARANCE - out * SLOPE)
	for ring: float in RINGS:
		for i: int in 6:
			var spot: Vector2 = at + Vector2.from_angle(i * PI / 3.0) * ring
			highest = maxf(highest, _ground.height_at(spot.x, spot.y) - ring * SLOPE)
	return highest + CLEARANCE
