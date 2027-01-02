# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Railways of the generated land (M8-97, docs/18-wide-land.md §3): a level bed with sleepers and rails that follows the
## planned line, a siding at every station, buffer stops and a train on every line that runs between its first and its
## last station. Worker threads make the track in pieces near the camera; nothing of it exists farther away.
##
## Presentation only: a train is no target and nothing hits it. The stations are drawn by `WideBuildings`.
class_name WideRailway
extends Node3D

## Top of the rails above the ground.
const RAIL_TOP: float = 0.72
const BED_TOP: float = 0.42
const GAUGE_HALF: float = 1.1
const STEP: float = 10.0
## Steps in one piece of track.
const PIECE: int = 60
const VIEW_M: float = 4000.0
const HYSTERESIS: float = 300.0
## The siding lies this far beside the track and this far to both sides of the platform.
const SIDING_M: float = 5.0
const SIDING_HALF: float = 96.0
const SPEED: float = 21.0
const STOP_S: float = 25.0
const TRAIN_VIEW_M: float = 4200.0
const BED_COLOR: Color = Color(0.37, 0.35, 0.33)
const SLEEPER_COLOR: Color = Color(0.2, 0.15, 0.11)
const RAIL_COLOR: Color = Color(0.6, 0.6, 0.62)
const ENGINE: PackedScene = preload("res://assets/env/wide/railway/env_neu_rail_engine.glb")
const COACH: PackedScene = preload("res://assets/env/wide/railway/env_neu_rail_coach.glb")
const BOX_WAGON: PackedScene = preload("res://assets/env/wide/railway/env_neu_rail_box_wagon.glb")


## A line cut into equal steps, with the height of its bed.
class Line:
	extends RefCounted
	var points: PackedVector2Array = PackedVector2Array()
	## Worked out by the first task that needs them.
	var tops: PackedFloat32Array = PackedFloat32Array()
	var task: int = -1
	## Where the train turns back, in steps.
	var first: float = 0.0
	var last: float = 0.0
	var cars: Array[Node3D] = []
	var lengths: PackedFloat32Array = PackedFloat32Array()
	var clock: float = 0.0


class Piece:
	extends RefCounted
	var line: Line
	var from: int
	var middle: Vector2
	var node: MeshInstance3D
	var task: int = -1
	var arrays: Array = []


var _ground: WideGround
var _lines: Array[Line] = []
var _pieces: Array[Piece] = []
var _next: int = 0
var _material: StandardMaterial3D = StandardMaterial3D.new()


func _init(ground: WideGround) -> void:
	_ground = ground


func _ready() -> void:
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.roughness = 1.0
	_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	for road: WidePlaces.Road in _ground.places.roads:
		if road.kind != WidePlaces.RoadKind.RAIL:
			continue
		var line: Line = Line.new()
		line.points = steps_of(road.points)
		_lines.append(line)
		for from: int in range(0, line.points.size() - 1, PIECE):
			_add_piece(line, from)
		_add_train(line)
	for place: WidePlaces.Place in _ground.places.stations:
		var siding: Line = Line.new()
		siding.points = siding_of(_ground.places.stations[place], place.at)
		_lines.append(siding)
		_add_piece(siding, 0)


func _exit_tree() -> void:
	for piece: Piece in _pieces:
		if piece.task >= 0:
			WorkerThreadPool.wait_for_task_completion(piece.task)
			piece.task = -1
	for line: Line in _lines:
		if line.task >= 0:
			WorkerThreadPool.wait_for_task_completion(line.task)
			line.task = -1


