# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Roll with the aileron key alone (M8-93, docs/17-flight-physics.md §4.3) for every aircraft: the nose
## stays where it is, the aircraft turns around its axis, sinks a little and goes on level by itself (M8-95). Heavy
## aircraft roll slowly and lose more height.
extends GdUnitTestSuite

const HEIGHT: float = 1000.0
const HEAVY_ROLL_S: float = 5.0


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _rigs() -> Array[FlightRig]:
	var out: Array[FlightRig] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		if not file.ends_with(".tres"):
			continue
		var def: AircraftDef = load("res://content/aircraft/" + file)
		if def.airframe == null:
			continue
		var rig: FlightRig = FlightRig.new(def)
		rig.has_fixed_trim = false
		rig.reset(HEIGHT)
		out.append(rig)
	assert_int(out.size()).is_equal(30)
	return out


## Holds the aileron key for `turns` rolls and lets go shortly before the wings are level. Returns the time it took (s).
func _roll(rig: FlightRig, side: float, lever: float, turns: int = 1, watch: Callable = Callable()) -> float:
	var turned: float = 0.0
	var last: float = rig.flight.bank
	var time: float = 0.0
	while time < 30.0:
		var before: float = turned
		rig.fly(FlightRig.manual(side, 0.0, 0.0, lever), FlightRig.DT, watch)
		turned += absf(wrapf(rig.flight.bank - last, -180.0, 180.0))
		last = rig.flight.bank
		time += FlightRig.DT
		var rate: float = (turned - before) / FlightRig.DT
		if turned > 360.0 * turns - rate * 0.2:
			break
	return time


func test_a_roll_from_level_flight_does_not_end_in_a_dive() -> void:
	for lever: float in [0.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			for rig: FlightRig in _rigs():
				rig.fly(FlightRig.manual(0.0, 0.0, 0.0, lever), 3.0)
				var height: float = rig.flight.position.y
				var time: float = _roll(rig, side, lever)
				rig.fly(FlightRig.manual(0.0, 0.0, 0.0, lever), 5.0)
				var lost: float = height - rig.flight.position.y
				var text: String = "%s, lever %.0f, side %.0f: %.1f s, " % [rig.def.id, lever, side, time]
				text += "%.1f m, %.1f m/s, bank %.0f" % [lost, rig.flight.vertical_speed, rig.flight.bank]
				var most: float = 95.0 if lever == 0.0 else 55.0
				if time > HEAVY_ROLL_S:
					most = 300.0 if lever == 0.0 else 220.0
				assert_float(lost).override_failure_message(text).is_between(-25.0, most)
				assert_float(rig.flight.vertical_speed).override_failure_message(text).is_between(-4.5, 2.5)
				assert_float(absf(rig.flight.bank)).override_failure_message(text).is_less(35.0)


func test_the_nose_stays_near_the_path_and_does_not_swing_after_the_roll() -> void:
	for side: float in [-1.0, 1.0]:
		for rig: FlightRig in _rigs():
			rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 3.0)
			var most: Array[float] = [0.0, 0.0]
			var watch: Callable = func() -> void: most[0] = maxf(most[0], absf(rad_to_deg(rig.physics.slip)))
			_roll(rig, side, 1.0, 1, watch)
			rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 1.5, watch)
			rig.fly(
				FlightRig.manual(0.0, 0.0, 0.0, 1.0),
				3.0,
				func() -> void: most[1] = maxf(most[1], absf(rig.rates().z)),
			)
			var text: String = "%s, side %.0f: slip %.1f deg, then %.1f deg/s" % [rig.def.id, side, most[0], most[1]]
			assert_float(most[0]).override_failure_message(text).is_less(13.0)
			assert_float(most[1]).override_failure_message(text).is_less(5.0)


func test_the_nose_does_not_move_aside_during_a_roll() -> void:
	for lever: float in [0.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			for rig: FlightRig in _rigs():
				rig.fly(FlightRig.manual(0.0, 0.0, 0.0, lever), 5.0)
				var wing: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(rig.flight.heading + 90.0))
				var span: Array[float] = [0.0, 0.0]
				var watch: Callable = func() -> void:
					var aside: float = rad_to_deg(
						asin(clampf(SegmentDynamics.basis_of(rig.flight).z.dot(wing), -1.0, 1.0))
					)
					span[0] = minf(span[0], aside)
					span[1] = maxf(span[1], aside)
				_roll(rig, side, lever, 1, watch)
				var text: String = (
					"%s, lever %.0f, side %.0f: %.1f to %.1f deg" % [rig.def.id, lever, side, span[0], span[1]]
				)
				assert_float(span[1] - span[0]).override_failure_message(text).is_less(5.5 if lever == 0.0 else 3.5)


