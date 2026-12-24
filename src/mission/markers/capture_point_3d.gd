# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A ground objective that changes owner when one side's ground units hold it (CAS missions, M4).
## `team` is the initial owner (NEUTRAL = uncontested).
@tool
class_name CapturePoint3D
extends MapMarker3D

@export_range(10.0, 1000.0, 1.0, "suffix:m") var radius: float = 80.0:
	set(value):
		radius = value
		_refresh_visual()
@export_range(1.0, 300.0, 0.5, "suffix:s") var capture_time_s: float = 20.0


func contains_ground(point: Vector2) -> bool:
	return ground_position().distance_to(point) <= radius


func _build_visual() -> Mesh:
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = maxf(radius - 4.0, 1.0)
	ring.outer_radius = radius
	return ring
