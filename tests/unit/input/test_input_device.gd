# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## InputDevice (M3-08): device detection from events and device-specific prompt keys.
extends GdUnitTestSuite

var _before: InputDevice.Kind


func before_test() -> void:
	_before = InputDevice.active
	TranslationServer.set_locale("en")


func after_test() -> void:
	InputDevice.active = _before


func test_kind_of_events() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	assert_int(InputDevice.kind_of(key)).is_equal(InputDevice.Kind.KEYBOARD_MOUSE)
	key.pressed = false
	assert_int(InputDevice.kind_of(key)).is_equal(-1)
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.pressed = true
	assert_int(InputDevice.kind_of(pad)).is_equal(InputDevice.Kind.GAMEPAD)
	var drift: InputEventJoypadMotion = InputEventJoypadMotion.new()
	drift.axis_value = 0.2
	assert_int(InputDevice.kind_of(drift)).is_equal(-1)
	drift.axis_value = -0.9
	assert_int(InputDevice.kind_of(drift)).is_equal(InputDevice.Kind.GAMEPAD)
	assert_int(InputDevice.kind_of(InputEventScreenDrag.new())).is_equal(InputDevice.Kind.TOUCH)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.pressed = true
	assert_int(InputDevice.kind_of(click)).is_equal(InputDevice.Kind.KEYBOARD_MOUSE)
	# Mouse events emulated from touch keep the touch prompts.
	click.device = InputEvent.DEVICE_ID_EMULATION
	assert_int(InputDevice.kind_of(click)).is_equal(-1)
	assert_int(InputDevice.kind_of(InputEventMouseMotion.new())).is_equal(-1)


func test_observe_switches_only_on_change() -> void:
	InputDevice.active = InputDevice.Kind.KEYBOARD_MOUSE
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.pressed = true
	assert_bool(InputDevice.observe(pad)).is_true()
	assert_int(InputDevice.active).is_equal(InputDevice.Kind.GAMEPAD)
	assert_bool(InputDevice.observe(pad)).is_false()
	assert_bool(InputDevice.observe(InputEventMouseMotion.new())).is_false()
	assert_int(InputDevice.active).is_equal(InputDevice.Kind.GAMEPAD)


func test_prompt_uses_the_device_variant_or_falls_back() -> void:
	assert_str(InputDevice.prompt(&"TUT_FIRE", InputDevice.Kind.KEYBOARD_MOUSE)).is_equal("Fire your guns: hold Space")
	assert_str(InputDevice.prompt(&"TUT_FIRE", InputDevice.Kind.GAMEPAD)).is_equal(
		"Fire your guns: hold the right trigger"
	)
	# No device variants: the base text.
	assert_str(InputDevice.prompt(&"TUT_DRONE", InputDevice.Kind.TOUCH)).is_equal(
		"Shoot down the yellow target drone: fly to the target mark"
	)
	InputDevice.active = InputDevice.Kind.TOUCH
	assert_str(InputDevice.prompt(&"TUT_FIRE")).is_equal("Fire your guns: hold the big button on the right")
	assert_str(InputDevice.prompt(&"NO_SUCH_KEY")).is_equal("NO_SUCH_KEY")
