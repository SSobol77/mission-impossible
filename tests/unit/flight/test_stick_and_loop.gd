# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Continuous altitude with the elevator stick and the loop (M8-10), barrel roll and flight path (M8-12).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _def: AircraftDef
var _bands: AltitudeBandsDef
var _fm: FlightModel
var _changes: Array[Vector2i] = []


func before_test() -> void:
	_def = (load("res://content/aircraft/blue_fighter_t1.tres") as AircraftDef).duplicate()
	_bands = load("res://content/flight/altitude_bands.tres")
	_fm = FlightModel.new(_def, _bands)
	_changes.clear()
	_fm.band_changed.connect(func(o: AltitudeBand.Band, n: AltitudeBand.Band) -> void: _changes.append(Vector2i(o, n)))


func _stick(pitch: float) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.pitch = pitch
	return c


func _loop() -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.loop = true
	return c


func _fly(intent: ControlIntent, ticks: int) -> void:
	for i: int in ticks:
		_fm.step(intent, DT)


func test_stick_back_climbs_and_centred_stick_holds_the_height() -> void:
	_fly(_stick(1.0), 60)
	var climbed: float = _fm.position.y - 120.0
	assert_float(climbed).is_between(_def.climb_rate * 0.6, _def.climb_rate)
	assert_float(_fm.pitch).is_greater(20.0)
	_fly(_stick(0.0), 120)
	var held: float = _fm.position.y
	assert_float(_fm.vertical_speed).is_equal(0.0)
	_fly(_stick(0.0), 120)
	assert_float(_fm.position.y).is_equal(held)


func test_half_stick_climbs_half_as_fast() -> void:
	_fly(_stick(0.5), 60)
	assert_float(_fm.vertical_speed).is_equal_approx(_def.climb_rate * 0.5, 1.5)


func test_climb_and_dive_level_off_at_the_limits_without_a_jolt() -> void:
	for pitch: float in [1.0, -1.0]:
		var last: float = _fm.vertical_speed
		for i: int in 360:
			_fm.step(_stick(pitch), DT)
			assert_float(absf(_fm.vertical_speed - last)).is_less(_def.climb_rate * 0.2)
			last = _fm.vertical_speed
		var limit: float = _bands.high_height if pitch > 0.0 else _bands.low_height
		assert_float(_fm.position.y).is_equal_approx(limit, 0.1)
		assert_float(_fm.vertical_speed).is_equal_approx(0.0, 0.5)


func test_band_follows_the_height_once_per_border() -> void:
	_fly(_stick(1.0), 240)
	assert_array(_changes).is_equal([Vector2i(AltitudeBand.Band.MID, AltitudeBand.Band.HIGH)])
	assert_int(_fm.effective_band()).is_equal(AltitudeBand.Band.HIGH)


func test_band_does_not_flicker_on_the_border() -> void:
	var border: float = (_bands.low_height + _bands.mid_height) * 0.5
	var inside: float = _bands.border_hysteresis * 0.9
	for current: AltitudeBand.Band in [AltitudeBand.Band.LOW, AltitudeBand.Band.MID]:
		assert_int(_bands.band_at(border + inside, current)).is_equal(current)
		assert_int(_bands.band_at(border - inside, current)).is_equal(current)
	assert_int(_bands.band_at(border + 6.0, AltitudeBand.Band.LOW)).is_equal(AltitudeBand.Band.MID)
	assert_int(_bands.band_at(border - 6.0, AltitudeBand.Band.MID)).is_equal(AltitudeBand.Band.LOW)


func test_stick_takes_over_from_a_band_transition() -> void:
	var request: ControlIntent = ControlIntent.new()
	request.altitude_request = 1
	_fm.step(request, DT)
	_fly(_stick(0.0), 20)
	var before: float = _fm.position.y
	_fm.step(_stick(-1.0), DT)
	assert_bool(_fm.is_transitioning()).is_false()
	assert_float(absf(_fm.position.y - before)).is_less(4.0)
	_fly(_stick(-1.0), 60)
	assert_float(_fm.position.y).is_less(before)


func test_band_request_starts_from_any_height() -> void:
	_fly(_stick(1.0), 30)
	_fly(_stick(0.0), 60)
	var from: float = _fm.position.y
	var request: ControlIntent = ControlIntent.new()
	request.altitude_request = -1
	_fm.step(request, DT)
	assert_float(absf(_fm.position.y - from)).is_less(2.0)
	_fly(_stick(0.0), 200)
	assert_float(_fm.position.y).is_equal(_bands.low_height)


func test_loop_returns_to_height_and_heading_and_costs_speed() -> void:
	_fm.reset(Vector2.ZERO, 40.0)
	var start: float = _fm.position.y
	var entry_speed: float = _fm.speed
	_fm.step(_loop(), DT)
	assert_bool(_fm.is_looping()).is_true()
	var top: float = start
	var ticks: int = 0
	while _fm.is_looping() and ticks < 600:
		_fm.step(_stick(-1.0), DT)
		top = maxf(top, _fm.position.y)
		ticks += 1
	assert_float(top).is_equal_approx(start + 2.0 * _def.loop_radius, 0.5)
	assert_float(_fm.position.y).is_equal(start)
	assert_float(_fm.heading).is_equal_approx(40.0, 1e-3)
	assert_float(_fm.speed).is_equal_approx(entry_speed * _def.loop_speed_kept, 1.5)
	assert_bool(_fm.is_manoeuvring()).is_false()
	assert_float(ticks * DT).is_between(1.5, 5.0)


