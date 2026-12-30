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
		rig.fly(FlightRig.manual(0.0, 0.3, 0.0, 1.0), 2.0)
		assert_float(rig.flight.vertical_speed).override_failure_message(str(rig.def.id)).is_greater(2.0)
		for i: int in 600:
			if rig.flight.vertical_speed < 1.0:
				break
			rig.fly(FlightRig.manual(0.0, -0.3, 0.0, 1.0), FlightRig.DT)
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 6.0)
		var height: float = rig.flight.position.y
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, 1.0), 15.0)
		var drift: float = absf(rig.flight.position.y - height)
		assert_float(drift).override_failure_message("%s: %.1f m" % [rig.def.id, drift]).is_less(15.0)


func test_too_slow_it_lowers_the_nose_and_does_not_stall() -> void:
	for rig: FlightRig in _rigs():
		var worst: Array[float] = [0.0]
		var watch: Callable = func() -> void:
			worst[0] = maxf(worst[0], maxf(rig.physics.stall_left, rig.physics.stall_right))
		rig.fly(FlightRig.manual(0.0, 0.0, 0.0, -0.8), 40.0, watch)
		assert_float(worst[0]).override_failure_message(str(rig.def.id)).is_less(0.02)
		assert_float(rig.flight.position.y).override_failure_message(str(rig.def.id)).is_less(HEIGHT)


func test_a_held_pull_and_the_glide_are_those_of_the_airframe() -> void:
	var free: Array[FlightRig] = _rigs()
	var fixed: Array[FlightRig] = _rigs(true)
	for i: int in free.size():
		for rig: FlightRig in [free[i], fixed[i]]:
			rig.fly(FlightRig.manual(0.0, 0.5, 0.0, 0.0), 3.0)
		assert_vector(free[i].flight.position).is_equal_approx(fixed[i].flight.position, Vector3.ONE * 0.01)
		for rig: FlightRig in [free[i], fixed[i]]:
			rig.reset(HEIGHT)
			rig.fly(FlightRig.manual(0.0, 0.0, 0.0, -1.0), 20.0)
		assert_vector(free[i].flight.position).is_equal_approx(fixed[i].flight.position, Vector3.ONE * 5.0)


func test_the_trim_wheel_still_moves_the_nose() -> void:
	for rig: FlightRig in _rigs():
		for wheel: float in [1.0, -1.0]:
			rig.reset(HEIGHT)
			var intent: ControlIntent = FlightRig.manual(0.0, 0.0)
			intent.trim = wheel
			rig.fly(intent, 6.0)
			var text: String = "%s, wheel %.0f: %.1f m/s" % [rig.def.id, wheel, rig.flight.vertical_speed]
			assert_float(rig.flight.vertical_speed * wheel).override_failure_message(text).is_greater(1.0)
