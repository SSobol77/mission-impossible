# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Heights of the whole authored terrain of every biome, 50 m apart (M8-96): the generated land of the slim version
## starts at their border. Run after changing a terrain:
##   godot --headless --path . -s tools/gen_wide_rim.gd               # write content/terrain/rim/<biome>.tres
##   godot --headless --path . -s tools/gen_wide_rim.gd -- --check    # compare, exit code 1 when stale
extends SceneTree

const MAPS: Dictionary[String, String] = {
	"border_skies": "res://content/missions/m00/map.tscn",
	"iron_valley": "res://content/missions/m06/map.tscn",
	"ash_coast": "res://content/missions/m11/map.tscn",
	"red_citadel": "res://content/missions/m16/map.tscn",
	"green_plateau": "res://content/maps/green_plateau/map.tscn",
	"death_valley": "res://content/maps/death_valley/map.tscn",
}
const OUT: String = "res://content/terrain/rim/%s.tres"
const TEXT: String = """[gd_resource type="Resource" script_class="TerrainFloorDef" format=3]

[ext_resource type="Script" path="res://src/data/terrain_floor_def.gd" id="1_grid"]

[resource]
script = ExtResource("1_grid")
origin = Vector2(-3000, -3000)
cell_size = 50.0
columns = 121
heights = PackedFloat32Array(%s)
"""


func _initialize() -> void:
	await process_frame
	var check: bool = OS.get_cmdline_user_args().has("--check")
	var stale: int = 0
	for biome: String in MAPS:
		var text: String = TEXT % ", ".join(_heights(MAPS[biome]))
		var path: String = OUT % biome
		if check:
			if FileAccess.get_file_as_string(path) != text:
				printerr("stale: %s (run tools/gen_wide_rim.gd)" % path)
				stale += 1
			continue
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	print("wide rim: %s" % ("%d stale" % stale if check else "written"))
	quit(1 if stale > 0 else 0)


func _heights(map_path: String) -> PackedStringArray:
	var map: Node3D = (load(map_path) as PackedScene).instantiate()
	root.add_child(map)
	var surface: GroundSurface = GroundSurface.new()
	for part: Node in map.get_node(^"Terrain").get_children():
		if part.name.begins_with("Terrain"):
			for mesh: Node in part.find_children("*", "MeshInstance3D", true, false):
				GroundSurface._add(surface._ground, mesh as MeshInstance3D)
	var out: PackedStringArray = PackedStringArray()
	for j: int in 121:
		for i: int in 121:
			# The ray has to meet a triangle, also at the border.
			var x: float = clampf(-3000.0 + i * 50.0, -2999.95, 2999.9)
			var z: float = clampf(-3000.0 + j * 50.0, -2999.95, 2999.9)
			var height: float = surface.height_at(x, z)
			assert(not is_nan(height), "no ground at %s %s of %s" % [x, z, map_path])
			out.append(str(snappedf(height, 0.01)))
	map.free()
	return out
