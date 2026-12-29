# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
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
		## First-run detection result (low/medium/high, empty until detected) and the GPU adapter
		## it was measured on; `Quality` re-detects when the adapter changes.
		&"detected_tier": &"",
		&"detected_adapter": "",
		&"frame_cap": 60,
		## Battery saver (M6-07): caps missions and menus at 30 fps.
		&"battery_saver": false,
	},
	&"controls":
	{
		&"auto_fire": true,
		&"aim_assist": true,
		## Automatic pull-up: the aircraft does not hit the ground or buildings (M8-36).
		&"ground_assist": false,
		## The assistant flies the turns and climbs the stick asks for (M8-78): auto (on a touch screen), on, manual.
		&"flight_assist": &"auto",
		&"tilt_steering": false,
		## Camera of every flight (M8-21, M8-22): behind, above (`FlightView`).
		&"flight_view": &"behind",
		&"touch_scale": 1.0,
		&"touch_opacity": 1.0,
		&"left_handed": false,
		&"stick_dead_zone": 0.12,
		## How gradually the stick of a pilot moves (M8-72, `StickSmoother`): 0 = direct, 1 = softest.
		&"stick_smoothing": 0.6,
		&"gamepad_dead_zone": 0.15,
		&"gamepad_response_exponent": 1.5,
		## Joysticks and gamepads (M8-24); layout: auto, stick, gamepad; throttle: axis_3, axis_4, off (`JoystickLayout`).
		&"joystick": true,
		&"joystick_layout": &"auto",
		&"joystick_throttle": &"axis_4",
		## Flight with the mouse on computers (M8-24, `MouseStick`).
		&"mouse_flight": true,
		&"mouse_sensitivity": 1.0,
		&"mouse_inverted": false,
	},
	&"accessibility":
	{
		&"colorblind_mode": false,
		&"text_scale": 1.0,
		&"reduce_shake": false,
		&"reduce_flashes": false,
		&"hold_to_toggle": false,
		## Radio subtitles in the HUD radio box (M7-07); squelch and voice play either way.
		&"subtitles": true,
	},
	&"general":
	{
		&"language": &"auto",
		## Save slot the main menu's Continue resumes (0 = none yet).
		&"last_slot": 0,
	},
	&"multiplayer":
	{
		## Connection chosen on the multiplayer home page: wifi or internet (M9-09).
		&"link": &"wifi",
		## The host's last choice for a duel: side (blue or red) and SkirmishMapDef id (M9-13).
		&"side": &"blue",
		&"map": &"border_fields",
	},
}

## File path; tests may change it before calling `load_settings()`.
var settings_path: String = DEFAULT_PATH

var _config: ConfigFile = ConfigFile.new()


func _ready() -> void:
	load_settings()
	apply_language()
	apply_accessibility()


## Language tag for a `general/language` value (`auto` or a tag of res://i18n/*.json): an explicit
## loaded tag, else the best match for the OS locale, else English. See Localization.resolve.
static func resolve_language(value: StringName, os_locale: String = OS.get_locale()) -> String:
	return Localization.resolve(value, os_locale)


func apply_language() -> void:
	var value: StringName = get_value(&"general", &"language")
	TranslationServer.set_locale(Localization.godot_locale(resolve_language(value)))


## Pushes the presentation options (colour-blind palette, text scale) to Accessibility (M7-09).
func apply_accessibility() -> void:
	var values: Dictionary = {
		&"colorblind_mode": get_value(&"accessibility", &"colorblind_mode"),
		&"text_scale": get_value(&"accessibility", &"text_scale"),
	}
	Accessibility.apply(values)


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
	if section == &"accessibility":
		apply_accessibility()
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
