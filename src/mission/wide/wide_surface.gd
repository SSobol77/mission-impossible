# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Where the wheels of ground units stand on the generated land (M8-96).
class_name WideSurface
extends GroundSurface

var _land: WideGround


func _init(ground: WideGround) -> void:
	_land = ground


func has_ground() -> bool:
	return true


func height_at(x: float, z: float) -> float:
	return _land.road_height(x, z)


func bed_along(points: PackedVector3Array) -> LaneBed:
	return WideBed.on_road(points, self)


func is_under_water(_x: float, _z: float, _depth: float = 0.0) -> bool:
	return false
