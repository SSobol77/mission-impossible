# SPDX-License-Identifier: GPL-2.0-only
## Minimal sandbox overlay: controls hint and return to the main menu on the pause action.
extends CanvasLayer

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		SceneRouter.goto(MAIN_MENU)
