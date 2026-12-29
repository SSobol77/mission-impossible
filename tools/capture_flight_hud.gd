# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Screenshots of the flight controls and the HUD in a running mission (M8-19), for review against the owner's picture:
##   CAPTURE_LOCALE=pl CAPTURE_DIR=/tmp/hud xvfb-run -a -s "-screen 0 2340x1080x24" godot --rendering-driver opengl3 \
##     --resolution 2340x1080 --path . res://tools/capture_flight_hud.tscn -- --touch
## Without `--touch` the desktop version is shown. Env: CAPTURE_MISSION (default M00), CAPTURE_LOCALE (en),
## CAPTURE_DIR (/tmp/hud), CAPTURE_LABEL (file name prefix), CAPTURE_DP (landscape screen height in dp, 411),
## CAPTURE_HOLD=1 holds the stick to the left, fires and opens the throttle for the second picture.
## CAPTURE_CUTOUT=41 puts a camera hole into a strip of that many window pixels at the left edge.
## CAPTURE_AIRCRAFT=blue_bomber_t1 flies that aircraft. CAPTURE_STEP=drone|aa_gun jumps to that step of the tutorial;
## CAPTURE_FROM=0,400 places the aircraft that many metres east and south of its target, CAPTURE_HEADING=0 turns it.
## CAPTURE_VIEW=above|behind sets the camera. CAPTURE_PHOTO=300 places it so many metres south
## of the first place to photograph.
## Pictures: <label>_rest.png and, with CAPTURE_HOLD, <label>_hold.png.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSION: String = "res://content/missions/m00/mission.tres"
const STEP_FRAME: int = 20
const PLACE_FRAME: int = 60
const REST_FRAMES: int = 90
const HOLD_FRAMES: int = 24

var _frames: int = 0
var _sandbox: FlightSandbox
var _label: String = "flight"
var _folder: String = "/tmp/hud"


func _ready() -> void:
	_label = _environment("CAPTURE_LABEL", _label)
	_folder = _environment("CAPTURE_DIR", _folder)
	DirAccess.make_dir_recursive_absolute(_folder)
	UiScale.emulate(_environment("CAPTURE_DP", "411").to_float())
	var strip: float = _environment("CAPTURE_CUTOUT", "0").to_float()
	if strip > 0.0:
		var middle: float = DisplayServer.window_get_size().y * 0.5
		SafeArea.simulate(Vector4(strip, 0.0, 0.0, 0.0), [Rect2(0.0, middle - strip * 0.5, strip, strip)])
	TranslationServer.set_locale(Localization.godot_locale(_environment("CAPTURE_LOCALE", "en")))
	SceneRouter.current_params = {MissionController.PARAMS_KEY: _environment("CAPTURE_MISSION", MISSION)}
	if OS.has_environment("CAPTURE_VIEW"):
		Settings.set_value(&"controls", &"flight_view", StringName(OS.get_environment("CAPTURE_VIEW")))
	var type: String = _environment("CAPTURE_AIRCRAFT", "")
	if type != "":
		SceneRouter.current_params[MissionController.AIRCRAFT_KEY] = "res://content/aircraft/%s.tres" % type
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	add_child(_sandbox)
	if TouchControls.touch_mode_requested():
		InputDevice.active = InputDevice.Kind.TOUCH


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == STEP_FRAME and OS.has_environment("CAPTURE_STEP"):
		_go_to_step(StringName(OS.get_environment("CAPTURE_STEP")))
	elif _frames == PLACE_FRAME and OS.has_environment("CAPTURE_STEP"):
		_place_at_target()
	if _frames == PLACE_FRAME and OS.has_environment("CAPTURE_PHOTO"):
		_place_at_photo_point(OS.get_environment("CAPTURE_PHOTO").to_float())
	if _frames == REST_FRAMES:
		_save("rest")
		if OS.get_environment("CAPTURE_HOLD") != "1":
			get_tree().quit()
			return
		_hold()
	elif _frames == REST_FRAMES + HOLD_FRAMES:
		_save("hold")
		get_tree().quit()


func _hud() -> MissionHud:
	return _sandbox.get_node(^"MissionHud")


func _go_to_step(id: StringName) -> void:
	for runtime: ObjectiveRuntime in _hud().director.objectives():
		var tutorial: TutorialDef = runtime.def as TutorialDef
		if tutorial == null:
			continue
		for i: int in tutorial.steps.size():
			if tutorial.steps[i].id == id:
				runtime.step_index = i
				runtime.step_started = false
				runtime.step_gap_left = 0.0


func _place_at_target() -> void:
	var targets: Array[Node3D] = _hud().contacts.objective_units
	if targets.is_empty():
		push_error("capture_flight_hud: this step has no target")
		return
	var at: Vector3 = HudContacts.unit_position(targets[0])
	var away: PackedStringArray = _environment("CAPTURE_FROM", "0,400").split(",")
	var from: Vector2 = Vector2(at.x + away[0].to_float(), at.z + away[1].to_float())
	_sandbox.aircraft.place(from, _environment("CAPTURE_HEADING", "0").to_float(), AltitudeBand.Band.MID)


func _place_at_photo_point(away: float) -> void:
	var contacts: HudContacts = _hud().contacts
	for id: StringName in contacts.objective_points:
		if contacts.point_kind(id) == HudContacts.Kind.PHOTO:
			_sandbox.aircraft.place(contacts.objective_points[id] + Vector2(0.0, away), 0.0, AltitudeBand.Band.MID)
			return


static func _environment(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback


func _save(what: String) -> void:
	var path: String = _folder.path_join("%s_%s.png" % [_label, what])
	var err: Error = get_viewport().get_texture().get_image().save_png(path)
	print("capture_flight_hud: %s %s" % [path, error_string(err)])


func _hold() -> void:
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	if menu.touch_controls == null:
		for action: StringName in [InputActions.STEER_LEFT, InputActions.FIRE_PRIMARY, InputActions.THROTTLE_UP]:
			Input.action_press(action)
		return
	var layout: TouchLayout = menu.touch_controls.layout
	_touch(0, layout.stick_center)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = layout.stick_center + Vector2(-layout.stick_radius * 0.8, 0.0)
	menu.touch_controls._input(drag)
	_touch(1, layout.centers[TouchLayout.TouchButton.FIRE])
	_touch(2, layout.lever_knob(1))


func _touch(index: int, at: Vector2) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = true
	(_sandbox.get_node(^"SandboxMenu") as SandboxMenu).touch_controls._input(event)
