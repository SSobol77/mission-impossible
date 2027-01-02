# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Clouds, sky and light of the slim version (M8-99, docs/19-clouds-and-light.md).
extends GdUnitTestSuite

const MAP: String = "res://content/missions/m00/map.tscn"


func _def() -> CloudSkyDef:
	return load(CloudSky.DEF_PATH) as CloudSkyDef


func test_the_definition_is_valid_and_can_be_flown_over() -> void:
	var def: CloudSkyDef = _def()
	assert_array(Array(def.validate())).is_empty()
	# Below 300 m, the highest band, every mission is flown in clear air; even a Lysander climbs above 6 500 m.
	assert_float(def.base).is_greater(600.0)
	assert_float(def.top).is_less(2000.0)
	assert_float(def.upper_height).is_less(6500.0)


func test_every_weather_has_clouds_of_its_own() -> void:
	var def: CloudSkyDef = _def()
	assert_float(def.coverage_of(&"storm").x).is_greater(def.coverage_of(&"clear").x)
	assert_float(def.coverage_of(&"clear").x).is_between(0.4, 0.75)
	assert_vector(def.coverage_of(&"calm")).is_equal(def.coverage_of(&"clear"))
	var wrong: CloudSkyDef = def.duplicate() as CloudSkyDef
	wrong.top = wrong.base
	wrong.coverage = PackedFloat32Array([0.5, 1.5])
	assert_int(wrong.validate().size()).is_equal(3)


func test_the_share_of_the_cloud_map_is_the_coverage() -> void:
	var image: Image = (load(CloudSky.FOLDER + "cloud_weather.png") as Texture2D).get_image()
	for share: float in [0.25, 0.6, 0.9]:
		var covered: int = 0
		var all: int = 0
		for y: int in range(0, image.get_height(), 3):
			for x: int in range(0, image.get_width(), 3):
				all += 1
				covered += 1 if image.get_pixel(x, y).r > 1.0 - share else 0
		assert_float(float(covered) / all).is_equal_approx(share, 0.02)


func test_old_cards_get_flat_clouds() -> void:
	var low: QualityProfile.Tier = QualityProfile.Tier.LOW
	var medium: QualityProfile.Tier = QualityProfile.Tier.MEDIUM
	assert_int(CloudLevel.choose("3.3 (Core Profile) Mesa 22.3.6", medium)).is_equal(CloudLevel.Kind.FLAT)
	assert_int(CloudLevel.choose("4.2", low)).is_equal(CloudLevel.Kind.FLAT)
	assert_int(CloudLevel.choose("", low)).is_equal(CloudLevel.Kind.FLAT)
	assert_int(CloudLevel.choose("4.6.0 NVIDIA 550.1", low)).is_equal(CloudLevel.Kind.LIGHT)
	assert_int(CloudLevel.choose("4.6 (Core Profile) Mesa 24", medium)).is_equal(CloudLevel.Kind.FULL)
	assert_int(CloudLevel.choose("3.3", low, "full")).is_equal(CloudLevel.Kind.FULL)


func test_the_cloud_picture_stays_small() -> void:
	assert_vector(CloudLevel.picture_size(CloudLevel.Kind.LIGHT, Vector2i(1280, 720))).is_equal(Vector2i(384, 216))
	var large: Vector2i = CloudLevel.picture_size(CloudLevel.Kind.FULL, Vector2i(3840, 2160))
	assert_int(large.y).is_equal(CloudLevel.MAX_LINES)
	assert_float(float(large.x) / large.y).is_equal_approx(16.0 / 9.0, 0.01)
	assert_int(CloudLevel.picture_size(CloudLevel.Kind.LIGHT, Vector2i.ZERO).x).is_greater(0)


func test_light_from_below_comes_from_the_ground_and_above_the_clouds_from_them() -> void:
	var land: Color = Color(0.36, 0.44, 0.2)
	var sun: Color = Color(1.4, 1.2, 0.9)
	var sky: Color = Color(0.2, 0.25, 0.4)
	var low: Color = CloudSky.bounce(land, sun, sky, 0.77, 0.6, 0.0)
	var shaded: Color = CloudSky.bounce(land, sun, sky, 0.77, 1.0, 0.0)
	var high: Color = CloudSky.bounce(land, sun, sky, 0.77, 0.6, 1.0)
	assert_float(low.g).is_greater(low.b)
	assert_float(shaded.g).is_less(low.g)
	assert_float(high.b).is_greater(2.0 * low.b)
	assert_float(CloudSky.bounce(land, Color.BLACK, Color.BLACK, 0.77, 0.6, 1.0).g).is_equal(0.0)


