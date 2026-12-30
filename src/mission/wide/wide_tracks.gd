# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Parts of the roads of the generated land that stand out of the ground (M8-96): the ramps on both sides of a bridge,
## the pieces that join a road of the authored map to its continuation, and the rails. Everything else of a road is
## painted by the shader of the ground. The ramps and joints of the whole land are one mesh.
class_name WideTracks
extends Node3D

const LIFT: float = 0.4
const RAIL_VIEW_M: float = 1700.0
const RAIL_PIECE_M: float = 1000.0
const SLEEPER_M: float = 6.0
const STEP: float = 10.0
## How far the foot of an embankment stands out for each metre of height, and how deep it goes into the ground.
const BANK_SLOPE: float = 1.3
const BANK_DEPTH: float = 2.5

var _ground: WideGround


func _init(ground: WideGround) -> void:
	_ground = ground


func _ready() -> void:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(_ground.def.road_color)
	tool.set_normal(Vector3.UP)
	for bridge: WidePlaces.Bridge in _ground.places.bridges:
		_add_ramp(tool, bridge, -1.0)
		_add_ramp(tool, bridge, 1.0)
	for road: WidePlaces.Road in _ground.places.roads:
		if _is_inside(road.points[0]):
			_add_joint(tool, road)
	_show(tool, 0.0)
	for road: WidePlaces.Road in _ground.places.roads:
		if road.is_rail:
			_lay_rails(road)


static func _is_inside(point: Vector2) -> bool:
	return maxf(absf(point.x), absf(point.y)) < WideGround.MAP_HALF


func _add_ramp(tool: SurfaceTool, bridge: WidePlaces.Bridge, side: float) -> void:
	var axis: Vector2 = Vector2.from_angle(bridge.turn) * side
	var aside: Vector2 = axis.orthogonal()
	var middle: Vector2 = Vector2(bridge.at.x, bridge.at.z)
	var last: PackedVector3Array = PackedVector3Array()
	var steps: int = ceili((WidePlaces.RAMP_END - WidePlaces.BRIDGE_HALF) / STEP)
	for i: int in steps + 1:
		var along: float = lerpf(WidePlaces.BRIDGE_HALF - 0.5, WidePlaces.RAMP_END, float(i) / steps)
		var at: Vector2 = middle + axis * along
		var top: float = bridge.height_at(at) + 0.1 if i < steps else (bridge.feet.x if side < 0.0 else bridge.feet.y)
		var row: PackedVector3Array = PackedVector3Array()
		for edge: float in [-1.0, 1.0]:
			var rim: Vector2 = at + aside * edge * WidePlaces.ROAD_HALF_WIDTH
			var low: float = minf(_ground.height_at(rim.x, rim.y), top) - BANK_DEPTH
			var foot: Vector2 = rim + aside * edge * (top - low) * BANK_SLOPE
			row.append(Vector3(foot.x, minf(low, _ground.height_at(foot.x, foot.y) - 0.5), foot.y))
			row.append(Vector3(rim.x, top, rim.y))
		row = PackedVector3Array([row[0], row[1], row[3], row[2]])
		if i > 0:
			for strip: int in 3:
				tool.set_color(_ground.def.road_color if strip == 1 else _ground.def.meadow_color)
				_add_quad(tool, last[strip], last[strip + 1], row[strip], row[strip + 1])
		last = row
	tool.set_color(_ground.def.road_color)


## From the last metres of the road on the authored map to the border, where the painted road begins.
func _add_joint(tool: SurfaceTool, road: WidePlaces.Road) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in road.points.size() - 1:
		var pieces: int = ceili(road.points[i].distance_to(road.points[i + 1]) / STEP)
		for k: int in pieces:
			points.append(road.points[i].lerp(road.points[i + 1], float(k) / pieces))
		if not _is_inside(road.points[i]):
			break
	_add_ribbon(tool, points, WidePlaces.ROAD_HALF_WIDTH)


func _add_ribbon(tool: SurfaceTool, points: PackedVector2Array, half_width: float, shift: float = 0.0) -> void:
	for i: int in points.size() - 1:
		var quad: PackedVector3Array = PackedVector3Array()
		for k: int in [i, i + 1]:
			var way: Vector2 = (
				(points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized().orthogonal()
			)
			for edge: float in [-half_width, half_width]:
				var at: Vector2 = points[k] + way * (edge + shift)
				quad.append(Vector3(at.x, _ground.road_height(at.x, at.y) + LIFT, at.y))
		_add_quad(tool, quad[0], quad[1], quad[2], quad[3])


func _lay_rails(road: WidePlaces.Road) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in road.points.size() - 1:
		var pieces: int = ceili(road.points[i].distance_to(road.points[i + 1]) / STEP)
		for k: int in pieces:
			points.append(road.points[i].lerp(road.points[i + 1], float(k) / pieces))
	var share: int = int(RAIL_PIECE_M / STEP)
	for from: int in range(0, points.size() - 1, share):
		var part: PackedVector2Array = points.slice(from, mini(from + share + 1, points.size()))
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		tool.set_color(Color(0.42, 0.36, 0.28))
		for i: int in part.size() - 1:
			var way: Vector2 = (part[i + 1] - part[i]).normalized()
			_add_ribbon(tool, PackedVector2Array([part[i], part[i] + way * SLEEPER_M * 0.4]), 2.0)
		tool.set_color(Color(0.62, 0.63, 0.65))
		_add_ribbon(tool, part, 0.22, -1.1)
		_add_ribbon(tool, part, 0.22, 1.1)
		_show(tool, RAIL_VIEW_M)


## Two triangles that face up or outwards; `a`, `b` = first edge, `c`, `d` = the next one, left before right.
static func _add_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner: Vector3 in [a, b, c, b, d, c]:
		tool.add_vertex(corner)


func _show(tool: SurfaceTool, view: float) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = tool.commit()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if view > 0.0:
		var middle: Vector3 = node.mesh.get_aabb().get_center()
		# The view range counts from the origin of the node.
		var moved: SurfaceTool = SurfaceTool.new()
		moved.begin(Mesh.PRIMITIVE_TRIANGLES)
		moved.append_from(node.mesh, 0, Transform3D(Basis.IDENTITY, -middle))
		node.mesh = moved.commit()
		node.position = middle
		node.visibility_range_end = view
	add_child(node)
