# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## End-to-end screen flow probe (M3-07 acceptance): Main Menu → Campaign map (M5-04) → Briefing →
## Hangar (M4-03) → Mission → (pause, resume) → Results → Campaign map, driven only by injected
## input events, once per device (later passes start on the campaign map):
## keyboard (Enter / Esc), gamepad (A / Start) and touch (taps on the focused button; pause via
## the Android back request, because touch has no pause key). Runs the real scenes through
## SceneRouter from the boot scene. The mission is ended by completing its primary objective via
## the director's command method once pause/resume has been checked. An act-complete screen on the
## map (after an act finale) is closed with its Continue button first.
## Run: godot --headless --path . res://tools/probe_mission_flow.tscn
## Env: PROBE_DEVICES (comma list, default "keyboard,gamepad,touch"), PROBE_STEP_TIMEOUT_S (20).
## Prints one JSON line per device pass and a summary; exit 1 on any failed step.
extends Node

enum Step { MENU, MAP, MAP_FLY, BRIEFING, HANGAR, MISSION, PAUSED, RESUMED, RESULTS, BACK_IN_MAP }

const BOOT: String = "res://src/ui/boot/boot.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const CAMPAIGN_MAP: String = "res://src/ui/campaign/campaign_map.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const HANGAR: String = "res://src/ui/mission/hangar.tscn"
const MISSION: String = "res://src/mission/mission_sandbox.tscn"
const STEP_NAMES: PackedStringArray = [
	"menu", "map", "map_fly", "briefing", "hangar", "mission", "paused", "resumed", "results", "map_again"
]

var _devices: PackedStringArray = ["keyboard", "gamepad", "touch"]
var _device_index: int = 0
var _step: Step = Step.MENU
var _step_time: float = 0.0
var _timeout: float = 20.0
var _acted: bool = false
var _log: Array[String] = []
var _failed: bool = false
var _passes: Array[Dictionary] = []
var _frames_waited: int = 0


func _ready() -> void:
	if OS.has_environment("PROBE_DEVICES"):
		_devices = OS.get_environment("PROBE_DEVICES").split(",", false)
	if OS.has_environment("PROBE_STEP_TIMEOUT_S"):
		_timeout = OS.get_environment("PROBE_STEP_TIMEOUT_S").to_float()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Survive scene changes: live under the root, next to the current scene.
	_start.call_deferred()


func _start() -> void:
	# This node is the main scene; change_scene_to_file() frees the current scene, so hand that
	# role to a throwaway placeholder first and keep the probe alive under the root.
	var placeholder: Node = Node.new()
	placeholder.name = "ProbePlaceholder"
	get_tree().root.add_child(placeholder)
	get_tree().current_scene = placeholder
	get_tree().change_scene_to_file(BOOT)


func _process(delta: float) -> void:
	if _device_index >= _devices.size():
		return
	_step_time += delta
	if _step_time > _timeout:
		var current: Node = get_tree().current_scene
		var focus: Control = get_viewport().gui_get_focus_owner()
		_fail(
			(
				"timeout in step %s (scene %s, focus %s)"
				% [
					STEP_NAMES[_step],
					current.scene_file_path if current != null else "-",
					focus.get_path() if focus != null else "-",
				]
			)
		)
		return
	var scene: Node = get_tree().current_scene
	if scene == null or SceneRouter.is_loading():
		return
	match _step:
		Step.MENU:
			_on_menu(scene)
		Step.MAP:
			_on_map(scene)
		Step.MAP_FLY:
			_on_map_fly(scene)
		Step.BRIEFING:
			_on_briefing(scene)
		Step.HANGAR:
			_on_hangar(scene)
		Step.MISSION:
			_on_mission(scene)
		Step.PAUSED:
			_on_paused(scene)
		Step.RESUMED:
			_on_resumed(scene)
		Step.RESULTS:
			_on_results(scene)
		Step.BACK_IN_MAP:
			_on_back_in_map(scene)


func _on_menu(scene: Node) -> void:
	if scene.scene_file_path != MAIN_MENU or _acted:
		return
	var menu: MainMenu = scene as MainMenu
	# Continue when a slot was played before; else Campaign, then the first free slot.
	var button: Button = scene.get_node(^"%ContinueButton")
	if not button.visible:
		button = scene.get_node(^"%CampaignButton")
		if menu.slot_picker.visible:
			button = get_viewport().gui_get_focus_owner() as Button
			var asks_side: bool = not menu.slot_picker.side_buttons.is_empty()
			var choices: Array[Button] = menu.slot_picker.side_buttons if asks_side else menu.slot_picker.buttons
			if button == null or not choices.has(button) or _wait_frames(5):
				return
			_activate(button)
			if asks_side:
				_next(Step.MAP)
			else:
				_frames_waited = 0
			return
	if not button.has_focus() or _wait_frames(5):
		return
	_activate(button)
	if button.name != "CampaignButton":
		_next(Step.MAP)
	else:
		_frames_waited = 0


