# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Sandbox overlay: controls hint, touch controls in touch mode or the same controls as instruments on a computer
## (M8-19), return to the main menu on pause (or open the mission's PauseMenu when the scene has one).
## Lives in the UI layer because it reads input devices; it hands the chosen InputSource to the
## parent FlightSandbox.
class_name SandboxMenu
extends CanvasLayer

## Touch controls or instruments have been added.
signal controls_changed
## The camera looks from another place now (M8-21).
signal view_changed

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var touch_controls: TouchControls
## Instruments of a mission on a computer; null in touch mode and in the free-flight sandboxes.
var panel: TouchControls

var _sandbox: FlightSandbox

@onready var _hint: Label = $Hint


func _ready() -> void:
	_sandbox = get_parent() as FlightSandbox
	if _sandbox != null:
		if _sandbox.is_node_ready():
			_apply_view(true)
		else:
			_sandbox.ready.connect(_apply_view.bind(true), CONNECT_ONE_SHOT)
	Settings.settings_changed.connect(_on_setting_changed)
	if TouchControls.touch_mode_requested():
		enable_touch(not DisplayServer.is_touchscreen_available())
	elif _sandbox != null:
		add_child(FlightPointer.new(func() -> InputSource: return _sandbox.aircraft.input_source))


## Shows the touch controls and switches the sandbox aircraft to touch input (a gamepad takes over
## while it is the active device, M6-09).
func enable_touch(emulate_with_mouse: bool) -> void:
	if touch_controls != null:
		return
	if panel != null:
		panel.queue_free()
		panel = null
	touch_controls = TouchControls.new()
	touch_controls.emulate_with_mouse = emulate_with_mouse
	add_child(touch_controls)
	touch_controls.pause_requested.connect(_return_to_menu)
	touch_controls.view_requested.connect(_switch_view)
	_hint.visible = false
	if _sandbox != null:
		touch_controls.aircraft = _sandbox.aircraft
		_sandbox.set_input_source(HybridInputSource.new(touch_controls.state))
		if _sandbox.is_node_ready():
			_apply_view(true)
	controls_changed.emit()


## Shows the controls as instruments of `aircraft`, unless the player has touch controls.
func show_panel(aircraft: Aircraft) -> void:
	if touch_controls != null or panel != null:
		return
	panel = TouchControls.new()
	panel.pilot = aircraft
	add_child(panel)
	panel.pause_requested.connect(_return_to_menu)
	panel.visible = not is_behind()
	controls_changed.emit()


## The controls on the screen: touch controls or instruments; null when there are none.
func controls() -> TouchControls:
	return touch_controls if touch_controls != null else panel


## The camera flies behind the aircraft (else it looks from above).
func is_behind() -> bool:
	return _sandbox != null and _sandbox.is_node_ready() and _sandbox.camera_rig.view == CameraRig.View.BEHIND


## Hides the key hint of the free flight, where a HUD stands in its place.
func hide_hint() -> void:
	_hint.visible = false


## Camera of the current setting; the instruments of the view from above belong to that view.
func _apply_view(at_once: bool) -> void:
	_sandbox.camera_rig.has_touch_controls = touch_controls != null
	_sandbox.camera_rig.set_view(FlightView.chosen(), at_once)
	if touch_controls != null:
		touch_controls.aircraft = _sandbox.aircraft
	if at_once:
		_sandbox.camera_rig.snap()
	if panel != null:
		panel.visible = not is_behind()
	view_changed.emit()


func _switch_view() -> void:
	if _sandbox != null:
		FlightView.switch_from(_sandbox.camera_rig.view)


func _on_setting_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section != &"controls" or _sandbox == null or not _sandbox.is_node_ready():
		return
	if key == &"flight_view":
		_apply_view(false)
	elif key == &"ground_assist":
		_sandbox.update_collisions()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.VIEW) and _sandbox != null:
		get_viewport().set_input_as_handled()
		_switch_view()
		return
	if event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		_return_to_menu()


## Android back: the mission's PauseMenu handles it itself; sandboxes return to the menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		if get_parent().get_node_or_null(^"PauseMenu") == null:
			_return_to_menu()


## Missions have a pause menu (M3-07); the free-flight sandboxes go straight back to the menu.
func _return_to_menu() -> void:
	var pause_menu: PauseMenu = get_parent().get_node_or_null(^"PauseMenu") as PauseMenu
	if pause_menu != null:
		pause_menu.open()
		return
	SceneRouter.goto(MAIN_MENU)
