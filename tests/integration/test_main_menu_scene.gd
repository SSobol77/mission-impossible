# SPDX-License-Identifier: GPL-2.0-only
## Scene test: the main menu placeholder loads and shows the project version.
extends GdUnitTestSuite

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"


func test_main_menu_shows_version() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var label: Label = runner.find_child("VersionLabel") as Label
	assert_object(label).is_not_null()
	var version: String = str(ProjectSettings.get_setting("application/config/version"))
	assert_str(label.text).contains(version)
