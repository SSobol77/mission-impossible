# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Woods and bushes of every map (M8-71): `woods.tres` beside each map.tscn.
##
##   godot --headless --path . -s tools/gen_woods.gd               # write
##   godot --headless --path . -s tools/gen_woods.gd -- --check    # compare, exit code 1 when stale
##   ... -- m03 green_plateau                                      # only these maps
##
## Trees stay clear of water, roads, buildings, props, unit places and lanes. They are lower than the clearance of
## the flight floor (tools/gen_collision_maps.gd), so no aircraft has to climb over them.
extends SceneTree

const MAP_ROOTS: PackedStringArray = ["res://content/missions", "res://content/maps"]
const FOLDER: String = "res://assets/env/tree_pack/props/env_neu_%s.glb"
const LEAF: String = "wood_leaf"
const CONIFER: String = "wood_conifer"
## Kind -> [number, lowest and highest height in metres, share that stands in the woods].
const BIOMES: Dictionary[String, Dictionary] = {
	"testmap":
	{
		LEAF: [950, 7.0, 8.8, 0.8],
		CONIFER: [300, 7.4, 8.8, 0.8],
		"tree_pack_tree_a": [190, 6.0, 9.0, 0.3],
		"tree_pack_tree_b": [190, 5.6, 8.5, 0.3],
		"tree_pack_bush_a": [500, 1.4, 2.8, 0.4],
	},
	"iron_valley":
	{
		LEAF: [350, 6.5, 8.0, 0.8],
		CONIFER: [950, 7.2, 8.8, 0.8],
		"tree_pack_pine_b": [450, 6.5, 9.0, 0.3],
		"tree_pack_bush_b": [500, 1.4, 2.6, 0.3],
	},
	"ash_coast":
	{
		LEAF: [350, 6.0, 7.5, 0.8],
		CONIFER: [900, 7.0, 8.6, 0.8],
		"tree_pack_pine_a": [450, 6.0, 9.0, 0.3],
		"tree_pack_bush_b": [600, 1.2, 2.4, 0.3],
	},
	"red_citadel":
	{
		CONIFER: [1400, 7.2, 8.8, 0.8],
		"tree_pack_pine_a": [450, 6.5, 9.0, 0.3],
		"tree_pack_bush_b": [450, 1.2, 2.4, 0.4],
	},
	"green_plateau":
	{
		LEAF: [350, 7.0, 8.8, 0.8],
		CONIFER: [450, 7.4, 8.8, 0.8],
	},
	"death_valley":
	{
		CONIFER: [160, 6.0, 7.5, 0.8],
		"tree_pack_bush_a": [500, 1.2, 2.6, 0.6],
		"tree_pack_bush_b": [600, 1.2, 2.6, 0.5],
	},
}
## Width of a patch of forest and its solid radius per metre of height (tools/gen_wood_patches.py).
const PATCH: float = 6.4
const PATCH_CROWN: float = 2.8
const TREE_CROWN: float = 0.3
## Neighbouring patches stand this share of their width apart.
const PATCH_STEP: float = 0.66
## Bushes do not stop an aircraft.
const MIN_SOLID_HEIGHT: float = 5.5
## The ground below a patch may differ this much from a slope.
const MAX_BUMP: float = 1.5
## The noise that sets where the woods are, and how much larger they are than the patches that fill them.
const WOOD_SCALE: float = 1.0 / 520.0
const WOOD_ROOM: float = 1.7
const EDGE: float = 380.0
const MAX_SLOPE: float = 0.4
const SHORE: float = 1.5
const LANE_CLEAR: float = 24.0
const MARKER_CLEAR: float = 45.0
## Roads and rivers: no tree within this distance.
const VERGE: float = 7.0
const PROP_CLEAR: float = 4.0
const BUILDING_CLEAR: float = 14.0
## Trees of the maps themselves; everything else needs more room.
const TREE_WORDS: PackedStringArray = ["tree", "pine", "oak", "poplar", "birch", "bush", "grass", "rock"]
const GROUND_MESH_SIZE: float = 700.0
const CELL: float = 16.0

