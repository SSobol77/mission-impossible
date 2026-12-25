# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Settings tabs (M5-09): every setting has a control bound to Settings, changes persist across a
## restart (a new Settings instance reading the same file), and the panel fits phone and tablet.
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const TEST_PATH: String = "user://test_settings_panel.cfg"
## Settings that are not user options: shown elsewhere, or internal state (quality detection, M6-03).
const NOT_IN_PANEL: Array[String] = [
	"meta/version",
	"general/last_slot",
	"graphics/detected_tier",
	"graphics/detected_adapter",
	"multiplayer/link",
	"multiplayer/side",
	"multiplayer/map",
]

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
	# The settings scale the shared project theme.
	Accessibility.set_text_scale(1.0)


func _panel() -> SettingsPanel:
	var panel: SettingsPanel = SettingsPanel.new(_store)
	add_child(panel)
	auto_free(panel)
	return panel


func _reloaded() -> Node:
	var fresh: Node = auto_free(SettingsScript.new())
	fresh.set("settings_path", TEST_PATH)
	fresh.call("load_settings")
	return fresh


func test_every_setting_has_a_control_on_one_of_five_tabs() -> void:
	var panel: SettingsPanel = _panel()
	assert_int(panel.tabs.get_tab_count()).is_equal(5)
	var defaults: Dictionary = SettingsScript.DEFAULTS
	for section: StringName in defaults:
		var keys: Dictionary = defaults[section]
		for key: StringName in keys:
			var path: String = SettingsPanel.path_of(section, key)
			if path in NOT_IN_PANEL:
				continue
			(
				assert_object(panel.control_for(section, key))
				. override_failure_message("no control for " + path)
				. is_not_null()
			)
	assert_int(panel.controls.size()).is_equal(SettingsPanel.all_rows().size())


func test_controls_show_stored_values() -> void:
	_store.call("set_value", &"audio", &"music", 0.35)
	_store.call("set_value", &"controls", &"tilt_steering", true)
	_store.call("set_value", &"graphics", &"quality_tier", &"low")
	var panel: SettingsPanel = _panel()
	assert_float((panel.control_for(&"audio", &"music") as HSlider).value).is_equal_approx(0.35, 0.001)
	assert_bool((panel.control_for(&"controls", &"tilt_steering") as CheckButton).button_pressed).is_true()
	assert_int((panel.control_for(&"graphics", &"quality_tier") as OptionButton).selected).is_equal(1)


func test_changes_persist_across_restart() -> void:
	var panel: SettingsPanel = _panel()
	(panel.control_for(&"controls", &"auto_fire") as CheckButton).button_pressed = false
	(panel.control_for(&"audio", &"sfx") as HSlider).value = 0.4
	(panel.control_for(&"accessibility", &"text_scale") as HSlider).value = 1.25
	var cap: OptionButton = panel.control_for(&"graphics", &"frame_cap")
	cap.select(2)
	cap.item_selected.emit(2)
	var quality: OptionButton = panel.control_for(&"graphics", &"quality_tier")
	quality.select(3)
	quality.item_selected.emit(3)
	(panel.control_for(&"accessibility", &"reduce_flashes") as CheckButton).button_pressed = true
	var restarted: Node = _reloaded()
	assert_bool(restarted.call("get_value", &"controls", &"auto_fire")).is_false()
	assert_float(restarted.call("get_value", &"audio", &"sfx")).is_equal_approx(0.4, 0.001)
	assert_float(restarted.call("get_value", &"accessibility", &"text_scale")).is_equal_approx(1.25, 0.001)
	assert_int(restarted.call("get_value", &"graphics", &"frame_cap")).is_equal(120)
	var tier: StringName = restarted.call("get_value", &"graphics", &"quality_tier")
	assert_str(String(tier)).is_equal("high")
	assert_bool(restarted.call("get_value", &"accessibility", &"reduce_flashes")).is_true()
	var again: SettingsPanel = SettingsPanel.new(restarted)
	add_child(again)
	auto_free(again)
	assert_float((again.control_for(&"audio", &"sfx") as HSlider).value).is_equal_approx(0.4, 0.001)


