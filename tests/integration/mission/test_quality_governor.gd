# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-04: the mission governor steps the active tier down and never up within a mission.
extends GdUnitTestSuite


func before_test() -> void:
	Quality.set_session_tier(QualityProfile.Tier.HIGH)


func after_test() -> void:
	Quality.reset_runtime()
	Quality.set_session_tier(-1)


func _governor() -> QualityGovernor:
	var governor: QualityGovernor = QualityGovernor.new()
	governor.enabled = false  # driven by sample(), not by real frames
	add_child(governor)
	governor.controller = TierController.new(3.0, 0.0)
	return governor


func _feed(governor: QualityGovernor, frame_ms: float, seconds: float, paused: bool = false) -> void:
	for i: int in ceili(seconds * 1000.0 / frame_ms):
		governor.sample(frame_ms, paused)


func test_slow_frames_step_down_one_tier_per_window_and_never_up() -> void:
	var governor: QualityGovernor = _governor()
	var steps: Array[int] = []
	governor.stepped_down.connect(func(tier: QualityProfile.Tier, _p95: float) -> void: steps.append(tier))
	_feed(governor, 30.0, 3.1)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.MEDIUM)
	# Fast frames afterwards never raise the tier again.
	_feed(governor, 8.0, 30.0)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.MEDIUM)
	_feed(governor, 30.0, 3.1)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.LOW)
	_feed(governor, 60.0, 10.0)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.LOW)
	assert_array(steps).is_equal([QualityProfile.Tier.MEDIUM, QualityProfile.Tier.LOW])
	governor.free()


func test_paused_frames_are_not_measured() -> void:
	var governor: QualityGovernor = _governor()
	_feed(governor, 100.0, 20.0, true)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.HIGH)
	governor.free()


func test_slow_frames_while_shaders_compile_are_not_measured() -> void:
	var governor: QualityGovernor = _governor()
	# QA F1: with an empty shader cache a pipeline is compiled every second for 20 s.
	for i: int in 20:
		for frame: int in 20:
			governor.sample(50.0, false, i + 1)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.HIGH)
	# Compilation is over and the frames are still slow: this is the device.
	for frame: int in 65:
		governor.sample(50.0, false, 20)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.MEDIUM)
	governor.free()


func test_leaving_the_mission_restores_the_user_tier() -> void:
	var governor: QualityGovernor = _governor()
	_feed(governor, 30.0, 3.1)
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.MEDIUM)
	governor.free()
	assert_int(Quality.current_tier()).is_equal(QualityProfile.Tier.HIGH)
