# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Segment physics of the slim version (M8-83, docs/17-flight-physics.md): what a pilot relies on, in all three levels.
## The figures of every aircraft against its sheet are the business of `FlightValidation`.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const HEAVY_BOMBER: String = "res://content/aircraft/blue_condor_t1.tres"
const JET: String = "res://content/aircraft/red_fighter_t3.tres"

var _def: AircraftDef
var _fm: FlightModel
var _area: MissionBoundsDef = load("res://content/missions/test_flight/bounds.tres")


func before_test() -> void:
	SlimBuild.forces_new_flight = true
	SlimBuild.offers_flight_aids = true
	_use(FIGHTER)


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	SlimBuild.offers_flight_aids = false


func _use(path: String, band: AltitudeBand.Band = AltitudeBand.Band.MID) -> void:
	_def = load(path)
	_fm = FlightModel.new(_def, load("res://content/flight/altitude_bands.tres") as AltitudeBandsDef)
	_fm.set_piloted(true)
	_fm.reset(Vector2.ZERO, 0.0, band)


func _physics() -> SegmentDynamics:
	return _fm.airframe as SegmentDynamics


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


func test_only_the_slim_version_on_computers_flies_it() -> void:
	assert_object(_fm.airframe).is_instanceof(SegmentDynamics)
	SlimBuild.forces_new_flight = false
	_use(FIGHTER)
	assert_bool(_fm.airframe is SegmentDynamics).is_false()


func test_every_aircraft_flies_as_one_of_its_kind() -> void:
	for id: String in [
		"blue_fighter_t1", "blue_condor_t1", "blue_fighter_t3", "red_fighter_t3", "blue_stork_t1", "blue_scout_t1"
	]:
		var flights: FlightValidation = FlightValidation.new(load("res://content/aircraft/%s.tres" % id) as AircraftDef)
		for finding: FlightValidation.Finding in flights.run():
			(
				assert_bool(finding.is_met())
				. override_failure_message(
					(
						"%s: %s = %.3f, not within [%.3f, %.3f]"
						% [id, finding.name, finding.value, finding.lowest, finding.highest]
					)
				)
				. is_true()
			)


func test_the_controls_need_time_and_the_aircraft_too() -> void:
	_fm.step(_intent(1.0, 0.0), DT)
	var first: float = _fm.airframe.roll_rate
	_fly(_intent(1.0, 0.0), 0.6)
	assert_float(first).is_less(_def.roll_rate * 0.2)
	assert_float(_fm.airframe.roll_rate).is_greater(_def.roll_rate * 0.6)
	# Released, the wings damp the roll; nobody levels them.
	var bank: float = _fm.bank
	_fly(_intent(0.0, 0.0), 1.0)
	assert_float(absf(_fm.airframe.roll_rate)).is_less(6.0)
	assert_float(absf(wrapf(_fm.bank - bank, -180.0, 180.0))).is_greater(2.0)


func test_the_wing_stalls_at_an_angle_at_any_speed() -> void:
	_fly(_intent(0.0, 0.0, false, 1.0), 10.0)
	var fast: float = _fm.speed
	var warned: bool = false
	var ticks: int = 0
	while not _fm.airframe.is_stalled(_fm) and ticks < 240:
		_fm.step(_intent(0.0, 1.0, false, 1.0), DT)
		warned = warned or (_physics().buffet() > 0.0 and not _fm.airframe.is_stalled(_fm))
		ticks += 1
	assert_bool(_fm.airframe.is_stalled(_fm)).is_true()
	assert_bool(warned).is_true()
	assert_float(_fm.speed).is_greater(_def.min_speed * 1.2)
	assert_float(fast).is_greater(_def.cruise_speed)
	# Speed alone does not end it, letting go of the stick does.
	_fly(_intent(0.0, 0.0), 1.5)
	assert_bool(_fm.airframe.is_stalled(_fm)).is_false()


func test_a_heavy_bomber_cannot_fly_a_loop() -> void:
	_use(HEAVY_BOMBER)
	# With `Vigor` it can (M8-108, owner's wish), the real one cannot.
	_physics().has_vigor = false
	_fly(_intent(0.0, 0.9, false, 1.0), 12.0)
	assert_int(_fm.airframe.loops_flown).is_equal(0)


