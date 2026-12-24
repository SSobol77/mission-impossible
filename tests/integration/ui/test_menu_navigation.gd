# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Arrow keys through the engine's own input path (M8-23). All screens are checked by tools/probe_layout.tscn.
extends GdUnitTestSuite

const MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var _menu: MainMenu


func before_test() -> void:
	var scene: PackedScene = load(MENU)
	_menu = auto_free(scene.instantiate())
	_menu.navigate = false
	get_tree().root.add_child(_menu)
	await await_idle_frame()


func test_left_on_the_leftmost_item_goes_to_the_other_end_of_the_row() -> void:
	(_menu.find_child("HelpButton") as Button).grab_focus()
	_press(KEY_LEFT)
	assert_str(_focused()).is_equal("CreditsButton")
	_press(KEY_RIGHT)
	assert_str(_focused()).is_equal("HelpButton")
	_press(KEY_RIGHT)
	assert_str(_focused()).is_equal("SettingsButton")


func test_tabs_turn_around_and_sliders_keep_left_and_right() -> void:
	_menu.open_settings()
	await await_idle_frame()
	var bar: TabBar = _menu.settings_panel.tabs.get_tab_bar()
	assert_object(get_viewport().gui_get_focus_owner()).is_same(bar)
	_press(KEY_LEFT)
	assert_int(bar.current_tab).is_equal(bar.tab_count - 1)
	_press(KEY_RIGHT)
	assert_int(bar.current_tab).is_equal(0)
	var slider: Control = _menu.settings_panel.control_for(&"controls", &"touch_scale")
	slider.grab_focus()
	var before: float = Settings.get_value(&"controls", &"touch_scale")
	_press(KEY_RIGHT)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(slider)
	var after: float = Settings.get_value(&"controls", &"touch_scale")
	assert_float(after).is_greater(before)
	Settings.set_value(&"controls", &"touch_scale", before)


func test_a_key_press_brings_back_a_lost_focus() -> void:
	(_menu.find_child("CreditsButton") as Button).grab_focus()
	get_viewport().gui_release_focus()
	_press(KEY_DOWN)
	assert_str(_focused()).is_equal("CreditsButton")


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		get_viewport().push_input(event)


func _focused() -> String:
	return String(get_viewport().gui_get_focus_owner().name)
