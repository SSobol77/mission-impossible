# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Woods of the maps (M8-71, M8-77): every map has them, they are shown, and an aircraft hits them.
extends GdUnitTestSuite

const MISSIONS: String = "res://content/missions"
const MAPS: String = "res://content/maps"


func _woods_files() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for root: String in [MISSIONS, MAPS]:
		for folder: String in DirAccess.get_directories_at(root):
			if ResourceLoader.exists(root.path_join(folder).path_join("map.tscn")):
				out.append(root.path_join(folder).path_join(WoodsDef.FILE_NAME))
	return out


func test_every_map_has_valid_woods() -> void:
	var files: PackedStringArray = _woods_files()
	assert_int(files.size()).is_greater_equal(27)
	for path: String in files:
		assert_bool(ResourceLoader.exists(path)).override_failure_message(path).is_true()
		var def: WoodsDef = load(path) as WoodsDef
		assert_array(def.validate()).override_failure_message(path).is_empty()
		assert_int(def.tree_count()).override_failure_message(path).is_greater(50)


func test_a_tree_keeps_its_place_in_ten_bytes() -> void:
	var data: PackedByteArray = PackedByteArray()
	WoodsDef.append_tree(data, Vector3(-1234.5, 67.8, 2999.9), 90.0, 8.5, Vector2(0.1, -0.2))
	assert_int(data.size()).is_equal(WoodsDef.BYTES_PER_TREE)
	var def: WoodsDef = WoodsDef.new()
	def.trees = [data]
	var foot: Vector4 = def.place(0, 0)
	assert_vector(Vector3(foot.x, foot.y, foot.z)).is_equal_approx(Vector3(-1234.5, 67.8, 2999.9), Vector3.ONE * 0.06)
	assert_float(foot.w).is_equal_approx(8.5, 0.05)
	assert_vector(def.rise_of(0, 0)).is_equal_approx(Vector2(0.1, -0.2), Vector2.ONE * 0.003)


func _shown(woods: MapWoods) -> int:
	var count: int = 0
	for node: Node in woods.get_children():
		if node is MultiMeshInstance3D:
			count += (node as MultiMeshInstance3D).multimesh.instance_count
	return count


func test_a_patch_of_forest_becomes_many_trees() -> void:
	var map: Node3D = auto_free((load(MISSIONS + "/m03/map.tscn") as PackedScene).instantiate())
	var woods: MapWoods = MapWoods.add_to(map)
	assert_int(_shown(woods)).is_equal(woods.tree_count())
	assert_int(woods.tree_count()).is_greater(WoodsDef.of_map(map).tree_count() * 10)
	var bare: Node3D = auto_free(Node3D.new())
	assert_object(MapWoods.add_to(bare)).is_null()


func test_scattered_plants_of_a_map_are_drawn_as_trees() -> void:
	for map_path: String in [MISSIONS + "/m03/map.tscn", MISSIONS + "/m07/map.tscn", MAPS + "/green_plateau/map.tscn"]:
		var map: Node3D = auto_free((load(map_path) as PackedScene).instantiate())
		MapWoods.add_to(map)
		var plants: int = 0
		for node: Node in map.find_children("*", "PropScatter", true, false):
			var scatter: PropScatter = node as PropScatter
			var plant: bool = TreeLook.plant_of(scatter.prop_scene) != &""
			plants += int(plant)
			assert_bool(scatter.visible).override_failure_message(scatter.name).is_equal(not plant)
		assert_int(plants).override_failure_message(map_path).is_greater(0)


func test_every_plant_has_a_drawing() -> void:
	for looks: Dictionary in [TreeLook.MODELS, TreeLook.PATCHES]:
		for plant: StringName in looks:
			var kinds: Array = looks[plant]
			for i: int in range(1 if looks == TreeLook.MODELS else 0, kinds.size()):
				assert_bool(TreeLook.Kind.values().has(kinds[i])).override_failure_message(plant).is_true()
	for path: String in _woods_files():
		for kind: String in (load(path) as WoodsDef).kinds:
			var known: bool = TreeLook.MODELS.has(StringName(kind)) or TreeLook.PATCHES.has(StringName(kind))
			assert_bool(known).override_failure_message("%s in %s" % [kind, path]).is_true()


func test_far_tiles_keep_only_the_outline_of_the_woods() -> void:
	var map: Node3D = auto_free((load(MISSIONS + "/m03/map.tscn") as PackedScene).instantiate())
	var woods: MapWoods = MapWoods.add_to(map)
	var near: int = 0
	for node: Node in woods.get_children():
		var tile: MultiMeshInstance3D = node as MultiMeshInstance3D
		if tile.name.begins_with("Near"):
			near += 1
			assert_float(tile.visibility_range_end).is_greater(500.0)
		else:
			assert_float(tile.visibility_range_end).is_equal(0.0)
	assert_int(near).is_greater(0)
	woods.show_all_trees()
	for node: Node in woods.get_children():
		assert_float((node as MultiMeshInstance3D).visibility_range_end).is_equal(0.0)


func test_an_aircraft_hits_a_wood_and_passes_over_it() -> void:
	var data: PackedByteArray = PackedByteArray()
	WoodsDef.append_tree(data, Vector3(100.0, 5.0, 60.0), 0.0, 8.0, Vector2.ZERO)
	var def: WoodsDef = WoodsDef.new()
	def.kinds = PackedStringArray(["env_neu_wood_leaf"])
	def.trees = [data]
	def.crowns = PackedFloat32Array([3.0])
	var field: ObstacleField = ObstacleField.new(null, def)
	assert_bool(field.hits(Vector3(100.0, 9.0, 60.0), 1.0)).is_true()
	assert_bool(field.hits(Vector3(118.0, 9.0, 60.0), 1.0)).is_true()
	assert_bool(field.hits(Vector3(130.0, 9.0, 60.0), 1.0)).is_false()
	assert_bool(field.hits(Vector3(100.0, 14.5, 60.0), 1.0)).is_false()
