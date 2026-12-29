# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight over hills (M8-27): TerrainFloorDef and its effect on FlightModel.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
var _bands: AltitudeBandsDef = load("res://content/flight/altitude_bands.tres")


## One ridge of 200 m across the way north, at z = -600, with slopes of 20 %.
func _ridge() -> TerrainFloorDef:
	var floor_def: TerrainFloorDef = TerrainFloorDef.new()
	floor_def.origin = Vector2(-3000.0, -3000.0)
	floor_def.cell_size = 100.0
	floor_def.columns = 61
	for row: int in 61:
		var z: float = -3000.0 + row * 100.0
		for column: int in 61:
			floor_def.heights.append(maxf(200.0 - absf(z + 600.0) * 0.2, 0.0))
	return floor_def


func _model(band: AltitudeBand.Band) -> FlightModel:
	var model: FlightModel = FlightModel.new(_def, _bands)
	model.terrain = _ridge()
	model.reset(Vector2(0.0, 1500.0), 0.0, band)
	return model


func test_height_is_interpolated_and_clamped_to_the_grid() -> void:
	var floor_def: TerrainFloorDef = TerrainFloorDef.new()
	floor_def.origin = Vector2(10.0, 20.0)
	floor_def.cell_size = 10.0
	floor_def.columns = 2
	floor_def.heights = PackedFloat32Array([0.0, 10.0, 20.0, 30.0])
	assert_array(Array(floor_def.validate())).is_empty()
	assert_float(floor_def.height_at(15.0, 25.0)).is_equal_approx(15.0, 0.001)
	assert_float(floor_def.height_at(20.0, 30.0)).is_equal_approx(30.0, 0.001)
	assert_float(floor_def.height_at(-500.0, -500.0)).is_equal_approx(0.0, 0.001)
	floor_def.columns = 3
	assert_array(Array(floor_def.validate())).is_not_empty()


func test_level_flight_is_lifted_over_a_ridge_without_a_jolt() -> void:
	var model: FlightModel = _model(AltitudeBand.Band.LOW)
	model.keeps_band = false
	var intent: ControlIntent = ControlIntent.new()
	var before: float = model.position.y
	var highest: float = 0.0
	for i: int in 60 * 40:
		model.step(intent, DT)
		assert_array(Array(model.check_invariants())).is_empty()
		assert_float(absf(model.position.y - before)).is_less(model.speed * 0.25 * DT)
		before = model.position.y
		highest = maxf(highest, before)
	assert_float(model.position.z).is_less(-600.0)
	assert_float(highest).is_greater_equal(198.0)
	# Behind the ridge the height is held until the pilot descends.
	assert_float(model.position.y).is_equal_approx(highest, 0.01)


## An AI aircraft comes down to the height of the band the ridge lifted it into (M8-36); its pilot asks for a lower one.
func test_ai_aircraft_comes_down_behind_the_ridge() -> void:
	var model: FlightModel = _model(AltitudeBand.Band.LOW)
	var highest: float = 0.0
	for i: int in 60 * 60:
		model.step(ControlIntent.new(), DT)
		assert_array(Array(model.check_invariants())).is_empty()
		highest = maxf(highest, model.position.y)
	assert_float(highest).is_greater_equal(198.0)
	assert_float(model.position.y).is_equal_approx(_bands.height_of(AltitudeBand.Band.MID), 1.0)


## An aircraft whose highest band is below the ridge is lifted out of it and comes down behind (M8-34).
func test_aircraft_returns_to_its_highest_band_behind_the_ridge() -> void:
	var low_flyer: AircraftDef = _def.duplicate()
	low_flyer.min_band = AltitudeBand.Band.MID
	low_flyer.max_band = AltitudeBand.Band.MID
	var model: FlightModel = FlightModel.new(low_flyer, _bands)
	model.terrain = _ridge()
	model.reset(Vector2(0.0, 300.0), 0.0, AltitudeBand.Band.MID)
	var level: float = _bands.height_of(AltitudeBand.Band.MID)
	var highest: float = 0.0
	var intent: ControlIntent = ControlIntent.new()
	for i: int in 60 * 60:
		model.step(intent, DT)
		assert_array(Array(model.check_invariants())).is_empty()
		highest = maxf(highest, model.position.y)
	assert_float(highest).is_greater(level + 50.0)
	assert_float(model.position.z).is_less(-1300.0)
	assert_float(model.position.y).is_equal_approx(level, 0.01)


func test_dive_ends_above_the_hill() -> void:
	var model: FlightModel = _model(AltitudeBand.Band.HIGH)
	var intent: ControlIntent = ControlIntent.new()
	intent.pitch = -1.0
	for i: int in 60 * 40:
		model.step(intent, DT)
		var here: float = model.terrain.height_at(model.position.x, model.position.z)
		assert_float(model.position.y).is_greater_equal(here - 0.001)
	assert_float(model.position.y).is_greater_equal(_bands.low_height)


func test_figures_of_a_guarded_pilot_and_band_changes_stay_above_the_hill() -> void:
	var model: FlightModel = _model(AltitudeBand.Band.MID)
	model.set_piloted(true)
	for i: int in 60 * 40:
		var intent: ControlIntent = ControlIntent.new()
		intent.assist = i % 600 < 120
		intent.pitch = 1.0 if i % 600 in range(120, 420) else 0.0
		intent.steer.x = 1.0 if i % 600 > 420 else 0.0
		intent.altitude_request = -1 if i % 300 == 10 else 0
		model.step(intent, DT)
		assert_array(Array(model.check_invariants())).is_empty()


func test_without_terrain_nothing_changes() -> void:
	var flat: FlightModel = FlightModel.new(_def, _bands)
	flat.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	for i: int in 600:
		flat.step(ControlIntent.new(), DT)
	assert_float(flat.position.y).is_equal(_bands.low_height)
