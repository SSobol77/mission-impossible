# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const SCREEN: Vector2 = Vector2(1920, 1080)

var _mouse: MouseStick


func before_test() -> void:
	_mouse = MouseStick.new()
	_mouse.point(SCREEN * 0.5, SCREEN)


func test_nothing_moves_until_the_mouse_does() -> void:
	assert_bool(_mouse.is_active).is_false()
	_mouse.point(SCREEN * 0.5 + Vector2(3, 0), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2.ZERO)


func test_aircraft_follows_the_pointer() -> void:
	_mouse.point(Vector2(1900, 540), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2(1.0, 0.0))
	_mouse.point(Vector2(960, 10), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2(0.0, 1.0))
	_mouse.inverted = true
	assert_vector(_mouse.deflection()).is_equal(Vector2(0.0, -1.0))


func test_level_turn_holds_the_height_and_sensitivity_scales() -> void:
	_mouse.point(SCREEN * 0.5 + Vector2(150, 30), SCREEN)
	var gentle: Vector2 = _mouse.deflection()
	assert_float(gentle.y).is_equal(0.0)
	assert_float(gentle.x).is_between(0.05, 0.9)
	_mouse.sensitivity = 2.0
	assert_float(_mouse.deflection().x).is_greater(gentle.x)


func test_rest_waits_for_the_next_movement() -> void:
	_mouse.point(Vector2(1900, 540), SCREEN)
	_mouse.rest()
	_mouse.point(Vector2(1901, 540), SCREEN)
	assert_bool(_mouse.is_active).is_false()
	_mouse.point(Vector2(1700, 540), SCREEN)
	assert_bool(_mouse.is_active).is_true()


func test_wheel_has_three_notches_and_a_disabled_mouse_does_nothing() -> void:
	for i: int in 3:
		_mouse.scroll(1)
	assert_int(_mouse.throttle).is_equal(1)
	_mouse.scroll(-1)
	assert_int(_mouse.throttle).is_equal(0)
	_mouse.enabled = false
	_mouse.scroll(1)
	_mouse.point(Vector2.ZERO, SCREEN)
	assert_int(_mouse.throttle).is_equal(0)
	assert_vector(_mouse.deflection()).is_equal(Vector2.ZERO)
