# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const ClockScript := preload("res://src/core/game_clock.gd")
const STEP: float = 1.0 / 60.0

var _clock: Node


func before_test() -> void:
	# Not added to the tree: pause must not touch the real SceneTree during unit tests.
	_clock = auto_free(ClockScript.new())


func after_test() -> void:
	Engine.time_scale = 1.0


func test_advances_while_running() -> void:
	_clock.call("start_mission")
	for i: int in 60:
		_clock.call("advance", STEP)
	assert_float(_clock.get("mission_time_s")).is_equal_approx(1.0, 0.0001)
	assert_int(_clock.get("mission_tick")).is_equal(60)


func test_pause_stops_mission_time() -> void:
	_clock.call("start_mission")
	_clock.call("advance", STEP)
	_clock.call("set_paused", true)
	for i: int in 30:
		_clock.call("advance", STEP)
	assert_int(_clock.get("mission_tick")).is_equal(1)
	_clock.call("set_paused", false)
	_clock.call("advance", STEP)
	assert_int(_clock.get("mission_tick")).is_equal(2)


func test_time_scale_is_clamped_and_applied() -> void:
	_clock.call("set_time_scale", 100.0)
	assert_float(_clock.call("get_time_scale")).is_equal(ClockScript.MAX_TIME_SCALE)
	assert_float(Engine.time_scale).is_equal(ClockScript.MAX_TIME_SCALE)
	_clock.call("set_time_scale", 0.0)
	assert_float(_clock.call("get_time_scale")).is_equal(ClockScript.MIN_TIME_SCALE)


func test_start_mission_resets() -> void:
	_clock.call("advance", STEP)
	_clock.call("start_mission")
	assert_float(_clock.get("mission_time_s")).is_equal(0.0)
	assert_bool(_clock.call("is_paused")).is_false()
