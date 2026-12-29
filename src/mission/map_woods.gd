# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shows every tree and bush of a map (M8-71, M8-77): the woods of `WoodsDef`, whose patches become single trees, and
## the plants the map itself scatters. Each tree is a card that turns to the camera (`env_neu_tree.gdshader`); all kinds
## of a tile share one MultiMesh, so a tile costs one or two draw calls and the renderer leaves out the tiles behind the
## camera. It also paints the mask by which the ground shaders draw the floor of the woods and the shade below trees.
class_name MapWoods
extends Node3D

const TILE: float = 1000.0
const NODE_NAME: StringName = &"Woods"
const MATERIAL: ShaderMaterial = preload("res://assets/env/trees/env_neu_tree_material.tres")
## Trees of one patch of forest at any distance, further trees and bushes only near the camera; by quality tier.
const PATCH_TREES: PackedInt32Array = [9, 12, 12]
const PATCH_MORE_TREES: PackedInt32Array = [9, 17, 17]
const PATCH_BUSHES: PackedInt32Array = [0, 4, 4]
## Distance from the camera to the middle of a tile up to which it shows all of its trees.
const NEAR_M: PackedFloat32Array = [1100.0, 1600.0, 1600.0]
## The same in the slim version, at every tier (M8-82).
const SLIM_PATCH_TREES: int = 6
const SLIM_PATCH_MORE_TREES: int = 4
const SLIM_NEAR_M: float = 600.0
const MASK_SIZES: PackedInt32Array = [1024, 2048, 2048]
const FLOATS: int = 16

## The woods whose shade the ground shaders draw.
static var _shown: MapWoods

## Per tile (x, z; y = 1 for the trees that only stand near the camera): transform (12) and custom data (4) of each
## tree, as MultiMesh wants them.
var _tiles: Dictionary[Vector3i, PackedFloat32Array] = {}
## x, z and radius of the shade on the ground; w = its strength.
var _shades: PackedVector4Array = PackedVector4Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Adds the plants to an instantiated map scene; returns null for a map without any.
static func add_to(map: Node3D) -> MapWoods:
	SlimGround.show_for(map)
	var woods: MapWoods = MapWoods.new()
	woods.name = NODE_NAME
	woods._rng.seed = 76
	var tier: int = Quality.current_tier()
	var def: WoodsDef = WoodsDef.of_map(map)
	if def != null:
		woods._take_woods(def, tier)
	woods._take_props(map)
	if woods._tiles.is_empty():
		woods.free()
		RenderingServer.global_shader_parameter_set(&"woods_place", Vector3.ZERO)
		return null
	woods._show()
	woods._set_near(_near_m(tier))
	woods._paint_shades(MASK_SIZES[tier])
	_shown = woods
	map.add_child(woods)
	return woods


func _ready() -> void:
	Quality.tier_changed.connect(_on_tier_changed)


## For pictures of a whole map from high above: no distance hides a tree.
func show_all_trees() -> void:
	_set_near(0.0)


func _on_tier_changed(tier: QualityProfile.Tier) -> void:
	_set_near(_near_m(tier))


static func _near_m(tier: int) -> float:
	return SLIM_NEAR_M if SlimBuild.is_active() else NEAR_M[tier]


func _set_near(distance: float) -> void:
	for tile: Node in get_children():
		if tile.name.begins_with("Near"):
			(tile as MultiMeshInstance3D).visibility_range_end = distance


func _exit_tree() -> void:
	if _shown == self:
		_shown = null
		RenderingServer.global_shader_parameter_set(&"woods_place", Vector3.ZERO)


func tree_count() -> int:
	var count: int = 0
	for data: PackedFloat32Array in _tiles.values():
		count += data.size() / FLOATS
	return count


func _take_woods(def: WoodsDef, tier: int) -> void:
	for kind: int in def.kinds.size():
		var plant: StringName = StringName(def.kinds[kind])
		for i: int in def.count_of(kind):
			if TreeLook.PATCHES.has(plant):
				_grow_patch(TreeLook.PATCHES[plant], def.place(kind, i), def.rise_of(kind, i), tier)
			else:
				_plant(plant, def.place(kind, i))


## The scattered plants of the map scene; their simple models stay as data for the generators and are not drawn.
func _take_props(map: Node3D) -> void:
	for node: Node in map.find_children("*", "PropScatter", true, false):
		var scatter: PropScatter = node as PropScatter
		var plant: StringName = TreeLook.plant_of(scatter.prop_scene)
		if plant == &"":
			continue
		scatter.visible = false
		for i: int in scatter.instances.size() / PropScatter.FLOATS_PER_INSTANCE:
			var at: Transform3D = scatter.instance_transform(i)
			_plant(plant, Vector4(at.origin.x, at.origin.y, at.origin.z, at.basis.y.length()))


func _plant(plant: StringName, foot: Vector4) -> void:
	var model: Array = TreeLook.MODELS[plant]
	var size: float = model[0]
	var height: float = foot.w * size
	var kind: int = model[_rng.randi_range(1, model.size() - 1)]
	var frost: float = TreeLook.FROST.get(plant, 0.0)
	_add(kind, Vector3(foot.x, foot.y, foot.z), height, frost)
	var reach: float = height * (0.75 if TreeLook.is_low(kind) else 0.55)
	_shades.append(Vector4(foot.x, foot.z, maxf(reach, 2.0), 0.7))