## The same way in steps of `STEP` metres.
static func steps_of(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var left: float = 0.0
	for i: int in points.size() - 1:
		var length: float = points[i].distance_to(points[i + 1])
		while left < length:
			out.append(points[i].lerp(points[i + 1], left / length))
			left += STEP
		left -= length
	if out[-1].distance_to(points[-1]) > 1.0:
		out.append(points[-1])
	return out


## Leaves the track before the platform, runs beside it and comes back; on the side away from the settlement.
static func siding_of(station: Vector3, home: Vector2) -> PackedVector2Array:
	var axis: Vector2 = Vector2.from_angle(station.z)
	var middle: Vector2 = Vector2(station.x, station.y)
	var outwards: Vector2 = axis.orthogonal()
	if outwards.dot(home - middle) > 0.0:
		outwards = -outwards
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in range(-10, 11):
		var along: float = k * SIDING_HALF / 10.0
		var aside: float = SIDING_M * smoothstep(SIDING_HALF, SIDING_HALF - 34.0, absf(along))
		out.append(middle + axis * along + outwards * aside)
	return out


func _add_piece(line: Line, from: int) -> void:
	var piece: Piece = Piece.new()
	piece.line = line
	piece.from = from
	piece.middle = line.points[mini(from + PIECE / 2, line.points.size() - 1)]
	_pieces.append(piece)


# --- Track ---------------------------------------------------------------------------------------------------------


## Looks after a few pieces per frame, or all of them at once with `wait`.
func update(point: Vector3, wait: bool = false) -> void:
	var at: Vector2 = Vector2(point.x, point.z)
	for i: int in mini(_pieces.size(), _pieces.size() if wait else 12):
		_next = (_next + 1) % _pieces.size()
		_look_after(_pieces[_next], point, wait)
	for line: Line in _lines:
		if not line.cars.is_empty():
			_drive(line, at, wait)


func _look_after(piece: Piece, point: Vector3, wait: bool) -> void:
	var distance: float = WideAir.way(piece.middle.distance_to(Vector2(point.x, point.z)), point.y)
	if piece.node == null and piece.task < 0 and distance < VIEW_M and _has_heights(piece.line, wait):
		piece.task = WorkerThreadPool.add_task(_build.bind(piece), false, "wide railway")
	if piece.task >= 0 and (wait or WorkerThreadPool.is_task_completed(piece.task)):
		WorkerThreadPool.wait_for_task_completion(piece.task)
		piece.task = -1
		_show(piece)
	elif piece.node != null and distance > VIEW_M + HYSTERESIS:
		piece.node.queue_free()
		piece.node = null


## Starts to work out the heights of a line when they are missing; true once they are there.
func _has_heights(line: Line, wait: bool) -> bool:
	if line.task < 0 and line.tops.is_empty():
		line.task = WorkerThreadPool.add_task(_measure.bind(line), false, "wide railway heights")
	if line.task >= 0 and (wait or WorkerThreadPool.is_task_completed(line.task)):
		WorkerThreadPool.wait_for_task_completion(line.task)
		line.task = -1
	return line.task < 0


## The bed is level across and smooth along: a mean of 90 m, but never below the ground beside the track.
func _measure(line: Line) -> void:
	var count: int = line.points.size()
	var ground: PackedFloat32Array = PackedFloat32Array()
	for i: int in count:
		var aside: Vector2 = _aside(line, i) * 2.6
		var here: float = -INF
		for shift: float in [-1.0, 0.0, 1.0]:
			var spot: Vector2 = line.points[i] + aside * shift
			here = maxf(here, _height(spot))
		ground.append(here)
	var tops: PackedFloat32Array = PackedFloat32Array()
	for i: int in count:
		var sum: float = 0.0
		for k: int in range(-4, 5):
			sum += ground[clampi(i + k, 0, count - 1)]
		tops.append(maxf(sum / 9.0, ground[i]) + BED_TOP)
	line.tops = tops


static func _aside(line: Line, i: int) -> Vector2:
	var way: Vector2 = line.points[mini(i + 1, line.points.size() - 1)] - line.points[maxi(i - 1, 0)]
	return way.normalized().orthogonal()


## `WideGround.road_height` for worker threads.
func _height(at: Vector2) -> float:
	for bridge: WidePlaces.Bridge in _ground.places.bridges:
		if absf(bridge.at.x - at.x) < bridge.ramp_end and absf(bridge.at.z - at.y) < bridge.ramp_end:
			var deck: float = bridge.height_at(at)
			if deck > -INF:
				return deck
	return _ground.drawn_height(at.x, at.y, _ground.places.near(Rect2(at, Vector2.ZERO)))


func _build(piece: Piece) -> void:
	var line: Line = piece.line
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var middle: Vector3 = Vector3(piece.middle.x, 0.0, piece.middle.y)
	var rows: Array[PackedVector3Array] = []
	for i: int in range(piece.from, mini(piece.from + PIECE, line.points.size() - 1) + 1):
		var row: PackedVector3Array = PackedVector3Array()
		var aside: Vector2 = _aside(line, i)
		for edge: float in [-4.4, -2.5, 2.5, 4.4]:
			var spot: Vector2 = line.points[i] + aside * edge
			var low: float = _height(spot) - 0.8 if absf(edge) > 3.0 else line.tops[i]
			row.append(Vector3(spot.x, minf(low, line.tops[i]), spot.y) - middle)
		rows.append(row)
	for i: int in rows.size() - 1:
		tool.set_color(BED_COLOR)
		for strip: int in 3:
			_add_quad(tool, rows[i][strip], rows[i][strip + 1], rows[i + 1][strip], rows[i + 1][strip + 1])
		tool.set_color(SLEEPER_COLOR)
		for k: int in 4:
			_add_strip(tool, rows[i], rows[i + 1], k * 0.25, k * 0.25 + 0.075, 0.12, 0.88, 0.09)
		tool.set_color(RAIL_COLOR)
		for side: float in [-GAUGE_HALF, GAUGE_HALF]:
			var share: float = 0.5 + side / 5.0
			_add_strip(tool, rows[i], rows[i + 1], 0.0, 1.0, share - 0.02, share + 0.02, RAIL_TOP - BED_TOP)
	piece.arrays = tool.commit_to_arrays()


## A flat patch on the bed between two rows: `along` and `across` as shares of the bed, `up` above it.
static func _add_strip(
	tool: SurfaceTool,
	from: PackedVector3Array,
	to: PackedVector3Array,
	along: float,
	along_end: float,
	across: float,
	across_end: float,
	up: float
) -> void:
	var left: Vector3 = from[1].lerp(to[1], along) + Vector3.UP * up
	var right: Vector3 = from[2].lerp(to[2], along) + Vector3.UP * up
	var next_left: Vector3 = from[1].lerp(to[1], along_end) + Vector3.UP * up
	var next_right: Vector3 = from[2].lerp(to[2], along_end) + Vector3.UP * up
	_add_quad(
		tool,
		left.lerp(right, across),
		left.lerp(right, across_end),
		next_left.lerp(next_right, across),
		next_left.lerp(next_right, across_end)
	)


static func _add_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner: Vector3 in [a, c, b, b, c, d]:
		tool.add_vertex(corner)


func _show(piece: Piece) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece.arrays)
	piece.arrays = []
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(piece.middle.x, 0.0, piece.middle.y)
	add_child(node)
	piece.node = node


