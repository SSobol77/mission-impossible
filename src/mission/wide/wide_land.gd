# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Draws the generated land around a map of the slim version (M8-96, docs/18-wide-land.md): chunks of 2 km appear ahead
## of the camera and go behind it. Worker threads work them out (`WideChunk`); the main thread takes at most one
## finished chunk per frame, so flying on never waits for the land.
##
## Presentation only. The height of the ground that aircraft and rounds meet is `WideGround`, which needs no chunk.
class_name WideLand
extends Node3D

const SHADER: Shader = preload("res://assets/env/wide/env_neu_wide_ground.gdshader")
## How far the land is drawn, by quality tier, metres.
const VIEW_M: PackedFloat32Array = [7500.0, 9500.0, 11500.0]
## Up to these distances of its middle a chunk is NEAR, MIDDLE and FAR, by quality tier.
const DETAIL_M: Array[Vector3] = [
	Vector3(2100.0, 4300.0, 7000.0), Vector3(2900.0, 5200.0, 8200.0), Vector3(3300.0, 6200.0, 9400.0)
]
## A chunk keeps its detail and its place this much longer, so that nothing flickers at a border.
const HYSTERESIS: float = 350.0
## Above this height a chunk nearer than the second distance is never coarser than FAR, metres.
const HIGH: float = 2500.0
const HIGH_DETAIL_M: float = 13000.0
## What the camera looks at is made first: chunks beside and behind it wait like ones this much farther away.
const BEHIND_M: float = 5000.0
const MAX_JOBS: int = 3
const TREE_VIEW_M: float = 2300.0
## Distance between the trees of a wood, by quality tier.
const TREE_STEP_M: PackedFloat32Array = [14.0, 10.5, 9.0]
## Up to the first distance every tree of a tile is drawn; at the end of the view this share of them is left.
const TREE_FULL_M: float = 800.0
const TREE_FAR_SHARE: float = 0.45
const HAZE_BLUE: float = 0.33
## Half of the flying area: a climb to the ceiling covers 40 to 55 km (M8-102).
const HALF_SIZE: float = 60000.0
const SOFT_MARGIN: float = 400.0

var ground: WideGround
var def: WideLandDef

## Sky and clouds over the land; null when the map has no sun.
var clouds: CloudSky

var _tier: int = 1
var _parts: Dictionary[Vector2i, Part] = {}
var _jobs: Dictionary[Vector2i, Job] = {}
var _wanted: Array[Vector2i] = []
var _middle: Vector3i = Vector3i(9999, 0, 9999)
var _materials: Dictionary[String, Variant] = {}
var _ahead: Vector2 = Vector2.ZERO
var _viewport: Viewport
var _card: QuadMesh
var _buildings: WideBuildings
var _railway: WideRailway
var _backdrop: WideBackdrop


## A chunk that is shown.
class Part:
	extends RefCounted
	var detail: WideChunk.Detail
	var node: MeshInstance3D
	var trees: Array[MultiMeshInstance3D] = []


class Job:
	extends RefCounted
	var chunk: WideChunk
	var task: int = -1


## The land for an instantiated map, or null where the map ends at its border: full version, phones, unknown biomes.
static func create(map: Node3D) -> WideLand:
	if not SlimBuild.has_wide_land() or map == null or not map.has_meta(&"biome"):
		return null
	var p_def: WideLandDef = WideLandDef.of_biome(str(map.get_meta(&"biome")))
	var solid: CollisionMapDef = CollisionMapDef.of_map(map)
	if p_def == null or solid == null:
		return null
	var land: WideLand = WideLand.new()
	land.clouds = CloudSky.create(map, p_def.meadow_color)
	land.name = "WideLand"
	land.def = p_def
	land.ground = WideGround.new(p_def, solid.ground)
	land._read_map(map)
	return land


