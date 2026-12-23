# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

var _layout: TouchLayout
var _state: TouchState
var _src: TouchInputSource


func before_test() -> void:
	_layout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 2.0)
	_state = TouchState.new(_layout)
	_src = TouchInputSource.new(_state)


func _touch(index: int, pos: Vector2, pressed: bool) -> bool:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return _state.handle_event(e)


func _drag(index: int, pos: Vector2) -> bool:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	return _state.handle_event(e)


func _stick_point() -> Vector2:
	return _layout.stick_center


func test_three_simultaneous_touches_stick_fire_altitude() -> void:
	var origin: Vector2 = _stick_point()
	assert_bool(_touch(0, origin, true)).is_true()
	assert_bool(_drag(0, origin + Vector2(_layout.stick_radius, -_layout.stick_radius * 0.5))).is_true()
	assert_bool(_touch(1, _layout.centers[TouchLayout.TouchButton.FIRE], true)).is_true()
	assert_bool(_touch(2, _layout.centers[TouchLayout.TouchButton.ALTITUDE_UP], true)).is_true()
	assert_int(_state.active_fingers()).is_equal(3)
	var intent: ControlIntent = _src.poll(0)
	assert_float(intent.steer.x).is_greater(0.5)
	assert_float(intent.steer.y).is_greater(0.2)  # dragging up = throttle up
	assert_bool(intent.fire_primary).is_true()
	assert_float(intent.pitch).is_equal(1.0)
	# The altitude button climbs as long as it is held; fire and stick stay active.
	var next: ControlIntent = _src.poll(1)
	assert_float(next.pitch).is_equal(1.0)
	assert_bool(next.loop).is_false()
	assert_bool(next.fire_primary).is_true()
	# Lifting the fire finger keeps the other two.
	_touch(1, _layout.centers[TouchLayout.TouchButton.FIRE], false)
	var after: ControlIntent = _src.poll(2)
	assert_bool(after.fire_primary).is_false()
	assert_float(after.steer.x).is_greater(0.5)
	assert_int(_state.active_fingers()).is_equal(2)


func test_stick_uses_radar_center_and_clamps_to_inner_ring() -> void:
	var p: Vector2 = _stick_point()
	_touch(0, p, true)
	assert_vector(_state.stick_origin).is_equal(p)
	_drag(0, p + Vector2(-_layout.stick_radius * 5.0, 0.0))
	assert_vector(_state.stick_vector).is_equal_approx(Vector2(-1.0, 0.0), Vector2(1e-5, 1e-5))
	_touch(0, p, false)
	assert_bool(_state.is_stick_active()).is_false()
	assert_vector(_state.stick_vector).is_equal(Vector2.ZERO)


func test_stick_ignores_touches_outside_inner_ring() -> void:
	var outside: Vector2 = _layout.stick_center + Vector2(_layout.stick_radius + 1.0, 0.0)
	assert_bool(_touch(0, outside, true)).is_false()


func test_second_finger_in_stick_zone_is_ignored() -> void:
	_touch(0, _stick_point(), true)
	assert_bool(_touch(1, _stick_point() + Vector2(40, 40), true)).is_false()
	assert_int(_state.stick_finger).is_equal(0)


func test_touch_outside_controls_is_not_consumed() -> void:
	assert_bool(_touch(0, Vector2(1300.0, 150.0), true)).is_false()


func test_pause_button_signals() -> void:
	var seen: Array[int] = []
	_state.button_pressed.connect(func(b: int) -> void: seen.append(b))
	_touch(4, _layout.centers[TouchLayout.TouchButton.PAUSE], true)
	assert_array(seen).is_equal([TouchLayout.TouchButton.PAUSE])


func test_release_all_clears_everything() -> void:
	_touch(0, _stick_point(), true)
	_touch(1, _layout.centers[TouchLayout.TouchButton.FIRE], true)
	_state.release_all()
	assert_int(_state.active_fingers()).is_equal(0)
	assert_bool(_src.poll(0).equals(ControlIntent.neutral())).is_true()


func test_dead_zone_applies_to_small_stick_offsets() -> void:
	var p: Vector2 = _stick_point()
	_touch(0, p, true)
	_drag(0, _state.stick_origin + Vector2(_layout.stick_radius * 0.05, 0.0))
	assert_vector(_src.poll(0).steer).is_equal(Vector2.ZERO)


func _tap_climb(index: int) -> ControlIntent:
	var at: Vector2 = _layout.centers[TouchLayout.TouchButton.ALTITUDE_UP]
	_touch(index, at, true)
	var intent: ControlIntent = _src.poll(0)
	_touch(index, at, false)
	_src.poll(0)
	return intent


func test_double_tap_on_climb_flies_one_loop() -> void:
	assert_bool(_tap_climb(0).loop).is_false()
	assert_bool(_tap_climb(0).loop).is_true()
	# The third quick tap starts a new pair instead of a second loop.
	assert_bool(_tap_climb(0).loop).is_false()


func test_slow_taps_on_climb_do_not_loop() -> void:
	assert_bool(_tap_climb(0).loop).is_false()
	for i: int in TouchInputSource.DOUBLE_TAP_TICKS:
		_src.poll(0)
	assert_bool(_tap_climb(0).loop).is_false()
