# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var _layout: TouchLayout
var _state: TouchState
var _saved_kind: InputDevice.Kind


func before_test() -> void:
	_saved_kind = InputDevice.active
	_layout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 2.0)
	_state = TouchState.new(_layout)


func after_test() -> void:
	InputDevice.active = _saved_kind
	Input.action_release(InputActions.FIRE_PRIMARY)


func _press_fire_touch() -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = 1
	e.position = _layout.centers[TouchLayout.TouchButton.FIRE]
	e.pressed = true
	_state.handle_event(e)


func test_touch_drives_intent_while_touch_is_active() -> void:
	InputDevice.active = InputDevice.Kind.TOUCH
	var src: HybridInputSource = HybridInputSource.new(_state)
	_press_fire_touch()
	assert_object(src.current()).is_same(src.touch)
	assert_bool(src.poll(0).fire_primary).is_true()


func test_gamepad_takes_over_and_releases_touch() -> void:
	InputDevice.active = InputDevice.Kind.TOUCH
	var src: HybridInputSource = HybridInputSource.new(_state)
	_press_fire_touch()
	assert_bool(src.poll(0).fire_primary).is_true()
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	assert_bool(InputDevice.observe(pad)).is_true()
	var intent: ControlIntent = src.poll(1)
	assert_object(src.current()).is_same(src.device)
	assert_bool(intent.fire_primary).is_false()
	assert_bool(_state.is_pressed(TouchLayout.TouchButton.FIRE)).is_false()


func test_device_source_reads_actions_while_gamepad_is_active() -> void:
	InputDevice.active = InputDevice.Kind.GAMEPAD
	var src: HybridInputSource = HybridInputSource.new(_state)
	Input.action_press(InputActions.FIRE_PRIMARY)
	assert_bool(src.poll(0).fire_primary).is_true()


func test_touch_returns_after_gamepad() -> void:
	InputDevice.active = InputDevice.Kind.GAMEPAD
	var src: HybridInputSource = HybridInputSource.new(_state)
	src.poll(0)
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	assert_bool(InputDevice.observe(touch)).is_true()
	src.poll(1)
	assert_object(src.current()).is_same(src.touch)
