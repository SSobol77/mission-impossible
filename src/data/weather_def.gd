# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission weather and light (M7-02): wind, visibility, radar degradation and a lighting override.
##
## Gameplay values (fixed tick, deterministic):
## - `wind_m_s`: air-mass velocity over the ground on the XZ plane (x = east, y = +Z = south). Every
##   aircraft drifts with it (FlightModel.wind); a bomb adds `WeaponDef.wind_drift` × wind to its
##   ground velocity at release, and the bomb sight predicts exactly that (BombPool.release_velocity).
## - `radar_range_factor` scales radar stations, AI detection and the HUD radar range.
## Presentation (MissionWeather, `_process`):
## - `visibility_factor` scales the map's fog begin/end distances;
## - `light_blend` blends the map's sun, ambient, fog and sky colours toward this definition's light
##   (0 = keep the map's lighting preset, 1 = replace it; night uses 1);
## - `tracer_emphasis` scales tracer thickness so gunfire stays readable at night and in storms.
## The presets in content/weather/ back the SetWeather trigger action (`preset_path`).
class_name WeatherDef
extends Resource

const PRESET_DIR: String = "res://content/weather/"
## Preset file per SetWeatherActionDef.Weather value, in enum order.
const PRESET_NAMES: PackedStringArray = ["clear", "overcast", "rain", "storm", "fog", "night"]
## Strongest wind the arcade model supports (fraction of the slowest cruise speed, about 35 %).
const MAX_WIND_M_S: float = 25.0

@export var id: StringName = &""
@export var wind_m_s: Vector2 = Vector2.ZERO
@export_range(0.1, 1.0, 0.01) var visibility_factor: float = 1.0
@export_range(0.1, 1.0, 0.01) var radar_range_factor: float = 1.0
@export_range(1.0, 4.0, 0.1) var tracer_emphasis: float = 1.0

@export_group("Light override")
@export_range(0.0, 1.0, 0.01) var light_blend: float = 0.0
@export var sun_color: Color = Color(1.0, 0.9, 0.76)
@export_range(0.0, 4.0, 0.01) var sun_energy: float = 1.4
@export var ambient_color: Color = Color(0.57, 0.66, 0.81)
@export_range(0.0, 4.0, 0.01) var ambient_energy: float = 0.63
@export var fog_color: Color = Color(0.84, 0.83, 0.78)
@export var sky_top_color: Color = Color(0.23, 0.43, 0.73)
@export var sky_horizon_color: Color = Color(0.84, 0.83, 0.78)


## Resource path of the preset for a `SetWeatherActionDef.Weather` value ("" when out of range).
static func preset_path(kind: int) -> String:
	if kind < 0 or kind >= PRESET_NAMES.size():
		return ""
	return "%s%s.tres" % [PRESET_DIR, PRESET_NAMES[kind]]


## A copy with the same values (used as the start point of a blend).
func copy() -> WeatherDef:
	return duplicate() as WeatherDef


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if wind_m_s.length() > MAX_WIND_M_S:
		errors.append("WeatherDef %s: wind %.1f m/s exceeds %.0f m/s" % [id, wind_m_s.length(), MAX_WIND_M_S])
	if visibility_factor < 0.1 or visibility_factor > 1.0:
		errors.append("WeatherDef %s: visibility_factor must be in [0.1, 1]" % id)
	if radar_range_factor < 0.1 or radar_range_factor > 1.0:
		errors.append("WeatherDef %s: radar_range_factor must be in [0.1, 1]" % id)
	if tracer_emphasis < 1.0:
		errors.append("WeatherDef %s: tracer_emphasis must be >= 1" % id)
	if light_blend < 0.0 or light_blend > 1.0:
		errors.append("WeatherDef %s: light_blend must be in [0, 1]" % id)
	return errors
