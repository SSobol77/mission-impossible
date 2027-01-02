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


## M8-106, M8-107: the slope of the path moves the picture evenly and the same way up and down.
func test_the_share_of_a_climb_grows_with_the_slope() -> void:
	var last: float = -1.0
	for angle: int in range(-60, 61):
		var slope: float = deg_to_rad(angle)
		var ahead: Vector3 = Vector3(0.0, sin(slope), -cos(slope))
		var up: Vector3 = Vector3(0.0, cos(slope), sin(slope))
		var share: float = CameraRig.slope_share(ahead, up)
		assert_float(share).is_between(last - 0.0001, last + 0.1)
		assert_float(CameraRig.slope_share(-ahead, up)).is_equal_approx(-share, 0.0001)
		last = share
	assert_float(CameraRig.slope_share(Vector3.FORWARD, Vector3.UP)).is_equal(0.0)
	assert_float(last).is_equal_approx(1.0, 0.0001)


## Through a whole loop the picture has no jump, and on the back it is the usual one.
func test_a_loop_moves_the_camera_without_a_jump() -> void:
	var last: float = 0.0
	for angle: int in 361:
		var slope: float = deg_to_rad(angle)
		var up: Vector3 = Vector3(0.0, cos(slope), sin(slope))
		var share: float = CameraRig.slope_share(Vector3(0.0, sin(slope), -cos(slope)), up)
		assert_float(absf(share - last)).is_less(0.1)
		if absi(angle - 180) < 50:
			assert_float(share).is_equal_approx(0.0, 0.0001)
		last = share


## Height in the picture (0 = top) of something this many degrees below its middle.
func _height_of(angle_deg: float) -> float:
	return 0.5 + tan(deg_to_rad(angle_deg)) / (2.0 * tan(deg_to_rad(25.0)))


## The aircraft sinks in the picture of a climb and rises in the one of a dive by at least an eighth of its height, and
## the flight path stays between compass and panels.
func test_a_climb_shows_the_sky_and_a_dive_the_land() -> void:
	var usual: float = _height_of(CameraRig.CHASE_ELEVATION_DEG - CameraRig.CHASE_PITCH_DEG)
	var climb: float = _height_of(CameraRig.CLIMB_ANGLES.x - CameraRig.CLIMB_ANGLES.y)
	var dive: float = _height_of(CameraRig.DIVE_ANGLES.x - CameraRig.DIVE_ANGLES.y)
	assert_float(climb).is_between(usual + 0.125, 0.84)
	assert_float(dive).is_less(usual - 0.2)
	assert_float(_height_of(-CameraRig.DIVE_ANGLES.y)).is_greater(0.18)
	assert_float(_height_of(-CameraRig.CLIMB_ANGLES.y)).is_less(0.75)
