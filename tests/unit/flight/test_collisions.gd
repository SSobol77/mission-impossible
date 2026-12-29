# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ground contact of the flight model and the obstacles of a map (M8-36).
extends GdUnitTestSuite

const BANDS: String = "res://content/flight/altitude_bands.tres"
const DELTA: float = 1.0 / 60.0


## A plain at height 0 that rises towards -Z from z = -200 with `slope`.
func _hill(slope: float) -> TerrainFloorDef:
	var grid: TerrainFloorDef = TerrainFloorDef.new()
	grid.origin = Vector2(-1000.0, -1000.0)
	grid.cell_size = 100.0
	grid.columns = 21
	for row: int in 21:
		var z: float = -1000.0 + row * 100.0
		for column: int in 21:
			grid.heights.append(maxf(-200.0 - z, 0.0) * slope)
	return grid


func _flight(slope: float = 0.0) -> FlightModel:
	var flight: FlightModel = FlightModel.new(AircraftDef.new(), load(BANDS) as AltitudeBandsDef)
	flight.ground = _hill(slope)
	flight.guard = false
	return flight


func _fly(flight: FlightModel, stick: float, seconds: float, start_height: float) -> float:
	var intent: ControlIntent = ControlIntent.new()
	intent.pitch = stick
	flight.position.y = start_height
	for i: int in roundi(seconds / DELTA):
		flight.step(intent, DELTA)
		if flight.impact > 0.0:
			return flight.impact
	return 0.0


func test_a_dive_into_the_plain_is_a_fatal_impact() -> void:
	var flight: FlightModel = _flight()
	var hit: float = _fly(flight, -1.0, 5.0, 100.0)
	assert_float(hit).is_greater(CrashDetector.FATAL_IMPACT)
	assert_float(flight.position.y).is_equal_approx(FlightModel.BELLY, 0.001)


func test_a_soft_touch_bounces_off() -> void:
	var flight: FlightModel = _flight()
	var hit: float = _fly(flight, -0.05, 5.0, 4.0)
	assert_float(hit).is_between(0.1, CrashDetector.FATAL_IMPACT)
	assert_float(flight.vertical_speed).is_greater(0.0)


func test_level_flight_into_a_steep_hill_is_fatal_and_over_a_gentle_one_a_graze() -> void:
	assert_float(_fly(_flight(0.6), 0.0, 10.0, 20.0)).is_greater(CrashDetector.FATAL_IMPACT)
	assert_float(_fly(_flight(0.03), 0.0, 10.0, 4.0)).is_between(0.1, CrashDetector.FATAL_IMPACT)


func test_level_flight_above_the_ground_touches_nothing() -> void:
	var flight: FlightModel = _flight()
	assert_float(_fly(flight, 0.0, 5.0, 3.0)).is_zero()
	assert_float(flight.position.y).is_equal_approx(3.0, 0.001)


func test_a_loop_flown_too_low_is_fatal() -> void:
	var flight: FlightModel = _flight(0.6)
	flight.set_piloted(true)
	flight.position.y = 30.0
	flight.bank = 180.0
	var intent: ControlIntent = ControlIntent.new()
	intent.assist = false
	intent.pitch = 1.0
	var hit: float = 0.0
	for i: int in 900:
		flight.step(intent, DELTA)
		hit = maxf(hit, flight.impact)
	assert_float(hit).is_greater(CrashDetector.FATAL_IMPACT)


func test_with_the_guard_the_aircraft_stays_above_the_flight_floor() -> void:
	var flight: FlightModel = _flight(0.2)
	flight.guard = true
	flight.terrain = _hill(0.2)
	var intent: ControlIntent = ControlIntent.new()
	intent.pitch = -1.0
	for i: int in 600:
		flight.step(intent, DELTA)
		assert_float(flight.impact).is_zero()
		assert_float(flight.position.y).is_greater_equal(flight.ground.height_at(flight.position.x, flight.position.z))


func test_the_spawn_height_clears_the_ground_also_for_a_pilot() -> void:
	var flight: FlightModel = _flight(0.6)
	flight.terrain = _hill(0.6)
	flight.reset(Vector2(0.0, -900.0), 0.0)
	assert_float(flight.position.y).is_greater_equal(flight.surface_at(0.0, -900.0))
	assert_float(flight.impact).is_zero()


