# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-105: a held pull without stall and swing, and a push that works at once (docs/17-flight-physics.md §4.8).
extends GdUnitTestSuite

const TICK_S: float = 1.0 / 60.0

var _had_new_flight: bool = false


func before() -> void:
	_had_new_flight = SlimBuild.forces_new_flight
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = _had_new_flight


func _flights() -> Array[FlightValidation]:
	var all: Array[FlightValidation] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file) as AircraftDef
		if def == null or def.airframe == null or def.flight_profile == null:
			continue
		var flights: FlightValidation = FlightValidation.new(def)
		flights.start("hand", 0.0, 3000.0)
		flights.physics.has_fixed_trim = false
		all.append(flights)
	return all


func test_a_held_pull_neither_shakes_nor_swings() -> void:
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	var flights: Array[FlightValidation] = _flights()
	assert_int(flights.size()).is_greater(20)
	for one: FlightValidation in flights:
		var watch: FlightWatch = FlightWatch.new()
		var intent: ControlIntent = FlightValidation.intent(0.0, pull, 1.0)
		var worst: float = 0.0
		var seen: Array = []
		for i: int in 60 * 12:
			one.fly(intent, TICK_S)
			if i > 30:
				worst = maxf(worst, one.physics.buffet())
				seen.append_array(watch.tick(i * TICK_S, intent, one.physics.pack(), one.physics.buffet()))
		var text: String = "%s: shake %.2f, found %s" % [one.def.id, worst, seen]
		assert_float(worst).override_failure_message(text).is_less(0.15)
		assert_array(seen).override_failure_message(text).is_empty()


## The nose rose by a degree under a light push, because the elevator began anew from the one of level flight.
func test_every_push_after_a_climb_lowers_the_nose_at_once() -> void:
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	for one: FlightValidation in _flights():
		one.fly(FlightValidation.intent(0.0, pull, 1.0), 2.5 / Vigor.TIMES)
		one.fly(FlightValidation.intent(0.0, 0.0, 1.0), 4.0)
		for push: float in [-0.8, -0.3, -0.6, -0.3]:
			var before_it: float = one.flight.pitch
			one.fly(FlightValidation.intent(0.0, push, 1.0), 0.3)
			var moved: float = one.flight.pitch - before_it
			var text: String = "%s, push %.1f: %.2f deg" % [one.def.id, push, moved]
			assert_float(moved).override_failure_message(text).is_less(-0.2)
			one.fly(FlightValidation.intent(0.0, 0.0, 1.0), 0.5)


func test_pedals_still_lead_into_the_stall() -> void:
	var one: FlightValidation = _flights()[0]
	var intent: ControlIntent = FlightValidation.intent(0.0, 1.0, 0.0)
	intent.yaw = 1.0
	var worst: float = 0.0
	for i: int in 60 * 8:
		one.fly(intent, TICK_S)
		worst = maxf(worst, maxf(one.physics.stall_left, one.physics.stall_right))
	assert_float(worst).is_greater(0.5)


## M8-106: below the ceiling the airframe shakes while it still climbs, and is quiet in level flight.
func test_level_flight_at_the_ceiling_is_quiet() -> void:
	assert_float(HighAir.buffet(1.0, 20.0)).is_equal_approx(HighAir.BUFFET, 0.0001)
	assert_float(HighAir.buffet(1.0, 1.0)).is_equal(0.0)
	assert_float(HighAir.buffet(0.5, -5.0)).is_equal(0.0)
	assert_float(HighAir.buffet(0.0, 50.0)).is_equal(0.0)
