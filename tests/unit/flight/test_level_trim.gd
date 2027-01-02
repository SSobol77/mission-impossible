# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Trim that follows the speed (M8-92, docs/17-flight-physics.md §4.2) for every aircraft: who lets go of the stick in
## level flight stays level at any power. The pull, the glide and the bare airframe are the ones the owner accepted.
extends GdUnitTestSuite

const HEIGHT: float = 1000.0


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _rigs(has_fixed_trim: bool = false) -> Array[FlightRig]:
	var out: Array[FlightRig] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		if not file.ends_with(".tres"):
			continue
		var def: AircraftDef = load("res://content/aircraft/" + file)
		if def.airframe == null:
			continue
		var rig: FlightRig = FlightRig.new(def)
		rig.has_fixed_trim = has_fixed_trim
		rig.reset(HEIGHT)
		out.append(rig)
	assert_int(out.size()).is_equal(30)
	return out


func test_hands_off_every_aircraft_stays_level_from_cruising_to_full_power() -> void:
	for lever: float in [1.0, 0.5, 0.0]:
		for rig: FlightRig in _rigs():
			rig.fly(FlightRig.manual(0.0, 0.0, 0.0, lever), 30.0)
			var text: String = "%s, lever %.2f: %.1f m" % [rig.def.id, lever, rig.flight.position.y]
			assert_float(rig.flight.position.y).override_failure_message(text).is_equal_approx(HEIGHT, 12.0)
			assert_float(rig.flight.vertical_speed).override_failure_message(text).is_between(-1.0, 1.0)


func test_levelled_out_of_a_climb_at_full_power_it_stays_level() -> void:
	for rig: FlightRig in _rigs():
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 10.0)
		rig.fly(FlightRig.manual(0.0, 0.3, 0.0, 1.0), 2.0 / Vigor.TIMES)
		assert_float(rig.flight.vertical_speed).override_failure_message(str(rig.def.id)).is_greater(2.0)
		for i: int in 600:
			if rig.flight.vertical_speed < 1.0:
				break
			rig.fly(FlightRig.manual(0.0, -0.3, 0.0, 1.0), FlightRig.DT)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 6.0)
		var height: float = rig.flight.position.y
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 15.0)
		var drift: float = absf(rig.flight.position.y - height)
		(
			assert_float(drift)
			. override_failure_message("%s: %.1f m, %.1f deg" % [rig.def.id, drift, rig.flight.pitch])
			. is_less(15.0)
		)


func test_too_slow_it_lowers_the_nose_and_does_not_stall() -> void:
	for rig: FlightRig in _rigs():
		var worst: Array[float] = [0.0]
		var watch: Callable = func() -> void:
			worst[0] = maxf(worst[0], maxf(rig.physics.stall_left, rig.physics.stall_right))
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, -0.8), 40.0, watch)
		assert_float(worst[0]).override_failure_message(str(rig.def.id)).is_less(0.02)
		assert_float(rig.flight.position.y).override_failure_message(str(rig.def.id)).is_less(HEIGHT)


## With the speed for a loop a pull turns the nose nearly as the bare airframe does. Without the speed it
## becomes a climb (M8-101), and beyond the edge the wing is kept from the stall (M8-105, test_hand_feel.gd).
func test_a_held_pull_is_that_of_the_airframe() -> void:
	var free: Array[FlightRig] = _rigs()
	var fixed: Array[FlightRig] = _rigs(true)
	for i: int in free.size():
		for rig: FlightRig in [free[i], fixed[i]]:
			rig.physics.has_vigor = false
			rig.flight.speed = rig.def.min_speed * 2.6
			rig.settle()
			rig.fly(FlightRig.manual(0.0, 0.5, 0.0, 1.0), 2.0)
		# The height may grow faster (M8-104), the movement of the aircraft itself is the same.
		var id: String = str(free[i].def.id)
		var turned: float = rad_to_deg(free[i].physics._basis.z.angle_to(fixed[i].physics._basis.z))
		assert_float(turned).override_failure_message("%s: %.2f deg" % [id, turned]).is_less(4.0)
		var faster: float = free[i].flight.speed - fixed[i].flight.speed
		assert_float(absf(faster)).override_failure_message("%s: %.2f m/s" % [id, faster]).is_less(2.0)


func test_the_trim_wheel_still_moves_the_nose() -> void:
	for rig: FlightRig in _rigs():
		for wheel: float in [1.0, -1.0]:
			rig.reset(HEIGHT)
			var intent: ControlIntent = FlightRig.manual(0.0, 0.0)
			intent.trim = wheel
			rig.fly(intent, 6.0)
			var text: String = "%s, wheel %.0f: %.1f m/s" % [rig.def.id, wheel, rig.flight.vertical_speed]
			assert_float(rig.flight.vertical_speed * wheel).override_failure_message(text).is_greater(1.0)


## M8-101: the owner pulled the nose up at 1,300 m, the aircraft lost its speed and fell aside.
func test_a_held_pull_becomes_a_climb_when_the_speed_for_a_loop_is_missing() -> void:
	var up: float = deg_to_rad(35.0)
	assert_float(LevelTrim.pull(1.1, up, 0.8, false)).is_equal(0.0)
	assert_float(LevelTrim.pull(2.2, up, 0.8, false)).is_equal(1.0)
	# Level flight, the last part before the top of a loop, and its back belong to the pilot.
	assert_float(LevelTrim.pull(1.1, 0.0, 1.0, false)).is_equal(1.0)
	assert_float(LevelTrim.pull(1.1, deg_to_rad(85.0), 0.1, false)).is_equal(1.0)
	assert_float(LevelTrim.pull(1.1, up, -0.8, false)).is_equal(1.0)


func test_the_wings_come_back_in_a_steep_climb_only_while_the_pilot_leaves_the_ailerons_alone() -> void:
	var climbing: Basis = Basis(Vector3.RIGHT, deg_to_rad(55.0))
	assert_float(LevelTrim.straight(climbing)).is_equal_approx(0.0, 0.0001)
	var left: float = LevelTrim.straight(climbing * Basis(Vector3.BACK, deg_to_rad(20.0)))
	var right: float = LevelTrim.straight(climbing * Basis(Vector3.BACK, deg_to_rad(-20.0)))
	assert_float(left).is_greater(0.2)
	assert_float(right).is_equal_approx(-left, 0.001)
	assert_float(LevelTrim.eased(left)).is_less(1.0)
	# A bank in a climb that is no loop stays (M8-103), a small rest of one goes.
	var flat: Basis = Basis(Vector3.RIGHT, deg_to_rad(17.0))
	assert_float(LevelTrim.straight(flat * Basis(Vector3.BACK, deg_to_rad(16.0)))).is_equal(0.0)
	assert_float(LevelTrim.straight(flat * Basis(Vector3.BACK, deg_to_rad(5.0)))).is_greater(0.02)
	# A turn with a level nose is the pilot's.
	assert_float(LevelTrim.straight(Basis(Vector3.BACK, deg_to_rad(40.0)))).is_equal(0.0)
