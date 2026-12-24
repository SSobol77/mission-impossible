# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const LOD0: String = "res://assets/aircraft/blue/bomber_t1/ac_blu_bomber_t1.glb"
const LOD1: String = "res://assets/aircraft/blue/bomber_t1/ac_blu_bomber_t1_lod1.glb"
const JET_LOD0: String = "res://assets/aircraft/blue/fighter_t3/ac_blu_fighter_t3.glb"
const DMG: String = "res://assets/palette/pal_neu_material_dmg.tres"
const AIRCRAFT_DIR: String = "res://content/aircraft"


func _model(path: String) -> Node3D:
	var model: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	add_child(model)
	auto_free(model)
	return model


func test_lod1_child_and_visibility_ranges() -> void:
	var model: Node3D = _model(LOD0)
	var near: Array[MeshInstance3D] = AircraftVisual.mesh_instances(model)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, load(LOD1) as PackedScene, 250.0)
	assert_object(visual.lod1).is_not_null()
	assert_object(model.get_node(NodePath(AircraftVisual.LOD1_NAME))).is_same(visual.lod1)
	for mesh: MeshInstance3D in near:
		assert_float(mesh.visibility_range_end).is_equal(250.0)
		assert_float(mesh.visibility_range_begin).is_equal(0.0)
	var far: Array[MeshInstance3D] = AircraftVisual.mesh_instances(visual.lod1)
	assert_int(far.size()).is_greater(0)
	for mesh: MeshInstance3D in far:
		assert_float(mesh.visibility_range_begin).is_equal(250.0)
		assert_float(mesh.visibility_range_end).is_equal(0.0)


func test_prop_spin_on_both_lods_follows_speed() -> void:
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(_model(LOD0), load(LOD1) as PackedScene, 250.0)
	var players: Array[AnimationPlayer] = visual.engine_players()
	assert_int(players.size()).is_equal(2)
	for player: AnimationPlayer in players:
		assert_str(String(player.current_animation)).is_equal("prop_spin")
	visual.set_speed_ratio(0.5)
	for player: AnimationPlayer in players:
		assert_float(player.speed_scale).is_equal_approx(0.5 * AircraftVisual.PROP_REVS_AT_CRUISE, 0.001)


func test_model_without_engine_animation_is_accepted() -> void:
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(_model(JET_LOD0), null, 250.0)
	assert_object(visual.lod1).is_null()
	assert_int(visual.engine_players().size()).is_equal(0)
	visual.set_speed_ratio(1.0)


func test_damaged_material_toggles_on_every_mesh() -> void:
	var model: Node3D = _model(LOD0)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, load(LOD1) as PackedScene, 250.0)
	var meshes: Array[MeshInstance3D] = AircraftVisual.mesh_instances(model)
	assert_int(meshes.size()).is_greater(3)
	visual.set_damaged(true)
	for mesh: MeshInstance3D in meshes:
		assert_str(mesh.material_override.resource_path).is_equal(DMG)
	visual.set_damaged(false)
	for mesh: MeshInstance3D in meshes:
		assert_object(mesh.material_override).is_null()


func test_textured_model_uses_its_own_damaged_material() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres") as AircraftDef
	var path: String = def.model_scene.resource_path
	var model: Node3D = _model(path)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, def.model_lod1, 250.0)
	visual.set_damaged(true)
	for mesh: MeshInstance3D in AircraftVisual.mesh_instances(model):
		assert_str(mesh.material_override.resource_path).is_equal(path.get_basename() + AircraftVisual.DAMAGED_SUFFIX)


func test_every_aircraft_definition_has_lod0_lod1_and_wreck() -> void:
	var count: int = 0
	for file: String in DirAccess.get_files_at(AIRCRAFT_DIR):
		if not file.ends_with(".tres"):
			continue
		var def: AircraftDef = load(AIRCRAFT_DIR.path_join(file)) as AircraftDef
		assert_object(def.model_scene).override_failure_message(file + ": model_scene").is_not_null()
		assert_object(def.model_lod1).override_failure_message(file + ": model_lod1").is_not_null()
		assert_object(def.wreck_scene).override_failure_message(file + ": wreck_scene").is_not_null()
		var stem: String = def.model_scene.resource_path.get_basename()
		assert_str(def.model_lod1.resource_path).is_equal(stem + "_lod1.glb")
		assert_str(def.wreck_scene.resource_path).is_equal(stem + "_wreck.glb")
		count += 1
	assert_int(count).is_equal(18)
