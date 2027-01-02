# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Sky, clouds and the light between sky, clouds and ground in the slim version (M8-99, docs/19-clouds-and-light.md).
##
## - The sky of the map keeps its colours (`MissionWeather` goes on writing them) and is drawn by an own shader.
## - The lower clouds are marched in a small picture (`_march`), joined with the last one (`_keep`) and put into the
##   scene by a quad in front of the camera; old cards draw them as one flat sheet instead (`CloudLevel`).
## - The same map of clouds shades the ground through the global shader values `cloud_*`.
## - The radiance map of the sky lights everything: sky from above, ground or sea of clouds from below.
##
## Presentation only: no value of it reaches the fixed tick.
class_name CloudSky
extends Node3D

const DEF_PATH: String = "res://content/terrain/clouds.tres"
const FOLDER: String = "res://assets/env/sky/env_neu_"
## Layer of the quad: the cameras of the round map leave it out.
const LAYER: int = 1 << 18
## Coverage follows the weather by this much per second.
const COVER_PER_S: float = 0.02
## The radiance map is worked out again when the light has changed by this much or the eye has climbed this far.
const LIGHT_STEP: float = 0.015
const HEIGHT_STEP_M: float = 60.0
## Haze lies low: from above the clouds the land stands out clearer (`Environment.fog_depth_curve`).
const HAZE_CURVE: Vector2 = Vector2(1.35, 2.3)
## High up one looks through the whole haze again, over a longer way.
const HIGH_CURVE: float = 1.8
## Farthest clouds for a low and for a high eye, metres.
const CLOUD_VIEW: Vector2 = Vector2(26000.0, 75000.0)
## A camera that jumps farther than this in a frame begins a new picture.
const JUMP_M: float = 120.0
## Margin around the quad, which goes along with the camera.
const NEVER_CULLED_M: float = 100.0
const GOLDEN: float = 0.61803398875

var def: CloudSkyDef
var level: CloudLevel.Kind = CloudLevel.Kind.FLAT
## Lower and upper clouds now, shares of the sky.
var cover: Vector2 = Vector2.ZERO
var drift: Vector2 = Vector2.ZERO

var _land_color: Color
## Begin and end of the haze as map and weather want them, and as last written for the height of the eye.
var _haze_low: Vector2
var _haze_now: Vector2 = Vector2.INF
var _air: WorldEnvironment
var _bound: Environment
## The material of the map: its colours are read, it is no longer drawn.
var _colors: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _sky: ShaderMaterial
var _quad: MeshInstance3D
var _view: ShaderMaterial
var _march: SubViewport
var _keep: SubViewport
var _march_look: ShaderMaterial
var _last_clip: Projection
var _last_eye: Vector3 = Vector3.INF
var _frame: int = 0
var _lit: PackedVector3Array = []
var _lit_height: float = INF
## Time and frames since the speed was last judged, and the best level that this computer can keep.
var _watched_s: float = 0.0
var _watched: int = 0
var _limit: CloudLevel.Kind = CloudLevel.Kind.FULL
var _draws: bool = true


## The sky for a map whose land goes on, or null when the map has no sun or sky. `land_color` = mean colour of the
## ground, which sends light back up.
static func create(map: Node3D, land_color: Color) -> CloudSky:
	var air: WorldEnvironment = map.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var suns: Array[Node] = map.find_children("*", "DirectionalLight3D", true, false)
	if air == null or air.environment == null or air.environment.sky == null or suns.is_empty():
		return null
	var sky: CloudSky = CloudSky.new()
	sky.name = "CloudSky"
	sky.def = load(DEF_PATH) as CloudSkyDef
	sky._air = air
	sky._sun = suns[0] as DirectionalLight3D
	sky._land_color = land_color
	sky.cover = sky.def.coverage_of(_weather())
	return sky


func _ready() -> void:
	# After the camera has found its place for this frame.
	process_priority = 1000
	_draws = DisplayServer.get_name() != "headless"
	level = _choose_level()
	Quality.tier_changed.connect(_on_tier_changed)
	_sky = ShaderMaterial.new()
	_sky.shader = load(FOLDER + "sky.gdshader")
	_sky.set_shader_parameter(&"weather_map", _weather_map())
	_sky.set_shader_parameter(&"upper_height", def.upper_height)
	if _draws:
		_build()
	RenderingServer.global_shader_parameter_set(&"cloud_weather", _weather_map())
	_share_shadow()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"cloud_shadow", Vector4.ZERO)


