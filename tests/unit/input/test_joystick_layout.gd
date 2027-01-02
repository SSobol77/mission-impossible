# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_flight_sticks_are_told_from_gamepads_by_name() -> void:
	for title: String in ["Logitech Extreme 3D", "Thrustmaster T.16000M", "T.Flight Hotas X", "Generic USB Joystick"]:
		assert_bool(JoystickLayout.is_flight_stick(title, true, JoystickLayout.AUTO)).is_true()
	for title: String in ["Xbox Series Controller", "PS5 Controller", "Mayflash Arcade Fightstick", "8BitDo Pro 2"]:
		assert_bool(JoystickLayout.is_flight_stick(title, true, JoystickLayout.AUTO)).is_false()


func test_unknown_devices_fly_as_sticks_and_the_setting_decides() -> void:
	assert_bool(JoystickLayout.is_flight_stick("VendorCo 1234", false, JoystickLayout.AUTO)).is_true()
	assert_bool(JoystickLayout.is_flight_stick("VendorCo 1234", false, JoystickLayout.GAMEPAD)).is_false()
	assert_bool(JoystickLayout.is_flight_stick("PS5 Controller", true, JoystickLayout.STICK)).is_true()


func test_lever_has_three_zones_and_forward_is_fast() -> void:
	assert_float(JoystickLayout.lever_notch(-1.0)).is_equal(1.0)
	assert_float(JoystickLayout.lever_notch(0.2)).is_equal(0.0)
	assert_float(JoystickLayout.lever_notch(0.9)).is_equal(-1.0)


## The engine is the exception (M8-64): keys move a lever of their own, sticks have a real one or spring back.
func test_both_layouts_bind_every_action() -> void:
	var by_keys: Array[StringName] = [
		InputActions.THRUST_MORE,
		InputActions.THRUST_LESS,
		InputActions.RUDDER_LEFT,
		InputActions.RUDDER_RIGHT,
		InputActions.TRIM_UP,
		InputActions.TRIM_DOWN,
		InputActions.ENGINE,
		InputActions.LOOK,
		InputActions.LOOK_LEFT,
		InputActions.LOOK_RIGHT,
		InputActions.LOOK_BACK,
		InputActions.LOOK_UP,
	]
	var by_sticks: Array[StringName] = [InputActions.THROTTLE_UP, InputActions.THROTTLE_DOWN]
	for action: StringName in InputActions.all():
		assert_bool(InputActions.KEYS.has(action)).is_equal(not by_sticks.has(action))
		if by_keys.has(action):
			continue
		assert_bool(InputActions.PAD.has(action)).is_true()
		assert_bool(InputActions.STICK.has(action)).is_true()
