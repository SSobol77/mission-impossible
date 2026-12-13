# SPDX-License-Identifier: GPL-2.0-only
## Where a spawn group appears. Units face the marker's forward (-Z); several units are spread on a
## circle of `spread_radius`; aircraft start in `band`.
@tool
class_name SpawnMarker3D
extends MapMarker3D

@export_range(0.0, 500.0, 1.0, "suffix:m") var spread_radius: float = 40.0:
	set(value):
		spread_radius = value
		_refresh_visual()
@export var band: AltitudeBand.Band = AltitudeBand.Band.MID


## Heading in degrees (0 = -Z, clockwise from above), FlightModel convention.
func heading() -> float:
	var forward: Vector3 = -global_transform.basis.z
	return wrapf(rad_to_deg(atan2(forward.x, -forward.z)), 0.0, 360.0)


## Ground position of unit `index` of `count`: centre for one unit, else evenly on the circle.
func slot_position(index: int, count: int) -> Vector2:
	var centre: Vector2 = ground_position()
	if count <= 1 or spread_radius <= 0.0:
		return centre
	var angle: float = TAU * float(index) / float(count)
	return centre + Vector2(cos(angle), sin(angle)) * spread_radius


func _build_visual() -> Mesh:
	# Arrow-like cone pointing forward plus the spread circle radius as its base.
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = maxf(spread_radius, 6.0)
	mesh.height = 12.0
	return mesh
