# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The drivable ground of a map (M8-65): terrain chunks, roads and the decks of bridges, but never the water.
##
## The rules of the game treat ground units as points on a lane whose marker heights are only roughly those of the
## terrain, so models hung in the air, sank into slopes and drove below the river. This class answers where the
## wheels or tracks of a model really stand. It is presentation only: nothing here changes a hit, a speed or a replay.
##
## Rays are cast against the triangles of the drawn meshes, so it needs no physics bodies. Build it at load time and
## keep the results (`LaneBed`): one ray costs a few microseconds, reading the meshes of a map about 20 ms.
class_name GroundSurface
extends RefCounted

const TERRAIN: NodePath = ^"Terrain"
const WATER_PREFIX: String = "Water"
## Meshes with this name anywhere in the map carry vehicles, e.g. the deck of the pontoon bridge.
const DECK_NAME: String = "Deck"
const RAY_FROM_Y: float = 2000.0
## Rays never run exactly along an edge between two triangles of the terrain grid.
const NUDGE: Vector2 = Vector2(0.0131, 0.0173)


class Part:
	extends RefCounted
	var mesh: TriangleMesh
	var box: AABB
	var to_local: Transform3D
	var to_world: Transform3D


var _ground: Array[Part] = []
var _water: Array[Part] = []


## Reads the meshes of `map`; empty (`has_ground()` false) for a null map or one without terrain.
static func of(map: Node) -> GroundSurface:
	var surface: GroundSurface = GroundSurface.new()
	if map == null:
		return surface
	var terrain: Node = map.get_node_or_null(TERRAIN)
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.mesh == null:
			continue
		var below_terrain: bool = terrain != null and terrain.is_ancestor_of(part)
		if below_terrain and String(terrain.get_path_to(part)).begins_with(WATER_PREFIX):
			_add(surface._water, part)
		elif below_terrain or String(part.name) == DECK_NAME:
			_add(surface._ground, part)
	return surface


func has_ground() -> bool:
	return not _ground.is_empty()


## Height of the highest drivable surface at a point of the map, NAN outside of it.
func height_at(x: float, z: float) -> float:
	return _highest(_ground, x, z)


## True where the drivable surface lies more than `depth` below the water.
func is_under_water(x: float, z: float, depth: float = 0.0) -> bool:
	var water: float = _highest(_water, x, z)
	return not is_nan(water) and water - height_at(x, z) > depth


## How vehicles stand along a lane.
func bed_along(points: PackedVector3Array) -> LaneBed:
	return LaneBed.along(points, self)


## How a vehicle stands at `at`, seen from above facing `forward`: the origin on the ground, tilted with the slope
## under its four corners. `half` = half of its track width and half of its length. `at` unchanged off the map.
func pose(at: Vector3, forward: Vector3, half: Vector2) -> Transform3D:
	var ahead: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	if ahead == Vector3.ZERO:
		ahead = Vector3.FORWARD
	var right: Vector3 = ahead.cross(Vector3.UP)
	var upright: Transform3D = Transform3D(Basis(right, Vector3.UP, -ahead), at)
	var middle: float = height_at(at.x, at.z)
	if is_nan(middle):
		return upright
	var corners: PackedFloat32Array = PackedFloat32Array()
	for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var spot: Vector3 = at + right * corner.x * half.x + ahead * corner.y * half.y
		var height: float = height_at(spot.x, spot.z)
		corners.append(middle if is_nan(height) else height)
	var climb: float = (corners[0] + corners[1] - corners[2] - corners[3]) / (4.0 * half.y)
	var lean: float = (corners[1] + corners[3] - corners[0] - corners[2]) / (4.0 * half.x)
	var nose: Vector3 = (ahead + Vector3.UP * climb).normalized()
	var side: Vector3 = (right + Vector3.UP * lean).normalized()
	var up: Vector3 = side.cross(nose).normalized()
	side = nose.cross(up)
	# On a crest the middle carries the vehicle, in a dip its corners do.
	var rest: float = maxf(middle, (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25)
	return Transform3D(Basis(side, up, -nose), Vector3(at.x, rest, at.z))


static func _add(list: Array[Part], source: MeshInstance3D) -> void:
	var part: Part = Part.new()
	part.mesh = source.mesh.generate_triangle_mesh()
	if part.mesh == null:
		return
	part.to_world = _world_transform(source)
	part.to_local = part.to_world.affine_inverse()
	part.box = part.to_world * source.get_aabb()
	list.append(part)


## Also right for a map that is not in the tree yet.
static func _world_transform(node: Node3D) -> Transform3D:
	var out: Transform3D = node.transform
	var above: Node = node.get_parent()
	while above is Node3D:
		out = (above as Node3D).transform * out
		above = above.get_parent()
	return out


static func _highest(list: Array[Part], at_x: float, at_z: float) -> float:
	var best: float = NAN
	var x: float = at_x + NUDGE.x
	var z: float = at_z + NUDGE.y
	for part: Part in list:
		var box: AABB = part.box
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z:
			continue
		if not is_nan(best) and box.end.y <= best:
			continue
		var direction: Vector3 = part.to_local.basis * Vector3.DOWN
		var hit: Dictionary = part.mesh.intersect_ray(part.to_local * Vector3(x, RAY_FROM_Y, z), direction)
		if hit.is_empty():
			continue
		var spot: Vector3 = hit["position"]
		var height: float = (part.to_world * spot).y
		if is_nan(best) or height > best:
			best = height
	return best
