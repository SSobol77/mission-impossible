# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Sandbox overlay: controls hint, touch controls in touch mode, return to the main menu on pause
## (or open the mission's PauseMenu when the scene has one).
## Lives in the UI layer because it reads input devices; it hands the chosen InputSource to the
## parent FlightSandbox.
class_name SandboxMenu
extends CanvasLayer

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var touch_controls: TouchControls

@onready var _hint: Label = $Hint


func _ready() -> void:
	if TouchControls.touch_mode_requested():
		enable_touch(not DisplayServer.is_touchscreen_available())


## Shows the touch controls and switches the sandbox aircraft to touch input (a gamepad takes over
## while it is the active device, M6-09).
func enable_touch(emulate_with_mouse: bool) -> void:
	if touch_controls != null:
		return
	touch_controls = TouchControls.new()
	touch_controls.emulate_with_mouse = emulate_with_mouse
	add_child(touch_controls)
	touch_controls.pause_requested.connect(_return_to_menu)
	_hint.visible = false
	var sandbox: FlightSandbox = get_parent() as FlightSandbox
	if sandbox != null:
		sandbox.set_input_source(HybridInputSource.new(touch_controls.state))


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
