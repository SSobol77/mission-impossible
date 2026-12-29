# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var _src: DeviceInputSource


func before_test() -> void:
	# The raw stick; how it moves is tested in tests/unit/input/test_stick_smoother.gd.
	Settings.set_value(&"controls", &"stick_smoothing", 0.0)
	_src = DeviceInputSource.new()


func after_test() -> void:
	Settings.set_value(&"controls", &"stick_smoothing", 0.6)
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.AUTO)
	for action: StringName in InputActions.all():
		Input.action_release(action)


func test_install_creates_all_actions_idempotently() -> void:
	InputActions.install()
	for action: StringName in InputActions.all():
		assert_bool(InputMap.has_action(action)).is_true()
		assert_bool(InputMap.action_get_events(action).is_empty()).is_false()
	assert_int(InputActions.install()).is_equal(0)


func test_default_bindings_match_controls_doc() -> void:
	assert_bool(_has_key(InputActions.STEER_LEFT, KEY_A)).is_true()
	assert_bool(_has_key(InputActions.THRUST_MORE, KEY_EQUAL)).is_true()
	assert_bool(_has_key(InputActions.THRUST_MORE, KEY_KP_ADD)).is_true()
	assert_bool(_has_key(InputActions.THRUST_LESS, KEY_MINUS)).is_true()
	assert_bool(_has_key(InputActions.PHOTO, KEY_C)).is_true()
	assert_bool(_has_key(InputActions.ALTITUDE_UP, KEY_DOWN)).is_true()
	assert_bool(_has_key(InputActions.ALTITUDE_DOWN, KEY_UP)).is_true()
	assert_bool(_has_key(InputActions.ASSIST, KEY_E)).is_true()
	assert_bool(_has_key(InputActions.NEXT_TARGET, KEY_TAB)).is_true()
	assert_bool(_has_key(InputActions.RUDDER_LEFT, KEY_Z)).is_true()
	assert_bool(_has_key(InputActions.RUDDER_RIGHT, KEY_X)).is_true()
	assert_bool(_has_key(InputActions.THROTTLE_UP, KEY_UP)).is_false()
	assert_bool(_has_key(InputActions.THROTTLE_DOWN, KEY_DOWN)).is_false()
	assert_bool(_has_key(InputActions.FIRE_PRIMARY, KEY_SPACE)).is_true()
	assert_bool(_has_key(InputActions.FIRE_SECONDARY, KEY_F)).is_true()
	assert_bool(_has_key(InputActions.SPECIAL, KEY_R)).is_true()
	assert_bool(_has_key(InputActions.PAUSE, KEY_ESCAPE)).is_true()
	assert_bool(_has_key(InputActions.WEAPON, KEY_Q)).is_true()


func test_neutral_without_input() -> void:
	var intent: ControlIntent = _src.poll(0)
	assert_bool(intent.assist).is_equal(DeviceInputSource.is_mobile())
	intent.assist = true
	assert_bool(intent.equals(ControlIntent.neutral())).is_true()


func test_keys_give_full_deflection_and_buttons() -> void:
	Input.action_press(InputActions.STEER_LEFT)
	Input.action_press(InputActions.THROTTLE_UP)
	Input.action_press(InputActions.FIRE_PRIMARY)
	var intent: ControlIntent = _src.poll(0)
	assert_vector(intent.steer).is_equal_approx(Vector2(-1.0, 1.0), Vector2(1e-5, 1e-5))
	assert_bool(intent.fire_primary).is_true()
	assert_bool(intent.fire_secondary).is_false()


func test_elevator_is_held_like_a_stick() -> void:
	Input.action_press(InputActions.ALTITUDE_UP)
	for tick: int in 3:
		assert_float(_src.poll(tick).pitch).is_equal(1.0)
	Input.action_release(InputActions.ALTITUDE_UP)
	assert_float(_src.poll(3).pitch).is_equal(0.0)
	Input.action_press(InputActions.ALTITUDE_DOWN)
	assert_float(_src.poll(4).pitch).is_equal(-1.0)
	assert_int(_src.poll(5).altitude_request).is_equal(0)