var _check: bool = false
var _stale: PackedStringArray = PackedStringArray()
var _solids: Dictionary[Mesh, TriangleMesh] = {}
## Places taken: x, z, radius, in cells of CELL metres.
var _taken: Dictionary[Vector2i, PackedVector3Array] = {}
var _grounds: Array[MeshInstance3D] = []
var _wet: Array[MeshInstance3D] = []
var _sea: float = -INF
## Noise above this is a wood.
var _wood_level: float = 0.0


func _initialize() -> void:
	await process_frame
	var only: PackedStringArray = OS.get_cmdline_user_args()
	_check = only.has("--check")
	if _check:
		only.remove_at(only.find("--check"))
	for dir: String in MAP_ROOTS:
		for key: String in DirAccess.get_directories_at(dir):
			var path: String = "%s/%s/map.tscn" % [dir, key]
			if ResourceLoader.exists(path) and (only.is_empty() or only.has(key)):
				_do_map(path)
	for path: String in _stale:
		printerr("stale: %s (run tools/gen_woods.gd)" % path)
	print("woods: %s" % ("%d stale" % _stale.size() if _check else "written"))
	quit(1 if _check and not _stale.is_empty() else 0)


func _do_map(path: String) -> void:
	var map: Node3D = (load(path) as PackedScene).instantiate()
	root.add_child(map)
	var chunk: Node = map.find_child("env_neu_*_terrain_00", true, false)
	var biome: String = String(chunk.name).trim_prefix("env_neu_").trim_suffix("_terrain_00")
	_survey(map)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(biome)
	var woods: FastNoiseLite = FastNoiseLite.new()
	woods.seed = 71 + biome.length()
	woods.frequency = WOOD_SCALE
	woods.fractal_octaves = 2
	var bounds: MissionBoundsDef = map.get_meta(&"bounds")
	var area: Rect2 = bounds.rect().grow(EDGE)
	var def: WoodsDef = WoodsDef.new()
	var kinds: Dictionary = BIOMES[biome]
	_wood_level = _level(kinds, area, woods)
	for kind: String in kinds:
		var numbers: Array = kinds[kind]
		var plan: PackedFloat32Array = PackedFloat32Array(numbers)
		var patch: bool = kind == LEAF or kind == CONIFER
		def.trees.append(_plant(plan, patch, area, woods, rng))
		def.crowns.append(PATCH_CROWN if patch else TREE_CROWN if plan[1] > MIN_SOLID_HEIGHT else 0.0)
	var out: String = path.get_base_dir().path_join(WoodsDef.FILE_NAME)
	_store(out, _text(def, kinds))
	print("%s: %d trees" % [out, def.tree_count()])
	map.free()


## The level that leaves just enough room for the patches.
func _level(kinds: Dictionary, area: Rect2, woods: FastNoiseLite) -> float:
	var needed: float = 0.0
	for kind: String in [LEAF, CONIFER]:
		if kinds.has(kind):
			var plan: Array = kinds[kind]
			var numbers: PackedFloat32Array = PackedFloat32Array(plan)
			needed += numbers[0] * numbers[3] * pow(PATCH * numbers[2] * PATCH_STEP, 2.0) * WOOD_ROOM
	var samples: PackedFloat32Array = PackedFloat32Array()
	for i: int in 100:
		for j: int in 100:
			samples.append(woods.get_noise_2dv(area.position + area.size * Vector2(i, j) / 99.0))
	samples.sort()
	return samples[clampi(roundi(samples.size() * (1.0 - needed / area.get_area())), 0, samples.size() - 1)]


# --- What is already there ---------------------------------------------------------------------------


