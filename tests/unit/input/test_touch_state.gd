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


func test_three_simultaneous_touches_stick_fire_throttle() -> void:
	var origin: Vector2 = _stick_point()
	assert_bool(_touch(0, origin, true)).is_true()
	assert_bool(_drag(0, origin + Vector2(_layout.stick_radius, -_layout.stick_radius * 0.5))).is_true()
	assert_bool(_touch(1, _layout.centers[TouchLayout.TouchButton.FIRE], true)).is_true()
	assert_bool(_touch(2, _layout.lever_knob(1), true)).is_true()
	assert_int(_state.active_fingers()).is_equal(3)
	var intent: ControlIntent = _src.poll(0)
	assert_float(intent.steer.x).is_greater(0.5)
	assert_float(intent.pitch).is_less(-0.1)  # pushed forward = dive
	assert_float(intent.steer.y).is_equal(1.0)
	assert_bool(intent.fire_primary).is_true()
	assert_bool(intent.loop).is_false()
	# Lifting the fire finger keeps the other two.
	_touch(1, _layout.centers[TouchLayout.TouchButton.FIRE], false)
	var after: ControlIntent = _src.poll(2)
	assert_bool(after.fire_primary).is_false()
	assert_float(after.steer.x).is_greater(0.5)
	assert_int(_state.active_fingers()).is_equal(2)


## Intent of the stick held at `deflection` (screen direction, 1 = edge of the ring).
func _stick(deflection: Vector2) -> ControlIntent:
	_touch(0, _stick_point(), true)
	_drag(0, _stick_point() + deflection * _layout.stick_radius)
	return _src.poll(0)


func test_stick_flies_like_a_fighters() -> void:
	assert_float(_stick(Vector2.DOWN).pitch).is_equal_approx(1.0, 1e-5)  # stick back = climb
	assert_float(_stick(Vector2.UP).pitch).is_equal_approx(-1.0, 1e-5)  # stick forward = dive
	assert_float(_stick(Vector2.UP).steer.y).is_equal(0.0)  # not the throttle any more
	var climbing_turn: ControlIntent = _stick(Vector2(1.0, 1.0).normalized())
	assert_float(climbing_turn.steer.x).is_greater(0.6)
	assert_float(climbing_turn.pitch).is_greater(0.5)
	_touch(0, _stick_point(), false)
	assert_float(_src.poll(0).pitch).is_equal(0.0)


func test_a_not_quite_level_turn_holds_the_height() -> void:
	for degrees: float in [-15.0, 0.0, 15.0]:
		var intent: ControlIntent = _stick(Vector2.RIGHT.rotated(deg_to_rad(degrees)))
		assert_float(intent.steer.x).is_greater(0.9)
		assert_float(intent.pitch).is_equal(0.0)


func test_throttle_lever_has_three_notches_and_stays_put() -> void:
	assert_float(_src.poll(0).steer.y).is_equal(0.0)
	assert_bool(_touch(3, _layout.lever_knob(1), true)).is_true()
	assert_float(_src.poll(0).steer.y).is_equal(1.0)
	_touch(3, _layout.lever_knob(1), false)
	assert_float(_src.poll(0).steer.y).is_equal(1.0)
	# Dragging past the end keeps the last notch.
	_touch(3, _layout.lever_knob(0), true)
	assert_float(_src.poll(0).steer.y).is_equal(0.0)
	_drag(3, _layout.lever_knob(-1) + Vector2(0.0, 500.0))
	assert_float(_src.poll(0).steer.y).is_equal(-1.0)
	# A layout change or a pause lets the fingers go, not the lever; another device resets it.
	_state.release_all()
	assert_float(_src.poll(0).steer.y).is_equal(-1.0)
	_src.reset()
	assert_float(_src.poll(0).steer.y).is_equal(0.0)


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


func test_loop_button_flies_one_loop_per_press() -> void:
	var at: Vector2 = _layout.centers[TouchLayout.TouchButton.LOOP]
	_touch(0, at, true)
	assert_bool(_src.poll(0).loop).is_true()
	assert_bool(_src.poll(1).loop).is_false()
	_touch(0, at, false)
	_src.poll(2)
	_touch(0, at, true)
	assert_bool(_src.poll(3).loop).is_true()
