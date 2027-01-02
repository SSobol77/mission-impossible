# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-106: a window that loses the keyboard holds no key, and a key that is still down comes back.
extends GdUnitTestSuite

var _keys: HeldKeys
var _seen: Array[String] = []


func before_test() -> void:
	InputActions.install()
	_seen.clear()
	_keys = auto_free(HeldKeys.new())
	_keys.noticed.connect(func(what: StringName, is_on: bool) -> void: _seen.append("%s %d" % [what, int(is_on)]))
	add_child(_keys)


func after_test() -> void:
	HeldKeys.release_all()
	Input.flush_buffered_events()


func _press(code: Key, is_pressed: bool, is_echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = is_pressed
	event.echo = is_echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_a_lost_keyboard_lets_go_of_every_key() -> void:
	_press(KEY_DOWN, true)
	assert_bool(Input.is_action_pressed(InputActions.ALTITUDE_UP)).is_true()
	_keys.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	Input.flush_buffered_events()
	assert_bool(Input.is_action_pressed(InputActions.ALTITUDE_UP)).is_false()
	assert_bool(Input.is_physical_key_pressed(KEY_DOWN)).is_false()
	assert_array(_seen).contains(["%s 1" % InputActions.ALTITUDE_UP, "focus 0", "%s 0" % InputActions.ALTITUDE_UP])


func test_a_key_that_is_still_down_comes_back() -> void:
	_press(KEY_UP, true)
	_keys.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	Input.flush_buffered_events()
	_press(KEY_UP, true, true)
	Input.flush_buffered_events()
	assert_bool(Input.is_action_pressed(InputActions.ALTITUDE_DOWN)).is_true()


func test_other_keys_are_not_noticed() -> void:
	assert_str(HeldKeys.action_of(KEY_F35)).is_empty()
	_press(KEY_F35, true)
	_press(KEY_F35, false)
	assert_array(_seen).is_empty()
