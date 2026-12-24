# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Sandbox overlay: controls hint, touch controls in touch mode or the same controls as instruments on a computer
## (M8-19), return to the main menu on pause (or open the mission's PauseMenu when the scene has one).
## Lives in the UI layer because it reads input devices; it hands the chosen InputSource to the
## parent FlightSandbox.
class_name SandboxMenu
extends CanvasLayer

## Touch controls or instruments have been added.
signal controls_changed

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var touch_controls: TouchControls
## Instruments of a mission on a computer; null in touch mode and in the free-flight sandboxes.
var panel: TouchControls

@onready var _hint: Label = $Hint


func _ready() -> void:
	if TouchControls.touch_mode_requested():
		enable_touch(not DisplayServer.is_touchscreen_available())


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
	_hint.visible = false
	var sandbox: FlightSandbox = get_parent() as FlightSandbox
	if sandbox != null:
		sandbox.set_input_source(HybridInputSource.new(touch_controls.state))
	controls_changed.emit()


## Shows the controls as instruments of `aircraft`, unless the player has touch controls.
func show_panel(aircraft: Aircraft) -> void:
	if touch_controls != null or panel != null:
		return
	panel = TouchControls.new()
	panel.pilot = aircraft
	add_child(panel)
	panel.pause_requested.connect(_return_to_menu)
	controls_changed.emit()


## The controls on the screen: touch controls or instruments; null when there are none.
func controls() -> TouchControls:
	return touch_controls if touch_controls != null else panel


func _unhandled_input(event: InputEvent) -> void:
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
