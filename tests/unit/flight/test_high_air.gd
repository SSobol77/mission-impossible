# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Thin air, the long climb and the ceiling of every aircraft in the segment physics (M8-100, M8-101,
## docs/17-flight-physics.md §3.1). All 30 aircraft with all pilots: tools/climb_report.gd.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func _def(id: String) -> AircraftDef:
	return load("res://content/aircraft/%s.tres" % id) as AircraftDef


func _all() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		var def: AircraftDef = (
			load("res://content/aircraft/" + file) as AircraftDef if file.ends_with(".tres") else null
		)
		if def != null and def.airframe != null:
			out.append(def)
	assert_int(out.size()).is_equal(30)
	return out


func test_every_aircraft_has_valid_figures_of_its_own() -> void:
	for def: AircraftDef in _all():
		var figures: AircraftFiguresDef = AircraftFiguresDef.of(def)
		assert_object(figures).override_failure_message(str(def.id)).is_not_null()
		assert_str(String(figures.aircraft_id)).is_equal(String(def.id))
		assert_array(Array(figures.validate())).override_failure_message(str(def.id)).is_empty()


func test_the_owners_figures() -> void:
	var spitfire: AircraftFiguresDef = AircraftFiguresDef.of(_def("blue_goshawk_t1"))
	assert_float(spitfire.top_speed_kmh).is_equal(670.0)
	assert_float(spitfire.ceiling).is_equal(13000.0)
	assert_float(AircraftFiguresDef.of(_def("red_fighter_t1")).top_speed_kmh).is_equal(704.0)
	assert_float(AircraftFiguresDef.of(_def("blue_kestrel_t1")).ceiling).is_equal(7300.0)


func test_wrong_figures_are_refused() -> void:
	var wrong: AircraftFiguresDef = AircraftFiguresDef.new()
	wrong.top_speed_height = wrong.ceiling
	wrong.front_guns = PackedVector2Array([Vector2(1.5, 20.0)])
	assert_int(wrong.validate().size()).is_equal(4)


func test_nothing_changes_where_missions_are_flown() -> void:
	for def: AircraftDef in _all():
		var air: HighAir = HighAir.of(def)
		for height: float in [0.0, 300.0, HighAir.LOW]:
			assert_float(air.stretch(height)).is_equal(1.0)
			assert_float(air.power(height)).is_equal(1.0)
			assert_float(air.fade(height)).is_equal(0.0)
			assert_float(air.hold_down(height, 80.0)).is_equal(0.0)


func test_the_same_pressure_needs_more_speed_in_thin_air() -> void:
	var air: HighAir = HighAir.of(_def("blue_goshawk_t1"))
	for height: float in [4000.0, 8000.0, 12000.0]:
		var faster: float = air.stretch(height)
		assert_float(faster).is_greater(1.2)
		assert_float(air.density(height) * faster * faster).is_equal_approx(air.density(HighAir.LOW), 0.001)


func test_power_goes_in_the_last_hundred_metres() -> void:
	var air: HighAir = HighAir.of(_def("red_scout_t3"))
	assert_float(HighAir.thrust_left(air.fade(air.top - 100.0))).is_equal(1.0)
	assert_float(HighAir.thrust_left(air.fade(air.spent))).is_equal_approx(0.15, 0.001)
	var before: float = 0.0
	for below: int in range(100, -1, -10):
		assert_float(air.fade(air.top - below)).is_greater_equal(before)
		before = air.fade(air.top - below)


## Flown, not computed: level flight at full power at the height of the top speed, from a little below that speed.
func test_every_aircraft_reaches_the_top_speed_of_its_prototype() -> void:
	SlimBuild.forces_new_flight = true
	for def: AircraftDef in _all():
		var figures: AircraftFiguresDef = AircraftFiguresDef.of(def)
		var flights: FlightValidation = FlightValidation.new(def)
		flights.start("top", figures.top_speed() * 0.93, figures.top_speed_height)
		flights.physics.has_fixed_trim = false
		flights.physics.reset()
		flights.physics.take_attitude(flights.flight)
		for i: int in 60 * 120:
			flights.flight.step(FlightValidation.intent(0.0, 0.0, 1.0), DT)
		var text: String = (
			"%s: %.0f km/h, prototype %.0f, at %.0f m"
			% [def.id, flights.flight.speed * 3.6, figures.top_speed_kmh, flights.flight.position.y]
		)
		var share: float = flights.flight.speed / figures.top_speed()
		assert_float(share).override_failure_message(text).is_between(0.97, 1.03)
		assert_float(HighAir.of(def).top_speed_of(def)).is_equal_approx(figures.top_speed(), 0.1)
	SlimBuild.forces_new_flight = false


## A quick, a slow and an unsteady aircraft from 500 m to the ceiling: tapped up gently, pulled up hard, pulled again
## and again, and touched on the ailerons in the climb.
func test_the_climb_to_the_ceiling_is_smooth_and_certain(
	id: String, _test_parameters: Array = [["red_scout_t3"], ["blue_fighter_t1"], ["blue_biplane_t1"]]
) -> void:
	for pilot: ClimbTest.Pilot in [
		ClimbTest.Pilot.GENTLE, ClimbTest.Pilot.STEEP, ClimbTest.Pilot.RESTLESS, ClimbTest.Pilot.ASTRAY
	]:
		var climb: ClimbTest = ClimbTest.new(_def(id), pilot)
		climb.run(500.0)
		assert_array(Array(climb.errors())).is_empty()
		var top: float = AircraftFiguresDef.of(_def(id)).ceiling
		assert_float(climb.highest).is_between(top * 0.99, top)


func test_nobody_passes_the_ceiling_by_a_zoom() -> void:
	var top: float = HighAir.of(_def("red_scout_t3")).top
	var flights: FlightValidation = FlightValidation.new(_def("red_scout_t3"))
	flights.start("climb", 0.0, top - 500.0)
	for i: int in 60 * 40:
		flights.fly(FlightValidation.intent(0.0, 0.5 if i < 90 else 0.0, 1.0), DT)
		assert_float(flights.flight.position.y).is_less_equal(top + 0.01)
		assert_bool(flights.flight.position.is_finite()).is_true()


func test_a_state_at_the_ceiling_travels_to_the_other_player() -> void:
	var state: AircraftNetState = AircraftNetState.new()
	state.motion.height = HighAir.of(_def("red_scout_t2")).top
	state.motion.anchor_height = state.motion.height
	state.motion.ground_pos = Vector2(-19000.0, 19000.0)
	assert_bool(state.is_valid()).is_true()
	state.motion.height = AircraftNetState.MAX_HEIGHT + 1.0
	assert_bool(state.is_valid()).is_false()