## M8-41: the fire button fires the armed weapon; a change with the button held fires nothing until it is released.
func test_fire_button_fires_the_armed_weapon() -> void:
	Input.action_press(InputActions.FIRE_PRIMARY)
	assert_bool(_src.poll(0).fire_primary).is_true()
	_src.arm(DeviceInputSource.Weapon.SECOND)
	var held: ControlIntent = _src.poll(1)
	assert_bool(held.fire_primary or held.fire_secondary).is_false()
	Input.action_release(InputActions.FIRE_PRIMARY)
	_src.poll(2)
	Input.action_press(InputActions.FIRE_PRIMARY)
	var second: ControlIntent = _src.poll(3)
	assert_bool(second.fire_secondary and not second.fire_primary and not second.special).is_true()
	Input.action_release(InputActions.FIRE_PRIMARY)
	_src.arm(DeviceInputSource.Weapon.SPECIAL)
	_src.poll(4)
	Input.action_press(InputActions.FIRE_PRIMARY)
	assert_bool(_src.poll(5).special).is_true()
	Input.action_release(InputActions.FIRE_PRIMARY)
	# The second button keeps its weapon whatever is armed.
	Input.action_press(InputActions.FIRE_SECONDARY)
	assert_bool(_src.poll(6).fire_secondary).is_true()
	Input.action_release(InputActions.FIRE_SECONDARY)


## M8-64: the camera has a key of its own, which does nothing in an aircraft without one and does not touch the weapon.
func test_photo_key_works_only_the_camera() -> void:
	Input.action_press(InputActions.PHOTO)
	assert_bool(_src.poll(0).special).is_false()
	_src.has_camera = true
	var intent: ControlIntent = _src.poll(1)
	assert_bool(intent.special and not intent.fire_primary and not intent.fire_secondary).is_true()
	assert_int(_src.armed).is_equal(DeviceInputSource.Weapon.GUNS)
	Input.action_release(InputActions.PHOTO)
	assert_bool(_src.poll(2).special).is_false()


func test_thrust_keys_move_a_lever_that_stays() -> void:
	Input.action_press(InputActions.THRUST_MORE)
	_src.poll(0)
	Input.action_release(InputActions.THRUST_MORE)
	assert_float(_src.poll(1).steer.y).is_equal_approx(ThrustLever.STEP, 1e-5)
	assert_float(_src.poll(200).steer.y).is_equal_approx(ThrustLever.STEP, 1e-5)
	# A stick that springs back takes over and leaves cruise behind.
	Input.action_press(InputActions.THROTTLE_DOWN)
	assert_float(_src.poll(201).steer.y).is_equal(-1.0)
	Input.action_release(InputActions.THROTTLE_DOWN)
	assert_float(_src.poll(202).steer.y).is_equal(0.0)


func test_next_target_counts_once_per_press() -> void:
	Input.action_press(InputActions.NEXT_TARGET)
	assert_bool(_src.poll(0).next_target).is_true()
	assert_bool(_src.poll(1).next_target).is_false()
	Input.action_release(InputActions.NEXT_TARGET)
	assert_bool(_src.poll(2).next_target).is_false()
	Input.action_press(InputActions.NEXT_TARGET)
	assert_bool(_src.poll(3).next_target).is_true()


func test_assist_key_switches_once_per_press_and_is_remembered() -> void:
	assert_bool(_src.poll(0).assist).is_false()
	Input.action_press(InputActions.ASSIST)
	for tick: int in 3:
		assert_bool(_src.poll(tick).assist).is_true()
	Input.action_release(InputActions.ASSIST)
	_src.poll(3)
	assert_bool(DeviceInputSource.new().poll(0).assist).is_true()
	Input.action_press(InputActions.ASSIST)
	assert_bool(_src.poll(4).assist).is_false()


func test_mouse_steering_brings_the_assistant_and_keys_take_it_back() -> void:
	var screen: Vector2 = Vector2(1920, 1080)
	_src.mouse.point(screen * 0.5, screen)
	_src.mouse.point(Vector2(1900, 540), screen)
	assert_bool(_src.poll(0).assist).is_true()
	Input.action_press(InputActions.STEER_LEFT)
	assert_bool(_src.poll(1).assist).is_false()


