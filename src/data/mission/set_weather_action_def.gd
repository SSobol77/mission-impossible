# SPDX-License-Identifier: GPL-2.0-only
## Blends the mission weather to `weather` over `transition_s` (presentation + visibility, M7).
class_name SetWeatherActionDef
extends TriggerActionDef

enum Weather { CLEAR = 0, OVERCAST = 1, RAIN = 2, STORM = 3, FOG = 4 }

@export var weather: Weather = Weather.CLEAR
@export_range(0.0, 120.0, 0.5, "suffix:s") var transition_s: float = 10.0


func kind_name() -> String:
	return "SetWeather"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if transition_s < 0.0:
		errors.append("SetWeather: transition_s must be >= 0")
	return errors
