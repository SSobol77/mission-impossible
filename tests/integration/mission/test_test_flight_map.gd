# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const MAP: String = "res://content/missions/test_flight/map.tscn"
const SANDBOX: String = "res://src/flight/flight_sandbox.tscn"


func test_map_has_terrain_props_light_and_bounds() -> void:
	var map: Node3D = (load(MAP) as PackedScene).instantiate()
	add_child(map)
	auto_free(map)
	assert_int(map.get_node("Terrain").get_child_count()).is_equal(10)  # 9 chunks + water
	var bounds: MissionBoundsDef = map.get_meta(&"bounds")
	assert_array(Array(bounds.validate())).is_empty()
	assert_vector(bounds.size).is_equal(Vector2(4000.0, 4000.0))
	assert_object(map.get_node("Sun")).is_instanceof(DirectionalLight3D)
	var env: Environment = (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_bool(env.fog_enabled).is_true()
	var total: int = 0
	for scatter: Node in map.get_node("Props").get_children():
		var count: int = (scatter as PropScatter).multimesh.instance_count
		assert_int(count).is_greater(0)
		total += count
	assert_int(total).is_greater(1000)


func test_sandbox_applies_map_bounds_to_aircraft() -> void:
	var sandbox: FlightSandbox = (load(SANDBOX) as PackedScene).instantiate()
	add_child(sandbox)
	auto_free(sandbox)
	assert_object(sandbox.aircraft.flight.bounds).is_not_null()
	assert_vector(sandbox.aircraft.global_position).is_equal_approx(
		Vector3(0.0, 120.0, 1200.0), Vector3(1e-3, 1e-3, 1e-3)
	)
	assert_object(sandbox.camera_rig.target).is_same(sandbox.aircraft)


func test_sandbox_flies_with_keyboard_actions() -> void:
	var sandbox: FlightSandbox = (load(SANDBOX) as PackedScene).instantiate()
	add_child(sandbox)
	auto_free(sandbox)
	assert_object(sandbox.aircraft.input_source).is_instanceof(DeviceInputSource)
	sandbox.aircraft.set_physics_process(false)
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_D
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for i: int in 60:
		sandbox.aircraft._physics_process(1.0 / 60.0)
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	# With keys the flight assistant is off (M8-78): D is the right aileron, and the aircraft rolls as long as it is held.
	var flight: FlightModel = sandbox.aircraft.flight
	assert_float(flight.airframe.roll_rate).is_between(flight.def.roll_rate * 0.8, flight.def.roll_rate)


func test_river_receives_shadows_without_casting_the_bed_onto_the_water() -> void:
	var map: Node3D = (load(MAP) as PackedScene).instantiate()
	add_child(map)
	auto_free(map)
	var receiver_count: int = 0
	for section: Node in map.get_node("Terrain").get_children():
		var bank: bool = section.name in [&"Water", &"Terrain10", &"Terrain11", &"Terrain12"]
		for node: Node in section.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var disabled: bool = mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			assert_bool(disabled == bank).is_true()
			if disabled:
				receiver_count += 1
	assert_int(receiver_count).is_equal(4)
