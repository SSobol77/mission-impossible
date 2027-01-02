# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-108: at medium power an aircraft does what it did at full power, at full power more, at the speeds and
## revolutions it had before (docs/17-flight-physics.md §4.9).
extends GdUnitTestSuite

const IDS: PackedStringArray = [
	"blue_scout_t1", "blue_fighter_t1", "blue_fighter_t2", "blue_bomber_t1", "blue_biplane_t1", "red_goshawk_t1"
]
## Lever for a little more than half of the power, and for all of it.
const MEDIUM: float = 0.0
const FULL: float = 1.0
const HEIGHT: float = 1500.0
const TICK_S: float = 1.0 / 60.0


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _level(id: String, lever: float, vigor: bool, seconds: float) -> FlightValidation:
	var flights: FlightValidation = FlightValidation.new(load("res://content/aircraft/%s.tres" % id) as AircraftDef)
	flights.start("vigor", 0.0, HEIGHT)
	flights.physics.has_fixed_trim = false
	flights.physics.has_vigor = vigor
	flights._place(HEIGHT)
	flights.fly(FlightValidation.intent(0.0, 0.0, lever), seconds)
	return flights


## Seconds for a whole roll with the stick held to the side.
func _roll_time(flights: FlightValidation, lever: float) -> float:
	var turned: float = 0.0
	for i: int in 60 * 12:
		flights.fly(FlightValidation.intent(1.0, 0.0, lever), TICK_S)
		turned += absf(flights.physics.pack()[5]) * TICK_S
		if turned >= TAU:
			return i * TICK_S
	return INF


## Seconds for a whole loop with the stick held back, INF when the aircraft does not come round.
func _loop_time(flights: FlightValidation, lever: float) -> float:
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	var axis: Vector3 = flights.physics._basis.x
	var was_on_its_back: bool = false
	for i: int in 60 * 30:
		flights.fly(FlightValidation.intent(0.0, pull, lever), TICK_S)
		var basis: Basis = flights.physics._basis
		was_on_its_back = was_on_its_back or basis.y.y < -0.9
		if was_on_its_back and basis.y.y > 0.9 and basis.z.y > 0.0:
			# The loop stays on its axis.
			assert_float(rad_to_deg(basis.x.angle_to(axis))).is_less(4.0)
			return i * TICK_S
	return INF


func test_it_grows_with_the_power_and_is_gone_without_an_engine() -> void:
	assert_float(Vigor.forces(0.0)).is_equal(1.0)
	assert_float(Vigor.forces(Vigor.BEGINS)).is_equal(1.0)
	assert_float(Vigor.forces(Vigor.MEDIUM)).is_equal_approx(Vigor.TIMES, 0.001)
	assert_float(Vigor.forces(1.0)).is_equal_approx(Vigor.TIMES, 0.001)
	assert_float(Vigor.ailerons(1.0)).is_equal(1.0)
	assert_float(Vigor.ailerons(Vigor.TIMES)).is_equal_approx(Vigor.ROLL, 0.001)
	var flights: FlightValidation = _level("blue_fighter_t1", MEDIUM, true, 2.0)
	assert_float(flights.physics._vigor).is_equal_approx(Vigor.TIMES, 0.01)
	flights.physics.plant.toggle()
	flights.fly(FlightValidation.intent(0.0, 0.0, MEDIUM), 1.0)
	assert_float(flights.physics._vigor).is_equal(1.0)
	# The bare airframe of the flight specification does not know it.
	flights = _level("blue_fighter_t1", MEDIUM, true, 0.1)
	flights.physics.has_fixed_trim = true
	flights.fly(FlightValidation.intent(0.0, 0.0, MEDIUM), 0.1)
	assert_float(flights.physics._vigor).is_equal(1.0)


func test_speed_and_revolutions_of_level_flight_stay() -> void:
	for id: String in IDS:
		for lever: float in [MEDIUM, FULL]:
			var real: FlightValidation = _level(id, lever, false, 90.0)
			var lively: FlightValidation = _level(id, lever, true, 90.0)
			var text: String = (
				"%s, lever %.1f: %.1f and %.1f m/s, %.0f and %.0f rpm, height %.0f"
				% [
					id,
					lever,
					real.flight.speed,
					lively.flight.speed,
					real.physics.plant.rpm(),
					lively.physics.plant.rpm(),
					lively.flight.position.y
				]
			)
			var faster: float = lively.flight.speed / real.flight.speed
			assert_float(faster).override_failure_message(text).is_between(0.96, 1.04)
			var quicker: float = lively.physics.plant.rpm() / real.physics.plant.rpm()
			assert_float(quicker).override_failure_message(text).is_between(0.97, 1.03)
			assert_float(lively.flight.position.y).override_failure_message(text).is_equal_approx(HEIGHT, 15.0)


func test_medium_power_does_what_full_power_did_and_full_power_more() -> void:
	for id: String in IDS:
		var before_it: FlightValidation = _level(id, FULL, false, 40.0)
		var roll: float = _roll_time(before_it, FULL)
		var medium: float = _roll_time(_level(id, MEDIUM, true, 40.0), MEDIUM)
		var full: float = _roll_time(_level(id, FULL, true, 40.0), FULL)
		var text: String = "%s, roll: %.2f s before, now %.2f and %.2f" % [id, roll, medium, full]
		assert_float(medium).override_failure_message(text).is_less(roll * 1.05)
		assert_float(full).override_failure_message(text).is_less(roll * 0.75)
		var loop: float = _loop_time(_level(id, FULL, false, 40.0), FULL)
		medium = _loop_time(_level(id, MEDIUM, true, 40.0), MEDIUM)
		full = _loop_time(_level(id, FULL, true, 40.0), FULL)
		text = "%s, loop: %.1f s before, now %.1f and %.1f" % [id, loop, medium, full]
		assert_float(medium).override_failure_message(text).is_less(minf(loop, 30.0))
		assert_float(full).override_failure_message(text).is_less(medium)


func test_weak_engine_sinks_no_faster_than_before() -> void:
	for id: String in IDS:
		var real: FlightValidation = _level(id, -0.45, false, 40.0)
		var lively: FlightValidation = _level(id, -0.45, true, 40.0)
		var text: String = "%s: %.0f and %.0f m" % [id, real.flight.position.y, lively.flight.position.y]
		assert_float(lively.flight.position.y).override_failure_message(text).is_greater(
			minf(real.flight.position.y, HEIGHT) - 25.0
		)
