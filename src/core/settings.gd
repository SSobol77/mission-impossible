# SPDX-License-Identifier: GPL-2.0-only
## Persistent user settings (autoload `Settings`), stored in `user://settings.cfg`.
##
## Every key has a default in DEFAULTS; unknown keys are rejected so typos fail loudly.
## Values are saved immediately on change (settings change rarely; simplicity beats batching).
extends Node

signal settings_changed(section: StringName, key: StringName, value: Variant)

const DEFAULT_PATH: String = "user://settings.cfg"
const SETTINGS_VERSION: int = 1

## Section -> key -> default value. The type of the default is the type of the setting.
const DEFAULTS: Dictionary = {
	&"meta": {&"version": SETTINGS_VERSION},
	&"audio":
	{
		&"master": 1.0,
		&"music": 0.8,
		&"sfx": 1.0,
		&"voice": 1.0,
	},
	&"graphics":
	{
		&"quality_tier": &"auto",
		&"frame_cap": 60,
	},
	&"controls":
	{
		&"auto_fire": true,
		&"aim_assist": true,
		&"tilt_steering": false,
		&"touch_scale": 1.0,
		&"touch_opacity": 0.8,
		&"left_handed": false,
		&"stick_dead_zone": 0.12,
		&"gamepad_dead_zone": 0.15,
		&"gamepad_response_exponent": 1.5,
	},
	&"accessibility":
	{
		&"colorblind_mode": false,
		&"text_scale": 1.0,
		&"reduce_shake": false,
		&"reduce_flashes": false,
		&"hold_to_toggle": false,
	},
	&"general":
	{
		&"language": &"auto",
		## Save slot the main menu's Continue resumes (0 = none yet).
		&"last_slot": 0,
	},
}
## Languages with a column in i18n/strings.csv; `auto` picks the OS language if listed, else the first.
const LANGUAGES: PackedStringArray = ["en", "pl"]

## File path; tests may change it before calling `load_settings()`.
var settings_path: String = DEFAULT_PATH

var _config: ConfigFile = ConfigFile.new()


func _ready() -> void:
	load_settings()
	apply_language()
	apply_frame_cap()


## Locale for a `general/language` value: an explicit supported code, else the OS language when
## supported, else English.
static func resolve_language(value: StringName, os_language: String = OS.get_locale_language()) -> String:
	if String(value) in LANGUAGES:
		return String(value)
	return os_language if os_language in LANGUAGES else LANGUAGES[0]


func apply_language() -> void:
	var value: StringName = get_value(&"general", &"language")
	TranslationServer.set_locale(resolve_language(value))


## `graphics/frame_cap` (frames per second, 0 = uncapped) becomes `Engine.max_fps`. Headless runs
## (tests, probes, CI simulations) stay uncapped so they finish faster than real time.
func apply_frame_cap() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cap: int = get_value(&"graphics", &"frame_cap")
	Engine.max_fps = maxi(cap, 0)


## Loads settings from disk; missing or corrupt files fall back to defaults (never fatal).
func load_settings() -> void:
	_config = ConfigFile.new()
	if FileAccess.file_exists(settings_path):
		var err: Error = _config.load(settings_path)
		if err != OK:
			push_warning("Settings: cannot read %s (%s); using defaults" % [settings_path, error_string(err)])
			_config = ConfigFile.new()


## Returns the stored value or the default. Asserts on unknown section/key.
func get_value(section: StringName, key: StringName) -> Variant:
	var default_value: Variant = _default_for(section, key)
	var value: Variant = _config.get_value(String(section), String(key), default_value)
	if typeof(value) != typeof(default_value):
		# Wrong type on disk (manual edit, old version): ignore it.
		return default_value
	return value


## Stores, persists and broadcasts a value. Returns an error for unknown keys or wrong types.
func set_value(section: StringName, key: StringName, value: Variant) -> Error:
	if not has_setting(section, key):
		push_error("Settings: unknown setting %s/%s" % [section, key])
		return ERR_INVALID_PARAMETER
	var default_value: Variant = _default_for(section, key)
	if typeof(value) != typeof(default_value):
		push_error("Settings: %s/%s expects type %s" % [section, key, type_string(typeof(default_value))])
		return ERR_INVALID_DATA
	_config.set_value(String(section), String(key), value)
	_config.set_value("meta", "version", SETTINGS_VERSION)
	var err: Error = _config.save(settings_path)
	if err != OK:
		push_error("Settings: cannot save %s (%s)" % [settings_path, error_string(err)])
	settings_changed.emit(section, key, value)
	if section == &"general" and key == &"language":
		apply_language()
	elif section == &"graphics" and key == &"frame_cap":
		apply_frame_cap()
	return err


func has_setting(section: StringName, key: StringName) -> bool:
	if not DEFAULTS.has(section):
		return false
	var keys: Dictionary = DEFAULTS[section]
	return keys.has(key)


## Restores every setting to its default and deletes the file.
func reset_to_defaults() -> void:
	_config = ConfigFile.new()
	if FileAccess.file_exists(settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


func _default_for(section: StringName, key: StringName) -> Variant:
	assert(has_setting(section, key), "Unknown setting %s/%s" % [section, key])
	if not has_setting(section, key):
		return null
	var keys: Dictionary = DEFAULTS[section]
	return keys[key]