## The whole flying area: 120 x 120 km.
static func bounds() -> MissionBoundsDef:
	var area: MissionBoundsDef = MissionBoundsDef.new()
	area.size = Vector2.ONE * HALF_SIZE * 2.0
	area.soft_margin = SOFT_MARGIN
	return area


func _ready() -> void:
	_tier = Quality.current_tier()
	Quality.tier_changed.connect(_on_tier_changed)
	_card = QuadMesh.new()
	_card.material = MapWoods.MATERIAL
	_card.custom_aabb = AABB(Vector3(-0.7, -0.2, -0.7), Vector3(1.4, 1.4, 1.4))
	if clouds != null:
		add_child(clouds)
	_buildings = WideBuildings.new(ground)
	_buildings.name = "Buildings"
	add_child(_buildings)
	var tracks: WideTracks = WideTracks.new(ground)
	tracks.name = "Tracks"
	add_child(tracks)
	_railway = WideRailway.new(ground)
	_railway.name = "Railway"
	add_child(_railway)
	_backdrop = WideBackdrop.new(ground, _tier, _materials)
	_backdrop.name = "Backdrop"
	add_child(_backdrop)
	# Mountains hide what stands behind them; the camera's own frustum already leaves out what is beside it.
	_viewport = get_viewport()
	_viewport.use_occlusion_culling = OS.get_environment("WIDE_NO_OCCLUSION") == ""


func _exit_tree() -> void:
	for job: Job in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.clear()
	_viewport.use_occlusion_culling = false


## What the shader needs from the map: its picture, so that the land goes on without an edge, and a clear horizon.
func _read_map(map: Node3D) -> void:
	var terrain: String = SlimGround.terrain_of(map)
	_materials = {
		"land_picture": def.picture,
		"picture_width": def.picture_width,
		"rock_color": def.rock_color,
		"meadow_color": def.meadow_color,
		"canopy_color": def.canopy_color,
		"water_color": def.water_color,
		"map_water_color": def.map_water_color,
		"road_color": def.road_color,
	}
	if terrain != "":
		_materials["map_picture"] = load(SlimGround.PICTURE % terrain)
	else:
		var photo: ShaderMaterial = _photo_material(map)
		if photo != null:
			_materials["map_picture"] = photo.get_shader_parameter(&"albedo_map")
			_materials["map_brightness"] = photo.get_shader_parameter(&"brightness")
			_materials["map_saturation"] = photo.get_shader_parameter(&"saturation")
			_materials["map_width"] = WideGround.MAP_HALF * 2.0
			_materials["map_fade"] = 500.0
	var air: WorldEnvironment = map.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if air != null and air.environment != null:
		air.environment = air.environment.duplicate(true) as Environment
		clear_air(air.environment, VIEW_M[Quality.current_tier()], clouds.def if clouds != null else null)
		_materials["sky_color"] = air.environment.fog_light_color


