# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Draws the villages, towns, castles, camps and bridges of the generated land (M8-96). All houses of a place become
## one mesh, so a village costs one draw call; far away it is drawn from plain blocks with roofs. Railway stations and
## level crossings (M8-97) are drawn the same way. `WideLayout` tells what stands where.
class_name WideBuildings
extends Node3D

const NEAR_M: float = 1900.0
const FAR_M: float = 6500.0
const HYSTERESIS: float = 300.0


## Triangles of one model, ready to be copied by a worker thread.
class Model:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var material: Material
	var box: AABB = AABB()
	var wall: Vector2
	var roof: Vector2


## A place or a bridge that can be drawn; `items` = model, x, y, z, yaw (radians), scale of each building.
class Site:
	extends RefCounted
	var at: Vector2
	## The settlement, or null when `items` are given.
	var place: WidePlaces.Place
	var items: PackedFloat32Array = PackedFloat32Array()
	var node: Node3D
	var task: int = -1
	var close: Array = []
	var far: Array = []


var _ground: WideGround
var _models: Array[Model] = []
var _sites: Array[Site] = []
var _place: int = 0


func _init(ground: WideGround) -> void:
	_ground = ground


func _ready() -> void:
	for scene: PackedScene in WideLayout.scenes_of(_ground.def):
		_models.append(_read(scene))
	for place: WidePlaces.Place in _ground.places.places:
		if place.is_settled():
			_add_site(place.at, PackedFloat32Array(), place)
	for bridge: WidePlaces.Bridge in _ground.places.bridges:
		_add_site(Vector2(bridge.at.x, bridge.at.z), WideLayout.bridge_item(_ground.def, bridge))
	for place: WidePlaces.Place in _ground.places.stations:
		var station: Vector3 = _ground.places.stations[place]
		_add_site(Vector2(station.x, station.y), WideLayout.station_items(_ground, place))
	if _ground.def.roads != null:
		for crossing: Vector4 in _ground.def.roads.crossings:
			_add_site(Vector2(crossing.x, crossing.y), WideLayout.crossing_items(_ground, crossing))


func _exit_tree() -> void:
	for site: Site in _sites:
		if site.task >= 0:
			WorkerThreadPool.wait_for_task_completion(site.task)
			site.task = -1


func _add_site(at: Vector2, items: PackedFloat32Array, place: WidePlaces.Place = null) -> void:
	var site: Site = Site.new()
	site.at = at
	site.items = items
	site.place = place
	_sites.append(site)


# --- Drawing -------------------------------------------------------------------------------------------------------


## Looks after a few sites per frame, or all of them at once with `wait`.
func update(point: Vector3, wait: bool = false) -> void:
	if _sites.is_empty():
		return
	for i: int in _sites.size() if wait else 6:
		_place = (_place + 1) % _sites.size()
		_look_after(_sites[_place], point, wait)


func _look_after(site: Site, point: Vector3, wait: bool) -> void:
	var distance: float = WideAir.way(site.at.distance_to(Vector2(point.x, point.z)), point.y)
	if site.node == null and site.task < 0 and distance < FAR_M:
		site.task = WorkerThreadPool.add_task(_build.bind(site), false, "wide buildings")
	if site.task >= 0 and (wait or WorkerThreadPool.is_task_completed(site.task)):
		WorkerThreadPool.wait_for_task_completion(site.task)
		site.task = -1
		_show(site)
	elif site.node != null and distance > FAR_M + HYSTERESIS:
		site.node.queue_free()
		site.node = null


func _build(site: Site) -> void:
	var middle: Vector3 = Vector3(site.at.x, 0.0, site.at.y)
	site.close = _empty()
	site.far = _empty()
	if site.place != null:
		site.items = WideLayout.layout_of(_ground, site.place)
	for i: int in site.items.size() / WideLayout.FLOATS:
		var from: int = i * WideLayout.FLOATS
		var model: Model = _models[int(site.items[from])]
		var basis: Basis = Basis(Vector3.UP, site.items[from + 4]).scaled(Vector3.ONE * site.items[from + 5])
		var at: Vector3 = Vector3(site.items[from + 1], site.items[from + 2], site.items[from + 3]) - middle
		_copy(site.close, model, Transform3D(basis, at))
		_copy_block(site.far, model, Transform3D(basis, at))


static func _empty() -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


static func _copy(to: Array, model: Model, place: Transform3D) -> void:
	_append(
		to, place * model.vertices, Transform3D(place.basis, Vector3.ZERO) * model.normals, model.uvs, model.indices
	)


static func _append(
	to: Array,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array
) -> void:
	var all: PackedVector3Array = to[Mesh.ARRAY_VERTEX]
	var first: int = all.size()
	all.append_array(vertices)
	to[Mesh.ARRAY_VERTEX] = all
	var all_normals: PackedVector3Array = to[Mesh.ARRAY_NORMAL]
	all_normals.append_array(normals)
	to[Mesh.ARRAY_NORMAL] = all_normals
	var all_uvs: PackedVector2Array = to[Mesh.ARRAY_TEX_UV]
	all_uvs.append_array(uvs)
	to[Mesh.ARRAY_TEX_UV] = all_uvs
	var all_indices: PackedInt32Array = to[Mesh.ARRAY_INDEX]
	for index: int in indices:
		all_indices.append(first + index)
	to[Mesh.ARRAY_INDEX] = all_indices


