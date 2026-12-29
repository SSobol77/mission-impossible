# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Boot scene: first scene the engine runs. Hands over to the main menu.
## Kept minimal so that start-up cost stays below the cold-start budget (docs/07 §5).
extends Node

const MAIN_MENU_SCENE: String = "res://src/ui/main_menu/main_menu.tscn"


func _ready() -> void:
	if RendererFallback.requested():
		if RendererFallback.restart() == OK:
			get_tree().quit()
			return
		push_error("Boot: cannot start again with OpenGL, staying on software Vulkan")
	# Menus use the pause/back actions before any flight scene creates a DeviceInputSource.
	InputActions.install()
	# Defer so the boot scene finishes entering the tree before it is replaced.
	if BenchmarkLauncher.requested():
		_go_to_benchmark.call_deferred()
	else:
		_go_to_main_menu.call_deferred()


func _go_to_benchmark() -> void:
	var err: Error = BenchmarkLauncher.launch()
	if err != OK:
		push_error("Boot: cannot start the benchmark (%s)" % error_string(err))
		_go_to_main_menu()


func _go_to_main_menu() -> void:
	var err: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if err != OK:
		push_error("Boot: cannot open main menu (%s)" % error_string(err))
