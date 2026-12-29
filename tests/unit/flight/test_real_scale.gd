# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Real scale of the level "Simulation" (M8-84, docs/17-flight-physics.md §8). The 530 cases of the specification run in
## `tools/flight_qualify.py`; here are the contracts and one aircraft of every engine kind.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func _flight(id: String) -> FlightModel:
	return FlightCases._spawn(FlightCases.definition(id))


func _physics(flight: FlightModel) -> SegmentDynamics:
	return flight.airframe as SegmentDynamics


func test_only_simulation_flies_the_real_scale() -> void:
	var flight: FlightModel = _flight("blue_fighter_t1")
	var arcade: ControlIntent = ControlIntent.new()
	arcade.assist = true
	var assisted: ControlIntent = ControlIntent.new()
	assisted.assist = false
	flight.step(arcade, DT)
	assert_bool(_physics(flight).is_real_scale).is_false()
	flight.step(assisted, DT)
	assert_bool(_physics(flight).is_real_scale).is_false()
	flight.step(FlightRig.manual(0.0, 0.0), DT)
	assert_bool(_physics(flight).is_real_scale).is_true()
	assert_float(_physics(flight).sizing.mass).is_equal_approx(2514.68, 0.01)
	flight.step(arcade, DT)
	assert_bool(_physics(flight).is_real_scale).is_false()


func test_the_change_of_scale_moves_nothing() -> void:
	var flight: FlightModel = _flight("blue_fighter_t1")
	var arcade: ControlIntent = ControlIntent.new()
	arcade.assist = true
	arcade.steer.x = 0.4
	for i: int in 120:
		flight.step(arcade, DT)
	var speed: float = flight.speed
	var bank: float = flight.bank
	var place: Vector3 = flight.position
	flight.step(FlightRig.manual(0.4, 0.2), DT)
	assert_float(flight.speed).is_equal_approx(speed, 0.5)
	assert_float(flight.bank).is_equal_approx(bank, 3.0)
	assert_float(flight.position.distance_to(place)).is_less(speed * DT * 1.1)


func test_hands_off_it_flies_straight_and_level() -> void:
	for id: String in ["blue_fighter_t1", "red_fighter_t2", "red_condor_t1"]:
		var rig: FlightRig = FlightRig.new(FlightCases.definition(id))
		rig.fly(FlightRig.manual(0.0, 0.0), 20.0)
		assert_float(rig.flight.speed).is_equal_approx(rig.def.cruise_speed, rig.def.cruise_speed * 0.05)
		assert_float(absf(rig.flight.vertical_speed)).is_less(1.0)
		assert_float(absf(rig.flight.bank)).is_less(3.0)


func test_a_new_life_starts_in_the_scale_of_the_game() -> void:
	var flight: FlightModel = _flight("red_scout_t2")
	flight.step(FlightRig.manual(0.3, 0.3), DT)
	assert_bool(_physics(flight).is_real_scale).is_true()
	flight.reset(Vector2(120.0, -40.0), 30.0)
	assert_bool(_physics(flight).is_real_scale).is_false()
	assert_bool(FlightMotion.of(flight).matches(FlightMotion.of(_flight("red_scout_t2")), 0.0)).is_true()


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
	rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 6.0)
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
