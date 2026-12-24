# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M7-02: WeatherState blending, static queries and FlightModel wind drift.
extends GdUnitTestSuite

const NIGHT: WeatherDef = preload("res://content/weather/night.tres")

const DT: float = 1.0 / 60.0
const PRESETS: PackedStringArray = ["clear", "overcast", "rain", "storm", "fog", "night"]


func after_test() -> void:
	WeatherState.active = null


func _def(wind: Vector2, radar: float, blend: float = 0.0) -> WeatherDef:
	var def: WeatherDef = WeatherDef.new()
	def.wind_m_s = wind
	def.radar_range_factor = radar
	def.light_blend = blend
	return def


func test_static_queries_are_calm_without_a_mission() -> void:
	WeatherState.active = null
	assert_vector(WeatherState.wind_now()).is_equal(Vector2.ZERO)
	assert_float(WeatherState.radar_factor()).is_equal(1.0)
	assert_float(WeatherState.tracer_emphasis_now()).is_equal(1.0)


func test_blend_is_linear_and_lands_exactly_on_the_target() -> void:
	var state: WeatherState = WeatherState.new(_def(Vector2.ZERO, 1.0))
	var target: WeatherDef = _def(Vector2(10, -4), 0.5)
	var finished: Array[WeatherDef] = []
	state.blend_finished.connect(func(t: WeatherDef) -> void: finished.append(t))
	state.blend_to(target, 2.0)
	for i: int in 60:
		state.step(DT)
	assert_vector(state.current.wind_m_s).is_equal_approx(Vector2(5, -2), Vector2(1e-3, 1e-3))
	assert_float(state.current.radar_range_factor).is_equal_approx(0.75, 1e-3)
	for i: int in 61:
		state.step(DT)
	assert_bool(state.is_blending()).is_false()
	assert_vector(state.current.wind_m_s).is_equal(Vector2(10, -4))
	assert_array(finished).has_size(1)
	# The current values are a copy: editing them never touches the preset.
	state.current.wind_m_s = Vector2.ONE
	assert_vector(target.wind_m_s).is_equal(Vector2(10, -4))


func test_retarget_mid_blend_starts_from_the_reached_values() -> void:
	var state: WeatherState = WeatherState.new(_def(Vector2.ZERO, 1.0))
	state.blend_to(_def(Vector2(20, 0), 1.0), 1.0)
	for i: int in 30:
		state.step(DT)
	var reached: Vector2 = state.current.wind_m_s
	state.blend_to(_def(Vector2(-20, 0), 1.0), 1.0)
	state.step(DT)
	assert_float(state.current.wind_m_s.distance_to(reached)).is_less(1.0)


func test_light_colours_come_from_the_weighted_preset() -> void:
	var night: WeatherDef = NIGHT
	var state: WeatherState = WeatherState.new(_def(Vector2.ZERO, 1.0, 0.0))
	state.blend_to(night, 1.0)
	state.step(DT)
	# From a weightless start the colours are the night's at once; only the weight ramps up.
	assert_object(state.current.sun_color).is_equal(night.sun_color)
	assert_float(state.current.light_blend).is_less(0.05)


func test_zero_transition_jumps() -> void:
	var state: WeatherState = WeatherState.new()
	state.blend_to(_def(Vector2(3, 3), 0.8), 0.0)
	assert_vector(state.current.wind_m_s).is_equal(Vector2(3, 3))
	assert_bool(state.is_blending()).is_false()


func test_presets_are_valid_and_resolve_by_name() -> void:
	for i: int in PRESETS.size():
		var action: SetWeatherActionDef = SetWeatherActionDef.new()
		action.weather = i as SetWeatherActionDef.Weather
		assert_array(action.validate()).is_empty()
		var def: WeatherDef = action.resolve()
		assert_object(def).is_not_null()
		assert_str(str(def.id)).is_equal(PRESETS[i])
		assert_array(def.validate()).is_empty()
	var storm: WeatherDef = load("res://content/weather/storm.tres")
	var night: WeatherDef = NIGHT
	assert_float(storm.radar_range_factor).is_less(1.0)
	assert_float(storm.visibility_factor).is_less(1.0)
	assert_float(night.tracer_emphasis).is_greater(1.0)
	assert_float(night.light_blend).is_equal(1.0)


func test_custom_preset_overrides_the_named_weather() -> void:
	var action: SetWeatherActionDef = SetWeatherActionDef.new()
	action.weather = SetWeatherActionDef.Weather.STORM
	action.preset = _def(Vector2(1, 0), 0.9)
	assert_object(action.resolve()).is_same(action.preset)
	action.preset.wind_m_s = Vector2(40, 0)
	assert_array(action.validate()).is_not_empty()


func test_wind_drifts_the_flight_model_over_the_ground() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	var bands: AltitudeBandsDef = AltitudeBandsDef.new()
	var calm: FlightModel = FlightModel.new(def, bands)
	var windy: FlightModel = FlightModel.new(def, bands)
	windy.wind = Vector2(10, 0)
	for i: int in 120:
		calm.step(ControlIntent.neutral(), DT)
		windy.step(ControlIntent.neutral(), DT)
	var drift: Vector3 = windy.position - calm.position
	assert_float(drift.x).is_equal_approx(20.0, 1e-2)
	assert_float(drift.z).is_equal_approx(0.0, 1e-2)
	# Airspeed and heading are untouched; ground velocity includes the wind.
	assert_float(windy.speed).is_equal(calm.speed)
	assert_float(windy.heading).is_equal(calm.heading)
	assert_vector(windy.velocity() - calm.velocity()).is_equal_approx(Vector3(10, 0, 0), Vector3(1e-4, 1e-4, 1e-4))
