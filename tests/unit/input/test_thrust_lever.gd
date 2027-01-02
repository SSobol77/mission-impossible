# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _lever: ThrustLever


func before_test() -> void:
	_lever = ThrustLever.new()


func _hold(direction: int, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_lever.drive(direction, DT)


func test_a_tap_is_one_step_and_the_lever_stays() -> void:
	_hold(1, 0.1)
	_hold(0, 2.0)
	assert_float(_lever.value).is_equal_approx(ThrustLever.STEP, 1e-5)
	_hold(-1, 0.1)
	_hold(0, 0.1)
	assert_float(_lever.value).is_equal_approx(0.0, 1e-5)


func test_a_held_key_reaches_the_end_and_not_more() -> void:
	_hold(1, 1.5)
	assert_float(_lever.value).is_equal(1.0)
	_hold(-1, 3.0)
	assert_float(_lever.value).is_equal(-1.0)
	_lever.reset()
	assert_float(_lever.value).is_equal(0.0)


func test_the_wheel_moves_it_in_steps() -> void:
	for i: int in 9:
		_lever.nudge(1)
	assert_float(_lever.value).is_equal(1.0)
	for i: int in 5:
		_lever.nudge(-1)
	assert_float(_lever.value).is_equal_approx(0.0, 1e-5)


func test_a_brisk_lever_is_pushed_through_in_half_a_second() -> void:
	_lever.is_brisk = true
	_lever.value = -1.0
	_hold(1, 0.65)
	assert_float(_lever.value).is_equal(1.0)
