# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _def: AircraftDef
var _bands: AltitudeBandsDef


func before_test() -> void:
	_def = (load("res://content/aircraft/blue_fighter_t1.tres") as AircraftDef).duplicate()
	_bands = load("res://content/flight/altitude_bands.tres")


func _intent(turn: float, throttle: float) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.steer = Vector2(turn, throttle)
	return c


func _bounds() -> MissionBoundsDef:
	var b: MissionBoundsDef = MissionBoundsDef.new()
	b.center = Vector2.ZERO
	b.size = Vector2(2000.0, 2000.0)
	b.soft_margin = 150.0
	return b


func test_starts_at_cruise_in_start_band() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	assert_float(fm.speed).is_equal(64.0)
	assert_int(fm.band).is_equal(AltitudeBand.Band.MID)
	assert_float(fm.position.y).is_equal(120.0)


func test_reset_with_start_band_override_is_clamped_to_allowed_bands() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	fm.reset(Vector2(10, 20), 45.0, AltitudeBand.Band.HIGH)
	assert_int(fm.band).is_equal(AltitudeBand.Band.HIGH)
	assert_float(fm.position.y).is_equal(_bands.height_of(AltitudeBand.Band.HIGH))
	_def.max_band = AltitudeBand.Band.MID
	fm.reset(Vector2(10, 20), 45.0, AltitudeBand.Band.HIGH)
	assert_int(fm.band).is_equal(AltitudeBand.Band.MID)
	fm.reset(Vector2(10, 20), 45.0)
	assert_int(fm.band).is_equal(_def.start_band)


func test_speed_is_clamped_to_def_limits() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	for i: int in 600:
		fm.step(_intent(0.0, 1.0), DT)
		assert_float(fm.speed).is_less_equal(_def.max_speed)
	assert_float(fm.speed).is_equal(_def.max_speed)
	for i: int in 600:
		fm.step(_intent(0.0, -1.0), DT)
		assert_float(fm.speed).is_greater_equal(_def.min_speed)
	assert_float(fm.speed).is_equal(_def.min_speed)


func test_neutral_throttle_returns_to_cruise() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	for i: int in 300:
		fm.step(_intent(0.0, 1.0), DT)
	for i: int in 600:
		fm.step(_intent(0.0, 0.0), DT)
	assert_float(fm.speed).is_equal_approx(_def.cruise_speed, 1e-4)


func test_turn_rate_never_exceeds_limit() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	for i: int in 2000:
		fm.step(_intent(rng.randf_range(-3.0, 3.0), rng.randf_range(-1.0, 1.0)), DT)
		assert_float(absf(fm.turn_rate)).is_less_equal(_def.turn_rate_limit(fm.speed) + 1e-4)
		assert_float(absf(fm.turn_rate)).is_less_equal(_def.max_turn_rate + 1e-4)
	assert_array(Array(fm.check_invariants())).is_empty()


func test_full_left_for_one_turn_period_returns_heading() -> void:
	_def.turn_response_time = 0.0
	var fm: FlightModel = FlightModel.new(_def, _bands)
	fm.reset(Vector2.ZERO, 37.0)
	var ticks: int = roundi(360.0 / _def.max_turn_rate / DT)
	for i: int in ticks:
		fm.step(_intent(-1.0, 0.0), DT)
	var err: float = absf(wrapf(fm.heading - 37.0, -180.0, 180.0))
	assert_float(err).is_less(1.0)
	assert_float(fm.turn_rate).is_less(0.0)


func test_heading_convention_right_turn_increases_heading() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	fm.step(_intent(1.0, 0.0), DT)
	assert_float(fm.heading).is_greater(0.0)
	assert_float(fm.bank).is_greater(0.0)
	fm.reset(Vector2.ZERO, 0.0)
	fm.step(_intent(0.0, 0.0), DT)
	# Heading 0 flies toward -Z.
	assert_float(fm.position.z).is_less(0.0)
	assert_float(absf(fm.position.x)).is_less(1e-6)


func test_bank_follows_turn_rate_and_levels_out() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	for i: int in 120:
		fm.step(_intent(-1.0, 0.0), DT)
	assert_float(fm.bank).is_equal_approx(-_def.max_bank_angle, 0.5)
	for i: int in 120:
		fm.step(_intent(0.0, 0.0), DT)
	assert_float(absf(fm.bank)).is_less(0.5)


func test_determinism_same_intents_same_position() -> void:
	var replay_records: Array = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	for i: int in 1800:
		replay_records.append([rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), 0, 0])
	var a: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var b: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var src_a: ReplayInputSource = ReplayInputSource.from_records(replay_records)
	var src_b: ReplayInputSource = ReplayInputSource.from_records(replay_records)
	for tick: int in replay_records.size():
		a.step(src_a.poll(tick), DT)
		b.step(src_b.poll(tick), DT)
	assert_float(a.position.distance_to(b.position)).is_less_equal(1e-4)
	assert_float(absf(a.heading - b.heading)).is_less_equal(1e-4)
	assert_float(absf(a.speed - b.speed)).is_less_equal(1e-4)


