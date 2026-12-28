# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight physics of an aircraft with a pilot and its assistant (M8-78).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const HEAVY_BOMBER: String = "res://content/aircraft/blue_condor_t1.tres"

var _def: AircraftDef
var _fm: FlightModel
var _area: MissionBoundsDef = load("res://content/missions/test_flight/bounds.tres")


func before_test() -> void:
	_use(FIGHTER)


func _use(path: String, band: AltitudeBand.Band = AltitudeBand.Band.MID) -> void:
	_def = load(path)
	_fm = FlightModel.new(_def, load("res://content/flight/altitude_bands.tres") as AltitudeBandsDef)
	_fm.set_piloted(true)
	_fm.reset(Vector2.ZERO, 0.0, band)


func _intent(aileron: float, elevator: float, assist: bool = false, throttle: float = 0.0) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.steer = Vector2(aileron, throttle)
	c.pitch = elevator
	c.assist = assist
	return c


func _fly(intent: ControlIntent, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_fm.step(intent, DT)
		var errors: PackedStringArray = _fm.check_invariants()
		if not errors.is_empty():
			fail(str(errors))
			return


func test_hands_off_flies_straight_and_level() -> void:
	_fly(_intent(0.0, 0.0), 20.0)
	assert_float(_fm.position.y).is_equal_approx(120.0, 0.5)
	assert_float(_fm.heading).is_equal_approx(0.0, 0.01)
	assert_float(_fm.speed).is_equal_approx(_def.cruise_speed, 1.0)


func test_throttle_sets_the_level_speed() -> void:
	_fly(_intent(0.0, 0.0, false, 1.0), 40.0)
	assert_float(_fm.speed).is_equal_approx(_def.max_speed, _def.max_speed * 0.03)
	_fly(_intent(0.0, 0.0, false, -1.0), 40.0)
	assert_float(_fm.speed).is_equal_approx(_def.min_speed, _def.min_speed * 0.06)


func test_pulling_flies_a_loop_that_costs_speed_on_top_and_ends_on_the_old_heading() -> void:
	_fly(_intent(0.0, 0.0, false, 1.0), 10.0)
	var start: float = _fm.position.y
	var entry: float = _fm.speed
	var top: float = start
	var slowest: float = entry
	var ticks: int = 0
	while _fm.airframe.loops_flown == 0 and ticks < 900:
		_fm.step(_intent(0.0, 1.0, false, 1.0), DT)
		top = maxf(top, _fm.position.y)
		slowest = minf(slowest, _fm.speed)
		ticks += 1
	assert_int(_fm.airframe.loops_flown).is_equal(1)
	assert_float(ticks * DT).is_between(3.0, 9.0)
	assert_float(top - start).is_greater(40.0)
	assert_float(slowest).is_less(entry * 0.85)
	assert_float(absf(wrapf(_fm.heading, -180.0, 180.0))).is_less(1.0)


func test_ailerons_roll_as_long_as_they_are_held_and_the_nose_falls() -> void:
	_fly(_intent(1.0, 0.0), 0.5)
	assert_float(_fm.bank).is_greater(40.0)
	var held: float = _fm.bank
	_fly(_intent(0.0, 0.0), 0.5)
	# Released the bank stays: nothing levels the wings but the pilot.
	assert_float(_fm.bank).is_greater(held - 5.0)
	_fly(_intent(1.0, 0.0), 360.0 / _def.roll_rate)
	assert_int(_fm.airframe.rolls_flown).is_equal(1)
	assert_float(_fm.pitch).is_less(-2.0)


func test_a_banked_pull_turns_and_a_dive_gains_speed() -> void:
	_fly(_intent(1.0, 0.0), 70.0 / _def.roll_rate)
	_fly(_intent(0.0, 0.8), 1.5)
	assert_float(wrapf(_fm.heading, -180.0, 180.0)).is_greater(20.0)
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	_fly(_intent(0.0, -1.0), 1.5)
	assert_float(_fm.pitch).is_less(-20.0)
	assert_float(_fm.speed).is_greater(_def.cruise_speed * 1.02)


func test_too_slow_stalls_until_speed_comes_back() -> void:
	_fm.speed = _def.min_speed * 0.5
	assert_bool(AirframeDynamics.is_stalled(_fm)).is_true()
	_fly(_intent(0.0, 1.0), 0.7)
	assert_float(_fm.vertical_speed).is_less(0.0)
	_fly(_intent(0.0, 0.0, true, 1.0), 6.0)
	assert_bool(AirframeDynamics.is_stalled(_fm)).is_false()


func test_a_heavy_bomber_cannot_fly_a_loop() -> void:
	_use(HEAVY_BOMBER)
	_fly(_intent(0.0, 1.0, false, 1.0), 12.0)
	assert_int(_fm.airframe.loops_flown).is_equal(0)


func test_assistant_turns_level_and_levels_the_wings() -> void:
	_fly(_intent(1.0, 0.0, true), 3.0)
	assert_float(_fm.heading).is_greater(30.0)
	assert_float(_fm.bank).is_between(30.0, 89.0)
	assert_float(_fm.position.y).is_equal_approx(120.0, 8.0)
	_fly(_intent(0.0, 0.0, true), 12.0)
	assert_float(_fm.bank).is_equal_approx(0.0, 0.5)
	assert_float(_fm.position.y).is_equal_approx(120.0, 8.0)


func test_assistant_holds_the_height_at_which_the_stick_was_released() -> void:
	_fly(_intent(0.0, 1.0, true), 1.0)
	_fly(_intent(0.0, 0.0, true), 4.0)
	var held: float = _fm.position.y
	assert_float(held).is_greater(125.0)
	_fly(_intent(0.0, 0.0, true), 30.0)
	assert_float(_fm.position.y).is_equal_approx(held, 3.0)


func test_assistant_recovers_from_every_attitude() -> void:
	for attitude: Vector2 in [Vector2(80.0, 0.0), Vector2(-60.0, 180.0), Vector2(0.0, 180.0), Vector2(30.0, -120.0)]:
		_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
		_fm.pitch = attitude.x
		_fm.bank = attitude.y
		_fly(_intent(0.0, 0.0, true), 8.0)
		assert_float(absf(_fm.pitch)).is_less(6.0)
		assert_float(absf(_fm.bank)).is_less(2.0)


func test_assistant_flies_a_requested_band_change() -> void:
	var request: ControlIntent = _intent(0.0, 0.0, true)
	request.altitude_request = 1
	_fm.step(request, DT)
	assert_bool(_fm.is_transitioning()).is_true()
	_fly(_intent(0.0, 0.0, true), 12.0)
	assert_bool(_fm.is_transitioning()).is_false()
	assert_int(_fm.band).is_equal(AltitudeBand.Band.HIGH)


func test_the_guard_pulls_a_diving_pilot_out() -> void:
	_fm.guard = true
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	for i: int in 1200:
		_fm.step(_intent(0.3, -1.0, false, 1.0), DT)
		assert_float(_fm.impact).is_zero()
		assert_float(_fm.position.y).is_greater(5.0)


func test_the_flight_path_never_jolts() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 78
	var last: Vector3 = _path()
	var intent: ControlIntent = _intent(0.0, 0.0)
	for i: int in 3600:
		if i % 30 == 0:
			intent = _intent(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf() < 0.5)
		_fm.step(intent, DT)
		# The ground and the highest point stop an aircraft at once.
		if _fm.impact == 0.0 and _fm.position.y < _fm.highest_point():
			assert_float(_path().distance_to(last)).is_less(5.0)
		last = _path()


func _path() -> Vector3:
	return _fm.velocity() + Vector3.UP * _fm.vertical_speed


func test_restored_motion_continues_every_figure_exactly() -> void:
	for start: ControlIntent in [_intent(0.0, 1.0), _intent(-1.0, 0.2), _intent(0.6, -0.4, true)]:
		_fm.reset(Vector2(5.0, 6.0), 100.0)
		_fly(start, 1.2)
		var copy: FlightModel = FlightModel.new(_def, _fm.bands)
		copy.set_piloted(true)
		copy.set_motion(FlightMotion.of(_fm))
		for i: int in 200:
			_fm.step(start, DT)
			copy.step(start, DT)
		assert_bool(FlightMotion.of(copy).matches(FlightMotion.of(_fm), 0.05)).is_true()


func test_the_pilot_keeps_the_controls_low_over_the_ground_with_the_guard_on() -> void:
	_fm.guard = true
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	_fly(_intent(0.0, 0.0), 1.0)
	_fly(_intent(1.0, 0.0), 0.5)
	assert_float(_fm.bank).is_greater(25.0)
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	_fly(_intent(0.0, 1.0), 1.0)
	assert_float(_fm.vertical_speed).is_greater(10.0)


func test_level_turns_low_over_the_ground_belong_to_the_pilot() -> void:
	_fm.guard = true
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	_fly(_intent(1.0, 0.0), 0.4)
	_fly(_intent(0.0, 0.6), 2.0)
	assert_float(_fm.bank).is_greater(20.0)
	assert_float(wrapf(_fm.heading, -180.0, 180.0)).is_greater(20.0)


func test_the_pilot_keeps_the_controls_along_the_edge_of_the_area() -> void:
	_fm.bounds = _area
	_fm.reset(Vector2(1950.0, 0.0), 0.0)
	_fly(_intent(0.0, 0.0), 1.0)
	assert_float(_fm.bank).is_between(-3.0, 3.0)
	_fly(_intent(-1.0, 0.0), 0.5)
	assert_float(_fm.bank).is_less(-25.0)


func test_at_the_edge_the_aircraft_turns_back_and_returns_the_controls() -> void:
	for path: String in [FIGHTER, HEAVY_BOMBER]:
		for heading: float in [90.0, 50.0, 130.0]:
			_use(path)
			_fm.bounds = _area
			_fm.reset(Vector2(1500.0, 0.0), heading)
			var warned: float = -1.0
			var taken: float = -1.0
			for i: int in 60 * 20:
				_fm.step(_intent(0.0, 0.0), DT)
				if _fm.in_warning_zone and warned < 0.0:
					warned = i * DT
				if _fm.airframe.is_automatic and taken < 0.0:
					taken = i * DT
				assert_float(_fm.bounds.edge_distance(Vector2(_fm.position.x, _fm.position.z))).is_greater(0.0)
			assert_float(taken - warned).is_greater(1.5)
			assert_bool(_fm.airframe.is_automatic).is_false()