func _process(delta: float) -> void:
	if _air.environment != _bound:
		_bind_air()
	cover = cover.move_toward(def.coverage_of(_weather()), COVER_PER_S * delta)
	drift += (def.wind + WeatherState.wind_now()) * delta
	_share_shadow()
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var height: float = camera.global_position.y
	# In every frame: in steps the upper clouds would jump while the aircraft climbs (M8-103).
	RenderingServer.global_shader_parameter_set(&"sky_eye", sky_eye(camera.global_position, drift))
	_light_scene(height)
	if _draws:
		_draw_clouds(camera)
		_watch(delta)


## Height of the eye, and the way of the upper clouds seen from it. Without its place on the ground they went along with
## the aircraft, and nobody could ever reach them (M8-105).
static func sky_eye(eye: Vector3, drifted: Vector2) -> Vector3:
	return Vector3(eye.y, drifted.x - eye.x, drifted.y - eye.z)


## Light that the ground sends up: what sun and sky give it, less the shadows of the clouds, times its colour. Above
## the clouds their white tops take its place.
static func bounce(land: Color, sun: Color, sky: Color, sun_height: float, share: float, above: float) -> Color:
	var falls: Color = sun * (sun_height * (1.0 - 0.6 * share)) + sky
	var ground: Color = land.srgb_to_linear() * falls
	var clouds: Color = (sun * (0.55 * sun_height) + sky * 0.6) * 0.85
	return ground.lerp(clouds, above * share)


static func _weather() -> StringName:
	return WeatherState.active.target.id if WeatherState.active != null else &"clear"


static func _weather_map() -> Texture2D:
	return load(FOLDER + "cloud_weather.png") as Texture2D


func _choose_level() -> CloudLevel.Kind:
	var forced: String = OS.get_environment("CLOUDS")
	var api: String = RenderingServer.get_video_adapter_api_version()
	return mini(CloudLevel.choose(api, Quality.current_tier(), forced), _limit) as CloudLevel.Kind


func _on_tier_changed(_tier: QualityProfile.Tier) -> void:
	_use_level(_choose_level())


func _use_level(kind: CloudLevel.Kind) -> void:
	if kind == level:
		return
	level = kind
	if _draws:
		_build()


## Takes the environment over in the first frame: by then `MissionWeather` has copied it and holds the material of the
## map, whose colours it goes on writing.
func _bind_air() -> void:
	_bound = _air.environment
	var old: ProceduralSkyMaterial = _bound.sky.sky_material as ProceduralSkyMaterial
	if old != null:
		_colors = old
	var sky: Sky = Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_bound.sky = sky
	_bound.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_bound.ambient_light_sky_contribution = 1.0
	_lit.clear()


func _sun_light() -> Color:
	return _sun.light_color.srgb_to_linear() * _sun.light_energy


func _to_sun() -> Vector3:
	return _sun.global_basis.z.normalized()


## How far the eye is above the clouds, 0 to 1.
func _above(height: float) -> float:
	return smoothstep(lerpf(def.base, def.top, 0.2), def.top, height)


