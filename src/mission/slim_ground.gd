# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ground pictures of the slim version (M8-82, tools/bake_slim_ground.gd): the ground shaders of that version read one
## picture of the terrain from above instead of working the ground out for every pixel.
class_name SlimGround
extends RefCounted

const PICTURE: String = "res://assets/env/slim/env_neu_slim_ground_%s.webp"
const SIDE_PX: int = 4096
## Ground width that a picture shows, around the middle of the map.
const WIDTH_M: float = 6400.0
const TERRAINS: Array[String] = ["testmap", "iron_valley", "ash_coast", "red_citadel"]

# The renderer keeps only the id of a global texture.
static var _picture: Texture2D


## Name of the terrain that `map` is built on, or "" when it has no baked picture.
static func terrain_of(map: Node) -> String:
	for part: Node in map.find_children("*", "Node3D", true, false):
		for terrain: String in TERRAINS:
			if part.scene_file_path.contains("env_neu_%s_terrain" % terrain):
				return terrain
	return ""


## Shows the picture of the terrain of `map` to the ground shaders. Does nothing in the full version.
static func show_for(map: Node) -> void:
	if not SlimBuild.is_active():
		return
	var terrain: String = terrain_of(map)
	if terrain == "":
		return
	# The picture shows the roads as well.
	var roads: Node3D = map.get_node_or_null(^"Terrain/Roads") as Node3D
	if roads != null:
		roads.visible = false
	_picture = load(PICTURE % terrain) as Texture2D
	RenderingServer.global_shader_parameter_set(&"slim_ground", _picture)