func test_a_bank_does_not_swing_the_nose() -> void:
	for rig: FlightRig in _rigs():
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 3.0)
		while absf(rig.flight.bank) < 20.0:
			rig.fly(FlightRig.manual(1.0, 0.0, 0.0, 1.0), FlightRig.DT)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 1.5)
		var most: Array[float] = [0.0]
		rig.fly(
			FlightRig.manual(0.0, 0.0, 0.0, 1.0),
			4.0,
			func() -> void: most[0] = maxf(most[0], absf(rad_to_deg(rig.physics.slip))),
		)
		assert_float(most[0]).override_failure_message("%s: %.2f deg" % [rig.def.id, most[0]]).is_less(4.0)


func test_two_rolls_in_a_row_stay_near_the_path_at_full_power() -> void:
	for rig: FlightRig in _rigs():
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 3.0)
		var height: float = rig.flight.position.y
		var time: float = _roll(rig, 1.0, 1.0, 2)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 5.0)
		var lost: float = height - rig.flight.position.y
		var text: String = "%s: %.1f s, %.1f m, %.1f m/s" % [rig.def.id, time, lost, rig.flight.vertical_speed]
		assert_float(lost).override_failure_message(text).is_between(
			-40.0, 600.0 if time > 2.0 * HEAVY_ROLL_S else 150.0
		)
		assert_float(rig.flight.vertical_speed).override_failure_message(text).is_between(-3.0, 3.0)


func test_a_roll_in_a_climb_goes_on_climbing() -> void:
	for id: String in ["blue_fighter_t1", "red_fighter_t3", "blue_scout_t3"]:
		var rig: FlightRig = FlightRig.new(load("res://content/aircraft/%s.tres" % id) as AircraftDef)
		rig.has_fixed_trim = false
		rig.reset(HEIGHT)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 8.0)
		while rig.flight.vertical_speed < 15.0 and rig.flight.position.y < HEIGHT + 500.0:
			rig.fly(FlightRig.manual(0.0, 0.4, 0.0, 1.0), FlightRig.DT)
		var height: float = rig.flight.position.y
		_roll(rig, 1.0, 1.0)
		assert_float(rig.flight.position.y - height).override_failure_message(id).is_greater(10.0)


func test_a_small_bank_does_not_lift_the_nose() -> void:
	for rig: FlightRig in _rigs():
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 3.0)
		var height: float = rig.flight.position.y
		while absf(rig.flight.bank) < 8.0:
			rig.fly(FlightRig.manual(1.0, 0.0, 0.0, 1.0), FlightRig.DT)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 4.0)
		var gained: float = rig.flight.position.y - height
		assert_float(absf(gained)).override_failure_message("%s: %.1f m" % [rig.def.id, gained]).is_less(12.0)


func test_a_held_pull_during_a_roll_is_the_pilots() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	var with_trim: FlightRig = FlightRig.new(def)
	var fixed: FlightRig = FlightRig.new(def)
	with_trim.has_fixed_trim = false
	for rig: FlightRig in [with_trim, fixed]:
		rig.reset(HEIGHT)
		rig.physics.has_vigor = false
		rig.fly(FlightRig.manual(1.0, 0.5, 0.0, 1.0), 3.0)
	# The height won is scaled (M8-104) and the wing is kept from the stall (M8-105);
	# without that the nose would turn 12 degrees further in the three seconds.
	var apart: float = rad_to_deg(with_trim.physics._basis.z.angle_to(fixed.physics._basis.z))
	assert_float(apart).is_less(15.0)
	var turned: float = rad_to_deg(with_trim.physics._basis.y.angle_to(fixed.physics._basis.y))
	assert_float(turned).is_less(15.0)
	assert_float(maxf(with_trim.physics.stall_left, with_trim.physics.stall_right)).is_less(0.05)
