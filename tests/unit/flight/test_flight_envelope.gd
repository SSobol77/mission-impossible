# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Limits of wing and engine for the aircraft of the AI (M8-86, docs/17-flight-physics.md §6).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const FIGHTER: String = "blue_fighter_t1"


func after_test() -> void:
	SlimBuild.forces_new_flight = false


func test_only_the_segment_flight_limits_an_aircraft() -> void:
	var def: AircraftDef = FlightCases.definition(FIGHTER)
	assert_object(FlightModel.new(def, FlightRig._high_bands()).envelope).is_null()
	SlimBuild.forces_new_flight = true
	assert_object(FlightModel.new(def, FlightRig._high_bands()).envelope).is_not_null()


func test_the_full_version_turns_as_its_sheet_says() -> void:
	assert_float(_hardest_turn(FIGHTER)).is_greater(FlightCases.definition(FIGHTER).turn_rate_limit(60.0) * 0.8)


func test_an_opponent_turns_no_faster_than_its_wing_allows() -> void:
	SlimBuild.forces_new_flight = true
	for id: String in ["blue_fighter_t1", "red_fighter_t1", "blue_biplane_t1", "red_fighter_t3", "blue_condor_t1"]:
		assert_float(_hardest_turn(id)).override_failure_message(id).is_between(5.0, 40.0)


func test_a_hard_turn_costs_speed_and_a_climb_too() -> void:
	var def: AircraftDef = FlightCases.definition(FIGHTER)
	var envelope: FlightEnvelope = FlightEnvelope.of(def)
	var speed: float = def.cruise_speed
	var level: float = envelope.acceleration(speed, 0.0, 0.0)
	assert_float(level).is_greater(0.0)
	assert_float(envelope.acceleration(speed, envelope.turn_limit(speed), 0.0)).is_less(level * 0.6)
	assert_float(envelope.acceleration(speed, 0.0, speed * 0.5)).is_less(level)
	assert_float(envelope.acceleration(def.max_speed, 0.0, 0.0)).is_equal_approx(0.0, 0.1)
	assert_float(FlightEnvelope.bank(0.0, speed)).is_equal(0.0)
	assert_float(FlightEnvelope.bank(20.0, speed)).is_between(45.0, 80.0)


func test_a_drone_has_no_envelope() -> void:
	for id: String in FlightCases.all_entries():
		var def: AircraftDef = FlightCases.definition(id)
		if def.is_drone:
			assert_object(FlightEnvelope.of(def)).is_null()


## Fastest turn in the first 4 s of a full turn at cruising speed, deg/s.
func _hardest_turn(id: String) -> float:
	var flight: FlightModel = FlightModel.new(FlightCases.definition(id), FlightRig._high_bands())
	flight.reset(Vector2.ZERO, 0.0)
	var most: float = 0.0
	for i: int in 240:
		var before: float = flight.heading
		flight.step(FlightRig.assisted(1.0), DT)
		most = maxf(most, absf(rad_to_deg(angle_difference(deg_to_rad(before), deg_to_rad(flight.heading)))) / DT)
	return most
