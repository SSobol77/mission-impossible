# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Real scale of the segment physics (M8-84, M8-86, docs/17-flight-physics.md §8). The 530 cases of the specification
## run in `tools/flight_qualify.py`; here are the contracts and one aircraft of every engine kind.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func _flight(id: String) -> FlightModel:
	return FlightCases._spawn(FlightCases.definition(id))


func _physics(flight: FlightModel) -> SegmentDynamics:
	return flight.airframe as SegmentDynamics


func test_every_level_of_help_flies_the_same_real_aircraft() -> void:
	var flight: FlightModel = _flight("blue_fighter_t1")
	for is_assisted: bool in [true, false]:
		var intent: ControlIntent = ControlIntent.new()
		intent.assist = is_assisted
		flight.step(intent, DT)
		assert_float(_physics(flight).sizing.mass).is_equal_approx(2514.68, 0.01)


func test_no_aircraft_turns_as_fast_as_the_arcade_flight() -> void:
	for id: String in ["blue_fighter_t1", "blue_biplane_t1", "red_goshawk_t1", "red_fighter_t3"]:
		var rig: FlightRig = FlightRig.new(FlightCases.definition(id))
		var most: Array[float] = [0.0]
		rig.fly(
			FlightRig.manual(0.0, 1.0),
			2.0,
			func() -> void: most[0] = maxf(most[0], rad_to_deg(rig.physics.path_turn(rig.flight).length()))
		)
		assert_float(most[0]).is_between(5.0, 40.0)
		assert_float(most[0]).is_less(rig.def.turn_rate_limit(rig.def.cruise_speed) * 0.5)


func test_hands_off_it_flies_straight_and_level() -> void:
	for id: String in ["blue_fighter_t1", "red_fighter_t2", "red_condor_t1"]:
		var rig: FlightRig = FlightRig.new(FlightCases.definition(id))
		rig.fly(FlightRig.manual(0.0, 0.0), 20.0)
		assert_float(rig.flight.speed).is_equal_approx(rig.def.cruise_speed, rig.def.cruise_speed * 0.05)
		assert_float(absf(rig.flight.vertical_speed)).is_less(1.0)
		assert_float(absf(rig.flight.bank)).is_less(3.0)


func test_a_new_life_starts_like_a_new_aircraft() -> void:
	var flight: FlightModel = _flight("red_scout_t2")
	for i: int in 60:
		flight.step(FlightRig.manual(0.3, 0.3), DT)
	flight.reset(Vector2(120.0, -40.0), 30.0)
	var fresh: FlightModel = _flight("red_scout_t2")
	fresh.reset(Vector2(120.0, -40.0), 30.0)
	assert_bool(FlightMotion.of(flight).matches(FlightMotion.of(fresh), 0.0)).is_true()


func test_an_incomplete_state_is_recognised() -> void:
	var motion: FlightMotion = FlightMotion.of(_flight("blue_scout_t1"))
	assert_bool(SegmentDynamics.can_restore(motion)).is_true()
	motion.segments[3] = INF
	assert_bool(SegmentDynamics.can_restore(motion)).is_false()
	motion.segments = PackedFloat32Array()
	assert_bool(SegmentDynamics.can_restore(motion)).is_false()


func test_the_lever_sets_power_and_not_speed() -> void:
	var rig: FlightRig = FlightRig.new(FlightCases.definition("blue_fighter_t3"))
	var speed: float = rig.flight.speed
	rig.fly(FlightRig.manual(0.0, 0.0, 0.0, -1.0), 5.0)
	assert_float(rig.physics.power).is_less(0.01)
	assert_float(rig.flight.speed).is_between(speed * 0.5, speed)
	# The idle stop has cut the engine: the turbine has to start first.
	assert_bool(rig.physics.power_plant().is_running()).is_false()
	rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 14.0)
	assert_float(rig.physics.power).is_greater(0.99)


func test_cases_of_the_specification() -> void:
	for test: String in ["blue_fighter_t1:F07", "red_fighter_t3:F03", "blue_condor_t1:F10", "red_bomber_t1:F13"]:
		var id: String = test.get_slice(":", 0)
		var cases: FlightCases = FlightCases.new(FlightCases.definition(id), FlightCases.all_entries()[id])
		assert_bool(cases.run(test.get_slice(":", 1))).is_true()
		assert_array(cases.checks).is_not_empty()
		for check: FlightCases.Check in cases.checks:
			(
				assert_bool(check.is_met())
				. override_failure_message("%s %s = %s" % [test, check.name, check.value])
				. is_true()
			)


func test_a_missing_measurement_is_no_pass() -> void:
	assert_bool(FlightCases.Check.new("x", NAN, -INF, INF).is_met()).is_false()
	assert_bool(FlightCases.Check.new("x", INF, 0.0, INF).is_met()).is_false()
	var cases: FlightCases = FlightCases.new(
		FlightCases.definition("blue_scout_t1"), FlightCases.all_entries()["blue_scout_t1"]
	)
	assert_bool(cases.run("Z99_UNKNOWN")).is_false()
