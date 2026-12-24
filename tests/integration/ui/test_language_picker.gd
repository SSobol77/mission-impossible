# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Language picker (M7-08): a globe button with the current language code opens one button per
## language file; pressing one stores `general/language`, switches the locale at once and closes
## the choice; the main menu shows it.
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const TEST_PATH: String = "user://test_language_picker.cfg"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"

var _store: Node
var _locale: String


func before_test() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	_store = auto_free(SettingsScript.new())
	_store.set("settings_path", TEST_PATH)
	_store.call("load_settings")


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	TranslationServer.set_locale(_locale)


func _picker() -> LanguagePicker:
	var picker: LanguagePicker = LanguagePicker.new(_store)
	add_child(picker)
	auto_free(picker)
	return picker


func test_one_code_button_per_language() -> void:
	var picker: LanguagePicker = _picker()
	assert_array(picker.buttons.keys()).contains_exactly(["en", "pl", "ru", "zh-Hans"])
	assert_str(picker.buttons["ru"].text).is_equal("RU")
	assert_str(picker.buttons["zh-Hans"].text).is_equal("ZH")
	assert_str(picker.buttons["zh-Hans"].tooltip_text).is_equal("简体中文")
	for tag: String in picker.buttons:
		var button: Button = picker.buttons[tag]
		assert_int(button.auto_translate_mode).is_equal(Node.AUTO_TRANSLATE_MODE_DISABLED)
		assert_float(button.custom_minimum_size.y).is_greater_equal(UiKit.TOUCH_TARGET)


func test_globe_opens_and_closes_the_choice() -> void:
	var picker: LanguagePicker = _picker()
	assert_str(picker.globe_button.text).is_equal("EN")
	assert_object(picker.globe_button.icon).is_not_null()
	assert_float(picker.globe_button.custom_minimum_size.y).is_greater_equal(UiKit.TOUCH_TARGET)
	assert_bool(picker.buttons["pl"].is_visible_in_tree()).is_false()
	picker.globe_button.pressed.emit()
	assert_bool(picker.buttons["pl"].is_visible_in_tree()).is_true()
	assert_bool(picker.buttons["en"].has_focus()).is_true()
	picker.buttons["pl"].pressed.emit()
	assert_str(picker.globe_button.text).is_equal("PL")
	assert_bool(picker.is_open()).is_false()
	assert_bool(picker.globe_button.has_focus()).is_true()
	picker.globe_button.pressed.emit()
	picker.globe_button.pressed.emit()
	assert_bool(picker.is_open()).is_false()


func test_choosing_switches_locale_persists_and_marks_button() -> void:
	var picker: LanguagePicker = _picker()
	picker.buttons["zh-Hans"].pressed.emit()
	await get_tree().process_frame
	assert_str(TranslationServer.get_locale()).is_equal("zh_Hans")
	assert_str(tr("MENU_SETTINGS")).is_equal("设置")
	var stored: StringName = _store.call("get_value", &"general", &"language")
	assert_str(String(stored)).is_equal("zh-Hans")
	assert_bool(picker.buttons["zh-Hans"].button_pressed).is_true()
	assert_bool(picker.buttons["en"].button_pressed).is_false()
	picker.buttons["ru"].pressed.emit()
	assert_str(tr("MENU_SETTINGS")).is_equal("Настройки")
	picker.buttons["en"].pressed.emit()
	assert_str(TranslationServer.get_locale()).is_equal("en")


func test_main_menu_shows_the_picker() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var picker: LanguagePicker = runner.find_child("LanguagePicker") as LanguagePicker
	assert_object(picker).is_not_null()
	assert_bool(picker.is_visible_in_tree()).is_true()
	assert_int(picker.buttons.size()).is_equal(Localization.locales().size())
	assert_bool(picker.get_viewport_rect().encloses(picker.get_global_rect())).is_true()