## The box of a model with a ridge roof in the colours of its walls and roof: ten triangles.
static func _copy_block(to: Array, model: Model, place: Transform3D) -> void:
	var low: Vector3 = model.box.position
	var high: Vector3 = model.box.end
	var eaves: float = lerpf(maxf(low.y, 0.0), high.y, 0.62)
	var middle: float = (low.z + high.z) * 0.5
	var corners: PackedVector3Array = [
		Vector3(low.x, low.y, low.z),
		Vector3(high.x, low.y, low.z),
		Vector3(high.x, low.y, high.z),
		Vector3(low.x, low.y, high.z),
		Vector3(low.x, eaves, low.z),
		Vector3(high.x, eaves, low.z),
		Vector3(high.x, eaves, high.z),
		Vector3(low.x, eaves, high.z),
		Vector3(low.x, high.y, middle),
		Vector3(high.x, high.y, middle)
	]
	var faces: Array[PackedInt32Array] = [
		[0, 4, 5, 1], [1, 5, 9, 6, 2], [2, 6, 7, 3], [3, 7, 8, 4, 0], [4, 8, 9, 5], [6, 9, 8, 7]
	]
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for face: int in faces.size():
		var ring: PackedInt32Array = faces[face]
		var a: Vector3 = corners[ring[0]]
		var normal: Vector3 = (corners[ring[2]] - a).cross(corners[ring[1]] - a).normalized()
		var first: int = vertices.size()
		for corner: int in ring:
			vertices.append(corners[corner])
			normals.append(normal)
			uvs.append(model.roof if face >= 4 else model.wall)
		for k: int in range(1, ring.size() - 1):
			indices.append_array([first, first + k, first + k + 1])
	_append(to, place * vertices, Transform3D(place.basis, Vector3.ZERO) * normals, uvs, indices)


func _show(site: Site) -> void:
	var node: Node3D = Node3D.new()
	node.position = Vector3(site.at.x, 0.0, site.at.y)
	if not site.items.is_empty():
		var close: MeshInstance3D = _instance(site.close, _models[int(site.items[0])].material)
		close.visibility_range_end = NEAR_M
		var far: MeshInstance3D = _instance(site.far, _models[int(site.items[0])].material)
		far.visibility_range_begin = NEAR_M
		far.visibility_range_end = FAR_M
		node.add_child(close)
		node.add_child(far)
	site.close = []
	site.far = []
	site.node = node
	add_child(node)


static func _instance(arrays: Array, material: Material) -> MeshInstance3D:
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _read(scene: PackedScene) -> Model:
	var model: Model = Model.new()
	var root: Node = scene.instantiate()
	var arrays: Array = _empty()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		var place: Transform3D = GroundSurface._world_transform(part)
		for surface: int in part.mesh.get_surface_count():
			var data: Array = part.mesh.surface_get_arrays(surface)
			var piece: Model = Model.new()
			piece.vertices = data[Mesh.ARRAY_VERTEX]
			piece.normals = data[Mesh.ARRAY_NORMAL]
			piece.uvs = data[Mesh.ARRAY_TEX_UV]
			piece.indices = data[Mesh.ARRAY_INDEX]
			_copy(arrays, piece, place)
			if model.material == null:
				model.material = part.mesh.surface_get_material(surface)
	root.free()
	model.vertices = arrays[Mesh.ARRAY_VERTEX]
	model.normals = arrays[Mesh.ARRAY_NORMAL]
	model.uvs = arrays[Mesh.ARRAY_TEX_UV]
	model.indices = arrays[Mesh.ARRAY_INDEX]
	_measure(model)
	return model


## Box of the model and the palette colours of its largest wall and roof.
static func _measure(model: Model) -> void:
	var walls: Dictionary[Vector2, float] = {}
	var roofs: Dictionary[Vector2, float] = {}
	model.box = AABB(model.vertices[0], Vector3.ZERO)
	for vertex: Vector3 in model.vertices:
		model.box = model.box.expand(vertex)
	for i: int in range(0, model.indices.size(), 3):
		var a: Vector3 = model.vertices[model.indices[i]]
		var span: Vector3 = (model.vertices[model.indices[i + 1]] - a).cross(model.vertices[model.indices[i + 2]] - a)
		var uv: Vector2 = model.uvs[model.indices[i]]
		var up: float = model.normals[model.indices[i]].y
		if up > 0.3:
			roofs[uv] = roofs.get(uv, 0.0) + span.length()
		elif up > -0.3:
			walls[uv] = walls.get(uv, 0.0) + span.length()
	model.wall = _largest(walls, model.uvs[0])
	model.roof = _largest(roofs, model.wall)


static func _largest(areas: Dictionary[Vector2, float], otherwise: Vector2) -> Vector2:
	var best: Vector2 = otherwise
	var most: float = 0.0
	for uv: Vector2 in areas:
		if areas[uv] > most:
			most = areas[uv]
			best = uv
	return best