func _light_scene(height: float) -> void:
	var sun: Color = _sun_light()
	var sky: Color = _bound.ambient_light_color.srgb_to_linear() * _bound.ambient_light_energy
	var top: Color = _colors.sky_top_color.srgb_to_linear()
	var haze: Color = _bound.fog_light_color.srgb_to_linear()
	var up: float = maxf(_to_sun().y, 0.0)
	var from_below: Color = bounce(_land_color, sun, sky, up, cover.x, _above(height))
	var curve: float = lerpf(HAZE_CURVE.x, HAZE_CURVE.y, smoothstep(300.0, 1800.0, height))
	_bound.fog_depth_curve = lerpf(curve, HIGH_CURVE, smoothstep(2500.0, 9000.0, height))
	_open_haze(height)
	var now: PackedVector3Array = [_vector(sun), _vector(sky), _vector(top), _vector(haze), _vector(from_below)]
	if _draws and _view != null:
		# A cloud mixes the light of the sun and of the whole sky: whiter than the sun on the ground.
		var white: Color = Color.WHITE * (sun.r * 0.3 + sun.g * 0.6 + sun.b * 0.1)
		_view.set_shader_parameter(&"sun_light", _vector(sun.lerp(white, 0.65)))
		_view.set_shader_parameter(&"sky_light", _vector(sky.lerp(haze, 0.45)))
		_view.set_shader_parameter(
			&"ground_light", _vector(bounce(_land_color, sun, sky, up, cover.x, 0.0).lerp(sky, 0.3))
		)
		_view.set_shader_parameter(&"haze_color", _vector(haze))
		_view.set_shader_parameter(&"haze_m", _cloud_haze(height))
		_view.set_shader_parameter(&"view_m", _cloud_view(height))
	if not _differs(now) and absf(height - _lit_height) < HEIGHT_STEP_M:
		return
	_lit = now
	_lit_height = height
	_sky.set_shader_parameter(&"sun_light", now[0])
	_sky.set_shader_parameter(&"ambient_light", now[1])
	_sky.set_shader_parameter(&"top_color", now[2])
	_sky.set_shader_parameter(&"haze_color", now[3])
	_sky.set_shader_parameter(&"bounce_light", now[4])
	_sky.set_shader_parameter(&"to_sun", _to_sun())
	_sky.set_shader_parameter(&"upper_coverage", cover.y)


## The horizon moves away with the height. The weather may write the haze anew in every frame.
func _open_haze(height: float) -> void:
	var now: Vector2 = Vector2(_bound.fog_depth_begin, _bound.fog_depth_end)
	if not now.is_equal_approx(_haze_now):
		_haze_low = now
	_haze_now = _haze_low * WideAir.haze(height)
	_bound.fog_depth_begin = _haze_now.x
	_bound.fog_depth_end = _haze_now.y


func _cloud_haze(height: float) -> float:
	return def.haze_m * _haze_low.y / 10000.0 * (1.0 + WideAir.CLOUD_HAZE * WideAir.open(height))


## So far clouds are drawn.
static func _cloud_view(height: float) -> float:
	return lerpf(CLOUD_VIEW.x, CLOUD_VIEW.y, WideAir.open(height))


func _differs(now: PackedVector3Array) -> bool:
	if _lit.size() != now.size():
		return true
	for i: int in now.size():
		if (now[i] - _lit[i]).length() > LIGHT_STEP:
			return true
	return false


