# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The land behind the last chunk, as it is seen from high up (M8-100, docs/18-wide-land.md §8): one coarse mesh of
## 160 x 160 km with hills, woods, sea and rivers of the same `WideGround`, worked out in a worker thread and drawn in
## one call. Around the camera it sinks below the chunks. An aircraft that flies far out (M8-102) gets a new one around
## itself; until that is ready the old one stays.
class_name WideBackdrop
extends MeshInstance3D

const SHADER: Shader = preload("res://assets/env/wide/env_neu_wide_far.gdshader")
const HALF: float = 80000.0
## A new mesh is made this far from the middle of the last one, and its middle lies on a lattice of this many metres.
const MOVE_M: float = 22000.0
const MIDDLE_STEP: float = 4000.0
## Squares along a side of the mesh, by quality tier, and texels of the picture.
const SQUARES: PackedInt32Array = [80, 128, 160]
const TEXELS: int = 640
## The slope is measured over this distance, like that of the chunks next to it.
const SLOPE_M: float = 400.0
## One step of the picture stands for this many metres to the shore.
const SHORE_M: float = 6.0

var _ground: WideGround
var _look: ShaderMaterial = ShaderMaterial.new()
var _squares: int
var _task: int = -1
var _picture_task: int = -1
var _arrays: Array = []
var _rows: Array[PackedByteArray] = []
## Middle of the mesh that is being made or was made last.
var _middle: Vector2 = Vector2.ZERO


func _init(ground: WideGround, tier: int, look: Dictionary[String, Variant]) -> void:
	_ground = ground
	_squares = SQUARES[tier]
	_look.shader = SHADER
	for key: String in ["land_picture", "picture_width", "rock_color", "meadow_color", "canopy_color", "water_color"]:
		_look.set_shader_parameter(key, look[key])
	_look.set_shader_parameter(&"sky_color", look.get("sky_color", Color(0.6, 0.7, 0.8)))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ignore_occlusion_culling = true
	visible = false


func _exit_tree() -> void:
	_finish()


## Shows the land for an eye at `point`; `reach` = up to here chunks are drawn. With `wait` it is there at once.
func update(point: Vector3, reach: float, wait: bool = false) -> void:
	if point.y < WideAir.FAR_LAND:
		visible = false
		return
	var away: Vector2 = (Vector2(point.x, point.z) - _middle).abs()
	if _task < 0 and (mesh == null or maxf(away.x, away.y) > MOVE_M) or _task >= 0:
		if _task < 0:
			_middle = (Vector2(point.x, point.z) / MIDDLE_STEP).round() * MIDDLE_STEP
			_rows.resize(TEXELS)
			_task = WorkerThreadPool.add_task(_build, false, "wide backdrop")
			_picture_task = WorkerThreadPool.add_group_task(_paint, TEXELS, 1, false, "wide backdrop picture")
		if wait or _is_ready():
			_finish()
			_take()
	if mesh == null:
		return
	visible = true
	_look.set_shader_parameter(&"hole_at", Vector2(point.x, point.z))
	_look.set_shader_parameter(&"hole_m", reach - WideGround.CHUNK * 1.2)


func _is_ready() -> bool:
	return WorkerThreadPool.is_task_completed(_task) and WorkerThreadPool.is_group_task_completed(_picture_task)


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		WorkerThreadPool.wait_for_group_task_completion(_picture_task)
	_task = -1


func _take() -> void:
	var land: ArrayMesh = ArrayMesh.new()
	land.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	land.surface_set_material(0, _look)
	var bytes: PackedByteArray = PackedByteArray()
	for row: PackedByteArray in _rows:
		bytes.append_array(row)
	var picture: Image = Image.create_from_data(TEXELS, TEXELS, false, Image.FORMAT_RG8, bytes)
	_look.set_shader_parameter(&"cover_map", ImageTexture.create_from_image(picture))
	_arrays = []
	_rows = []
	position = Vector3(_middle.x, 0.0, _middle.y)
	_look.set_shader_parameter(&"middle", _middle)
	mesh = land


func _build() -> void:
	var side: int = _squares + 1
	var step: float = HALF * 2.0 / _squares
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	for j: int in side:
		for i: int in side:
			var x: float = _middle.x + i * step - HALF
			var z: float = _middle.y + j * step - HALF
			var height: float = _ground.plain_height(x, z)
			var fall: Vector2 = Vector2(
				height - _ground.plain_height(x + SLOPE_M, z), height - _ground.plain_height(x, z + SLOPE_M)
			)
			var normal: Vector3 = Vector3(fall.x, SLOPE_M, fall.y).normalized()
			vertices.append(Vector3(x - _middle.x, height, z - _middle.y))
			normals.append(normal)
			colors.append(WideChunk.look_of(_ground, x, z, height, normal.y))
			if i < _squares and j < _squares:
				var first: int = j * side + i
				indices.append_array([first, first + 1, first + side, first + 1, first + side + 1, first + side])
	_arrays.resize(Mesh.ARRAY_MAX)
	_arrays[Mesh.ARRAY_VERTEX] = vertices
	_arrays[Mesh.ARRAY_NORMAL] = normals
	_arrays[Mesh.ARRAY_COLOR] = colors
	_arrays[Mesh.ARRAY_INDEX] = indices


## One row of the picture: R = distance to the shore, G = wood.
func _paint(row: int) -> void:
	var nowhere: Array[WidePlaces.Place] = []
	var step: float = HALF * 2.0 / TEXELS
	var z: float = _middle.y + (row + 0.5) * step - HALF
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(TEXELS * 2)
	for i: int in TEXELS:
		var x: float = _middle.x + (i + 0.5) * step - HALF
		var wet: float = _ground.water(x, z, nowhere)
		bytes[i * 2] = 128 + int(clampf(wet / SHORE_M, -127.0, 127.0))
		if wet < -35.0:
			bytes[i * 2 + 1] = int(255.0 * _ground.wood(x, z, _ground.plain_height(x, z), wet, nowhere))
	_rows[row] = bytes