func test_soft_zone_warns_and_turns_back() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var events: Array[bool] = []
	fm.out_of_bounds_warning.connect(func(active: bool) -> void: events.append(active))
	# Start near the east edge flying east (heading 90), no pilot input.
	fm.reset(Vector2(800.0, 0.0), 90.0)
	var max_x: float = 0.0
	for i: int in 600:
		fm.step(_intent(0.0, 0.0), DT)
		max_x = maxf(max_x, fm.position.x)
	assert_bool(events.size() >= 1 and events[0]).is_true()
	assert_float(max_x).is_less_equal(1000.0)
	# After being pushed back it points inward again and the warning cleared.
	assert_float(fm.position.x).is_less(850.0)
	assert_bool(events.has(false)).is_true()
	assert_bool(fm.in_warning_zone).is_false()


func test_hard_clamp_holds_against_pilot() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands, _bounds())
	fm.reset(Vector2(990.0, 0.0), 90.0)
	for i: int in 900:
		# Pilot keeps throttle up and fights the push-back with alternating input.
		fm.step(_intent(1.0 if (i / 30) % 2 == 0 else -1.0, 1.0), DT)
		assert_float(absf(fm.position.x)).is_less_equal(1000.0 + 1e-3)
		assert_float(absf(fm.position.z)).is_less_equal(1000.0 + 1e-3)
	assert_array(Array(fm.check_invariants())).is_empty()


func test_reset_clamps_start_into_bounds() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands, _bounds())
	fm.reset(Vector2(5000.0, -5000.0), 0.0)
	assert_float(fm.position.x).is_equal(1000.0)
	assert_float(fm.position.z).is_equal(-1000.0)


func test_heading_of_matches_forward() -> void:
	for h: float in [0.0, 45.0, 90.0, 180.0, 270.0, 333.0]:
		var fm: FlightModel = FlightModel.new(_def, _bands)
		fm.reset(Vector2.ZERO, h)
		var f: Vector3 = fm.forward()
		var back: float = FlightModel.heading_of(Vector2(f.x, f.z))
		assert_float(absf(wrapf(back - h, -180.0, 180.0))).is_less(1e-3)


func test_mission_bounds_validation() -> void:
	var b: MissionBoundsDef = _bounds()
	assert_array(Array(b.validate())).is_empty()
	b.soft_margin = 1500.0
	assert_bool(b.validate().size() > 0).is_true()


func test_set_motion_continues_exactly_like_the_original() -> void:
	var original: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var climb: ControlIntent = _intent(0.6, 1.0)
	climb.altitude_request = 1
	original.step(climb, DT)
	for i: int in 20:
		original.step(_intent(0.6, 1.0), DT)
	var copy: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var signals: Array[int] = []
	copy.band_change_started.connect(func(_from: int, _to: int) -> void: signals.append(1))
	copy.set_motion(FlightMotion.of(original))
	assert_array(signals).is_empty()
	for i: int in 90:
		original.step(_intent(-0.3, 0.0), DT)
		copy.step(_intent(-0.3, 0.0), DT)
	assert_vector(copy.position).is_equal(original.position)
	assert_float(copy.heading).is_equal(original.heading)
	assert_int(copy.band).is_equal(original.band)


func test_set_motion_clamps_foreign_values() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands, _bounds())
	var foreign: FlightMotion = FlightMotion.new()
	foreign.ground_pos = Vector2(9e4, -9e4)
	foreign.height = 5000.0
	foreign.heading = 725.0
	foreign.speed = 4000.0
	foreign.turn_rate = 9e4
	foreign.vertical_speed = -9e4
	foreign.anchor_height = -50.0
	foreign.target_band = AltitudeBand.Band.LOW
	foreign.band_transition = 1.0
	fm.set_motion(foreign)
	assert_array(fm.check_invariants()).is_empty()
	foreign.pitch = 400.0
	foreign.bank = -900.0
	fm.set_piloted(true)
	fm.set_motion(foreign)
	assert_array(fm.check_invariants()).is_empty()


func test_turn_rate_follows_the_stick_smoothly() -> void:
	var fm: FlightModel = FlightModel.new(_def, _bands)
	fm.step(_intent(1.0, 0.0), DT)
	var limit: float = _def.turn_rate_limit(fm.speed)
	assert_float(fm.turn_rate).is_between(limit * 0.05, limit * 0.3)
	for i: int in 60:
		fm.step(_intent(1.0, 0.0), DT)
	assert_float(fm.turn_rate).is_equal_approx(_def.turn_rate_limit(fm.speed), 0.5)
	for i: int in 90:
		fm.step(_intent(0.0, 0.0), DT)
	assert_float(fm.turn_rate).is_equal(0.0)