func test_loop_from_the_ceiling_keeps_the_invariants() -> void:
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	_fm.step(_loop(), DT)
	while _fm.is_looping():
		assert_array(_fm.check_invariants()).is_empty()
		_fm.step(_stick(0.0), DT)
	assert_float(_fm.position.y).is_equal(_bands.high_height)


func test_loop_works_at_any_speed_but_needs_a_capable_aircraft() -> void:
	_fm.speed = _def.min_speed
	_fm.step(_loop(), DT)
	assert_bool(_fm.is_looping()).is_true()
	_fly(_stick(0.0), 400)
	assert_bool(_fm.is_looping()).is_false()
	_def.loop_radius = 0.0
	_fm.step(_loop(), DT)
	assert_bool(_fm.is_looping()).is_false()


func _roll(side: int) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.roll = side
	return c


func test_barrel_roll_turns_once_and_ends_beside_the_old_track() -> void:
	for side: int in [-1, 1]:
		_fm.reset(Vector2.ZERO, 0.0)
		_fm.step(_roll(side), DT)
		assert_bool(_fm.is_rolling()).is_true()
		var turned: float = 0.0
		var top: float = 0.0
		var ticks: int = 0
		while _fm.is_rolling() and ticks < 600:
			assert_float(_fm.roll_angle() * side).is_greater_equal(turned)
			turned = _fm.roll_angle() * side
			top = maxf(top, _fm.position.y - 120.0)
			assert_array(_fm.check_invariants()).is_empty()
			_fm.step(_stick(-1.0), DT)
			ticks += 1
		assert_float(ticks * DT).is_equal_approx(_def.roll_time, 2.0 * DT)
		assert_float(turned).is_greater(355.0)
		assert_float(top).is_equal_approx(2.0 * _def.roll_radius, 0.2)
		assert_float(_fm.position.x).is_equal_approx(side * _def.roll_shift, 1e-2)
		assert_float(_fm.position.y).is_equal_approx(120.0, 1.0)
		assert_float(_fm.heading).is_equal_approx(0.0, 1e-3)


## The nose, the guns and the reticle use `nose` and `path_elevation`: both must be the direction in
## which the aircraft really moves, whatever it flies.
func test_guns_point_along_the_real_movement() -> void:
	for start: ControlIntent in [_stick(1.0), _stick(-0.6), _loop(), _roll(1), _roll(-1)]:
		_fm.reset(Vector2.ZERO, 30.0)
		_fly(_stick(-0.4), 20)
		_fm.step(start, DT)
		start.loop = false
		start.roll = 0
		for i: int in 70:
			var before: Vector3 = _fm.position
			_fm.step(start, DT)
			var moved: Vector3 = (_fm.position - before).normalized()
			var level: float = cos(_fm.path_elevation())
			var path: Vector3 = Vector3(_fm.nose().x * level, sin(_fm.path_elevation()), _fm.nose().y * level)
			assert_float(rad_to_deg(moved.angle_to(path))).is_less(4.0)


func test_manoeuvres_begin_without_a_jolt_from_a_climb_or_dive() -> void:
	for pitch: float in [1.0, -1.0]:
		for start: ControlIntent in [_loop(), _roll(1)]:
			_fm.reset(Vector2.ZERO, 0.0)
			_fly(_stick(pitch), 30)
			var last: float = _fm.vertical_speed
			_fm.step(start, DT)
			assert_float(absf(_fm.vertical_speed - last)).is_less(_def.climb_rate * 0.2)


func test_seekers_only_aim_near_the_horizon_and_the_nose_points_back_on_top() -> void:
	assert_bool(_fm.can_aim()).is_true()
	_fm.loop_angle = 90.0
	assert_bool(_fm.can_aim()).is_false()
	_fm.loop_angle = 180.0
	assert_bool(_fm.can_aim()).is_true()
	assert_float(_fm.nose().dot(Vector2(_fm.forward().x, _fm.forward().z))).is_equal_approx(-1.0, 1e-5)


func test_restored_motion_continues_a_climb_and_a_loop_exactly() -> void:
	for start: ControlIntent in [_stick(0.7), _loop(), _roll(-1)]:
		_fm.reset(Vector2(5.0, 6.0), 100.0)
		start.steer.x = 0.4
		_fm.step(start, DT)
		start.loop = false
		start.roll = 0
		_fly(start, 25)
		var copy: FlightModel = FlightModel.new(_def, _bands)
		copy.set_motion(FlightMotion.of(_fm))
		for i: int in 200:
			_fm.step(start, DT)
			copy.step(start, DT)
		assert_bool(FlightMotion.of(copy).matches(FlightMotion.of(_fm), 0.0)).is_true()
