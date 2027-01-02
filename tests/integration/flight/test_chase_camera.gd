# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cameras after the owner's pictures (M8-91): place of the aircraft on the screen, level horizon, zoom, look around.
extends GdUnitTestSuite

const MISSION: String = "res://src/mission/mission_sandbox.tscn"
const FOLDER: String = "res://content/aircraft/"
const FRAME: float = 1.0 / 60.0

var _sandbox: FlightSandbox


func before_test() -> void:
	SceneRouter.current_params = {}
	SlimBuild.forces_new_flight = true


func after_test() -> void:
	for action: StringName in InputActions.all():
		Input.action_release(action)
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)
	SlimBuild.forces_new_flight = false


func _open(view: StringName = FlightView.BEHIND) -> CameraRig:
	Settings.set_value(&"controls", &"flight_view", view)
	_sandbox = (load(MISSION) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	var rig: CameraRig = _sandbox.camera_rig
	rig.set_process(false)
	_sandbox.aircraft.set_physics_process(false)
	_sandbox.aircraft.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rig.snap()
	return rig


func _fly(rig: CameraRig, attitude: Vector3, seconds: float = 2.0) -> void:
	var body: Basis = Aircraft.basis_for(attitude.y, attitude.x, attitude.z)
	_sandbox.aircraft.global_transform = Transform3D(body, Vector3(100.0, 500.0, -50.0))
	for i: int in roundi(seconds / FRAME):
		rig._process(FRAME)


## Place on a 16:9 screen, 0 .. 1 from the top left; independent of the window of the test.
static func _shown(rig: CameraRig, point: Vector3) -> Vector2:
	var local: Vector3 = rig.camera.global_transform.affine_inverse() * point
	var scale: float = tan(deg_to_rad(rig.camera.fov) * 0.5) * -local.z
	return Vector2(0.5 + local.x / scale * 0.5 * 9.0 / 16.0, 0.5 - local.y / scale * 0.5)


func test_every_aircraft_fills_the_same_part_of_the_picture() -> void:
	var rig: CameraRig = _open()
	var tested: int = 0
	for file: String in DirAccess.get_files_at(FOLDER):
		var def: AircraftDef = load(FOLDER + file.trim_suffix(".remap")) as AircraftDef
		if def == null or def.airframe == null:
			continue
		tested += 1
		var model: Node3D = auto_free(def.model_scene.instantiate())
		_sandbox.aircraft.visual.model.get_parent().add_child(model)
		var size: float = AircraftVisual.span_of(model)
		assert_float(size).override_failure_message(def.id).is_between(CameraRig.SPAN_LEAST, 40.0)
		_sandbox.aircraft.visual.model = model
		_fly(rig, Vector3.ZERO, FRAME)
		var tip: Vector3 = _sandbox.aircraft.global_basis.x * size * 0.5
		var middle: Vector3 = _sandbox.aircraft.global_position
		var share: float = _shown(rig, middle + tip).x - _shown(rig, middle - tip).x
		assert_float(share).override_failure_message("%s: %.2f" % [def.id, share]).is_between(0.30, 0.37)
	assert_int(tested).is_equal(30)


func test_the_aircraft_hangs_below_the_middle_and_the_way_ahead_is_free() -> void:
	var rig: CameraRig = _open()
	_fly(rig, Vector3.ZERO)
	var aircraft: Aircraft = _sandbox.aircraft
	assert_float(rig.global_position.distance_to(aircraft.global_position)).is_equal_approx(rig._chase_distance(), 0.1)
	var at: Vector2 = _shown(rig, aircraft.global_position)
	assert_float(at.x).is_equal_approx(0.5, 0.005)
	assert_float(at.y).is_between(0.66, 0.72)
	var ahead: Vector2 = _shown(rig, rig.global_position - aircraft.global_basis.z * 1000.0)
	assert_float(ahead.y).is_between(0.45, 0.50)


func test_the_horizon_stays_level_in_a_bank() -> void:
	var rig: CameraRig = _open()
	_fly(rig, Vector3(0.0, 40.0, 60.0))
	assert_float(rig.global_basis.x.y).is_equal_approx(0.0, 0.005)


func test_the_full_version_and_touch_keep_their_camera() -> void:
	SlimBuild.forces_new_flight = false
	var rig: CameraRig = _open()
	_fly(rig, Vector3.ZERO)
	assert_float(rig.global_position.distance_to(_sandbox.aircraft.global_position)).is_equal_approx(24.0, 0.1)
	assert_object(_sandbox.get_node(^"SandboxMenu").get_node_or_null(^"CameraHands")).is_null()
	SlimBuild.forces_new_flight = true
	rig.has_touch_controls = true
	_fly(rig, Vector3.ZERO)
	assert_float(rig.global_position.distance_to(_sandbox.aircraft.global_position)).is_equal_approx(29.0, 0.1)


func test_held_keys_reach_the_camera_and_come_back() -> void:
	var rig: CameraRig = _open()
	var hands: CameraHands = _sandbox.get_node(^"SandboxMenu").get_node(^"CameraHands")
	Input.action_press(InputActions.ZOOM)
	hands._process(FRAME)
	_fly(rig, Vector3.ZERO, 1.0)
	assert_float(rig.camera.fov).is_equal_approx(18.0, 0.2)
	Input.action_release(InputActions.ZOOM)
	Input.action_press(InputActions.LOOK_BACK)
	hands._process(FRAME)
	_fly(rig, Vector3.ZERO)
	var aircraft: Aircraft = _sandbox.aircraft
	var nose: Vector3 = -aircraft.global_basis.z
	assert_float(rig.camera.fov).is_equal_approx(50.0, 0.2)
	assert_float((rig.global_position - aircraft.global_position).normalized().dot(nose)).is_greater(0.95)
	assert_float(_shown(rig, aircraft.global_position).y).is_between(0.66, 0.72)
	Input.action_release(InputActions.LOOK_BACK)
	hands._process(FRAME)
	_fly(rig, Vector3.ZERO)
	assert_float((rig.global_position - aircraft.global_position).normalized().dot(nose)).is_less(-0.95)


func test_a_look_to_the_side_keeps_the_horizon_level_in_a_climb() -> void:
	var rig: CameraRig = _open()
	rig.look = Vector2(90.0, 0.0)
	_fly(rig, Vector3(20.0, 0.0, 0.0))
	assert_float(rig.global_basis.x.y).is_equal_approx(0.0, 0.01)
	assert_float(-rig.global_basis.z.x).is_greater(0.95)


func test_the_pilot_turns_the_head_and_the_eye_stays() -> void:
	var rig: CameraRig = _open(FlightView.PILOT)
	_fly(rig, Vector3.ZERO)
	var eye: Vector3 = rig.global_position
	rig.look = Vector2(-90.0, 0.0)
	_fly(rig, Vector3.ZERO)
	assert_vector(rig.global_position).is_equal_approx(eye, Vector3.ONE * 0.01)
	assert_float(-rig.global_basis.z.x).is_less(-0.99)


func test_the_look_keys_turn_the_right_way() -> void:
	assert_vector(CameraHands.by_keys()).is_equal(Vector2.ZERO)
	Input.action_press(InputActions.LOOK_RIGHT)
	assert_vector(CameraHands.by_keys()).is_equal(Vector2(90.0, 0.0))
	Input.action_press(InputActions.LOOK_BACK)
	assert_vector(CameraHands.by_keys()).is_equal(Vector2(135.0, 0.0))
	Input.action_release(InputActions.LOOK_RIGHT)
	assert_vector(CameraHands.by_keys()).is_equal(Vector2(180.0, 0.0))


func test_the_mouse_turns_the_view_instead_of_the_aircraft() -> void:
	var rig: CameraRig = _open()
	var hands: CameraHands = _sandbox.get_node(^"SandboxMenu").get_node(^"CameraHands")
	assert_bool(CameraHands.has_mouse()).is_false()
	Input.action_press(InputActions.LOOK)
	assert_bool(CameraHands.has_mouse()).is_true()
	hands._process(FRAME)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(200.0, 40.0)
	hands._input(motion)
	hands._process(FRAME)
	assert_vector(rig.look).is_equal_approx(Vector2(50.0, -10.0), Vector2.ONE * 0.01)
	Input.action_release(InputActions.LOOK)
	hands._process(FRAME)
	assert_vector(rig.look).is_equal(Vector2.ZERO)


func test_no_gunsight_while_looking_back_and_no_message_on_the_aircraft() -> void:
	var rig: CameraRig = _open()
	var hud: MissionHud = _sandbox.get_node(^"MissionHud")
	_fly(rig, Vector3.ZERO)
	hud.gunsight._update_state(FRAME)
	assert_bool(hud.gunsight.is_active).is_true()
	rig.look = Vector2(180.0, 0.0)
	_fly(rig, Vector3.ZERO)
	hud.gunsight._update_state(FRAME)
	assert_bool(hud.gunsight.is_active).is_false()
	hud.show_message(ShowMessageActionDef.new())
	await await_idle_frame()
	await await_idle_frame()
	var box: Rect2 = hud.radio_box().get_global_rect()
	assert_float(box.end.y).is_less(hud.get_viewport().get_visible_rect().size.y * 0.42)
	assert_bool(box.intersects(hud.objective_tracker().text_rect())).is_false()


func test_in_a_roll_the_picture_looks_along_the_path_and_not_along_the_nose() -> void:
	var rig: CameraRig = _open()
	var aircraft: Aircraft = _sandbox.aircraft
	_fly(rig, Vector3.ZERO)
	var pitch: float = rig.camera.global_rotation_degrees.x
	var path: Vector3 = aircraft.flight.airframe.air_over_ground(aircraft.flight)
	var course: float = rad_to_deg(atan2(path.x, -path.z))
	aircraft.flight.airframe.roll_rate = 130.0
	# The nose is 10 degrees above the path and 8 degrees beside it.
	_fly(rig, Vector3(10.0, course + 8.0, 120.0))
	var turned: float = wrapf(-rig.camera.global_rotation_degrees.y - course, -180.0, 180.0)
	assert_float(rig.camera.global_rotation_degrees.x).is_equal_approx(pitch, 1.0)
	assert_float(turned).is_equal_approx(0.0, 1.0)
	aircraft.flight.airframe.roll_rate = 0.0
	_fly(rig, Vector3(10.0, course + 8.0, 0.0), 6.0)
	# In a climb the camera looks further up than the nose (M8-107).
	var share: float = CameraRig.slope_share(Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(10.0)), Vector3.UP)
	var further: float = (CameraRig.CHASE_PITCH_DEG - CameraRig.CLIMB_ANGLES.y) * share
	assert_float(further).is_greater(4.0)
	assert_float(rig.camera.global_rotation_degrees.x).is_equal_approx(pitch + 10.0 + further, 1.0)