static func _photo_material(map: Node3D) -> ShaderMaterial:
	for node: Node in map.get_node(^"Terrain").find_children("Ground", "MeshInstance3D", true, false):
		var material: ShaderMaterial = (node as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if material != null and material.get_shader_parameter(&"albedo_map") != null:
			return material
	return null


## Blue haze that begins far out and has swallowed the ground before the last chunk ends. The sky takes its colour at
## the horizon and below it, so nobody sees where the land stops.
static func clear_air(air: Environment, view: float, look: CloudSkyDef = null) -> void:
	air.fog_depth_begin = view * 0.12
	air.fog_depth_end = view - WideGround.CHUNK * 0.55
	air.fog_depth_curve = 1.35
	air.fog_density = 1.0
	var sky: ProceduralSkyMaterial = air.sky.sky_material as ProceduralSkyMaterial if air.sky != null else null
	if sky == null:
		return
	var haze: Color = sky.sky_horizon_color.lerp(sky.sky_top_color, HAZE_BLUE)
	if look != null:
		haze = haze.lerp(look.haze_color, look.air_share)
		sky.sky_top_color = sky.sky_top_color.lerp(look.top_color, look.air_share)
	air.fog_light_color = haze
	sky.sky_horizon_color = haze
	sky.ground_horizon_color = haze
	sky.ground_bottom_color = haze
	sky.set_meta(MissionWeather.OPEN_HORIZON, true)


## Draws everything around `point` before the first frame.
func prepare(point: Vector3) -> void:
	_look_around(point)
	var jobs: Array[Job] = []
	for at: Vector2i in _wanted:
		jobs.append(_start(at, _detail_for(at, point, null)))
	_wanted.clear()
	for job: Job in jobs:
		WorkerThreadPool.wait_for_task_completion(job.task)
		_show(job.chunk)
	_jobs.clear()
	_buildings.update(point, true)
	_railway.update(point, true)
	_backdrop.update(point, WideAir.chunks(VIEW_M[_tier], point.y), true)
	_thin_woods(point)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var ahead: Vector3 = -camera.global_basis.z
	update_around(camera.global_position, Vector2(ahead.x, ahead.z).normalized())
	camera.far = maxf(view_distance(), sight(camera.global_position.y))


## `ahead` = where the camera looks on the ground plane; zero = everywhere.
func update_around(point: Vector3, ahead: Vector2 = Vector2.ZERO) -> void:
	_ahead = ahead
	_look_around(point)
	for at: Vector2i in _jobs:
		var job: Job = _jobs[at]
		if WorkerThreadPool.is_task_completed(job.task):
			WorkerThreadPool.wait_for_task_completion(job.task)
			_jobs.erase(at)
			_show(job.chunk)
			break
	while _jobs.size() < MAX_JOBS and not _wanted.is_empty():
		var at: Vector2i = _wanted.pop_front()
		if not _jobs.has(at):
			var shown: Part = _parts.get(at)
			_start(at, _detail_for(at, point, shown))
	_buildings.update(point)
	_railway.update(point)
	_backdrop.update(point, WideAir.chunks(VIEW_M[_tier], point.y))
	_thin_woods(point)


## Far plane of a camera that shows all of it, corners of the picture included.
func view_distance() -> float:
	return VIEW_M[Quality.current_tier()] * 1.25


## Far plane for a camera at `height`: behind the end of the haze.
func sight(height: float) -> float:
	return VIEW_M[_tier] * 1.25 * WideAir.haze(height).y


func chunk_count() -> int:
	return _parts.size()


func pending() -> int:
	return _jobs.size() + _wanted.size()


## Lists what is missing, nearest first, whenever the camera has moved to another eighth of a chunk, or up as
## far.
func _look_around(point: Vector3) -> void:
	var middle: Vector3i = Vector3i((point / (WideGround.CHUNK / 8.0)).floor())
	middle.y = maxi(middle.y, 2)
	if middle == _middle:
		return
	_middle = middle
	var range_m: float = WideAir.chunks(VIEW_M[_tier], point.y)
	var reach: int = ceili(range_m / WideGround.CHUNK) + 1
	var centre: Vector2i = Vector2i((Vector2(point.x, point.z) / WideGround.CHUNK).round())
	var view: float = range_m + WideGround.CHUNK * 0.5
	_wanted.clear()
	for j: int in range(centre.y - reach, centre.y + reach + 1):
		for i: int in range(centre.x - reach, centre.x + reach + 1):
			var at: Vector2i = Vector2i(i, j)
			if maxi(absi(i), absi(j)) <= 1 or _distance(at, point) > view:
				continue
			var part: Part = _parts.get(at)
			if part == null or part.detail != _detail_for(at, point, part):
				_wanted.append(at)
	_wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _urgency(a, point) < _urgency(b, point))
	for at: Vector2i in _parts.keys():
		if _distance(at, point) > view + HYSTERESIS:
			_remove(at)


func _urgency(at: Vector2i, point: Vector3) -> float:
	var distance: float = _distance(at, point)
	if _ahead == Vector2.ZERO or distance < WideGround.CHUNK:
		return distance
	var side: Vector2 = Vector2(at) * WideGround.CHUNK - Vector2(point.x, point.z)
	return distance + (0.0 if side.normalized().dot(_ahead) > 0.6 else BEHIND_M)


