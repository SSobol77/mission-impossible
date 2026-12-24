# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Screenshots of the flight controls and the HUD in a running mission (M8-19), for review against the owner's picture:
##   CAPTURE_LOCALE=pl CAPTURE_DIR=/tmp/hud xvfb-run -a -s "-screen 0 2340x1080x24" godot --rendering-driver opengl3 \
##     --resolution 2340x1080 --path . res://tools/capture_flight_hud.tscn -- --touch
## Without `--touch` the desktop version is shown. Env: CAPTURE_MISSION (default M00), CAPTURE_LOCALE (en),
## CAPTURE_DIR (/tmp/hud), CAPTURE_LABEL (file name prefix), CAPTURE_DP (landscape screen height in dp, 411),
## CAPTURE_HOLD=1 holds the stick to the left, fires and opens the throttle for the second picture.
## CAPTURE_CUTOUT=41 puts a camera hole into a strip of that many window pixels at the left edge.
## Pictures: <label>_rest.png and, with CAPTURE_HOLD, <label>_hold.png.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSION: String = "res://content/missions/m00/mission.tres"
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
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	add_child(_sandbox)
	if TouchControls.touch_mode_requested():
		InputDevice.active = InputDevice.Kind.TOUCH


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == REST_FRAMES:
		_save("rest")
		if OS.get_environment("CAPTURE_HOLD") != "1":
			get_tree().quit()
			return
		_hold()
	elif _frames == REST_FRAMES + HOLD_FRAMES:
		_save("hold")
		get_tree().quit()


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
