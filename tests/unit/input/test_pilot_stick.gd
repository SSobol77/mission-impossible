# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Calibration of the stick for the segment physics (M8-83, docs/17-flight-physics.md §5).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0


func before_test() -> void:
	SlimBuild.forces_new_flight = true
	SlimBuild.offers_flight_aids = true
	InputActions.install()


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	SlimBuild.offers_flight_aids = false
	for action: StringName in InputActions.all():
		Input.action_release(action)


func test_the_curve_of_the_specification() -> void:
	# Dead zone 3 %, expo 35 %: half the way of the stick gives about 35.5 % command.
	assert_float(StickCurveDef.shape(0.5, 0.03, 0.35)).is_equal_approx(0.355, 0.002)
	assert_float(StickCurveDef.shape(-0.5, 0.03, 0.35)).is_equal_approx(-0.355, 0.002)
	assert_float(StickCurveDef.shape(0.03, 0.03, 0.35)).is_equal(0.0)
	assert_float(StickCurveDef.shape(1.0, 0.03, 0.35)).is_equal_approx(1.0, 0.0001)
	assert_float(StickCurveDef.shape(-1.4, 0.03, 0.35)).is_equal_approx(-1.0, 0.0001)


func test_the_curve_has_no_step_and_never_falls() -> void:
	var last: float = -1.0
	for i: int in 401:
		var out: float = StickCurveDef.shape(i / 200.0 - 1.0, 0.04, 0.5)
		assert_float(out - last).is_between(-0.000001, 0.015)
		last = out


func test_the_dead_zone_is_a_circle_and_keeps_the_direction() -> void:
	var curve: StickCurveDef = PilotStick.GAMEPAD
	var straight: StickCurveDef = curve.duplicate() as StickCurveDef
	straight.expo = Vector3.ZERO
	assert_vector(curve.shape_stick(Vector2(0.06, 0.07))).is_equal(Vector2.ZERO)
	var out: Vector2 = straight.shape_stick(Vector2(0.3, 0.6))
	assert_float(out.y / out.x).is_equal_approx(2.0, 0.0001)
	# An axis alone keeps its own curve, a square corner reaches both stops.
	assert_float(curve.shape_stick(Vector2(-1.0, 0.0)).x).is_equal_approx(-1.0, 0.0001)
	assert_vector(curve.shape_stick(Vector2(1.0, 1.0))).is_equal_approx(Vector2.ONE, Vector2.ONE * 0.0001)


func test_the_calibrations_are_those_of_the_specification() -> void:
	assert_vector(PilotStick.FLIGHT_STICK.dead_zone).is_equal(Vector3(0.02, 0.02, 0.04))
	assert_vector(PilotStick.FLIGHT_STICK.expo).is_equal(Vector3(0.4, 0.25, 0.5))
	assert_vector(PilotStick.GAMEPAD.dead_zone).is_equal(Vector3(0.1, 0.1, 0.12))
	assert_vector(PilotStick.GAMEPAD.expo).is_equal(Vector3(0.5, 0.4, 0.55))


func test_the_calibrations_are_valid() -> void:
	assert_array(PilotStick.FLIGHT_STICK.validate()).is_empty()
	assert_array(PilotStick.GAMEPAD.validate()).is_empty()
	var broken: StickCurveDef = StickCurveDef.new()
	broken.dead_zone.x = 1.0
	broken.expo.y = -0.1
	broken.filter_s.z = NAN
	assert_int(broken.validate().size()).is_equal(3)


func test_an_axis_goes_through_curve_and_filter() -> void:
	var stick: PilotStick = PilotStick.new()
	var intent: ControlIntent = ControlIntent.new()
	Input.action_press(InputActions.STEER_RIGHT, 0.5)
	stick.apply(intent, DT)
	var first: float = intent.steer.x
	for i: int in 60:
		stick.apply(intent, DT)
	var curve: StickCurveDef = PilotStick.GAMEPAD
	assert_float(first).is_between(0.01, intent.steer.x)
	assert_float(intent.steer.x).is_equal_approx(StickCurveDef.shape(0.5, curve.dead_zone.y, curve.expo.y), 0.01)


func test_the_trim_wheel_stays_where_it_was_left_and_works_only_by_hand() -> void:
	var stick: PilotStick = PilotStick.new()
	var intent: ControlIntent = ControlIntent.new()
	intent.by_hand = true
	Input.action_press(InputActions.TRIM_UP)
	for i: int in 60:
		stick.apply(intent, DT)
	Input.action_release(InputActions.TRIM_UP)
	stick.apply(intent, DT)
	assert_float(intent.trim).is_equal_approx(PilotStick.TRIM_RATE, 0.01)
	intent.by_hand = false
	stick.apply(intent, DT)
	assert_float(intent.trim).is_equal(0.0)
	stick.reset()
	assert_float(stick.trim).is_equal(0.0)


func test_a_record_with_trim_survives_the_replay() -> void:
	var intent: ControlIntent = ControlIntent.from_record([0.25, -1.0, ControlIntent.BIT_BY_HAND, 0, 0.5, -0.5, 0.3])
	assert_bool(intent.by_hand).is_true()
	assert_float(intent.trim).is_equal_approx(0.3, 0.0001)
	var again: ControlIntent = ControlIntent.from_record(intent.to_record())
	assert_bool(again.by_hand).is_true()
	assert_float(again.trim).is_equal_approx(0.3, 0.0001)
	# Every other flight writes the record it always had.
	assert_int(ControlIntent.new().to_record().size()).is_equal(ControlIntent.RECORD_SIZE)


func test_the_key_goes_through_the_three_levels() -> void:
	var before: StringName = Settings.get_value(&"controls", &"flight_assist")
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.ON)
	var seen: Array[StringName] = []
	for i: int in 3:
		FlightAssist.next_level(false)
		var level: StringName = Settings.get_value(&"controls", &"flight_assist")
		seen.append(level)
	assert_array(seen).is_equal([FlightAssist.OFF, FlightAssist.BY_HAND, FlightAssist.ON])
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.BY_HAND)
	assert_bool(FlightAssist.is_by_hand()).is_true()
	assert_bool(FlightAssist.is_on(true)).is_false()
	SlimBuild.forces_new_flight = false
	assert_bool(FlightAssist.is_by_hand()).is_false()
	Settings.set_value(&"controls", &"flight_assist", before)


func _key(code: Key, is_pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = is_pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## M8-106: a key that hangs, or a slow finger, must not make the opposite key dead.
func test_of_two_opposite_keys_the_later_one_counts() -> void:
	var stick: PilotStick = PilotStick.new()
	var source: DeviceInputSource = DeviceInputSource.new()
	source.set("_pilot", stick)
	var intent: ControlIntent = ControlIntent.new()
	for towards: float in [-1.0, 1.0]:
		var first: Key = KEY_DOWN if towards < 0.0 else KEY_UP
		var later: Key = KEY_UP if towards < 0.0 else KEY_DOWN
		_key(first, true)
		for i: int in 60:
			intent = source.poll(DT)
		assert_float(intent.pitch * towards).is_less(-0.5)
		_key(later, true)
		for i: int in 60:
			intent = source.poll(DT)
		assert_float(intent.pitch * towards).is_greater(0.5)
		_key(later, false)
		for i: int in 60:
			intent = source.poll(DT)
		assert_float(intent.pitch * towards).is_less(-0.5)
		_key(first, false)
		for i: int in 60:
			intent = source.poll(DT)
		assert_float(intent.pitch).is_equal_approx(0.0, 0.01)