static func _vector(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


func _share_shadow() -> void:
	var sun: Vector3 = _to_sun()
	var aside: Vector2 = Vector2(sun.x, sun.z) / maxf(sun.y, 0.25)
	var dark: float = def.shadow * clampf(_sun.light_energy / 1.2, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"cloud_shadow", Vector4(drift.x, drift.y, cover.x, dark))
	RenderingServer.global_shader_parameter_set(
		&"cloud_shadow_way", Vector4(aside.x, aside.y, lerpf(def.base, def.top, 0.2), 1.0 / def.weather_width)
	)


## The parts that draw the lower clouds at the present level.
func _build() -> void:
	for old: Node in [_quad, _march, _keep]:
		if old != null:
			old.queue_free()
	_march = null
	_keep = null
	_last_eye = Vector3.INF
	var flat: bool = level == CloudLevel.Kind.FLAT
	_view = ShaderMaterial.new()
	_view.shader = load(FOLDER + ("cloud_flat.gdshader" if flat else "cloud_view.gdshader"))
	# Smoke, fire and tracers are drawn after the clouds.
	_view.render_priority = Material.RENDER_PRIORITY_MIN
	_describe_layer(_view)
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	_quad = MeshInstance3D.new()
	_quad.name = "Clouds"
	_quad.mesh = mesh
	_quad.material_override = _view
	_quad.layers = LAYER
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = NEVER_CULLED_M
	_quad.ignore_occlusion_culling = true
	add_child(_quad)
	if flat:
		return
	_march_look = ShaderMaterial.new()
	_march_look.shader = load(FOLDER + "cloud_march.gdshader")
	_march_look.set_shader_parameter(&"shape_map", load(FOLDER + "cloud_shape.png"))
	_march_look.set_shader_parameter(&"max_steps", CloudLevel.STEPS[level])
	_march_look.set_shader_parameter(&"sun_steps", CloudLevel.SUN_STEPS[level])
	_describe_layer(_march_look)
	var keep_look: ShaderMaterial = ShaderMaterial.new()
	keep_look.shader = load(FOLDER + "cloud_keep.gdshader")
	_march = _picture("March", _march_look)
	_keep = _picture("Keep", keep_look)
	keep_look.set_shader_parameter(&"picture", _march.get_texture())
	_march_look.set_shader_parameter(&"last_picture", _keep.get_texture())
	_view.set_shader_parameter(&"cloud_picture", _march.get_texture())


func _describe_layer(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"weather_map", _weather_map())
	material.set_shader_parameter(&"weather_width", def.weather_width)
	material.set_shader_parameter(&"cloud_base", def.base)
	material.set_shader_parameter(&"cloud_top", def.top)
	material.set_shader_parameter(&"upper_height", def.upper_height)


func _picture(title: String, material: ShaderMaterial) -> SubViewport:
	var view: SubViewport = SubViewport.new()
	view.name = title
	view.disable_3d = true
	view.use_hdr_2d = true
	view.transparent_bg = true
	view.size = CloudLevel.picture_size(level, _window())
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sheet: ColorRect = ColorRect.new()
	sheet.material = material
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.add_child(sheet)
	add_child(view)
	return view


func _window() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size) if get_window() == null else get_window().size


func _draw_clouds(camera: Camera3D) -> void:
	var eye: Vector3 = camera.global_position
	# The shader fills the picture wherever the quad stands, but Godot leaves out what stands behind the camera: it goes
	# along. At its first place the clouds vanished for everybody who flew more than 16 km away from the map (M8-102).
	_quad.global_position = eye
	_view.set_shader_parameter(&"drift", drift)
	_view.set_shader_parameter(&"coverage", cover.x)
	_view.set_shader_parameter(&"upper_coverage", cover.y)
	_view.set_shader_parameter(&"to_sun", _to_sun())
	if _march == null:
		return
	var size: Vector2i = CloudLevel.picture_size(level, _window())
	if _march.size != size:
		_march.size = size
		_keep.size = size
		_last_eye = Vector3.INF
	var place: Transform3D = camera.get_camera_transform()
	var lens: Projection = camera.get_camera_projection()
	_frame += 1
	var goes_on: bool = _last_eye.distance_to(eye) < JUMP_M
	_march_look.set_shader_parameter(&"keep_last", CloudLevel.KEEP[level] if goes_on else 0.0)
	_march_look.set_shader_parameter(&"last_world_to_clip", _last_clip)
	_march_look.set_shader_parameter(&"view_to_world", Projection(place))
	_march_look.set_shader_parameter(&"half_view", Vector2(1.0 / lens.x.x, 1.0 / lens.y.y))
	_march_look.set_shader_parameter(&"eye", eye)
	_march_look.set_shader_parameter(&"view_m", _cloud_view(eye.y))
	_march_look.set_shader_parameter(&"to_sun", _to_sun())
	_march_look.set_shader_parameter(&"drift", drift)
	_march_look.set_shader_parameter(&"coverage", cover.x)
	_march_look.set_shader_parameter(&"frame_shift", fmod(_frame * GOLDEN, 1.0))
	_last_clip = lens * Projection(place.affine_inverse())
	_last_eye = eye


## A computer that cannot keep up gets the next lighter level for the rest of the flight.
func _watch(delta: float) -> void:
	if level == CloudLevel.Kind.FLAT or OS.get_environment("CLOUDS") != "":
		return
	_watched += 1
	_watched_s += delta
	if _watched_s < CloudLevel.SLOW_S:
		return
	if _watched_s / _watched > CloudLevel.SLOW_FRAME_S:
		_limit = (level - 1) as CloudLevel.Kind
		_use_level(_limit)
	_watched_s = 0.0
	_watched = 0
