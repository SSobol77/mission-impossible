# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission weather driver (M7-02): owns the mission's WeatherState, advances it in the fixed tick
## (before aircraft and pools, so every unit sees the same wind in a tick) and applies its
## presentation to the map: fog distances (visibility), sun, ambient, fog and sky colours (light
## override, e.g. night). Created by MissionController; the start weather is `MissionDef.weather`,
## SetWeather trigger actions (MissionDirector.weather_requested) blend to a new one.
## The map's Environment and sky material are duplicated first, so the cached map scene keeps its
## original lighting for the next mission.
class_name MissionWeather
extends Node

## Before aircraft (0), ground sites (50), pools (100) and the director (200).
const PHYSICS_PRIORITY: int = -50
## Mark on a sky whose lower half takes the colour of the horizon too (`WideLand`, M8-96).
const OPEN_HORIZON: StringName = &"open_horizon"

var state: WeatherState
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D

var _base_fog_begin: float = 0.0
var _base_fog_end: float = 0.0
var _base_fog_density: float = 0.0
var _base_fog_color: Color
var _base_ambient_color: Color
var _base_ambient_energy: float = 1.0
var _base_sun_color: Color
var _base_sun_energy: float = 1.0
var _base_sky_top: Color
var _base_sky_horizon: Color


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY
	state = WeatherState.new()


## Binds the map's WorldEnvironment and sun (either may be missing) and sets the start weather.
func setup(start: WeatherDef, map: Node) -> void:
	state.set_immediate(start)
	WeatherState.active = state
	if map != null:
		_bind_map(map)
	apply_presentation()


## Starts the blend requested by a SetWeather action.
func on_weather_requested(action: SetWeatherActionDef) -> void:
	var def: WeatherDef = action.resolve()
	if def == null:
		push_warning("MissionWeather: no weather preset for %d" % action.weather)
		return
	state.blend_to(def, action.transition_s)


func _physics_process(delta: float) -> void:
	state.step(delta)


func _process(_delta: float) -> void:
	apply_presentation()


func _exit_tree() -> void:
	if WeatherState.active == state:
		WeatherState.active = null


func _bind_map(map: Node) -> void:
	var env_node: WorldEnvironment = map.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if env_node != null and env_node.environment != null:
		environment = env_node.environment.duplicate(true) as Environment
		env_node.environment = environment
		_base_fog_begin = environment.fog_depth_begin
		_base_fog_end = environment.fog_depth_end
		_base_fog_density = environment.fog_density
		_base_fog_color = environment.fog_light_color
		_base_ambient_color = environment.ambient_light_color
		_base_ambient_energy = environment.ambient_light_energy
		if environment.sky != null:
			sky_material = environment.sky.sky_material as ProceduralSkyMaterial
			if sky_material != null:
				_base_sky_top = sky_material.sky_top_color
				_base_sky_horizon = sky_material.sky_horizon_color
	for found: Node in map.find_children("*", "DirectionalLight3D", true, false):
		sun = found as DirectionalLight3D
		_base_sun_color = sun.light_color
		_base_sun_energy = sun.light_energy
		break


## Writes the current weather into the bound environment and sun. Presentation only.
func apply_presentation() -> void:
	var w: WeatherDef = state.current
	var k: float = w.light_blend
	if environment != null:
		environment.fog_depth_begin = _base_fog_begin * w.visibility_factor
		environment.fog_depth_end = _base_fog_end * w.visibility_factor
		# Thicker air: the fog reaches full strength sooner as visibility drops.
		environment.fog_density = minf(1.0, _base_fog_density + (1.0 - w.visibility_factor) * 0.4)
		environment.fog_light_color = _base_fog_color.lerp(w.fog_color, k)
		environment.ambient_light_color = _base_ambient_color.lerp(w.ambient_color, k)
		environment.ambient_light_energy = lerpf(_base_ambient_energy, w.ambient_energy, k)
	if sky_material != null:
		sky_material.sky_top_color = _base_sky_top.lerp(w.sky_top_color, k)
		sky_material.sky_horizon_color = _base_sky_horizon.lerp(w.sky_horizon_color, k)
		sky_material.ground_horizon_color = sky_material.sky_horizon_color
		if sky_material.has_meta(OPEN_HORIZON):
			sky_material.ground_bottom_color = sky_material.sky_horizon_color
	if sun != null:
		sun.light_color = _base_sun_color.lerp(w.sun_color, k)
		sun.light_energy = lerpf(_base_sun_energy, w.sun_energy, k)
