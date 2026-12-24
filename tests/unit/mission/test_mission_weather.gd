# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M7-02: MissionWeather applies visibility and the light override to the map, and follows SetWeather.
extends GdUnitTestSuite

const NIGHT: WeatherDef = preload("res://content/weather/night.tres")

const DT: float = 1.0 / 60.0


func after_test() -> void:
	WeatherState.active = null


func _map() -> Node3D:
	var map: Node3D = Node3D.new()
	var env_node: WorldEnvironment = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var env: Environment = Environment.new()
	env.fog_depth_begin = 600.0
	env.fog_depth_end = 4800.0
	env.fog_density = 0.5
	env.ambient_light_energy = 0.6
	var sky: Sky = Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env_node.environment = env
	map.add_child(env_node)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 1.4
	map.add_child(sun)
	add_child(map)
	return auto_free(map)


func _weather(start: WeatherDef, map: Node) -> MissionWeather:
	var weather: MissionWeather = MissionWeather.new()
	add_child(weather)
	auto_free(weather)
	weather.set_physics_process(false)
	weather.set_process(false)
	weather.setup(start, map)
	return weather


func test_setup_activates_the_state_and_keeps_the_map_resource() -> void:
	var map: Node3D = _map()
	var original: Environment = (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	var weather: MissionWeather = _weather(load("res://content/weather/fog.tres") as WeatherDef, map)
	assert_object(WeatherState.active).is_same(weather.state)
	assert_object(weather.environment).is_not_same(original)
	assert_float(original.fog_depth_end).is_equal(4800.0)
	# Fog preset visibility 0.3: the fog closes in to 30 %.
	assert_float(weather.environment.fog_depth_end).is_equal_approx(1440.0, 0.01)
	weather.free()
	assert_object(WeatherState.active).is_null()


func test_night_replaces_the_light() -> void:
	var map: Node3D = _map()
	var night: WeatherDef = NIGHT
	var weather: MissionWeather = _weather(night, map)
	assert_float(weather.sun.light_energy).is_equal_approx(night.sun_energy, 1e-4)
	assert_bool(weather.sun.light_color.is_equal_approx(night.sun_color)).is_true()
	assert_float(weather.environment.ambient_light_energy).is_equal_approx(night.ambient_energy, 1e-4)
	assert_bool(weather.sky_material.sky_top_color.is_equal_approx(night.sky_top_color)).is_true()


func test_clear_keeps_the_map_lighting() -> void:
	var map: Node3D = _map()
	var weather: MissionWeather = _weather(null, map)
	# Light energy is stored as a 32-bit float.
	assert_float(weather.sun.light_energy).is_equal_approx(1.4, 1e-4)
	assert_float(weather.environment.fog_depth_end).is_equal_approx(4800.0, 0.01)
	assert_float(weather.environment.ambient_light_energy).is_equal_approx(0.6, 1e-4)


func test_set_weather_action_blends_over_its_transition() -> void:
	var map: Node3D = _map()
	var weather: MissionWeather = _weather(null, map)
	var action: SetWeatherActionDef = SetWeatherActionDef.new()
	action.weather = SetWeatherActionDef.Weather.STORM
	action.transition_s = 1.0
	weather.on_weather_requested(action)
	for i: int in 30:
		weather._physics_process(DT)
	var storm: WeatherDef = load("res://content/weather/storm.tres")
	assert_vector(WeatherState.wind_now()).is_equal_approx(storm.wind_m_s * 0.5, Vector2(0.05, 0.05))
	for i: int in 31:
		weather._physics_process(DT)
	weather.apply_presentation()
	assert_vector(WeatherState.wind_now()).is_equal(storm.wind_m_s)
	assert_float(WeatherState.radar_factor()).is_equal(storm.radar_range_factor)
	assert_float(weather.environment.fog_depth_end).is_equal_approx(4800.0 * storm.visibility_factor, 0.01)


func test_night_tracers_are_thicker() -> void:
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	var weapon: WeaponDef = load("res://content/weapons/twin_mg.tres")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var slot: int = pool.fire(
		weapon, Vector2.ZERO, AltitudeBand.Band.MID, Vector2(0, -1), Vector2.ZERO, Team.Faction.BLUE, null, rng
	)
	var day_width: float = pool._tracer_transform(slot).basis.x.length()
	WeatherState.active = WeatherState.new(NIGHT)
	var night_width: float = pool._tracer_transform(slot).basis.x.length()
	assert_float(night_width).is_equal_approx(day_width * 2.5, 1e-3)
