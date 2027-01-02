# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The ground of the generated land for rounds, bombs and missiles (M8-96). On the maps of the campaign they land at
## height 0 as before, because the missions are balanced for that (`applies_at` is false there); outside, and everywhere
## on the maps with hills, they meet the real ground.
class_name WideRelief
extends TerrainFloorDef

var _ground: WideGround
## Hills of the authored map; null = a map on which rounds land at height 0.
var _map: TerrainFloorDef


func _init(ground: WideGround, map: TerrainFloorDef) -> void:
	_ground = ground
	_map = map
	cell_size = WideGround.NODE
	columns = ground.columns
	heights = ground.heights
	_summit = 2000.0


func applies_at(x: float, z: float) -> bool:
	return _map != null or absf(x) > WideGround.MAP_HALF or absf(z) > WideGround.MAP_HALF


func height_at(x: float, z: float) -> float:
	if absf(x) > WideGround.MAP_HALF or absf(z) > WideGround.MAP_HALF:
		return _ground.height_at(x, z)
	return _map.height_at(x, z) if _map != null else 0.0


func hides(from: Vector3, to: Vector3) -> bool:
	if _map != null or applies_at(from.x, from.z) or applies_at(to.x, to.z):
		return super(from, to)
	return false