## The next mission's node has focus; pressing it moves focus to Fly.
func _on_map(scene: Node) -> void:
	if scene.scene_file_path != CAMPAIGN_MAP:
		return
	var map: CampaignMap = scene as CampaignMap
	if map.act_complete != null:
		# Act finale completed (M5-08): the act-complete screen has focus on Continue; close it.
		var cont: Button = map.act_complete.continue_button
		if cont.has_focus() and not _wait_frames(5):
			_log.append("act complete: %d" % map.act_complete.act.number)
			_activate(cont)
		return
	var node: Button = map.view.buttons.get(map.selected)
	if node == null or not node.has_focus() or _wait_frames(5):
		return
	_log.append("mission: %s" % map.selected)
	_activate(node)
	_next(Step.MAP_FLY)


func _on_map_fly(scene: Node) -> void:
	var map: CampaignMap = scene as CampaignMap
	if map == null or not map.fly_button.has_focus() or _wait_frames(5):
		return
	_activate(map.fly_button)
	_next(Step.BRIEFING)


func _on_briefing(scene: Node) -> void:
	if scene.scene_file_path != BRIEFING:
		return
	var briefing: BriefingScreen = scene as BriefingScreen
	if not briefing.start_button.has_focus() or _wait_frames(5):
		return
	_activate(briefing.start_button)
	_next(Step.HANGAR)


func _on_hangar(scene: Node) -> void:
	if scene.scene_file_path != HANGAR:
		return
	var hangar: HangarScreen = scene as HangarScreen
	if not hangar.launch_button.has_focus() or _wait_frames(5):
		return
	_activate(hangar.launch_button)
	_next(Step.MISSION)


func _on_mission(scene: Node) -> void:
	if scene.scene_file_path != MISSION:
		return
	var controller: MissionController = scene.get_node(^"MissionController")
	if not controller.is_running() or controller.director.time_s < 1.0:
		return
	_pause_input(scene)
	_next(Step.PAUSED)


func _on_paused(scene: Node) -> void:
	var pause: PauseMenu = scene.get_node(^"PauseMenu")
	if not pause.is_open() or not GameClock.is_paused() or not pause.resume_button.has_focus():
		return
	if _wait_frames(5):
		return
	_activate(pause.resume_button)
	_next(Step.RESUMED)


func _on_resumed(scene: Node) -> void:
	var pause: PauseMenu = scene.get_node(^"PauseMenu")
	if pause.is_open() or GameClock.is_paused():
		return
	var controller: MissionController = scene.get_node(^"MissionController")
	var primary: ObjectiveDef = controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY)[0]
	controller.director.set_objective_state(primary.id, ObjectiveDef.State.COMPLETED)
	_next(Step.RESULTS)


func _on_results(scene: Node) -> void:
	var results: ResultsScreen = scene.get_node(^"ResultsScreen")
	if not results.is_showing() or not results.continue_button.has_focus() or _wait_frames(5):
		return
	_log.append("result: %s" % " | ".join(results.lines))
	_activate(results.continue_button)
	_next(Step.BACK_IN_MAP)


func _on_back_in_map(scene: Node) -> void:
	if scene.scene_file_path != CAMPAIGN_MAP:
		return
	var report: Dictionary = {"device": _devices[_device_index], "ok": true, "steps": _log}
	print(JSON.stringify(report))
	_passes.append(report)
	_device_index += 1
	_log = []
	_step = Step.MAP
	_step_time = 0.0
	_acted = false
	if _device_index >= _devices.size():
		_finish()


## True while still waiting `frames` frames in the current step (containers settle, focus moves).
func _wait_frames(frames: int) -> bool:
	_frames_waited += 1
	return _frames_waited < frames


func _next(step: Step) -> void:
	_log.append("%s ok (%.1fs)" % [STEP_NAMES[_step], _step_time])
	_step = step
	_step_time = 0.0
	_frames_waited = 0


func _device() -> String:
	return _devices[_device_index]


## Presses the focused button with the current device.
func _activate(button: Button) -> void:
	match _device():
		"keyboard":
			_key(KEY_ENTER)
		"gamepad":
			_joy(JOY_BUTTON_A)
		_:
			_tap(button)


func _pause_input(scene: Node) -> void:
	match _device():
		"keyboard":
			_key(KEY_ESCAPE)
		"gamepad":
			_joy(JOY_BUTTON_START)
		_:
			# Touch players use the on-screen pause button or the Android back button.
			scene.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _joy(button_index: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventJoypadButton = InputEventJoypadButton.new()
		ev.button_index = button_index
		ev.pressed = pressed
		ev.device = 0
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _tap(control: Control) -> void:
	# Control rect (canvas units) -> window pixels (stretch transform of the root viewport).
	var at: Vector2 = control.get_global_rect().get_center()
	var screen: Vector2 = get_tree().root.get_final_transform() * at
	for pressed: bool in [true, false]:
		var ev: InputEventScreenTouch = InputEventScreenTouch.new()
		ev.index = 0
		ev.position = screen
		ev.pressed = pressed
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _fail(message: String) -> void:
	_failed = true
	var report: Dictionary = {"device": _device(), "ok": false, "error": message, "steps": _log}
	print(JSON.stringify(report))
	_passes.append(report)
	_finish()


func _finish() -> void:
	set_process(false)
	var ok: int = 0
	for p: Dictionary in _passes:
		if p["ok"]:
			ok += 1
	print("mission flow: %d/%d device passes ok" % [ok, _devices.size()])
	GameClock.set_paused(false)
	get_tree().quit(0 if not _failed and ok == _devices.size() else 1)
