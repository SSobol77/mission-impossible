# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Woods of the maps (M8-71): every map has them, they are shown, and an aircraft hits them.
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
	var stand: Transform3D = def.transform_of(0, 0)
	# The trees stay upright; one metre to the east the ground is 0.1 m higher.
	assert_vector(stand.basis.y).is_equal_approx(Vector3.UP * 8.5, Vector3.ONE * 0.06)
	var edge: Vector3 = stand.basis.z / stand.basis.z.x
	assert_float(edge.y - edge.z * -0.2).is_equal_approx(0.1, 0.011)


func test_the_map_shows_all_its_trees() -> void:
	var map: Node3D = auto_free((load(MISSIONS + "/m03/map.tscn") as PackedScene).instantiate())
	var woods: MapWoods = MapWoods.add_to(map)
	var shown: int = 0
	for node: Node in woods.get_children():
		shown += (node as MultiMeshInstance3D).multimesh.instance_count
	assert_int(shown).is_equal(WoodsDef.of_map(map).tree_count())
	var bare: Node3D = auto_free(Node3D.new())
	assert_object(MapWoods.add_to(bare)).is_null()


func test_an_aircraft_hits_a_wood_and_passes_over_it() -> void:
	var data: PackedByteArray = PackedByteArray()
	WoodsDef.append_tree(data, Vector3(100.0, 5.0, 60.0), 0.0, 8.0, Vector2.ZERO)
	var def: WoodsDef = WoodsDef.new()
	def.props = [null]
	def.trees = [data]
	def.crowns = PackedFloat32Array([3.0])
	var field: ObstacleField = ObstacleField.new(null, def)
	assert_bool(field.hits(Vector3(100.0, 9.0, 60.0), 1.0)).is_true()
	assert_bool(field.hits(Vector3(118.0, 9.0, 60.0), 1.0)).is_true()
	assert_bool(field.hits(Vector3(130.0, 9.0, 60.0), 1.0)).is_false()
	assert_bool(field.hits(Vector3(100.0, 14.5, 60.0), 1.0)).is_false()
