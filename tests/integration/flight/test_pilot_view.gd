# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Camera just above the cockpit (M8-90): its place on every airframe, that it moves as one piece with the aircraft, and
## where the view is offered.
extends GdUnitTestSuite

const MISSION: String = "res://src/mission/mission_sandbox.tscn"
const FOLDER: String = "res://content/aircraft/"
## Clear air wanted below the eye (m).
const CLEARANCE: float = 0.3

var _sandbox: FlightSandbox


func before_test() -> void:
	SceneRouter.current_params = {}
	SlimBuild.forces_new_flight = true


func after_test() -> void:
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)
	SlimBuild.forces_new_flight = false


func _open() -> CameraRig:
	Settings.set_value(&"controls", &"flight_view", FlightView.PILOT)
	_sandbox = (load(MISSION) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	return _sandbox.camera_rig


static func _pilots() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for file: String in DirAccess.get_files_at(FOLDER):
		var def: AircraftDef = load(FOLDER + file.trim_suffix(".remap")) as AircraftDef
		if def != null and def.airframe != null:
			out.append(def)
	return out


## Distance from `from` along `way` to the skin of `model`, or INF.
static func _skin(model: Node3D, from: Vector3, way: Vector3) -> float:
	var nearest: float = INF
	for part: MeshInstance3D in AircraftVisual.mesh_instances(model):
		if String(part.name).begins_with("Propeller"):
			continue
		var into: Transform3D = part.global_transform.affine_inverse()
		var hit: Dictionary = part.mesh.generate_triangle_mesh().intersect_ray(into * from, into.basis * way)
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			nearest = minf(nearest, from.distance_to(part.global_transform * at))
	return nearest


func test_the_eye_of_every_aircraft_is_free_and_looks_over_the_nose() -> void:
	var pilots: Array[AircraftDef] = _pilots()
	assert_int(pilots.size()).is_equal(30)
	for def: AircraftDef in pilots:
		var model: Node3D = auto_free(def.model_scene.instantiate())
		add_child(model)
		var eye: Vector3 = def.airframe.pilot_view
		var below: float = _skin(model, eye, Vector3.DOWN)
		assert_float(below).override_failure_message("%s: %.2f m above the skin" % [def.id, below]).is_between(
			CLEARANCE, 2.0
		)
		for down: float in [0.0, 5.0, 10.0]:
			var way: Vector3 = Vector3.FORWARD.rotated(Vector3.LEFT, deg_to_rad(down))
			var ahead: float = _skin(model, eye, way)
			(
				assert_bool(is_inf(ahead))
				. override_failure_message("%s: skin %.1f m ahead, %.0f degrees down" % [def.id, ahead, down])
				. is_true()
			)
		var nose_shown: bool = false
		for down: int in range(10, 28):
			nose_shown = (
				nose_shown or is_finite(_skin(model, eye, Vector3.FORWARD.rotated(Vector3.LEFT, deg_to_rad(down))))
			)
		assert_bool(nose_shown).override_failure_message("%s: nothing of the aircraft in view" % def.id).is_true()


func test_the_camera_is_one_piece_with_the_aircraft_in_every_attitude() -> void:
	var rig: CameraRig = _open()
	rig.set_process(false)
	var aircraft: Aircraft = _sandbox.aircraft
	aircraft.set_physics_process(false)
	aircraft.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var eye: Vector3 = HomeSide.look(aircraft.definition).airframe.pilot_view
	rig.snap()
	for attitude: Vector3 in [Vector3.ZERO, Vector3(0, 0, 80), Vector3(85, 40, 0), Vector3(-30, 200, 180)]:
		var body: Basis = Aircraft.basis_for(attitude.y, attitude.x, attitude.z)
		aircraft.global_transform = Transform3D(body, Vector3(100.0, 500.0, -50.0))
		rig._process(1.0 / 60.0)
		assert_vector(rig.global_position).is_equal_approx(aircraft.global_transform * eye, Vector3.ONE * 0.02)
		assert_float(rig.global_basis.x.angle_to(body.x)).is_less(0.002)
		assert_float(rig.global_basis.z.angle_to(body.z)).is_less(0.002)


func test_the_view_glides_in_and_a_lost_aircraft_is_seen_from_behind() -> void:
	var rig: CameraRig = _open()
	var usual: float = rig._usual_fov
	rig.set_view(CameraRig.View.BEHIND, true)
	rig.set_view(CameraRig.View.PILOT)
	assert_float(rig.pilot_blend).is_equal(0.0)
	rig._process(rig.view_change_time / 2.0)
	assert_float(rig.pilot_blend).is_equal_approx(0.5, 0.01)
	rig._process(rig.view_change_time)
	assert_float(rig.pilot_blend).is_equal(1.0)
	var flash: MeshInstance3D = _sandbox.aircraft._muzzle_flash
	assert_float((flash.mesh as QuadMesh).size.x).is_less(_sandbox.aircraft._flash_size.x * 0.5)
	assert_float(rig.camera.fov).is_greater(usual + CameraRig.PILOT_FOV - 1.0)
	_sandbox.aircraft.health.apply_damage(DamageInfo.new(1.0e6))
	assert_bool(_sandbox.aircraft.is_destroyed()).is_true()
	rig._process(rig.view_change_time)
	assert_float(rig.pilot_blend).is_equal(0.0)
	assert_vector((flash.mesh as QuadMesh).size).is_equal_approx(_sandbox.aircraft._flash_size, Vector2.ONE * 0.001)
	assert_int(rig.view).is_equal(CameraRig.View.PILOT)


func test_the_key_goes_through_three_views_in_the_slim_version_only() -> void:
	assert_array(FlightView.offered()).is_equal([FlightView.BEHIND, FlightView.ABOVE, FlightView.PILOT])
	assert_str(FlightView.next(CameraRig.View.BEHIND)).is_equal("above")
	assert_str(FlightView.next(CameraRig.View.ABOVE)).is_equal("pilot")
	assert_str(FlightView.next(CameraRig.View.PILOT)).is_equal("behind")
	assert_int(FlightView.resolve(FlightView.PILOT)).is_equal(CameraRig.View.PILOT)
	SlimBuild.forces_new_flight = false
	assert_str(FlightView.next(CameraRig.View.ABOVE)).is_equal("behind")
	assert_int(FlightView.resolve(FlightView.PILOT)).is_equal(CameraRig.View.BEHIND)


func test_the_instruments_look_ahead_and_the_switch_names_the_view() -> void:
	TranslationServer.set_locale("en")
	_open()
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	assert_bool(menu.looks_ahead()).is_true()
	var hud: MissionHud = _sandbox.get_node(^"MissionHud")
	assert_bool(hud.gunsight.at_target).is_true()
	assert_str(hud.tr(PilotSwitches.VIEW_TEXTS[FlightView.chosen()])).is_equal("COCKPIT")