func _survey(map: Node3D) -> void:
	_taken.clear()
	_grounds.clear()
	_wet.clear()
	_sea = -INF
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		if _within(map, mesh, ["Water", "Roads"]):
			_wet.append(mesh)
		elif box.size.x > GROUND_MESH_SIZE:
			_grounds.append(mesh)
			var material: ShaderMaterial = mesh.get_active_material(0) as ShaderMaterial
			var level: Variant = material.get_shader_parameter(&"sea_level_m") if material != null else null
			if level is float:
				_sea = level
		else:
			_take_box(box.grow(BUILDING_CLEAR))
	for node: Node in map.find_children("*", "PropScatter", true, false):
		var scatter: PropScatter = node as PropScatter
		var aabb: AABB = PropScatter.extract_mesh(scatter.prop_scene).get_aabb()
		var half: float = maxf(aabb.size.x, aabb.size.z) * 0.5
		var title: String = scatter.prop_scene.resource_path.get_file()
		var clear: float = BUILDING_CLEAR
		for word: String in TREE_WORDS:
			if title.contains(word):
				clear = PROP_CLEAR
				half = 0.0
		for i: int in range(0, scatter.instances.size(), PropScatter.FLOATS_PER_INSTANCE):
			var radius: float = half * scatter.instances[i + 4] + clear
			_take(Vector2(scatter.instances[i], scatter.instances[i + 2]), radius)
	for marker: Node in MapMarkers.collect(map):
		if marker is LanePath3D:
			for point: Vector3 in (marker as LanePath3D).curve.tessellate_even_length(5, 12.0):
				var at: Vector3 = (marker as LanePath3D).global_transform * point
				_take(Vector2(at.x, at.z), LANE_CLEAR)
		else:
			var place: Vector3 = (marker as Node3D).global_position
			var spread: float = (marker as SpawnMarker3D).spread_radius if marker is SpawnMarker3D else 0.0
			_take(Vector2(place.x, place.z), maxf(MARKER_CLEAR, spread))


func _within(map: Node, node: Node, names: Array[String]) -> bool:
	var at: Node = node
	while at != map:
		if names.has(String(at.name)):
			return true
		at = at.get_parent()
	return false


func _take_box(box: AABB) -> void:
	var x: float = box.position.x
	while x < box.end.x + CELL:
		var z: float = box.position.z
		while z < box.end.z + CELL:
			_take(Vector2(minf(x, box.end.x), minf(z, box.end.z)), CELL * 0.75)
			z += CELL
		x += CELL


func _take(at: Vector2, radius: float) -> void:
	for i: int in range(floori((at.x - radius) / CELL), floori((at.x + radius) / CELL) + 1):
		for j: int in range(floori((at.y - radius) / CELL), floori((at.y + radius) / CELL) + 1):
			var members: PackedVector3Array = _taken.get(Vector2i(i, j), PackedVector3Array())
			members.append(Vector3(at.x, at.y, radius))
			_taken[Vector2i(i, j)] = members


## Whether nothing stands within `own` metres.
func _is_free(at: Vector2, own: float) -> bool:
	for i: int in range(floori((at.x - own) / CELL), floori((at.x + own) / CELL) + 1):
		for j: int in range(floori((at.y - own) / CELL), floori((at.y + own) / CELL) + 1):
			for place: Vector3 in _taken.get(Vector2i(i, j), PackedVector3Array()):
				var apart: float = place.z + own
				if Vector2(place.x, place.y).distance_squared_to(at) < apart * apart:
					return false
	return true


# --- Planting ----------------------------------------------------------------------------------------


