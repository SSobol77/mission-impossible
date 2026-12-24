# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const TEST_PATH: String = "user://test_settings.cfg"

var _settings: Node


func before_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	_settings = auto_free(SettingsScript.new())
	_settings.set("settings_path", TEST_PATH)
	_settings.call("load_settings")


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_defaults_when_no_file() -> void:
	assert_float(_settings.call("get_value", &"audio", &"music")).is_equal(0.8)
	assert_bool(_settings.call("get_value", &"controls", &"auto_fire")).is_true()


func test_persists_across_instances() -> void:
	assert_int(_settings.call("set_value", &"audio", &"music", 0.25)).is_equal(OK)
	var reloaded: Node = auto_free(SettingsScript.new())
	reloaded.set("settings_path", TEST_PATH)
	reloaded.call("load_settings")
	assert_float(reloaded.call("get_value", &"audio", &"music")).is_equal(0.25)


func test_signal_emitted_on_change() -> void:
	var received: Array = []
	var settings_signal: Signal = _settings.get("settings_changed")
	settings_signal.connect(func(s: StringName, k: StringName, v: Variant) -> void: received.append([s, k, v]))
	_settings.call("set_value", &"accessibility", &"reduce_shake", true)
	assert_array(received).is_equal([[&"accessibility", &"reduce_shake", true]])


func test_rejects_wrong_type_and_unknown_key() -> void:
	assert_int(_settings.call("set_value", &"audio", &"music", "loud")).is_equal(ERR_INVALID_DATA)
	assert_int(_settings.call("set_value", &"audio", &"nope", 1.0)).is_equal(ERR_INVALID_PARAMETER)


func test_corrupt_file_falls_back_to_defaults() -> void:
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("this is [not a valid config")
	file.close()
	_settings.call("load_settings")
	assert_float(_settings.call("get_value", &"audio", &"master")).is_equal(1.0)
