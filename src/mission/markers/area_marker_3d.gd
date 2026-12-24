# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A region of the ground plane (circle or rotated box) for ReachArea / EscortUnit objectives and
## AreaEnter conditions. Height is ignored: areas are columns through every altitude band.
@tool
class_name AreaMarker3D
extends MapMarker3D

enum Shape { CIRCLE = 0, BOX = 1 }

@export var shape: Shape = Shape.CIRCLE:
	set(value):
		shape = value
		_refresh_visual()
@export_range(1.0, 5000.0, 1.0, "suffix:m") var radius: float = 150.0:
	set(value):
		radius = value
		_refresh_visual()
## Box size on the ground (x, z) before the marker's yaw.
@export var size: Vector2 = Vector2(300.0, 300.0):
	set(value):
		size = value
		_refresh_visual()


## True when `point` (world x, z) lies inside the area.
func contains_ground(point: Vector2) -> bool:
	var local: Vector3 = global_transform.affine_inverse() * Vector3(point.x, global_position.y, point.y)
	if shape == Shape.CIRCLE:
		return Vector2(local.x, local.z).length() <= radius
	return absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.y * 0.5


func contains(point: Vector3) -> bool:
	return contains_ground(Vector2(point.x, point.z))


func _build_visual() -> Mesh:
	if shape == Shape.CIRCLE:
		var cylinder: CylinderMesh = CylinderMesh.new()
		cylinder.top_radius = radius
		cylinder.bottom_radius = radius
		cylinder.height = 2.0
		cylinder.radial_segments = 48
		return cylinder
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(size.x, 2.0, size.y)
	return box
