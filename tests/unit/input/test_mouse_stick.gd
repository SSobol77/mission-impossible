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


func test_a_disabled_mouse_does_nothing() -> void:
	_mouse.enabled = false
	_mouse.point(Vector2.ZERO, SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2.ZERO)


# ---- Stick with a spring (M8-109) ---------------------


func _spring() -> void:
	_mouse = MouseStick.new()
	_mouse.springs = true


func _wait(seconds: float) -> void:
	for tick: int in roundi(seconds * 60.0):
		_mouse.follow(1.0 / 60.0)


func test_a_mouse_that_lies_still_lets_go_of_the_stick() -> void:
	_spring()
	_mouse.move(Vector2(-600, 0), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2(-1.0, 0.0))
	_wait(MouseStick.STAYS_S - 0.05)
	assert_vector(_mouse.deflection()).is_equal(Vector2(-1.0, 0.0))
	_wait(1.0)
	assert_vector(_mouse.deflection()).is_equal(Vector2.ZERO)
	assert_bool(_mouse.is_active).is_false()


func test_a_moving_hand_holds_the_stick_and_each_axis_rests_alone() -> void:
	_spring()
	_mouse.move(Vector2(300, 600), SCREEN)
	for i: int in 30:
		_wait(0.1)
		_mouse.move(Vector2(0, 2), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2(0.0, -1.0))


func test_the_way_back_begins_at_once_whatever_was_pushed_before() -> void:
	_spring()
	_mouse.move(Vector2(5000, 0), SCREEN)
	_mouse.move(Vector2(-390, 0), SCREEN)
	assert_float(_mouse.deflection().x).is_equal(0.0)


func test_a_trembling_desk_and_a_switched_off_mouse_do_nothing() -> void:
	_spring()
	_mouse.move(Vector2(3, 3), SCREEN)
	assert_bool(_mouse.is_active).is_false()
	_wait(1.0)
	assert_vector(_mouse.offset).is_equal(Vector2.ZERO)
	_mouse.enabled = false
	_mouse.move(Vector2(600, 0), SCREEN)
	assert_vector(_mouse.deflection()).is_equal(Vector2.ZERO)
