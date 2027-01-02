# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## In-mission pause menu (M3-07, look of M8-17): Resume, Restart, Settings, Quit (with confirmation).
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
const BACK_WIDTH: float = 361.0

## False in tests: scene changes are only reported via `navigation_requested`.
var navigate: bool = true
## False once the results screen took over.
var enabled: bool = true
var resume_button: Button
var restart_button: Button
var settings_button: Button
## Packs the flight log and shows its folder (M8-105); only where one is written.
var log_button: Button
var quit_button: Button
var confirm_yes: Button
var confirm_no: Button
var settings_back: Button

var _compact: bool = false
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
	resume_button.grab_focus(true)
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
	settings_back.grab_focus(true)


## The log up to now as one packed file, ready to be sent to whoever looks for a fault.
func show_log() -> void:
	var recorder: FlightRecorder = get_tree().get_first_node_in_group(FlightRecorder.GROUP) as FlightRecorder
	if recorder != null:
		recorder.finish()
	DirAccess.make_dir_recursive_absolute(FlightRecorder.folder())
	OS.shell_show_in_file_manager(FlightRecorder.folder(), true)


func ask_quit() -> void:
	_show_panel(_confirm)
	confirm_no.grab_focus(true)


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
		resume_button.grab_focus(true)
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
	_compact = UiScreenTheme.is_compact(get_viewport().get_visible_rect().size)
	_build_main()
	_build_settings()
	_build_confirm()


## Window with a dimmed background; `panel_name` names the background, which is shown and hidden.
func _window(panel_name: String, title: String, content: Control) -> MenuWindow:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = panel_name
	backdrop.color = UiTheme.BATTLE_BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var window: MenuWindow = MenuWindow.new(MenuWindow.Style.DIALOG, _compact)
	window.set_title(title)
	window.set_content(content)
	backdrop.add_child(window)
	return window


func _column() -> VBoxContainer:
	return UiKit.vbox(UiScreenTheme.small(UiDialogTheme.COLUMN, _compact))


func _build_main() -> void:
	var column: VBoxContainer = _column()
	resume_button = DialogButton.make("PAUSE_RESUME", resume, UiSounds.TAP, UiDialogTheme.GOLD_ROW, "play", "forward")
	restart_button = DialogButton.make("PAUSE_RESTART", restart, UiSounds.TAP, UiDialogTheme.STEEL_ROW, "restart")
	settings_button = DialogButton.make("MENU_SETTINGS", open_settings, UiSounds.TAP, UiDialogTheme.STEEL_ROW, "gear")
	log_button = DialogButton.make("PAUSE_FLIGHT_LOG", show_log, UiSounds.TAP, UiDialogTheme.STEEL_ROW, "clipboard")
	log_button.visible = SlimBuild.has_new_flight()
	quit_button = DialogButton.make("PAUSE_QUIT", ask_quit, UiSounds.TAP, UiDialogTheme.DANGER_ROW, "leave", "warning")
	var buttons: Array[Button] = [resume_button, restart_button, settings_button, log_button, quit_button]
	for button: Button in buttons:
		column.add_child(button)
	var window: MenuWindow = _window("Main", "PAUSE_TITLE", column)
	window.set_tab("PAUSE_SUBTITLE")
	_main = get_node(^"Main")


func _build_settings() -> void:
	var column: VBoxContainer = _column()
	for entry: Array in [
		[&"controls", &"aim_assist", "SET_AIM_ASSIST"],
		[&"controls", &"auto_fire", "SET_AUTO_FIRE"],
		[&"controls", &"ground_assist", "SET_GROUND_ASSIST"],
		[&"controls", &"mouse_flight", "SET_MOUSE_FLIGHT"],
		[&"accessibility", &"reduce_shake", "SET_REDUCE_SHAKE"],
		[&"accessibility", &"reduce_flashes", "SET_REDUCE_FLASHES"],
	]:
		var section: StringName = entry[0]
		var key: StringName = entry[1]
		var text: String = entry[2]
		var toggle: SwitchButton = _toggle(section, key, text)
		column.add_child(toggle)
	column.move_child(_add_assist(column), 0)
	for aid: String in ["flight_assist", "ground_assist"]:
		(column.get_node(aid) as Control).visible = SlimBuild.has_flight_aids()
	# The switch for the mouse, in reach during a flight (M8-109).
	(column.get_node(^"mouse_flight") as Control).visible = SlimBuild.has_new_flight()
	var volume: TickSlider = _volume_slider()
	column.add_child(_volume_box(volume))
	settings_back = DialogButton.make("UI_BACK", back, UiSounds.BACK, UiDialogTheme.STEEL_ROW, "back")
	settings_back.custom_minimum_size.x = BACK_WIDTH
	var window: MenuWindow = _window("Settings", "MENU_SETTINGS", column)
	window.set_tab("PAUSE_SETTINGS_SUBTITLE")
	# Back stands on the lower edge of the frame.
	window.foot = 4.0
	window.actions.add_child(settings_back)
	_settings = get_node(^"Settings")


