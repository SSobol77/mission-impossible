# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Renders the pictures of the mission briefing (M8-14) from the game's own content, so they always show
## the real terrain and aircraft: `assets/ui/briefing/ui_neu_briefing_<mission>.jpg`, the mission map from
## above in the frame of `MapPreview` (same ground rectangle, north up), and `ui_<blu|red>_side_<aircraft>.png`,
## a grey side view of every aircraft. Run again after changing a map, its markers or an airframe:
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 640x360 --path . res://tools/gen_briefing_art.tscn
## BRIEFING_MISSIONS=m01,m02 limits the maps (none = aircraft only). Needs a real renderer, so CI
## only checks that the files exist (tests/integration/ui/test_screen_designs.gd).
extends Node

const OUT: String = "res://assets/ui/briefing/"
const MAP_SIZE: Vector2i = Vector2i(1024, 1170)
const SIDE_SIZE: Vector2i = Vector2i(320, 160)
const WAIT_FRAMES: int = 5
const MEAN_LUMINANCE: float = 0.3
## Relative spread of brightness that flat biomes are stretched to.
const SPREAD: float = 0.28
const CAMERA_HEIGHT: float = 3000.0

var _viewport: SubViewport
var _camera: Camera3D


func _ready() -> void:
	Quality.set_session_tier(QualityProfile.Tier.HIGH)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 1.0
	_camera.far = CAMERA_HEIGHT + 1000.0
	_viewport.add_child(_camera)
	_run()


func _run() -> void:
	var wanted: PackedStringArray = OS.get_environment("BRIEFING_MISSIONS").split(",", false)
	var campaign: CampaignDef = load(CampaignMap.CAMPAIGN) as CampaignDef
	for node: CampaignMissionDef in campaign.missions:
		if wanted.is_empty() or wanted.has(String(node.id)):
			await _render_map(node)
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		if file.ends_with(".tres"):
			await _render_side(load("res://content/aircraft/" + file) as AircraftDef)
	get_tree().quit()


func _render_map(node: CampaignMissionDef) -> void:
	var mission: MissionDef = load(node.mission_path) as MissionDef
	var ground: Rect2 = MapPreview.bounds_of(MapMarkers.points_in_packed_scene(mission.map_scene))
	var map: Node3D = mission.map_scene.instantiate() as Node3D
	_viewport.size = MAP_SIZE
	_viewport.transparent_bg = false
	_viewport.add_child(map)
	var woods: MapWoods = MapWoods.add_to(map)
	if woods != null:
		woods.show_all_trees()
	var environment: WorldEnvironment = map.find_child("WorldEnvironment", true, false) as WorldEnvironment
	# Night and weather would hide the terrain: every map gets the same soft daylight.
	if environment != null:
		environment.environment = _daylight()
	for child: Node in map.find_children("*", "DirectionalLight3D", true, false):
		(child as DirectionalLight3D).visible = false
	var sun: DirectionalLight3D = _sun(1.0)
	var view: Vector2 = Vector2(MAP_SIZE)
	var origin: Vector2 = MapPreview.to_view(Vector2.ZERO, ground, view)
	var scale_px: float = MapPreview.to_view(Vector2.RIGHT, ground, view).x - origin.x
	var middle: Vector2 = (view * 0.5 - origin) / scale_px
	_camera.size = view.y / scale_px
	_camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(middle.x, CAMERA_HEIGHT, middle.y)).looking_at(
		Vector3(middle.x, 0.0, middle.y), Vector3.FORWARD
	)
	_camera.current = true
	await _settle()
	var path: String = MapPreview.picture_path(node.mission_path)
	var err: Error = _graded(_viewport.get_texture().get_image()).save_jpg(ProjectSettings.globalize_path(path), 0.88)
	print("gen_briefing_art: %s %s" % [path, error_string(err)])
	for old: Node in [map, sun]:
		_viewport.remove_child(old)
		old.queue_free()


func _daylight() -> Environment:
	var out: Environment = Environment.new()
	out.background_mode = Environment.BG_COLOR
	out.background_color = Color(0.12, 0.15, 0.13)
	out.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	out.ambient_light_color = Color(0.8, 0.88, 0.95)
	out.ambient_light_energy = 0.55
	return out


func _sun(energy: float) -> DirectionalLight3D:
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, -65.0, 0.0)
	light.light_energy = energy
	light.light_specular = 0.0
	_viewport.add_child(light)
	return light


## Aerial photograph look of the design: muted, dark and equally bright for every biome.
func _graded(image: Image) -> Image:
	image.convert(Image.FORMAT_RGB8)
	var small: Image = image.duplicate() as Image
	small.resize(32, 32, Image.INTERPOLATE_TRILINEAR)
	var total: float = 0.0
	var squares: float = 0.0
	for i: int in 1024:
		var light: float = small.get_pixel(i % 32, floori(i / 32.0)).get_luminance()
		total += light
		squares += light * light
	var mean: float = maxf(total / 1024.0, 0.001)
	var spread: float = sqrt(maxf(squares / 1024.0 - mean * mean, 0.0)) / mean
	# Contrast works around middle grey, so the picture is brought there first.
	image.adjust_bcs(clampf(0.5 / mean, 0.4, 4.0), 1.0, 1.0)
	image.adjust_bcs(1.0, clampf(SPREAD / maxf(spread, 0.01), 0.85, 1.7), 0.6)
	image.adjust_bcs(MEAN_LUMINANCE * 2.0, 1.0, 1.0)
	return image


func _render_side(def: AircraftDef) -> void:
	var scene: PackedScene = def.model_scene if def.model_scene != null else load(HangarScreen.DEFAULT_MODEL)
	var model: Node3D = scene.instantiate() as Node3D
	_viewport.size = SIDE_SIZE * 2
	_viewport.transparent_bg = true
	_viewport.add_child(model)
	var light: DirectionalLight3D = _sun(0.75)
	var bounds: AABB = AABB()
	var grey: StandardMaterial3D = StandardMaterial3D.new()
	grey.albedo_color = Color(0.78, 0.82, 0.85)
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = child as MeshInstance3D
		part.material_override = grey
		var box: AABB = part.global_transform * part.get_aabb()
		bounds = box if not bounds.has_volume() else bounds.merge(box)
	var middle: Vector3 = bounds.get_center()
	_camera.size = maxf(bounds.size.y, bounds.size.z * float(SIDE_SIZE.y) / float(SIDE_SIZE.x)) * 1.04
	# The nose points left as in the design.
	_camera.global_transform = Transform3D(Basis.IDENTITY, middle + Vector3(-100.0, 0.0, 0.0)).looking_at(
		middle, Vector3.UP
	)
	_camera.current = true
	await _settle()
	var image: Image = _viewport.get_texture().get_image()
	image.resize(SIDE_SIZE.x, SIDE_SIZE.y, Image.INTERPOLATE_LANCZOS)
	var path: String = BriefingScreen.side_view_path(def)
	var err: Error = image.save_png(ProjectSettings.globalize_path(path))
	print("gen_briefing_art: %s %s" % [path, error_string(err)])
	for node: Node in [model, light]:
		_viewport.remove_child(node)
		node.queue_free()


func _settle() -> void:
	for i: int in WAIT_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
