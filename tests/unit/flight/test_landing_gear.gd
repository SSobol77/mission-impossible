# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Landing gear (M8-47, M8-48): wheels on the ground when parked, folded and gone in flight.
extends GdUnitTestSuite

const AIRCRAFT_DIR: String = "res://content/aircraft"
const FIXED: Array[StringName] = [
	&"blue_biplane_t1",
	&"blue_kestrel_t1",
	&"blue_scout_t1",
	&"blue_stork_t1",
	&"red_biplane_t1",
	&"red_kestrel_t1",
	&"red_stork_t1",
]


func _definitions() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for file: String in ResourceLoader.list_directory(AIRCRAFT_DIR):
		if file.ends_with(".tres"):
			out.append(load(AIRCRAFT_DIR.path_join(file)) as AircraftDef)
	return out


func test_only_the_light_aircraft_have_fixed_wheels() -> void:
	var definitions: Array[AircraftDef] = _definitions()
	assert_int(definitions.size()).is_equal(30)
	for def: AircraftDef in definitions:
		assert_bool(def.gear_scene == null).override_failure_message(String(def.id)).is_equal(def.id in FIXED)


func test_all_wheels_of_a_parked_aircraft_touch_the_floor() -> void:
	for def: AircraftDef in _definitions():
		if def.gear_scene == null:
			continue
		var gear: Node3D = def.gear_scene.instantiate()
		auto_free(gear)
		add_child(gear)
		gear.rotation.x = deg_to_rad(def.parked_pitch_deg)
		var lowest: Array[float] = []
		for node: Node in gear.find_children("Leg*", "MeshInstance3D", true, false):
			var leg: MeshInstance3D = node as MeshInstance3D
			var low: float = INF
			for point: Vector3 in leg.mesh.get_faces():
				low = minf(low, (leg.global_transform * point).y)
			lowest.append(low)
		assert_int(lowest.size()).is_equal(3)
		var spread: float = lowest.max() - lowest.min()
		assert_float(spread).override_failure_message("%s: %.3f m" % [def.id, spread]).is_less(0.03)


func test_gear_folds_after_the_start_and_is_removed() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t2.tres")
	var model: Node3D = def.model_scene.instantiate()
	auto_free(model)
	add_child(model)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, null, 250.0)
	visual.raise_gear(def.gear_scene)
	var gear: Node3D = visual.gear
	assert_object(gear).is_not_null()
	assert_object(gear.get_parent()).is_same(model)
	Engine.time_scale = 8.0
	await get_tree().create_timer(AircraftVisual.GEAR_DELAY_S + 2.4).timeout
	Engine.time_scale = 1.0
	assert_object(visual.gear).is_null()
	assert_bool(is_instance_valid(gear)).is_false()


func test_fixed_wheels_add_nothing_in_flight() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_biplane_t1.tres")
	var model: Node3D = def.model_scene.instantiate()
	auto_free(model)
	add_child(model)
	var visual: AircraftVisual = AircraftVisual.new()
	visual.setup(model, null, 250.0)
	visual.raise_gear(def.gear_scene)
	assert_object(visual.gear).is_null()
