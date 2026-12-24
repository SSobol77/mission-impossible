# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func _setup() -> Array[Node3D]:
	var aircraft: Aircraft = (load("res://src/flight/aircraft.tscn") as PackedScene).instantiate()
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	var rig: CameraRig = (load("res://src/flight/camera_rig.tscn") as PackedScene).instantiate()
	rig.target = aircraft
	add_child(rig)
	auto_free(rig)
	rig.set_process(false)
	return [aircraft, rig]


func test_snap_places_camera_behind_and_above_at_pitch() -> void:
	var nodes: Array[Node3D] = _setup()
	var aircraft: Aircraft = nodes[0]
	var rig: CameraRig = nodes[1]
	aircraft.place(Vector2(0.0, 0.0), 90.0)
	rig.snap()
	var to_cam: Vector3 = rig.global_position - aircraft.global_position
	# Heading 90 flies toward +X, so the camera is on the -X side and above.
	assert_float(to_cam.x).is_less(0.0)
	assert_float(to_cam.y).is_greater(0.0)
	var pitch: float = rad_to_deg(atan2(to_cam.y, Vector2(to_cam.x, to_cam.z).length()))
	assert_float(pitch).is_equal_approx(rig.pitch_deg, 0.5)
	assert_float(to_cam.length()).is_equal_approx(rig.distance_mid, 0.5)


func test_yaw_follows_heading_change() -> void:
	var nodes: Array[Node3D] = _setup()
	var aircraft: Aircraft = nodes[0]
	var rig: CameraRig = nodes[1]
	aircraft.place(Vector2.ZERO, 0.0)
	rig.snap()
	aircraft.place(Vector2.ZERO, 60.0)
	for i: int in 120:
		rig._process(1.0 / 60.0)
	assert_float(rig.yaw).is_equal_approx(60.0, 1.0)


func test_shake_is_reduced_by_accessibility_setting() -> void:
	var nodes: Array[Node3D] = _setup()
	var rig: CameraRig = nodes[1]
	var previous: bool = Settings.get_value(&"accessibility", &"reduce_shake")
	Settings.set_value(&"accessibility", &"reduce_shake", true)
	rig.add_shake(0.8)
	assert_float(rig.trauma).is_equal_approx(0.2, 1e-4)
	Settings.set_value(&"accessibility", &"reduce_shake", false)
	rig.trauma = 0.0
	rig.add_shake(0.8)
	assert_float(rig.trauma).is_equal_approx(0.8, 1e-4)
	Settings.set_value(&"accessibility", &"reduce_shake", previous)