## A 10 x 4 m deck, 6 to 8 m high, on two walls at its ends.
func _bridge() -> CollisionMapDef:
	var shape: ObstacleShapeDef = ObstacleShapeDef.new()
	shape.origin = Vector2(-5.0, -2.0)
	shape.cell_size = 1.0
	shape.columns = 10
	for row: int in 4:
		for column: int in 10:
			shape.low.append(0.0 if column in [0, 9] else 6.0)
			shape.high.append(8.0)
	shape.top = 8.0
	shape.reach = 5.4
	var map: CollisionMapDef = CollisionMapDef.new()
	map.shapes = [shape]
	# Turned by 90 degrees and twice as large at (100, 10, 50).
	map.obstacles = PackedFloat32Array([100.0, 10.0, 50.0, 90.0, 2.0, 0.0])
	return map


func test_obstacles_are_solid_where_the_model_is() -> void:
	var field: ObstacleField = ObstacleField.new(_bridge())
	# The deck lies along Z now: 20 m long, 8 m wide, 22 to 26 m high.
	assert_bool(field.hits(Vector3(100.0, 24.0, 50.0), 0.2)).is_true()
	assert_bool(field.hits(Vector3(100.0, 24.0, 58.0), 0.2)).is_true()
	assert_bool(field.hits(Vector3(108.0, 24.0, 50.0), 0.2)).is_false()
	assert_bool(field.hits(Vector3(100.0, 16.0, 50.0), 0.2)).is_false()
	assert_bool(field.hits(Vector3(100.0, 16.0, 59.0), 0.2)).is_true()
	assert_bool(field.hits(Vector3(100.0, 27.0, 50.0), 0.2)).is_false()
	assert_bool(field.hits(Vector3(100.0, 27.0, 50.0), 1.5)).is_true()
	assert_bool(ObstacleField.new().hits(Vector3.ZERO, 5.0)).is_false()


func test_every_map_has_valid_collision_data() -> void:
	var checked: int = 0
	for root: String in ["res://content/missions", "res://content/maps"]:
		for key: String in DirAccess.get_directories_at(root):
			var dir: String = root.path_join(key)
			if not ResourceLoader.exists(dir.path_join("map.tscn")):
				continue
			var solid: CollisionMapDef = load(dir.path_join(CollisionMapDef.FILE_NAME))
			assert_object(solid).override_failure_message(dir).is_not_null()
			assert_array(solid.validate()).override_failure_message(dir).is_empty()
			assert_int(solid.obstacle_count()).override_failure_message(dir).is_greater(0)
			checked += 1
	assert_int(checked).is_greater_equal(28)


## Hills and tall buildings lie below the flight floor, so AI aircraft never fly into them.
func test_the_flight_floor_clears_the_ground_and_every_obstacle() -> void:
	for key: String in ["m03", "m08", "m12", "m20", "m22", "test_flight"]:
		var solid: CollisionMapDef = load("res://content/missions/%s/collision.tres" % key)
		var lowest: float = (load(BANDS) as AltitudeBandsDef).height_of(AltitudeBand.Band.LOW)
		for i: int in solid.obstacle_count():
			var at: int = i * CollisionMapDef.FLOATS_PER_OBSTACLE
			var x: float = solid.obstacles[at]
			var z: float = solid.obstacles[at + 2]
			var top: float = (
				solid.obstacles[at + 1] + solid.shapes[int(solid.obstacles[at + 5])].top * solid.obstacles[at + 4]
			)
			var height: float = maxf(solid.flight_floor.height_at(x, z), lowest)
			assert_float(height).override_failure_message("%s obstacle %d" % [key, i]).is_greater(top)
		for i: int in range(0, solid.ground.heights.size(), 7):
			var x: float = solid.ground.origin.x + (i % solid.ground.columns) * solid.ground.cell_size
			var z: float = solid.ground.origin.y + (i / solid.ground.columns) * solid.ground.cell_size
			assert_float(solid.flight_floor.height_at(x, z)).is_greater(solid.ground.heights[i])
