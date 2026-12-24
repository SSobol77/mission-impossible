# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Current mission weather (M7-02): the blended values of a WeatherDef target, advanced in the fixed
## tick by MissionWeather. Gameplay reads it through the static queries (`wind_now()`,
## `radar_factor()`, `tracer_emphasis_now()`), which return calm, full-range values when no mission
## weather is active (sandbox, tests, menus).
##
## Contract:
## - `set_immediate(def)` jumps to `def`; `blend_to(def, seconds)` blends linearly from the current
##   values (wind, factors and every light colour) and lands exactly on `def` after `seconds`.
## - A new `blend_to` during a blend starts from the values reached so far (no jump).
## - Values only change in `step(delta)` (fixed tick), so a replay sees the same wind every tick.
class_name WeatherState
extends RefCounted

signal blend_finished(target: WeatherDef)

## The mission's weather; null outside missions.
static var active: WeatherState = null

## Blended values (start, target and the current mix).
var current: WeatherDef
var target: WeatherDef
var blend_time: float = 0.0
var blend_duration: float = 0.0

var _from: WeatherDef


func _init(start: WeatherDef = null) -> void:
	set_immediate(start)


## Calm air, full visibility and radar range, the map's own light.
static func calm() -> WeatherDef:
	var def: WeatherDef = WeatherDef.new()
	def.id = &"calm"
	return def


static func wind_now() -> Vector2:
	return active.current.wind_m_s if active != null else Vector2.ZERO


static func radar_factor() -> float:
	return active.current.radar_range_factor if active != null else 1.0


static func tracer_emphasis_now() -> float:
	return active.current.tracer_emphasis if active != null else 1.0


func set_immediate(def: WeatherDef) -> void:
	target = def if def != null else calm()
	current = target.copy()
	_from = target.copy()
	blend_time = 0.0
	blend_duration = 0.0


func blend_to(def: WeatherDef, seconds: float) -> void:
	if def == null:
		return
	if seconds <= 0.0:
		set_immediate(def)
		blend_finished.emit(target)
		return
	_from = current.copy()
	target = def
	blend_time = 0.0
	blend_duration = seconds


func is_blending() -> bool:
	return blend_duration > 0.0


## Fraction of the running blend in [0, 1] (1 when not blending).
func progress() -> float:
	return clampf(blend_time / blend_duration, 0.0, 1.0) if is_blending() else 1.0


func step(delta: float) -> void:
	if not is_blending() or delta <= 0.0:
		return
	blend_time += delta
	var t: float = progress()
	if t >= 1.0:
		current = target.copy()
		blend_duration = 0.0
		blend_time = 0.0
		blend_finished.emit(target)
		return
	_mix(t)


func _mix(t: float) -> void:
	var a: WeatherDef = _from
	var b: WeatherDef = target
	current.wind_m_s = a.wind_m_s.lerp(b.wind_m_s, t)
	current.visibility_factor = lerpf(a.visibility_factor, b.visibility_factor, t)
	current.radar_range_factor = lerpf(a.radar_range_factor, b.radar_range_factor, t)
	current.tracer_emphasis = lerpf(a.tracer_emphasis, b.tracer_emphasis, t)
	# The light colours fade in and out with the blend weight: from a weightless preset (clear) the
	# colours are taken from the target at once and only the weight ramps.
	current.light_blend = lerpf(a.light_blend, b.light_blend, t)
	var colour_t: float = t
	if a.light_blend <= 0.0:
		colour_t = 1.0
	elif b.light_blend <= 0.0:
		colour_t = 0.0
	current.sun_color = a.sun_color.lerp(b.sun_color, colour_t)
	current.sun_energy = lerpf(a.sun_energy, b.sun_energy, colour_t)
	current.ambient_color = a.ambient_color.lerp(b.ambient_color, colour_t)
	current.ambient_energy = lerpf(a.ambient_energy, b.ambient_energy, colour_t)
	current.fog_color = a.fog_color.lerp(b.fog_color, colour_t)
	current.sky_top_color = a.sky_top_color.lerp(b.sky_top_color, colour_t)
	current.sky_horizon_color = a.sky_horizon_color.lerp(b.sky_horizon_color, colour_t)
