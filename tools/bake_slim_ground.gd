# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Bakes the ground of the slim version (M8-82): one colour picture of each terrain from above, drawn once with the
## full ground shaders, so that old graphics cards only read a texture. Run after changing a terrain or its shader:
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 640x360 --path . res://tools/bake_slim_ground.tscn
## Env: BAKE_TERRAINS=testmap,iron_valley (default: all).
extends Node

## Terrain -> a map that shows it.
const MAPS: Dictionary[String, String] = {
	"testmap": "res://content/missions/m03/map.tscn",
	"iron_valley": "res://content/missions/m08/map.tscn",
	"ash_coast": "res://content/missions/m12/map.tscn",
	"red_citadel": "res://content/missions/m18/map.tscn",
}
const HEIGHT_M: float = 3000.0
const SETTLE_FRAMES: int = 5
const QUALITY: float = 0.88


func _ready() -> void:
	RenderingServer.global_shader_parameter_set(&"woods_place", Vector3.ZERO)
	RenderingServer.global_shader_parameter_set(&"ground_quality", 1.0)
	var wanted: PackedStringArray = OS.get_environment("BAKE_TERRAINS").split(",", false)
	for terrain: String in MAPS:
		if wanted.is_empty() or wanted.has(terrain):
			await _bake(terrain)
	get_tree().quit()


func _bake(terrain: String) -> void:
	var stage: SubViewport = SubViewport.new()
	stage.own_world_3d = true
	stage.size = Vector2i.ONE * SlimGround.SIDE_PX
	stage.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var map: Node3D = (load(MAPS[terrain]) as PackedScene).instantiate()
	for part: Node in map.get_children():
		if part.name != &"Terrain":
			map.remove_child(part)
			part.queue_free()
	stage.add_child(map)
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SlimGround.WIDTH_M
	camera.near = 1.0
	camera.far = HEIGHT_M + 1000.0
	stage.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, HEIGHT_M, 0.0), Vector3.ZERO, Vector3.FORWARD)
	camera.current = true
	for i: int in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image: Image = stage.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var path: String = SlimGround.PICTURE % terrain
	var err: Error = image.save_webp(ProjectSettings.globalize_path(path), true, QUALITY)
	print("bake_slim_ground: %s %s" % [path, error_string(err)])
	stage.queue_free()
