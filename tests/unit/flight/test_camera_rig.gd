# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_smooth_damp_converges_without_overshoot() -> void:
	var value: float = 0.0
	var vel: float = 0.0
	var prev: float = value
	for i: int in 240:
		var r: Vector2 = CameraRig.smooth_damp(value, 100.0, vel, 0.35, 1.0 / 60.0)
		value = r.x
		vel = r.y
		assert_float(value).is_less_equal(100.0)
		assert_float(value).is_greater_equal(prev)
		prev = value
	assert_float(value).is_equal_approx(100.0, 0.01)


func test_smooth_damp_is_frame_rate_independent() -> void:
	var results: Array[float] = []
	for fps: int in [30, 60, 120]:
		var value: float = 0.0
		var vel: float = 0.0
		for i: int in fps / 2:  # 0.5 s
			var r: Vector2 = CameraRig.smooth_damp(value, 90.0, vel, 0.35, 1.0 / float(fps))
			value = r.x
			vel = r.y
		results.append(value)
	assert_float(absf(results[0] - results[2])).is_less(1.0)
	assert_float(absf(results[1] - results[2])).is_less(0.3)


func test_smooth_damp_angle_takes_shortest_arc() -> void:
	var r: Vector2 = CameraRig.smooth_damp_angle(350.0, 10.0, 0.0, 0.35, 1.0 / 60.0)
	assert_float(r.x).is_greater(350.0)


func test_distance_by_band_is_continuous() -> void:
	var rig: CameraRig = auto_free((load("res://src/flight/camera_rig.tscn") as PackedScene).instantiate())
	assert_float(rig.distance_for_height(30.0)).is_equal(rig.distance_low)
	assert_float(rig.distance_for_height(120.0)).is_equal(rig.distance_mid)
	assert_float(rig.distance_for_height(300.0)).is_equal(rig.distance_high)
	assert_float(rig.distance_for_height(75.0)).is_equal_approx((rig.distance_low + rig.distance_mid) / 2.0, 1e-4)
	assert_float(rig.distance_low).is_less(rig.distance_mid)
