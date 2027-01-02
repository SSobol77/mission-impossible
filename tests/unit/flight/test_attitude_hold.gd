# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The aircraft stays where the stick is let go (M8-103, docs/17-flight-physics.md §4.7): no swing of the nose, no
## roll and
## no turn of its own after any manoeuvre.
extends GdUnitTestSuite

const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const DT: float = 1.0 / 60.0
## A key moves the stick this share of its way per tick, out and back, and it is back below LAST.
const KEY_SHARE: float = 0.12
const LAST: float = 0.003
## The movement may take this long to stop; then the aircraft is watched, s.
const STOP_S: float = 0.75
const WATCH_S: float = 5.0
## Most way back of nose, bank and course after that: less than can be seen, degrees.
const MOST_SWING: float = 0.7
## Most way back of the nose while the movement stops, from the moment in which the key is let go, degrees.
const MOST_BACK: float = 2.0
const MOST_BACK_IN_BANK: float = 3.0
## Most change of a bank, and of a climb angle, that were let go, degrees.
const MOST_BANK_CHANGE: float = 1.5
const MOST_PITCH_CHANGE: float = 2.6


## Stick (roll, pull, pedals) and how long it is held, s.
class Figure:
	extends RefCounted
	var name: String
	var stick: Vector3
	var seconds: float

	func _init(p_name: String, p_stick: Vector3, p_seconds: float) -> void:
		name = p_name
		stick = p_stick
		seconds = p_seconds


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _aircraft() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft/" + file) as AircraftDef
		if def != null and def.airframe != null:
			out.append(def)
	assert_int(out.size()).is_equal(30)
	return out


func _flight(def: AircraftDef, height: float, lever: float) -> FlightValidation:
	var flights: FlightValidation = FlightValidation.new(def)
	flights.start("hold", 0.0, height)
	flights.physics.has_fixed_trim = false
	flights.fly(FlightValidation.intent(0.0, 0.0, lever), 4.0)
	return flights


## Holds the stick as a key does. Returns the angle of the nose in every tick from the release on.
func _fly(flights: FlightValidation, figure: Figure, lever: float) -> PackedFloat32Array:
	var noses: PackedFloat32Array = PackedFloat32Array()
	var stick: Vector3 = Vector3.ZERO
	var time: float = 0.0
	while time < figure.seconds or stick != Vector3.ZERO:
		var is_held: bool = time < figure.seconds
		stick = stick.lerp(figure.stick if is_held else Vector3.ZERO, KEY_SHARE)
		if not is_held:
			noses.append(flights.flight.pitch)
			if stick.length() < LAST:
				stick = Vector3.ZERO
		flights.fly(FlightValidation.intent(stick.x, stick.y, lever, stick.z), DT)
		time += DT
	return noses


## Smaller one of the largest ways up and down of an angle: 0 when it only goes one way.
static func _swing(angles: PackedFloat32Array) -> float:
	var now: float = 0.0
	var low: float = 0.0
	var high: float = 0.0
	var up: float = 0.0
	var down: float = 0.0
	for i: int in range(1, angles.size()):
		now += wrapf(angles[i] - angles[i - 1], -180.0, 180.0)
		low = minf(low, now)
		high = maxf(high, now)
		up = maxf(up, now - low)
		down = maxf(down, high - now)
	return minf(up, down)