func _plant(
	plan: PackedFloat32Array, patch: bool, area: Rect2, woods: FastNoiseLite, rng: RandomNumberGenerator
) -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	var count: int = roundi(plan[0])
	var inside: int = roundi(count * plan[3])
	for tries: int in count * 80:
		var planted: int = data.size() / WoodsDef.BYTES_PER_TREE
		if planted >= count:
			break
		var at: Vector2 = Vector2(
			rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)
		)
		# When the woods are full, the rest becomes groves in the open.
		if planted < inside and tries < count * 50 and woods.get_noise_2dv(at) < _wood_level:
			continue
		var height: float = rng.randf_range(plan[1], plan[2])
		var half: float = PATCH * height * 0.5 if patch else 2.0
		if not _is_free(at, half * PATCH_STEP if patch else 0.0) or not _is_land(at, half):
			continue
		var y: float = _ground_at(at)
		if y == -INF or y < _sea + SHORE:
			continue
		var reach: float = half * 0.8
		var rise: Vector2 = Vector2(
			_ground_at(at + Vector2(reach, 0)) - _ground_at(at - Vector2(reach, 0)),
			_ground_at(at + Vector2(0, reach)) - _ground_at(at - Vector2(0, reach))
		)
		rise /= 2.0 * reach
		if not rise.is_finite() or rise.length() > MAX_SLOPE or (patch and not _is_even(at, y, rise, reach)):
			continue
		var foot: Vector3 = Vector3(at.x, y - (0.12 if patch else 0.03) * height, at.y)
		WoodsDef.append_tree(data, foot, rng.randf_range(0.0, 360.0), height, rise if patch else Vector2.ZERO)
		_take(at, half * PATCH_STEP)
	return data


## No water and no road in a square around the place.
func _is_land(at: Vector2, half: float) -> bool:
	var steps: int = ceili((half + VERGE) / 9.0)
	for i: int in range(-steps, steps + 1):
		for j: int in range(-steps, steps + 1):
			var point: Vector2 = at + Vector2(i, j) / steps * (half + VERGE)
			for mesh: MeshInstance3D in _wet:
				if _surface(mesh, point) > -INF:
					return false
	return true


func _is_even(at: Vector2, y: float, rise: Vector2, reach: float) -> bool:
	for i: int in range(-1, 2):
		for j: int in range(-1, 2):
			var offset: Vector2 = Vector2(i, j) * reach
			var ground: float = _ground_at(at + offset)
			if absf(ground - y - rise.dot(offset)) > MAX_BUMP or ground < _sea + SHORE:
				return false
	return true


func _ground_at(at: Vector2) -> float:
	var height: float = -INF
	for mesh: MeshInstance3D in _grounds:
		height = maxf(height, _surface(mesh, at))
	return height


## Height of a mesh at a place; -INF beside it.
func _surface(node: MeshInstance3D, at: Vector2) -> float:
	var from: Vector3 = node.to_local(Vector3(at.x, 2000.0, at.y))
	var box: AABB = node.get_aabb()
	if from.x < box.position.x or from.x > box.end.x or from.z < box.position.z or from.z > box.end.z:
		return -INF
	if not _solids.has(node.mesh):
		_solids[node.mesh] = node.mesh.generate_triangle_mesh()
	var hit: Dictionary = _solids[node.mesh].intersect_ray(from, Vector3.DOWN)
	if hit.is_empty():
		return -INF
	var point: Vector3 = hit["position"]
	return node.to_global(point).y


# --- Files -------------------------------------------------------------------------------------------


func _text(def: WoodsDef, kinds: Dictionary) -> String:
	var out: String = '[gd_resource type="Resource" script_class="WoodsDef" format=4]\n\n'
	out += '[ext_resource type="Script" path="res://src/data/woods_def.gd" id="1_woods"]\n'
	var props: PackedStringArray = PackedStringArray()
	var trees: PackedStringArray = PackedStringArray()
	for kind: String in kinds:
		out += '[ext_resource type="PackedScene" path="%s" id="%s"]\n' % [FOLDER % kind, kind]
		props.append('ExtResource("%s")' % kind)
		trees.append('PackedByteArray("%s")' % Marshalls.raw_to_base64(def.trees[trees.size()]))
	out += '\n[resource]\nscript = ExtResource("1_woods")\n'
	out += "props = Array[PackedScene]([%s])\n" % ", ".join(props)
	out += "trees = Array[PackedByteArray]([%s])\n" % ", ".join(trees)
	var crowns: PackedStringArray = PackedStringArray()
	for crown: float in def.crowns:
		crowns.append(String.num(crown, 2))
	return out + "crowns = PackedFloat32Array(%s)\n" % ", ".join(crowns)


## Writes the file, or with --check notes a difference.
func _store(path: String, text: String) -> void:
	if _check:
		if FileAccess.get_file_as_string(path) != text:
			_stale.append(path)
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