func test_the_sky_follows_the_weather_of_the_mission() -> void:
	SlimBuild.forces_new_flight = true
	var map: Node3D = auto_free((load(MAP) as PackedScene).instantiate())
	add_child(map)
	var clouds: CloudSky = CloudSky.create(map, Color(0.4, 0.4, 0.2))
	assert_object(clouds).is_not_null()
	map.add_child(clouds)
	var weather: MissionWeather = auto_free(MissionWeather.new())
	add_child(weather)
	weather.setup(load("res://content/weather/storm.tres") as WeatherDef, map)
	clouds._process(1.0)
	var air: Environment = (map.find_child("WorldEnvironment", true, false) as WorldEnvironment).environment
	assert_object(air).is_same(weather.environment)
	assert_object(air.sky.sky_material).is_instanceof(ShaderMaterial)
	assert_int(air.ambient_light_source).is_equal(Environment.AMBIENT_SOURCE_SKY)
	# The weather goes on writing the colours that the sky reads.
	assert_object(clouds._colors).is_same(weather.sky_material)
	var before: float = clouds.cover.x
	clouds._process(1.0)
	assert_float(clouds.cover.x).is_greater(before)
	assert_vector(clouds.drift).is_not_equal(Vector2.ZERO)
	SlimBuild.forces_new_flight = false


func test_the_clouds_go_along_with_the_camera() -> void:
	SlimBuild.forces_new_flight = true
	var map: Node3D = auto_free((load(MAP) as PackedScene).instantiate())
	add_child(map)
	var clouds: CloudSky = auto_free(CloudSky.create(map, Color(0.36, 0.44, 0.2)))
	add_child(clouds)
	# A test without a window builds no clouds of its own.
	clouds.level = CloudLevel.Kind.FLAT
	clouds._draws = true
	clouds._build()
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.make_current()
	# Far from the map and looking away from it the quad was behind the camera, and the engine left it out.
	for spot: Vector3 in [Vector3(-19400.0, 3720.0, -19400.0), Vector3(58000.0, 9000.0, 1000.0)]:
		camera.global_position = spot
		clouds._process(0.1)
		assert_vector(clouds._quad.global_position).is_equal_approx(spot, Vector3.ONE * 0.01)
	SlimBuild.forces_new_flight = false


func test_a_map_without_a_sky_has_no_clouds() -> void:
	var empty: Node3D = auto_free(Node3D.new())
	assert_object(CloudSky.create(empty, Color.WHITE)).is_null()


func test_aircraft_and_vehicles_get_the_shadow_once() -> void:
	for path: String in SlimBuild.CLOUDED:
		var file: String = FileAccess.get_file_as_string(path)
		assert_bool(file.contains("cloud_shade")).is_false()
		var code: String = SlimBuild.clouded(file)
		assert_int(code.count(SlimBuild.CLOUD_INCLUDE)).is_equal(1)
		assert_int(code.count("ALBEDO *= cloud_shade")).is_equal(1)
		assert_int(code.find(SlimBuild.CLOUD_INCLUDE)).is_greater(code.find("render_mode"))


## M8-103: the sky got the height of the eye only every 60 m, so its upper clouds stood still and then jumped in a
## climb.
func test_the_sky_follows_the_eye_in_every_frame() -> void:
	assert_bool(ProjectSettings.has_setting("shader_globals/sky_eye")).is_true()
	var code: String = (load("res://assets/env/sky/env_neu_sky.gdshader") as Shader).code
	assert_str(code).contains("global uniform vec3 sky_eye;")
	assert_str(code).not_contains("uniform float eye_height")
	# M8-105: and its place on the ground, or the clouds would fly along with the aircraft.
	var here: Vector3 = CloudSky.sky_eye(Vector3(100.0, 900.0, 50.0), Vector2(7.0, 3.0))
	assert_vector(here).is_equal(Vector3(900.0, -93.0, -47.0))