func test_nothing_swings_after_a_manoeuvre_and_the_attitude_stays() -> void:
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	# The way of the stick of a real aircraft: `Vigor` needs less time for it (M8-108).
	var figures: Array[Figure] = [
		Figure.new("pull", Vector3(0.0, pull, 0.0), 0.5 / Vigor.TIMES),
		Figure.new("long pull", Vector3(0.0, pull, 0.0), 0.9 / Vigor.TIMES),
		Figure.new("push", Vector3(0.0, -0.5, 0.0), 0.5 / Vigor.TIMES),
		Figure.new("roll", Vector3(0.6, 0.0, 0.0), 0.6 / Vigor.ROLL),
		Figure.new("roll and pull", Vector3(-1.0, pull, 0.0), 0.4 / Vigor.ROLL),
	]
	for def: AircraftDef in _aircraft():
		for figure: Figure in figures:
			var flights: FlightValidation = _flight(def, 3000.0, 1.0)
			var noses: PackedFloat32Array = _fly(flights, figure, 1.0)
			flights.fly(
				FlightValidation.intent(0.0, 0.0, 1.0), STOP_S, func() -> void: noses.append(flights.flight.pitch)
			)
			var back: float = _swing(noses)
			var limit: float = MOST_BACK if figure.stick.x == 0.0 else MOST_BACK_IN_BANK
			assert_float(back).override_failure_message("%s, %s: %.2f" % [def.id, figure.name, back]).is_less(limit)
			var pitches: PackedFloat32Array = PackedFloat32Array()
			var banks: PackedFloat32Array = PackedFloat32Array()
			var courses: PackedFloat32Array = PackedFloat32Array()
			flights.fly(
				FlightValidation.intent(0.0, 0.0, 1.0),
				WATCH_S,
				func() -> void:
					pitches.append(flights.flight.pitch)
					banks.append(flights.flight.bank)
					courses.append(flights.flight.heading)
			)
			var text: String = (
				"%s, %s: pitch %.1f to %.1f swing %.2f, bank %.1f to %.1f swing %.2f, course swing %.2f"
				% [
					def.id,
					figure.name,
					pitches[0],
					pitches[-1],
					_swing(pitches),
					banks[0],
					banks[-1],
					_swing(banks),
					_swing(courses)
				]
			)
			assert_float(_swing(pitches)).override_failure_message(text).is_less(MOST_SWING)
			assert_float(_swing(banks)).override_failure_message(text).is_less(MOST_SWING)
			assert_float(_swing(courses)).override_failure_message(text).is_less(MOST_SWING)
			if absf(banks[-1]) > 1.0:
				assert_float(absf(banks[-1] - banks[0])).override_failure_message(text).is_less(MOST_BANK_CHANGE)
			if figure.stick.x == 0.0:
				assert_float(absf(pitches[-1] - pitches[0])).override_failure_message(text).is_less(MOST_PITCH_CHANGE)
				var turned: float = absf(wrapf(courses[-1] - courses[0], -180.0, 180.0))
				assert_float(turned).override_failure_message(text).is_less(0.5)


func test_a_push_and_a_pull_leave_the_bank_alone() -> void:
	for def: AircraftDef in _aircraft():
		for pull: float in [-0.5, ControlIntent.pull_by_hand(1.0, 0.0)]:
			var flights: FlightValidation = _flight(def, 3000.0, 1.0)
			flights.flight.pitch = 17.0
			flights.flight.bank = -20.0
			flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 1.5)
			var bank: float = flights.flight.bank
			assert_float(bank).override_failure_message(str(def.id)).is_between(-22.0, -18.0)
			_fly(flights, Figure.new("touch", Vector3(0.0, pull, 0.0), 0.5 / Vigor.TIMES), 1.0)
			flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 2.0)
			var text: String = "%s, %.1f: bank %.1f to %.1f" % [def.id, pull, bank, flights.flight.bank]
			assert_float(absf(flights.flight.bank - bank)).override_failure_message(text).is_less(3.5)


func test_a_small_rest_of_a_bank_is_taken_away_and_the_course_stays() -> void:
	for def: AircraftDef in _aircraft():
		var flights: FlightValidation = _flight(def, 1000.0, 0.0)
		flights.flight.bank = 5.0
		flights.fly(FlightValidation.intent(0.0, 0.0), 4.0)
		var course: float = flights.flight.heading
		assert_float(absf(flights.flight.bank)).override_failure_message(str(def.id)).is_less(0.3)
		flights.fly(FlightValidation.intent(0.0, 0.0), 10.0)
		var turned: float = absf(wrapf(flights.flight.heading - course, -180.0, 180.0))
		assert_float(turned).override_failure_message(str(def.id)).is_less(0.5)


func test_a_touch_of_the_stick_leaves_no_gap_in_a_climb() -> void:
	var flights: FlightValidation = _flight(load(FIGHTER) as AircraftDef, 2000.0, 1.0)
	var pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
	_fly(flights, Figure.new("pull", Vector3(0.0, pull, 0.0), 1.0), 1.0)
	flights.fly(FlightValidation.intent(0.0, 0.0, 1.0), 8.0)
	var before: float = flights.physics._aid.lift
	assert_float(before).is_greater(25.0)
	_fly(flights, Figure.new("touch", Vector3(0.0, pull * 0.6, 0.0), 0.3), 1.0)
	assert_float(flights.physics._aid.lift).is_greater(before * 0.85)


func test_without_an_engine_the_bank_stays_and_the_nose_comes_down_evenly() -> void:
	var flights: FlightValidation = _flight(load(FIGHTER) as AircraftDef, 2000.0, 0.0)
	flights.switch_engine()
	flights.flight.bank = 25.0
	flights.fly(FlightValidation.intent(0.0, 0.0), 20.0)
	assert_float(flights.flight.bank).is_between(22.0, 28.0)
	assert_float(flights.flight.vertical_speed).is_between(-16.0, -4.0)
	assert_bool(flights.physics.is_stalled(flights.flight)).is_false()
