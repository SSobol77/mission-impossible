# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

const LOD0: String = "res://assets/aircraft/blue/bomber_t3/ac_blu_bomber_t3.glb"
const LOD1: String = "res://assets/aircraft/blue/bomber_t3/ac_blu_bomber_t3_lod1.glb"
const PROP_LOD0: String = "res://assets/aircraft/blue/scout_t1/ac_blu_scout_t1.glb"
const DMG: String = "res://assets/palette/pal_neu_material_dmg.tres"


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


func test_jet_plays_exhaust_pulse_on_both_lods() -> void:
	var model: Node3D = _model(LOD0)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, load(LOD1) as PackedScene, 250.0)
	var players: Array[AnimationPlayer] = visual.engine_players()
	assert_int(players.size()).is_equal(2)
	for player: AnimationPlayer in players:
		assert_str(String(player.current_animation)).is_equal("exhaust_pulse")
	visual.set_speed_ratio(0.5)
	assert_float(players[0].speed_scale).is_equal_approx(0.5 * AircraftVisual.EXHAUST_RATE_AT_CRUISE, 0.001)


func test_prop_spin_rate_follows_speed() -> void:
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(_model(PROP_LOD0), null, 250.0)
	assert_object(visual.lod1).is_null()
	var player: AnimationPlayer = visual.engine_players()[0]
	assert_str(String(player.current_animation)).is_equal("prop_spin")
	visual.set_speed_ratio(1.0)
	assert_float(player.speed_scale).is_equal_approx(AircraftVisual.PROP_REVS_AT_CRUISE, 0.001)


func test_damaged_material_toggles_on_every_mesh() -> void:
	var model: Node3D = _model(LOD0)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, load(LOD1) as PackedScene, 250.0)
	var meshes: Array[MeshInstance3D] = AircraftVisual.mesh_instances(model)
	visual.set_damaged(true)
	for mesh: MeshInstance3D in meshes:
		assert_str(mesh.material_override.resource_path).is_equal(DMG)
	visual.set_damaged(false)
	for mesh: MeshInstance3D in meshes:
		assert_object(mesh.material_override).is_null()