func test_by_hand_power_and_trim_move_the_nose() -> void:
	var free: ControlIntent = _intent(0.0, 0.0, false, 1.0)
	free.by_hand = true
	_fly(free, 3.0)
	# The pilot holds the wings level (M8-103), the bare airframe does not.
	assert_float(absf(_fm.bank)).is_less(0.01)
	_use(FIGHTER)
	_physics().has_fixed_trim = true
	_fly(free, 3.0)
	var bank: float = _fm.bank
	# Hardly: the propeller's side effects are damped to SIDE_EFFECTS, so that a loop stays on its axis.
	assert_float(absf(bank)).is_between(0.1, 2.0)
	_use(FIGHTER)
	_physics().has_fixed_trim = true
	var cruising: ControlIntent = _intent(0.0, 0.0)
	cruising.by_hand = true
	_fly(cruising, 3.0)
	assert_float(absf(_fm.bank)).is_less(absf(bank) * 0.5)
	_use(FIGHTER)
	_physics().has_fixed_trim = true
	free = _intent(0.0, 0.0)
	free.by_hand = true
	free.trim = -0.4
	_fly(free, 3.0)
	assert_float(_fm.pitch).is_less(-1.0)


func test_assistant_never_stalls_and_levels_the_wings() -> void:
	for path: String in [FIGHTER, HEAVY_BOMBER, JET]:
		_use(path)
		var start: float = _fm.position.y
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 83
		for i: int in 40:
			_fly(_intent(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), true, rng.randf_range(0.0, 1.0)), 0.5)
			assert_bool(_fm.airframe.is_stalled(_fm)).is_false()
		_fly(_intent(0.0, 0.0, true), 10.0)
		assert_float(absf(_fm.bank)).is_less(1.0)
		assert_float(start).is_greater(0.0)


func test_assistant_turns_with_the_stick_and_never_faster_than_the_wing_allows() -> void:
	var last: float = 0.0
	for steer: float in [0.3, 0.6, 1.0]:
		_use(FIGHTER)
		_fly(_intent(steer, 0.0, true), 6.0)
		assert_float(_fm.turn_rate).is_greater(last)
		last = _fm.turn_rate
	assert_float(last).is_between(8.0, 25.0)


func test_assistant_recovers_from_every_attitude() -> void:
	for attitude: Vector2 in [Vector2(80.0, 0.0), Vector2(-60.0, 180.0), Vector2(0.0, 180.0), Vector2(30.0, -120.0)]:
		_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
		_fm.pitch = attitude.x
		_fm.bank = attitude.y
		_fly(_intent(0.0, 0.0, true), 20.0)
		assert_float(absf(_fm.pitch)).is_less(9.0)
		assert_float(absf(_fm.bank)).is_less(2.0)


func test_the_guard_pulls_a_diving_pilot_out() -> void:
	_fm.guard = true
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	for i: int in 1200:
		_fm.step(_intent(0.3, -1.0, false, 1.0), DT)
		assert_float(_fm.impact).is_zero()


func test_restored_motion_continues_exactly() -> void:
	for start: ControlIntent in [_intent(0.0, 1.0), _intent(-1.0, 0.2), _intent(0.0, 0.85), _intent(0.6, -0.4, true)]:
		_fm.reset(Vector2(5.0, 6.0), 100.0)
		_fly(start, 1.2)
		var copy: FlightModel = FlightModel.new(_def, _fm.bands)
		copy.set_piloted(true)
		copy.set_motion(FlightMotion.of(_fm))
		for i: int in 200:
			_fm.step(start, DT)
			copy.step(start, DT)
		assert_float(copy.position.distance_to(_fm.position)).is_less(0.01)
		assert_bool(FlightMotion.of(copy).matches(FlightMotion.of(_fm), 0.05)).is_true()


func test_a_damaged_state_cannot_break_the_flight() -> void:
	var motion: FlightMotion = FlightMotion.of(_fm)
	for i: int in motion.segments.size():
		motion.segments[i] = 1.0e6 * (1.0 if i % 2 == 0 else -1.0)
	_fm.set_motion(motion)
	_fly(_intent(0.3, 0.3), 5.0)
	assert_float(_fm.speed).is_between(1.0, _def.max_speed * 2.0)


func test_wind_pushes_and_shakes_but_does_not_throw() -> void:
	_fm.wind = Vector2(12.0, 0.0)
	_fly(_intent(0.0, 0.0), 20.0)
	assert_float(absf(_fm.bank)).is_less(40.0)
	assert_float(_fm.position.x).is_greater(100.0)


func test_at_the_edge_the_aircraft_turns_back_and_returns_the_controls() -> void:
	for path: String in [FIGHTER, HEAVY_BOMBER]:
		for heading: float in [90.0, 50.0, 130.0]:
			_use(path)
			_fm.bounds = _area
			_fm.reset(Vector2(1500.0, 0.0), heading)
			for i: int in 60 * 20:
				_fm.step(_intent(0.0, 0.0), DT)
				assert_float(_fm.bounds.edge_distance(Vector2(_fm.position.x, _fm.position.z))).is_greater(0.0)
			assert_bool(_fm.airframe.is_automatic).is_false()
