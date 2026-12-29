# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Renders the pictures of the skirmish maps (`SkirmishMapDef.picture`, duel and Dogfight setup) from a high
## point beside the arena: assets/ui/maps/ui_neu_map_<id>.jpg. Run again after changing one of the maps:
## xvfb-run -a godot --rendering-driver opengl3 --resolution 640x360 --path . res://tools/gen_map_pictures.tscn
## MAP_PICTURE_TRIAL=/tmp/dir writes every pose of `TRIAL_POSES` as PNG there instead.
extends Node

const SIZE: Vector2i = Vector2i(480, 272)
const OUT: String = "res://assets/ui/maps/ui_neu_map_%s.jpg"
const CONFIG: String = "res://content/missions/test_flight/dogfight.tres"
const WAIT_FRAMES: int = 6
## Camera position per map id; it looks at the origin.
const POSES: Dictionary[StringName, Vector3] = {
	&"border_fields": Vector3(0.0, 420.0, 1500.0),
	&"green_plateau": Vector3(-1300.0, 380.0, 900.0),
	&"death_valley": Vector3(-1400.0, 450.0, -900.0),
}
const TRIAL_POSES: Array[Vector3] = [
	Vector3(0.0, 420.0, 1500.0),
	Vector3(1300.0, 380.0, 900.0),
	Vector3(-1300.0, 380.0, 900.0),
	Vector3(-1400.0, 450.0, -900.0),
	Vector3(1400.0, 450.0, -900.0),
	Vector3(0.0, 330.0, -1600.0),
]

var _viewport: SubViewport = SubViewport.new()
var _camera: Camera3D = Camera3D.new()


func _ready() -> void:
	Quality.set_session_tier(QualityProfile.Tier.HIGH)
	_viewport.size = SIZE * 2
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_camera.far = 9000.0
	_camera.fov = 48.0
	_viewport.add_child(_camera)
	_run()


func _run() -> void:
	var trial: String = OS.get_environment("MAP_PICTURE_TRIAL")
	for def: SkirmishMapDef in (load(CONFIG) as DogfightConfig).maps:
		var map: Node3D = (load(def.map_path) as PackedScene).instantiate() as Node3D
		_viewport.add_child(map)
		var woods: MapWoods = MapWoods.add_to(map)
		if woods != null:
			woods.show_all_trees()
		if trial == "":
			var image: Image = await _shot(POSES[def.id])
			var err: Error = image.save_jpg(ProjectSettings.globalize_path(OUT % def.id), 0.9)
			print("gen_map_pictures: %s %s" % [OUT % def.id, error_string(err)])
		else:
			for i: int in TRIAL_POSES.size():
				(await _shot(TRIAL_POSES[i])).save_png("%s/%s_%d.png" % [trial, def.id, i])
		_viewport.remove_child(map)
		map.queue_free()
	get_tree().quit()


func _shot(from: Vector3) -> Image:
	_camera.look_at_from_position(from, Vector3.ZERO)
	_camera.current = true
	for i: int in WAIT_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	return image
