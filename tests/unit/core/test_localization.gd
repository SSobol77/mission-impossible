# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Localization (M7-08): JSON language files are discovered, registered with the TranslationServer,
## named natively and matched to OS locales; a fifth language needs only a JSON file (fixture).
extends GdUnitTestSuite

const FIFTH: String = "res://tests/fixtures/i18n_fifth"
const SettingsScript := preload("res://src/core/settings.gd")
const TEST_PATH: String = "user://test_localization.cfg"

var _locale: String


func before_test() -> void:
	_locale = TranslationServer.get_locale()


func after_test() -> void:
	Localization.ensure_loaded(Localization.DEFAULT_DIR)
	TranslationServer.set_locale(_locale)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_shipped_languages_in_display_order() -> void:
	assert_array(Array(Localization.locales())).contains_exactly(["en", "pl", "ru", "zh-Hans"])
	assert_str(Localization.display_name("pl")).is_equal("Polski")
	assert_str(Localization.display_name("ru")).is_equal("Русский")
	assert_str(Localization.display_name("zh-Hans")).is_equal("简体中文")
	assert_str(Localization.display_name("xx")).is_equal("xx")


func test_every_language_translates_menu_keys() -> void:
	var expected: Dictionary[String, String] = {
		"en": "Settings", "pl": "Ustawienia", "ru": "Настройки", "zh_Hans": "设置"
	}
	for locale: String in expected:
		TranslationServer.set_locale(locale)
		assert_str(tr("MENU_SETTINGS")).override_failure_message(locale).is_equal(expected[locale])


func test_godot_locale_codes() -> void:
	assert_str(Localization.godot_locale("zh-Hans")).is_equal("zh_Hans")
	assert_str(Localization.godot_locale("pt-BR")).is_equal("pt_BR")
	assert_str(Localization.godot_locale("pl")).is_equal("pl")


func test_os_locale_matching() -> void:
	var tags: PackedStringArray = ["en", "pl", "pt-BR", "ru", "sr-Latn", "zh-Hans"]
	assert_str(Localization.match_os_locale("pl_PL", tags)).is_equal("pl")
	assert_str(Localization.match_os_locale("ru-RU", tags)).is_equal("ru")
	assert_str(Localization.match_os_locale("pt_BR", tags)).is_equal("pt-BR")
	assert_str(Localization.match_os_locale("pt_PT", tags)).is_equal("pt-BR")
	assert_str(Localization.match_os_locale("zh_CN", tags)).is_equal("zh-Hans")
	assert_str(Localization.match_os_locale("zh", tags)).is_equal("zh-Hans")
	assert_str(Localization.match_os_locale("zh_HK", tags)).is_equal("en")
	assert_str(Localization.match_os_locale("zh_Hant_TW", tags)).is_equal("en")
	assert_str(Localization.match_os_locale("sr_Cyrl_RS", tags)).is_equal("en")
	assert_str(Localization.match_os_locale("sr_RS", tags)).is_equal("sr-Latn")
	assert_str(Localization.match_os_locale("", tags)).is_equal("en")
	assert_str(Localization.match_os_locale("de_DE", tags)).is_equal("en")


func test_fifth_language_needs_only_a_json_file() -> void:
	Localization.ensure_loaded(FIFTH)
	assert_array(Array(Localization.locales())).contains_exactly(["en", "de"])
	assert_str(Localization.display_name("de")).is_equal("Deutsch")
	assert_str(Localization.resolve(&"auto", "de_AT")).is_equal("de")
	TranslationServer.set_locale("de")
	assert_str(tr("MENU_SETTINGS")).is_equal("Einstellungen")
	# Keys the new file lacks show English, not the raw key.
	assert_str(tr("MENU_HELP")).is_equal("Help")
	# The Settings tab and the main-menu picker offer it without code changes.
	assert_array(SettingsPanel.language_options()).contains_exactly([&"auto", &"en", &"de"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	var store: Node = auto_free(SettingsScript.new())
	store.set("settings_path", TEST_PATH)
	store.call("load_settings")
	var picker: LanguagePicker = LanguagePicker.new(store)
	add_child(picker)
	auto_free(picker)
	assert_array(picker.buttons.keys()).contains_exactly(["en", "de"])
	assert_str(picker.buttons["de"].text).is_equal("DE")
	assert_str(picker.buttons["de"].tooltip_text).is_equal("Deutsch")


func test_unload_removes_translations() -> void:
	Localization.unload()
	TranslationServer.set_locale("pl")
	assert_str(tr("MENU_SETTINGS")).is_equal("MENU_SETTINGS")
	Localization.ensure_loaded()
	assert_str(tr("MENU_SETTINGS")).is_equal("Ustawienia")