## Single trees instead of a patch: evenly spread over the disc, higher in the middle, bushes along the edge.
func _grow_patch(kinds: Array, foot: Vector4, rise: Vector2, tier: int) -> void:
	var is_slim: bool = SlimBuild.is_active()
	var lasting: int = SLIM_PATCH_TREES if is_slim else PATCH_TREES[tier]
	var trees: int = lasting + (SLIM_PATCH_MORE_TREES if is_slim else PATCH_MORE_TREES[tier])
	var bushes: int = 0 if is_slim else PATCH_BUSHES[tier]
	var radius: float = TreeLook.PATCH_WIDTH * foot.w * 0.5
	var ground: float = foot.y + TreeLook.PATCH_SINK * foot.w
	var turn: float = _rng.randf() * TAU
	# Every n-th tree is one of those that stay, so the patch keeps its outline from afar.
	var stay: float = float(lasting) / trees
	for i: int in trees + bushes:
		var bush: bool = i >= trees
		var out: float = _rng.randf_range(0.9, 1.12) if bush else sqrt((i + 0.5) / trees)
		var angle: float = turn + i * 2.39996 + _rng.randf_range(-0.3, 0.3)
		var at: Vector2 = Vector2.from_angle(angle) * radius * (out + _rng.randf_range(-0.07, 0.07))
		var height: float = foot.w * (_rng.randf_range(0.95, 1.3) - 0.2 * out)
		var kind: int = kinds[_rng.randi_range(0, kinds.size() - 1)]
		if kind == TreeLook.Kind.SAPLING:
			height *= 0.7
		if bush:
			kind = TreeLook.Kind.BUSH_A if _rng.randf() < 0.5 else TreeLook.Kind.BUSH_B
			height = _rng.randf_range(1.6, 2.8)
		var near: bool = bush or floori((i + 1) * stay) == floori(i * stay)
		_add(kind, Vector3(foot.x + at.x, ground + rise.dot(at) - 0.04 * height, foot.z + at.y), height, 0.0, near)
	_shades.append(Vector4(foot.x, foot.z, radius * 1.12, 0.85))


func _add(kind: int, foot: Vector3, height: float, frost: float, near: bool = false) -> void:
	var tile: Vector3i = Vector3i(roundi(foot.x / TILE), 1 if near else 0, roundi(foot.z / TILE))
	var data: PackedFloat32Array = _tiles.get(tile, PackedFloat32Array())
	var mirror: float = -1.0 if _rng.randf() < 0.5 else 1.0
	data.append_array(
		[
			height,
			0.0,
			0.0,
			foot.x,
			0.0,
			height,
			0.0,
			foot.y,
			0.0,
			0.0,
			height,
			foot.z,
			kind,
			_rng.randf(),
			frost,
			mirror
		]
	)
	_tiles[tile] = data


func _show() -> void:
	var card: QuadMesh = QuadMesh.new()
	card.material = MATERIAL
	card.custom_aabb = AABB(Vector3(-0.7, -0.2, -0.7), Vector3(1.4, 1.4, 1.4))
	for tile: Vector3i in _tiles:
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = card
		multimesh.instance_count = _tiles[tile].size() / FLOATS
		multimesh.buffer = _tiles[tile]
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = "%s_%d_%d" % ["Near" if tile.y == 1 else "Wood", tile.x + 8, tile.z + 8]
		node.multimesh = multimesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## A picture of the map from above: white where trees keep the light from the ground.
func _paint_shades(pixels: int) -> void:
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for shade: Vector4 in _shades:
		low = low.min(Vector2(shade.x, shade.y) - Vector2.ONE * shade.z)
		high = high.max(Vector2(shade.x, shade.y) + Vector2.ONE * shade.z)
	low -= Vector2.ONE * 20.0
	var width: float = maxf(high.x - low.x, high.y - low.y) + 20.0
	var picture: Image = Image.create_empty(pixels, pixels, false, Image.FORMAT_LA8)
	picture.fill(Color(0.0, 0.0, 0.0, 1.0))
	var stamps: Dictionary[Vector2i, Image] = {}
	for shade: Vector4 in _shades:
		var size: int = maxi(ceili(shade.z * 2.0 / width * pixels) + 1, 3)
		var key: Vector2i = Vector2i(size, roundi(shade.w * 100.0))
		if not stamps.has(key):
			stamps[key] = _stamp(size, shade.w)
		var corner: Vector2 = (Vector2(shade.x, shade.y) - low) / width * pixels - Vector2.ONE * size * 0.5
		picture.blend_rect(stamps[key], Rect2i(0, 0, size, size), Vector2i(corner.round()))
	picture.convert(Image.FORMAT_L8)
	var texture: ImageTexture = ImageTexture.create_from_image(picture)
	RenderingServer.global_shader_parameter_set(&"woods_mask", texture)
	RenderingServer.global_shader_parameter_set(&"woods_place", Vector3(low.x, low.y, 1.0 / width))
	set_meta(&"shade", texture)


static func _stamp(size: int, strength: float) -> Image:
	var stamp: Image = Image.create_empty(size, size, false, Image.FORMAT_LA8)
	for y: int in size:
		for x: int in size:
			var out: float = Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * size * 0.5) / (size * 0.5)
			stamp.set_pixel(x, y, Color(1.0, 1.0, 1.0, strength * smoothstep(1.0, 0.45, out)))
	return stamp
