# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The help of the game for gaining height (M8-102, docs/17-flight-physics.md §4.6).
extends GdUnitTestSuite

const IDS: PackedStringArray = ["blue_fighter_t1", "red_fighter_t3", "blue_bomber_t1", "blue_scout_t1"]
## Lever positions of a little, half and all of the power.
const LEVERS: PackedFloat32Array = [-0.7, 0.0, 1.0]


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _validation(id: String, height: float) -> FlightValidation:
	var flights: FlightValidation = FlightValidation.new(load("res://content/aircraft/%s.tres" % id) as AircraftDef)
	flights.start("climb aid", 0.0, height)
	flights.physics.has_fixed_trim = false
	return flights


## Pulls until the nose points up by `degrees`, lets go, and returns the height won in `seconds`.
func _climb(flights: FlightValidation, lever: float, degrees: float, seconds: float) -> float:
	flights.fly(FlightValidation.intent(0.0, 0.0, lever), 2.0)
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	for i: int in 300:
		if flights.flight.pitch > degrees:
			break
		flights.fly(FlightValidation.intent(0.0, pull, lever), 1.0 / 60.0)
	var from: float = flights.flight.position.y
	flights.fly(FlightValidation.intent(0.0, 0.0, lever), seconds)
	return flights.flight.position.y - from


func test_more_power_climbs_faster_and_little_power_climbs_too() -> void:
	assert_float(ClimbAid.climb_with(10.0, 0.0)).is_between(18.0, 20.0)
	assert_float(ClimbAid.climb_with(10.0, 1.0)).is_between(48.0, 60.0)
	assert_float(ClimbAid.climb_with(0.0, 1.0)).is_equal(0.0)
	var last: float = 0.0
	for climb: int in range(0, 400, 5):
		var now: float = ClimbAid.climb_with(climb, 1.0)
		assert_float(now).is_greater_equal(last).is_greater_equal(float(climb))
		last = now
	for id: String in IDS:
		var won: PackedFloat32Array = PackedFloat32Array()
		for lever: float in LEVERS:
			var flights: FlightValidation = _validation(id, 2000.0)
			won.append(_climb(flights, lever, 50.0, 30.0))
			assert_bool(flights.physics.is_stalled(flights.flight)).is_false()
			assert_float(absf(flights.flight.bank)).is_less(5.0)
		assert_float(won[0]).override_failure_message("%s: %s" % [id, won]).is_greater(300.0)
		assert_float(won[1]).override_failure_message("%s: %s" % [id, won]).is_greater(won[0] * 1.2)
		assert_float(won[2]).override_failure_message("%s: %s" % [id, won]).is_greater(won[1] * 1.2)


func test_the_climb_lasts_after_the_stick_is_let_go() -> void:
	for id: String in IDS:
		var flights: FlightValidation = _validation(id, 2000.0)
		_climb(flights, 1.0, 30.0, 4.0)
		var speed: float = flights.flight.speed
		for i: int in 12:
			var from: float = flights.flight.position.y
			flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 1.0)
			assert_float(flights.flight.position.y - from).is_greater(40.0)
			assert_float(flights.flight.pitch).is_between(18.0, 55.0)
		assert_float(flights.flight.speed).is_greater(speed * 0.85)


func test_a_loop_level_flight_and_a_glide_are_left_alone() -> void:
	var flights: FlightValidation = _validation("blue_fighter_t1", 2000.0)
	flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 20.0)
	assert_float(flights.physics._aid.lift).is_less(0.5)
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	var was_on_its_back: bool = false
	for i: int in 60 * 20:
		flights.fly(FlightValidation.intent(0.0, pull, 1.0), 1.0 / 60.0)
		assert_float(flights.physics._aid.lift).is_less(0.5)
		was_on_its_back = was_on_its_back or flights.physics._basis.y.y < -0.9
	assert_bool(was_on_its_back).is_true()
	var glider: FlightValidation = _validation("blue_fighter_t1", 2000.0)
	glider.switch_engine()
	_climb(glider, 0.0, 20.0, 20.0)
	assert_float(glider.physics._aid.lift).is_equal(0.0)
	assert_float(glider.flight.vertical_speed).is_less(0.0)


func test_the_extra_climb_is_a_part_of_the_motion() -> void:
	var flights: FlightValidation = _validation("blue_fighter_t1", 2000.0)
	_climb(flights, 1.0, 30.0, 5.0)
	assert_float(flights.physics._aid.lift).is_greater(20.0)
	var other: FlightValidation = _validation("blue_fighter_t1", 2000.0)
	other.flight.set_motion(FlightMotion.of(flights.flight))
	assert_float(other.physics._aid.lift).is_equal_approx(flights.physics._aid.lift, 0.001)
	for flown: FlightValidation in [flights, other]:
		flown.fly(FlightValidation.intent(0.0, 0.0, 1.0), 5.0)
	assert_float(other.flight.position.y).is_equal_approx(flights.flight.position.y, 0.5)