# --- Trains --------------------------------------------------------------------------------------------------------


## A train for a line with two stations or more: passengers on every other line, goods on the rest.
func _add_train(line: Line) -> void:
	var stops: PackedFloat32Array = PackedFloat32Array()
	for station: Vector3 in _ground.places.stations.values():
		var at: Vector2 = Vector2(station.x, station.y)
		for i: int in line.points.size():
			if line.points[i].distance_to(at) < STEP * 0.75:
				stops.append(i)
				break
	if stops.size() < 2:
		return
	stops.sort()
	line.first = stops[0]
	line.last = stops[-1]
	line.clock = 137.0 * _lines.size()
	var wagon: PackedScene = COACH if _lines.size() % 2 == 1 else BOX_WAGON
	for i: int in 6:
		var car: Node3D = (ENGINE if i == 0 else wagon).instantiate()
		car.visible = false
		add_child(car)
		line.cars.append(car)
		line.lengths.append(19.4 if i == 0 else (15.4 if wagon == COACH else 11.4))


func _process(delta: float) -> void:
	for line: Line in _lines:
		line.clock += delta


## The engine pulls the train to the last station and pushes it back.
func _drive(line: Line, at: Vector2, wait: bool) -> void:
	var way: float = (line.last - line.first) * STEP
	var ride: float = way / SPEED
	var time: float = fmod(line.clock, 2.0 * (ride + STOP_S))
	var share: float = time / ride if time < ride + STOP_S else 1.0 - (time - ride - STOP_S) / ride
	var gone: float = line.first * STEP + smoothstep(0.0, 1.0, clampf(share, 0.0, 1.0)) * way
	var is_near: bool = line.points[int(gone / STEP)].distance_to(at) < TRAIN_VIEW_M and _has_heights(line, wait)
	for i: int in line.cars.size():
		var car: Node3D = line.cars[i]
		car.visible = is_near
		if not is_near:
			continue
		var half: float = line.lengths[i] * 0.5
		gone -= half if i > 0 else 0.0
		var front: Vector3 = _on_rails(line, gone + half * 0.7)
		var back: Vector3 = _on_rails(line, gone - half * 0.7)
		car.look_at_from_position((front + back) * 0.5, front, Vector3.UP)
		gone -= half


static func _on_rails(line: Line, along: float) -> Vector3:
	var step: float = clampf(along / STEP, 0.0, line.points.size() - 1.001)
	var i: int = int(step)
	var at: Vector2 = line.points[i].lerp(line.points[i + 1], step - i)
	return Vector3(at.x, lerpf(line.tops[i], line.tops[i + 1], step - i) + RAIL_TOP - BED_TOP, at.y)