func test_rudder_keys() -> void:
	Input.action_press(InputActions.RUDDER_LEFT)
	assert_float(_src.poll(0).yaw).is_equal(-1.0)
	Input.action_release(InputActions.RUDDER_LEFT)
	Input.action_press(InputActions.RUDDER_RIGHT)
	assert_float(_src.poll(1).yaw).is_equal(1.0)


func test_analog_stick_uses_dead_zone_and_curve() -> void:
	Input.action_press(InputActions.STEER_RIGHT, 0.1)
	assert_vector(_src.poll(0).steer).is_equal(Vector2.ZERO)
	Input.action_press(InputActions.STEER_RIGHT, 0.6)
	var expected: float = pow((0.6 - _src.dead_zone) / (1.0 - _src.dead_zone), _src.response_exponent)
	assert_float(_src.poll(1).steer.x).is_equal_approx(expected, 1e-4)


func test_shape_stick_properties() -> void:
	assert_vector(DeviceInputSource.shape_stick(Vector2(0.1, 0.05), 0.15, 1.5)).is_equal(Vector2.ZERO)
	assert_vector(DeviceInputSource.shape_stick(Vector2(1.0, 0.0), 0.15, 1.5)).is_equal(Vector2(1.0, 0.0))
	var diag: Vector2 = DeviceInputSource.shape_stick(Vector2(-1.0, 1.0), 0.15, 1.5)
	assert_vector(diag).is_equal(Vector2(-1.0, 1.0))
	# Monotonic along an axis.
	var prev: float = 0.0
	for i: int in 21:
		var v: float = DeviceInputSource.shape_stick(Vector2(i / 20.0, 0.0), 0.15, 1.5).x
		assert_float(v).is_greater_equal(prev)
		prev = v


func test_settings_drive_dead_zone() -> void:
	var previous: float = Settings.get_value(&"controls", &"gamepad_dead_zone")
	Settings.set_value(&"controls", &"gamepad_dead_zone", 0.3)
	_src.reload_settings()
	assert_float(_src.dead_zone).is_equal(0.3)
	Settings.set_value(&"controls", &"gamepad_dead_zone", previous)


func test_mouse_flies_until_a_key_takes_over() -> void:
	var screen: Vector2 = Vector2(1920, 1080)
	_src.mouse.point(screen * 0.5, screen)
	_src.mouse.point(Vector2(1900, 540), screen)
	_src.lever.nudge(5)
	assert_vector(_src.poll(0).steer).is_equal(Vector2(1.0, 1.0))
	Input.action_press(InputActions.STEER_LEFT)
	assert_vector(_src.poll(1).steer).is_equal(Vector2(-1.0, 1.0))
	Input.action_release(InputActions.STEER_LEFT)
	assert_float(_src.poll(2).steer.x).is_equal(0.0)
	Input.action_press(InputActions.THROTTLE_DOWN)
	assert_float(_src.poll(3).steer.y).is_equal(-1.0)
	Input.action_release(InputActions.THROTTLE_DOWN)
	assert_float(_src.poll(4).steer.y).is_equal(0.0)


func test_switched_off_devices_have_no_bindings() -> void:
	for setting: StringName in [&"mouse_flight", &"joystick"]:
		Settings.set_value(&"controls", setting, false)
	for action: StringName in InputActions.all():
		for event: InputEvent in InputMap.action_get_events(action):
			assert_bool(event is InputEventKey or action == InputActions.PAUSE).is_true()
	assert_bool(_src.mouse.enabled).is_false()
	for setting: StringName in [&"mouse_flight", &"joystick"]:
		Settings.set_value(&"controls", setting, true)
	assert_int(InputMap.action_get_events(InputActions.FIRE_PRIMARY).size()).is_equal(3)


func test_hot_plug_is_logged_and_signalled() -> void:
	var seen: Array[PackedInt32Array] = []
	_src.devices_changed.connect(func(ids: PackedInt32Array) -> void: seen.append(ids))
	_src._on_joy_connection_changed(3, true)
	assert_int(seen.size()).is_equal(1)
	var last: Dictionary = EventLog.entries().back()
	var category: String = last.get("category", "")
	assert_str(category).is_equal("input")


func _has_key(action: StringName, key: Key) -> bool:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey and (e as InputEventKey).physical_keycode == key:
			return true
	return false