func _build_confirm() -> void:
	var text: Label = UiScreenTheme.label("PAUSE_CONFIRM", UiScreenTheme.small(UiDialogTheme.TEXT, _compact))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box: PanelContainer = PanelContainer.new()
	box.theme_type_variation = UiScreenTheme.small(UiDialogTheme.STATS_BOX, _compact)
	box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	box.add_child(text)
	confirm_no = DialogButton.make("PAUSE_CANCEL", back, UiSounds.BACK, UiDialogTheme.STEEL_ROW, "back")
	confirm_yes = DialogButton.make("PAUSE_CONFIRM_QUIT", quit_mission, UiSounds.TAP, UiDialogTheme.DANGER_ROW, "leave")
	var window: MenuWindow = _window("Confirm", "PAUSE_QUIT", box)
	window.title_width = MenuWindow.LONG_TITLE_WIDTH
	for button: Button in [confirm_no, confirm_yes]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		window.actions.add_child(button)
	_confirm = get_node(^"Confirm")


func _volume_slider() -> TickSlider:
	var volume: TickSlider = TickSlider.new()
	volume.name = "MasterVolume"
	volume.ticks = 23
	volume.major_every = 4
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	var master: float = Settings.get_value(&"audio", &"master")
	volume.value = master
	volume.value_changed.connect(func(v: float) -> void: Settings.set_value(&"audio", &"master", v))
	return volume


func _volume_box(volume: TickSlider) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.theme_type_variation = UiScreenTheme.small(UiDialogTheme.BOX, _compact)
	box.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var lines: VBoxContainer = UiKit.vbox(UiDialogTheme.VOLUME)
	lines.add_child(UiKit.label("PAUSE_VOLUME", UiScreenTheme.small(UiDialogTheme.TEXT, _compact)))
	var row: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	var speaker: Texture2D = UiScreenTheme.picture("icon_speaker")
	row.add_child(UiScreenTheme.image(speaker, speaker.get_size() * UiDialogTheme.SCALE))
	volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(volume)
	lines.add_child(row)
	box.add_child(lines)
	return box


## The flight assistant is a choice of three in the settings; here it is on or off.
func _add_assist(column: VBoxContainer) -> SwitchButton:
	var with_touch: bool = TouchControls.touch_mode_requested()
	var toggle: SwitchButton = SwitchButton.make("SET_FLIGHT_ASSIST", UiDialogTheme.SWITCH)
	toggle.name = "flight_assist"
	toggle.button_pressed = FlightAssist.is_on(with_touch)
	toggle.toggled.connect(
		func(on: bool) -> void:
			UiSounds.play(UiSounds.TOGGLE)
			if on != FlightAssist.is_on(with_touch):
				FlightAssist.toggle(with_touch)
	)
	opened.connect(func() -> void: toggle.set_pressed_no_signal(FlightAssist.is_on(with_touch)))
	column.add_child(toggle)
	return toggle


func _toggle(section: StringName, key: StringName, text: String) -> SwitchButton:
	var toggle: SwitchButton = SwitchButton.make(text, UiDialogTheme.SWITCH)
	toggle.name = String(key)
	var on_now: bool = Settings.get_value(section, key)
	toggle.button_pressed = on_now
	toggle.toggled.connect(func(_on: bool) -> void: UiSounds.play(UiSounds.TOGGLE))
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_value(section, key, on))
	return toggle


## Scene change through SceneRouter; `navigate = false` only reports it (tests).
func _go(path: String, params: Dictionary = {}) -> void:
	navigation_requested.emit(path)
	if navigate:
		SceneRouter.goto(path, params)
