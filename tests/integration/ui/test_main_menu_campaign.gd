# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Main menu (M5-09): Continue resumes the last played slot on the campaign map, Campaign opens the
## slot picker (summaries, unreadable slots disabled), Settings opens the settings tabs.
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const SETTINGS_PATH: String = "user://test_menu_settings.cfg"

var _settings: Node
var _slots: SlotStore
var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	_navigated = []
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_settings = auto_free(SettingsScript.new())
	_settings.set("settings_path", SETTINGS_PATH)
	_settings.call("load_settings")
	_slots = auto_free(SlotStore.new())
	_slots.directory = "user://menu_test_%d" % _slots.get_instance_id()


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	if DirAccess.dir_exists_absolute(_slots.directory):
		for name: String in DirAccess.get_files_at(_slots.directory):
			DirAccess.remove_absolute(_slots.directory.path_join(name))
		DirAccess.remove_absolute(_slots.directory)


func _menu() -> MainMenu:
	var menu: MainMenu = (load(MAIN_MENU) as PackedScene).instantiate()
	menu.navigate = false
	menu.settings_store = _settings
	menu.slot_store = _slots
	menu.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(menu)
	auto_free(menu)
	return menu


func _save_campaign(slot: int, stars: Dictionary, credits: int) -> void:
	var state: CampaignState = CampaignState.new()
	state.stars = stars
	state.credits = credits
	state.sectors = {"sector_a2": "blue"}
	assert_int(_slots.save_slot(slot, SaveData.new(state.to_dict()))).is_equal(OK)


func _summary(card: Button) -> String:
	return (card as SlotCard).summary()


func test_new_player_has_no_continue_and_picks_a_slot() -> void:
	var menu: MainMenu = _menu()
	var continue_button: Button = menu.get_node(^"%ContinueButton")
	var campaign_button: Button = menu.get_node(^"%CampaignButton")
	assert_bool(continue_button.visible).is_false()
	assert_bool(campaign_button.has_focus()).is_true()
	campaign_button.pressed.emit()
	assert_bool(menu.slot_picker.visible).is_true()
	assert_int(menu.slot_picker.buttons.size()).is_equal(3)
	assert_str(_summary(menu.slot_picker.buttons[0])).contains("Empty")
	assert_bool(menu.slot_picker.buttons[0].has_focus()).is_true()
	menu.slot_picker.buttons[1].pressed.emit()
	# A new campaign asks for the clan first; back returns to the slots.
	assert_array(_navigated).is_empty()
	assert_int(menu.slot_picker.side_buttons.size()).is_equal(2)
	assert_bool(menu.slot_picker.side_buttons[0].has_focus()).is_true()
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(menu.slot_picker.visible).is_true()
	menu.slot_picker.buttons[1].pressed.emit()
	menu.slot_picker.side_buttons[1].pressed.emit()
	assert_array(_navigated).contains_exactly([CampaignMap.PATH])
	var session: CampaignService = CampaignService.new()
	assert_int(session.open_slot(_slots, 2)).is_equal(OK)
	assert_int(session.side()).is_equal(Team.Faction.RED)
	assert_int(_settings.call("get_value", &"general", &"last_slot")).is_equal(2)


func test_continue_resumes_the_last_played_slot() -> void:
	_save_campaign(3, {"m00": 2, "m01": 1}, 420)
	_settings.call("set_value", &"general", &"last_slot", 3)
	var menu: MainMenu = _menu()
	var continue_button: Button = menu.get_node(^"%ContinueButton")
	assert_bool(continue_button.visible).is_true()
	assert_bool(continue_button.has_focus()).is_true()
	assert_int(menu.continue_slot()).is_equal(3)
	continue_button.pressed.emit()
	assert_array(_navigated).contains_exactly([CampaignMap.PATH])
	# The map opened from Continue shows the saved progress of slot 3.
	var session: CampaignService = CampaignService.new()
	assert_int(session.open_slot(_slots, 3)).is_equal(OK)
	assert_int(session.snapshot().credits).is_equal(420)


func test_slot_summary_and_unreadable_slot() -> void:
	_save_campaign(1, {"m00": 3}, 150)
	DirAccess.make_dir_recursive_absolute(_slots.directory)
	var broken: FileAccess = FileAccess.open(_slots.directory.path_join("slot_2.json"), FileAccess.WRITE)
	broken.store_string("{not json")
	broken.close()
	var menu: MainMenu = _menu()
	menu.open_slot_picker()
	var buttons: Array[Button] = menu.slot_picker.buttons
	assert_str(_summary(buttons[0])).is_equal("Slot 1 · Blue 1/25 missions · 150 credits · 4 sectors SLOT_LOAD")
	assert_bool(buttons[0].disabled).is_false()
	assert_bool(buttons[1].disabled).is_true()
	assert_str(_summary(buttons[1])).contains("Unreadable")
	assert_str(_summary(buttons[2])).contains("Empty")
	# A broken last slot hides Continue instead of opening it.
	_settings.call("set_value", &"general", &"last_slot", 2)
	assert_int(menu.continue_slot()).is_equal(0)
	menu.slot_picker.back_button.pressed.emit()
	assert_bool(menu.slot_picker.visible).is_false()
	assert_bool((menu.get_node(^"%CampaignButton") as Button).has_focus()).is_true()


func test_settings_page_opens_and_back_returns() -> void:
	var menu: MainMenu = _menu()
	var settings_button: Button = menu.get_node(^"%SettingsButton")
	settings_button.pressed.emit()
	assert_bool(menu.settings_panel.visible).is_true()
	assert_object(menu.settings_panel.store).is_same(_settings)
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(menu.settings_panel.visible).is_false()
	assert_bool(settings_button.has_focus()).is_true()


func test_saved_campaign_can_change_its_clan_and_keeps_its_progress() -> void:
	_save_campaign(1, {"m00": 3}, 150)
	var menu: MainMenu = _menu()
	menu.open_slot_picker()
	menu.slot_picker.buttons[0].pressed.emit()
	menu.slot_picker.side_buttons[1].pressed.emit()
	menu.slot_picker.refresh()
	assert_str(_summary(menu.slot_picker.buttons[0])).contains("Slot 1 · Red 1/25 missions · 150 credits")
	menu.slot_picker.buttons[0].pressed.emit()
	assert_bool(menu.slot_picker.side_buttons[1].has_focus()).is_true()
	assert_that(menu.slot_picker.side_buttons[1].theme_type_variation).is_equal(UiWindowTheme.CARD)
