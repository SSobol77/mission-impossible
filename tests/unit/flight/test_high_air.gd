# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Thin air, the long climb and the service ceiling of the segment physics (M8-100, docs/17-flight-physics.md §3.1).
## All 30 aircraft: tools/climb_report.gd.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func _def(id: String) -> AircraftDef:
	return load("res://content/aircraft/%s.tres" % id) as AircraftDef


func test_nothing_changes_where_missions_are_flown() -> void:
	for height: float in [0.0, 300.0, 1000.0, HighAir.RATED]:
		assert_float(HighAir.stretch(height)).is_equal(1.0)
		assert_float(HighAir.power(height, 1.0)).is_equal(1.0)
		assert_float(HighAir.fade(height)).is_equal(0.0)
		assert_float(HighAir.hold_down(height, 80.0)).is_equal(0.0)


func test_the_same_pressure_needs_more_speed_in_thin_air() -> void:
	for height: float in [4000.0, 8000.0, 12000.0]:
		var faster: float = HighAir.stretch(height)
		var pressure: float = HighAir.density(height) * faster * faster
		assert_float(pressure).is_equal_approx(HighAir.density(HighAir.RATED), 0.001)


func test_power_goes_in_the_last_hundred_metres() -> void:
	assert_float(HighAir.thrust_left(HighAir.fade(11900.0))).is_equal(1.0)
	assert_float(HighAir.thrust_left(HighAir.fade(HighAir.SPENT))).is_equal_approx(0.15, 0.001)
	var before: float = 0.0
	for height: int in range(11900, 12001, 10):
		assert_float(HighAir.fade(height)).is_greater_equal(before)
		before = HighAir.fade(height)


## Bank and shake of a quick, a slow and an unsteady aircraft: from 500 m to the ceiling with the hands off.
func test_the_climb_to_the_ceiling_is_smooth_and_certain(
	id: String, _test_parameters: Array = [["red_scout_t3"], ["blue_fighter_t1"], ["blue_biplane_t1"]]
) -> void:
	var climb: ClimbTest = ClimbTest.new(_def(id))
	climb.run(500.0)
	assert_array(Array(climb.errors())).is_empty()
	# Above 11 900 m the engine is short of breath: slower, and never above the ceiling.
	assert_float(climb.highest).is_between(HighAir.FADE, HighAir.TOP)


func test_nobody_passes_the_ceiling_by_a_zoom() -> void:
	var flights: FlightValidation = FlightValidation.new(_def("red_scout_t3"))
	flights.start("climb", 0.0, 11500.0)
	for i: int in 60 * 40:
		flights.fly(FlightValidation.intent(0.0, 0.5 if i < 90 else 0.0, 1.0), DT)
		assert_float(flights.flight.position.y).is_less_equal(HighAir.TOP + 0.01)
		assert_bool(flights.flight.position.is_finite()).is_true()


func test_a_state_at_the_ceiling_travels_to_the_other_player() -> void:
	var state: AircraftNetState = AircraftNetState.new()
	state.motion.height = HighAir.TOP
	state.motion.anchor_height = HighAir.TOP
	state.motion.ground_pos = Vector2(-19000.0, 19000.0)
	assert_bool(state.is_valid()).is_true()
	state.motion.height = AircraftNetState.MAX_HEIGHT + 1.0
	assert_bool(state.is_valid()).is_false()