static func _distance(at: Vector2i, point: Vector3) -> float:
	return (Vector2(at) * WideGround.CHUNK).distance_to(Vector2(point.x, point.z))


## `shown` = the chunk as it is now, or null.
func _detail_for(at: Vector2i, point: Vector3, shown: Part) -> WideChunk.Detail:
	var distance: float = WideAir.way(_distance(at, point), point.y)
	for detail: int in 3:
		var limit: float = DETAIL_M[_tier][detail]
		if distance < limit + (HYSTERESIS if shown != null and shown.detail <= detail else 0.0):
			return detail as WideChunk.Detail
	# Seen from above, the squares of the horizon would show in the mountains.
	if point.y > HIGH and _distance(at, point) < HIGH_DETAIL_M:
		return WideChunk.Detail.FAR
	return WideChunk.Detail.HORIZON


func _start(at: Vector2i, detail: WideChunk.Detail) -> Job:
	var job: Job = Job.new()
	job.chunk = WideChunk.new(ground, at, detail, TREE_STEP_M[_tier])
	job.task = WorkerThreadPool.add_task(job.chunk.build, false, "wide land")
	_jobs[at] = job
	return job


func _show(chunk: WideChunk) -> void:
	_remove(chunk.at)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, chunk.arrays)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	for key: String in _materials:
		material.set_shader_parameter(key, _materials[key])
	material.set_shader_parameter(&"control", ImageTexture.create_from_image(chunk.control))
	material.set_shader_parameter(&"control_side", float(chunk.control.get_width()))
	mesh.surface_set_material(0, material)
	var part: Part = Part.new()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Land_%d_%d" % [chunk.at.x, chunk.at.y]
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(chunk.at.x - 0.5, 0.0, chunk.at.y - 0.5) * WideGround.CHUNK
	for i: int in chunk.trees.size():
		if not chunk.trees[i].is_empty():
			part.trees.append(_trees(chunk.trees[i], chunk.tree_middles[i]))
			node.add_child(part.trees[-1])
	if not chunk.hidden_by.is_empty():
		var hills: ArrayOccluder3D = ArrayOccluder3D.new()
		hills.set_arrays(chunk.hidden_by, chunk.hidden_by_indices)
		var occluder: OccluderInstance3D = OccluderInstance3D.new()
		occluder.occluder = hills
		node.add_child(occluder)
	add_child(node)
	part.detail = chunk.detail
	part.node = node
	_parts[chunk.at] = part
	if not chunk.nodes.is_empty():
		ground.remember(chunk.at, chunk.nodes)


func _trees(data: PackedFloat32Array, middle: Vector3) -> MultiMeshInstance3D:
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _card
	multimesh.instance_count = data.size() / WideChunk.TREE_FLOATS
	multimesh.buffer = data
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The view range counts from here.
	node.position = middle
	node.visibility_range_end = TREE_VIEW_M
	return node


## Fewer trees in the tiles farther away, where they stand close together on the screen anyway.
func _thin_woods(point: Vector3) -> void:
	for part: Part in _parts.values():
		for tile: MultiMeshInstance3D in part.trees:
			var distance: float = point.distance_to(part.node.position + tile.position)
			var share: float = lerpf(1.0, TREE_FAR_SHARE, smoothstep(TREE_FULL_M, TREE_VIEW_M, distance))
			tile.multimesh.visible_instance_count = ceili(tile.multimesh.instance_count * share)


func _remove(at: Vector2i) -> void:
	var part: Part = _parts.get(at)
	if part == null:
		return
	part.node.queue_free()
	_parts.erase(at)
	ground.forget(at)


func _on_tier_changed(tier: QualityProfile.Tier) -> void:
	_tier = tier
	_middle = Vector3i(9999, 0, 9999)
