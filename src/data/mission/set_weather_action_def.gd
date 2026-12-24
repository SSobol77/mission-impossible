# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Blends the mission weather to `weather` over `transition_s` (M7-02): wind, visibility, radar range
## and light (WeatherDef). `preset` overrides the named weather with a custom WeatherDef; otherwise
## the preset `WeatherDef.preset_path(weather)` (content/weather/) is used.
class_name SetWeatherActionDef
extends TriggerActionDef

enum Weather { CLEAR = 0, OVERCAST = 1, RAIN = 2, STORM = 3, FOG = 4, NIGHT = 5 }

@export var weather: Weather = Weather.CLEAR
@export_range(0.0, 120.0, 0.5, "suffix:s") var transition_s: float = 10.0
@export var preset: WeatherDef


func kind_name() -> String:
	return "SetWeather"


## The weather definition this action blends to (null when the preset file is missing).
func resolve() -> WeatherDef:
	if preset != null:
		return preset
	var path: String = WeatherDef.preset_path(weather)
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as WeatherDef


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if transition_s < 0.0:
		errors.append("SetWeather: transition_s must be >= 0")
	if preset != null:
		errors.append_array(preset.validate())
	elif WeatherDef.preset_path(weather) == "":
		errors.append("SetWeather: unknown weather %d" % weather)
	return errors
