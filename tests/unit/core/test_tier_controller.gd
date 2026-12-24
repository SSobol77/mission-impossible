# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-04: runtime step-down from synthetic frame times.
extends GdUnitTestSuite

const BUDGET_MS: float = 22.0


## Feeds `seconds` of frames of `frame_ms`; returns how many step-downs were signalled.
func _run(controller: TierController, frame_ms: float, seconds: float) -> int:
	var steps: int = 0
	var frames: int = ceili(seconds * 1000.0 / frame_ms)
	for i: int in frames:
		if controller.feed(frame_ms, BUDGET_MS):
			steps += 1
	return steps


func test_steps_down_after_three_seconds_over_budget() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	# 2.9 s of 30 ms frames: not yet a full window.
	assert_int(_run(controller, 30.0, 2.9)).is_equal(0)
	assert_int(_run(controller, 30.0, 0.2)).is_equal(1)


func test_never_steps_within_budget() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	assert_int(_run(controller, 16.7, 60.0)).is_equal(0)


func test_short_spikes_below_five_percent_do_not_step() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	var steps: int = 0
	# 60 fps with one 80 ms hitch per second: 3 hitches in ~180 frames (< 5 %).
	for i: int in 60 * 30:
		var frame_ms: float = 80.0 if i % 60 == 0 else 16.0
		if controller.feed(frame_ms, BUDGET_MS):
			steps += 1
	assert_int(steps).is_equal(0)


func test_sustained_ten_percent_slow_frames_step() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	var steps: int = 0
	for i: int in 60 * 3 + 30:
		var frame_ms: float = 40.0 if i % 10 == 0 else 16.0
		if controller.feed(frame_ms, BUDGET_MS):
			steps += 1
	assert_int(steps).is_equal(1)
	assert_float(controller.last_window_p95).is_equal(40.0)


func test_each_further_step_needs_another_full_window() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	assert_int(_run(controller, 30.0, 9.2)).is_equal(3)


func test_one_burst_of_slow_frames_does_not_step() -> void:
	var controller: TierController = TierController.new(3.0, 0.0, 2)
	assert_int(_run(controller, 30.0, 3.1)).is_equal(0)
	assert_int(_run(controller, 16.7, 6.0)).is_equal(0)
	# The good windows in between reset the count.
	assert_int(_run(controller, 30.0, 3.1)).is_equal(0)


func test_two_windows_in_a_row_step_once() -> void:
	var controller: TierController = TierController.new(3.0, 0.0, 2)
	assert_int(_run(controller, 30.0, 5.9)).is_equal(0)
	assert_int(_run(controller, 30.0, 0.3)).is_equal(1)
	assert_int(_run(controller, 30.0, 5.5)).is_equal(0)


func test_warmup_is_ignored() -> void:
	var controller: TierController = TierController.new(3.0, 2.0)
	# 2 s warm-up + 3 s window of slow frames: the step comes at about 5 s, not 3 s.
	assert_int(_run(controller, 30.0, 4.9)).is_equal(0)
	assert_int(_run(controller, 30.0, 0.2)).is_equal(1)


func test_restart_discards_the_partial_window() -> void:
	var controller: TierController = TierController.new(3.0, 0.0)
	assert_int(_run(controller, 30.0, 2.5)).is_equal(0)
	controller.restart()
	assert_int(_run(controller, 30.0, 2.5)).is_equal(0)


func test_p95_is_nearest_rank() -> void:
	var controller: TierController = TierController.new(100.0, 0.0)
	for i: int in 100:
		controller.feed(float(i + 1), BUDGET_MS)
	assert_float(controller.p95()).is_equal(95.0)
