# SPDX-License-Identifier: GPL-2.0-only
## In-mission pause menu (M3-07): Resume, Restart, Settings, Quit (with confirmation).
## Opened by the pause action (Esc / gamepad Start), the touch pause button (via SandboxMenu), the
## Android back button, and automatically when the app loses the foreground (M6-07). While open the
## tree is paused through `GameClock`; this layer keeps processing. Back / Esc / gamepad B: leave a
## sub-panel, else resume.
class_name PauseMenu
extends CanvasLayer

## Emitted before every scene change (tests and probes follow the flow through it).
signal navigation_requested(path: String)
signal opened
signal closed

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const LAYER: int = 50

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
## False once the results screen took over.
var enabled: bool = true
var resume_button: Button
var restart_button: Button
var settings_button: Button
var quit_button: Button
var confirm_yes: Button
var confirm_no: Button
var settings_back: Button

var _main: Control
var _settings: Control
var _confirm: Control


func _ready() -> void:
	InputActions.install()
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_show_panel(null)


func is_open() -> bool:
	return _main.visible or _settings.visible or _confirm.visible


func open() -> void:
	if not enabled or is_open():
		return
	GameClock.set_paused(true)
	_show_panel(_main)
	resume_button.grab_focus()
	opened.emit()


func resume() -> void:
	if not is_open():
		return
	_show_panel(null)
	GameClock.set_paused(false)
	closed.emit()


func restart() -> void:
	_show_panel(null)
	GameClock.set_paused(false)
	_go(get_parent().scene_file_path, SceneRouter.current_params)


func open_settings() -> void:
	_show_panel(_settings)
	settings_back.grab_focus()


func ask_quit() -> void:
	_show_panel(_confirm)
	confirm_no.grab_focus()


## Ends the mission as aborted and returns to the main menu.
func quit_mission() -> void:
	_show_panel(null)
	GameClock.set_paused(false)
	var controller: MissionController = get_parent().get_node_or_null(^"MissionController") as MissionController
	if controller != null and controller.is_running():
		controller.director.abort()
	_go(CampaignMap.exit_path(SceneRouter.current_params), CampaignMap.exit_params(SceneRouter.current_params))


## Back: sub-panel -> main panel; main panel -> resume; closed -> open.
func back() -> void:
	if _settings.visible or _confirm.visible:
		_show_panel(_main)
		resume_button.grab_focus()
	elif _main.visible:
		resume()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and enabled:
		back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		auto_pause()


## Mobile lifecycle (M6-07): the app left the foreground (incoming call, app switch, notification
## shade, desktop window lost focus). The mission state stays in memory and the player comes back
## to this menu, never straight into combat.
func auto_pause() -> void:
	if not enabled or is_open() or GameClock.is_paused():
		return
	open()


func _show_panel(panel: Control) -> void:
	for p: Control in [_main, _settings, _confirm]:
		p.visible = p == panel


func _build() -> void:
	var main_box: VBoxContainer = UiKit.centered_panel(self, "Main")
	_main = get_node(^"Main")
	main_box.add_child(UiKit.label(tr("PAUSE_TITLE"), UiTheme.HEADING))
	resume_button = UiKit.button(tr("PAUSE_RESUME"), resume)
	restart_button = UiKit.button(tr("PAUSE_RESTART"), restart)
	settings_button = UiKit.button(tr("MENU_SETTINGS"), open_settings)
	quit_button = UiKit.button(tr("PAUSE_QUIT"), ask_quit)
	for b: Button in [resume_button, restart_button, settings_button, quit_button]:
		main_box.add_child(b)
	UiKit.focus_chain([resume_button, restart_button, settings_button, quit_button])
	var settings_box: VBoxContainer = UiKit.centered_panel(self, "Settings")
	_settings = get_node(^"Settings")
	settings_box.add_child(UiKit.label(tr("MENU_SETTINGS"), UiTheme.HEADING))
	var toggles: Array[Button] = []
	for entry: Array in [
		[&"controls", &"aim_assist", "Aim assist"],
		[&"controls", &"auto_fire", "Auto fire"],
		[&"accessibility", &"reduce_shake", "Reduce screen shake"],
		[&"accessibility", &"reduce_flashes", "Reduce flashes"],
	]:
		var section: StringName = entry[0]
		var key: StringName = entry[1]
		var text: String = entry[2]
		var toggle: CheckButton = _toggle(section, key, text)
		settings_box.add_child(toggle)
		toggles.append(toggle)
	settings_box.add_child(UiKit.label(tr("PAUSE_VOLUME")))
	var volume: HSlider = HSlider.new()
	volume.name = "MasterVolume"
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.custom_minimum_size = Vector2(400, UiKit.TOUCH_TARGET)
	var master: float = Settings.get_value(&"audio", &"master")
	volume.value = master
	volume.value_changed.connect(func(v: float) -> void: Settings.set_value(&"audio", &"master", v))
	settings_box.add_child(volume)
	settings_back = UiKit.button(tr("UI_BACK"), back, UiSounds.BACK)
	settings_box.add_child(settings_back)
	toggles.append(settings_back)
	UiKit.focus_chain(toggles)
	var confirm_box: VBoxContainer = UiKit.centered_panel(self, "Confirm")
	_confirm = get_node(^"Confirm")
	confirm_box.add_child(UiKit.label(tr("PAUSE_CONFIRM")))
	confirm_yes = UiKit.button(tr("PAUSE_CONFIRM_QUIT"), quit_mission)
	confirm_no = UiKit.button(tr("PAUSE_CANCEL"), back, UiSounds.BACK)
	confirm_box.add_child(confirm_yes)
	confirm_box.add_child(confirm_no)
	UiKit.focus_chain([confirm_no, confirm_yes])


func _toggle(section: StringName, key: StringName, text: String) -> CheckButton:
	var toggle: CheckButton = CheckButton.new()
	toggle.name = String(key)
	toggle.text = text
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.custom_minimum_size = Vector2(0, UiKit.TOUCH_TARGET)
	toggle.toggled.connect(func(_on: bool) -> void: UiSounds.play(UiSounds.TOGGLE))
	var on_now: bool = Settings.get_value(section, key)
	toggle.button_pressed = on_now
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_value(section, key, on))
	return toggle


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
