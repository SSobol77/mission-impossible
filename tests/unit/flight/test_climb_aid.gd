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
	# Trimmed for the air of `Vigor` (M8-108).
	flights._place(height)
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
	assert_float(ClimbAid.climb_with(10.0, 1.0, 0.0)).is_equal_approx(13.0, 0.001)
	assert_float(ClimbAid.climb_with(10.0, 1.0, 1.0)).is_equal_approx(20.0, 0.001)
	assert_float(ClimbAid.climb_with(0.0, 1.0, 1.0)).is_equal(0.0)
	# The steeper the nose, the faster the climb, up to the steepest one that lasts; on its back nothing is added.
	var last: float = 0.0
	for degrees: int in range(0, 60, 2):
		var angle: float = deg_to_rad(degrees)
		var now: float = ClimbAid.climb_with(90.0 * sin(angle), cos(angle), 1.0)
		assert_float(now).is_greater_equal(last).is_greater_equal(90.0 * sin(angle))
		last = now
	assert_float(ClimbAid.climb_with(50.0, -0.5, 1.0)).is_equal(50.0)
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


func test_level_flight_is_left_alone_and_a_loop_goes_over_the_top() -> void:
	var flights: FlightValidation = _validation("blue_fighter_t1", 2000.0)
	flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 20.0)
	assert_float(flights.physics._aid.lift).is_less(1.0)
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	var was_on_its_back: bool = false
	for i: int in 60 * 20:
		flights.fly(FlightValidation.intent(0.0, pull, 1.0), 1.0 / 60.0)
		if flights.physics._basis.y.y < -0.9:
			was_on_its_back = true
			# Ends within the time of ClimbAid.FOLLOW_S; the loop is that quick (M8-108).
			assert_float(flights.physics._aid.lift).is_less(15.0)
	assert_bool(was_on_its_back).is_true()


## M8-104: with every touch of the stick the extra climb went away and came back with up to 5 g.
func test_the_height_grows_without_jumps_whatever_the_stick_does() -> void:
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	for id: String in IDS:
		var flights: FlightValidation = _validation(id, 2000.0)
		_climb(flights, 1.0, 25.0, 4.0)
		var last: Array[float] = [flights.flight.position.y, NAN]
		var most: Array[float] = [0.0]
		var watch: Callable = func() -> void:
			var climb: float = (flights.flight.position.y - last[0]) * 60.0
			if not is_nan(last[1]):
				most[0] = maxf(most[0], absf(climb - last[1]) * 60.0)
			assert_float(climb).is_equal_approx(ClimbAid.shown(flights.flight), 1.5)
			last[0] = flights.flight.position.y
			last[1] = climb
		for i: int in 4:
			flights.fly(FlightValidation.intent(0.0, pull * 0.5, 1.0), 0.4, watch)
			flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 2.0, watch)
		assert_float(most[0]).override_failure_message("%s: %.1f m/s²" % [id, most[0]]).is_less(
			25.0 * sqrt(Vigor.TIMES)
		)


func test_a_glide_is_steady_straight_and_not_too_long() -> void:
	for id: String in IDS:
		var flights: FlightValidation = _validation(id, 3000.0)
		flights.flight.bank = 4.0
		flights.switch_engine()
		flights.fly(FlightValidation.intent(0.0, 0.0), 45.0)
		var flight: FlightModel = flights.flight
		var from: Vector3 = flight.position
		var course: float = flight.heading
		var speeds: Vector2 = Vector2(INF, 0.0)
		var sinks: Vector2 = Vector2(INF, 0.0)
		for i: int in 40:
			flights.fly(FlightValidation.intent(0.0, 0.0), 1.0)
			speeds = Vector2(minf(speeds.x, flight.speed), maxf(speeds.y, flight.speed))
			sinks = Vector2(minf(sinks.x, -flight.vertical_speed), maxf(sinks.y, -flight.vertical_speed))
		var way: float = Vector2(flight.position.x - from.x, flight.position.z - from.z).length()
		var ratio: float = way / (from.y - flight.position.y)
		var text: String = "%s: ratio %.1f, speed %s, sink %s, bank %.2f" % [id, ratio, speeds, sinks, flight.bank]
		assert_float(ratio).override_failure_message(text).is_between(2.5, 9.0)
		assert_float(speeds.y - speeds.x).override_failure_message(text).is_less(20.0)
		assert_float(sinks.y - sinks.x).override_failure_message(text).is_less(2.5)
		assert_float(sinks.x).override_failure_message(text).is_greater(2.0)
		assert_float(absf(flight.bank)).override_failure_message(text).is_less(0.5)
		assert_float(absf(wrapf(flight.heading - course, -180.0, 180.0))).override_failure_message(text).is_less(1.0)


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


func test_a_pull_with_little_power_climbs_in_every_aircraft() -> void:
	# The flight of 2027-01-02: a heavy bomber with the lever far back answered a held pull by sinking (M8-109).
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		if not file.ends_with(".tres") or not file.begins_with("blue"):
			continue
		var flights: FlightValidation = _validation(file.get_basename(), 1000.0)
		flights.fly(FlightValidation.intent(0.0, 0.0, -0.75), 8.0)
		var height: float = flights.flight.position.y
		var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
		var lowest: float = INF
		for second: int in 20:
			flights.fly(FlightValidation.intent(0.0, pull, -0.75), 1.0)
			lowest = minf(lowest, flights.flight.position.y)
		var won: float = flights.flight.position.y - height
		assert_float(lowest - height).override_failure_message("%s sinks %.1f m" % [file, lowest - height]).is_greater(
			-5.0
		)
		assert_float(won).override_failure_message("%s wins %.1f m" % [file, won]).is_greater(40.0)