func test_language_choice_switches_locale_and_persists() -> void:
	var panel: SettingsPanel = _panel()
	var language: OptionButton = panel.control_for(&"general", &"language")
	language.select(2)
	language.item_selected.emit(2)
	assert_str(TranslationServer.get_locale()).is_equal("pl")
	assert_str(tr("MENU_SETTINGS")).is_equal("Ustawienia")
	var stored: StringName = _reloaded().call("get_value", &"general", &"language")
	assert_str(String(stored)).is_equal("pl")
	language.select(1)
	language.item_selected.emit(1)
	assert_str(TranslationServer.get_locale()).is_equal("en")


func test_resolve_language() -> void:
	assert_str(SettingsScript.resolve_language(&"pl", "de_DE")).is_equal("pl")
	assert_str(SettingsScript.resolve_language(&"auto", "pl_PL")).is_equal("pl")
	assert_str(SettingsScript.resolve_language(&"auto", "pl")).is_equal("pl")
	assert_str(SettingsScript.resolve_language(&"auto", "ru_RU")).is_equal("ru")
	assert_str(SettingsScript.resolve_language(&"auto", "zh_CN")).is_equal("zh-Hans")
	assert_str(SettingsScript.resolve_language(&"auto", "zh_Hans_SG")).is_equal("zh-Hans")
	# Traditional Chinese regions do not get Simplified text.
	assert_str(SettingsScript.resolve_language(&"auto", "zh_TW")).is_equal("en")
	assert_str(SettingsScript.resolve_language(&"auto", "de_DE")).is_equal("en")
	assert_str(SettingsScript.resolve_language(&"xx", "de")).is_equal("en")
	assert_str(SettingsScript.resolve_language(&"zh-Hans", "en_US")).is_equal("zh-Hans")


func test_panel_fits_phone_and_tablet() -> void:
	for screen: Vector2 in [Vector2(2340, 1080), Vector2(2048, 1536)]:
		var holder: CenterContainer = CenterContainer.new()
		add_child(holder)
		auto_free(holder)
		holder.size = screen
		var panel: SettingsPanel = SettingsPanel.new(_store)
		holder.add_child(panel)
		await await_idle_frame()
		await await_idle_frame()
		for i: int in panel.tabs.get_tab_count():
			panel.tabs.current_tab = i
			await await_idle_frame()
			# Width must fit; height may exceed the screen because the menu pages scroll (M6-08,
			# checked per screen shape by tools/probe_layout.tscn).
			var rect: Rect2 = panel.get_global_rect()
			(
				assert_bool(rect.position.x >= 0.0 and rect.end.x <= screen.x)
				. override_failure_message("tab %d: %s wider than %s" % [i, rect, screen])
				. is_true()
			)
		assert_float(panel.tabs.get_tab_bar().size.y).is_greater_equal(56.0)


func test_copy_diagnostics_puts_the_report_on_the_clipboard() -> void:
	var panel: SettingsPanel = _panel()
	assert_bool(panel.diagnostics_note.visible).is_false()
	var text: String = panel.copy_diagnostics()
	assert_str(text).starts_with(Diagnostics.HEADER)
	assert_str(text).contains("quality_tier: ")
	assert_bool(panel.diagnostics_note.visible).is_true()


func test_sliders_show_their_value_as_percent() -> void:
	var panel: SettingsPanel = _panel()
	var path: String = SettingsPanel.path_of(&"audio", &"sfx")
	(panel.control_for(&"audio", &"sfx") as HSlider).value = 0.4
	assert_str(panel.values[path].text).contains("40")
	(panel.control_for(&"audio", &"sfx") as HSlider).value = 1.0
	assert_str(panel.values[path].text).contains("100")
