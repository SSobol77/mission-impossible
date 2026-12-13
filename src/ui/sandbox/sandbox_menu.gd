# SPDX-License-Identifier: GPL-2.0-only
## Sandbox overlay: controls hint, touch controls in touch mode, return to the main menu on pause.
## Lives in the UI layer because it reads input devices; it hands the chosen InputSource to the
## parent FlightSandbox.
extends CanvasLayer

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var touch_controls: TouchControls

@onready var _hint: Label = $Hint


func _ready() -> void:
	if TouchControls.touch_mode_requested():
		enable_touch(not DisplayServer.is_touchscreen_available())


## Shows the touch controls and switches the sandbox aircraft to touch input.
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
		sandbox.set_input_source(TouchInputSource.new(touch_controls.state))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		_return_to_menu()


func _return_to_menu() -> void:
	SceneRouter.goto(MAIN_MENU)
