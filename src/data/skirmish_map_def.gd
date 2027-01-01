# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A map the player can choose for the dogfight (M8-27): its scene and the layout of the fight on it.
## The scene is a path, so the setup page can list the maps without loading them.
class_name SkirmishMapDef
extends Resource

## Stable id, used in the scene parameters.
@export var id: StringName = &""
@export var name_key: String = ""
## Small picture for the setup page.
@export var picture: Texture2D
@export_file("*.tscn") var map_path: String = ""
## The same ground with the roads that go on beyond its border, for the slim version with its generated land (M8-98);
## empty where `map_path` has them itself.
@export_file("*.tscn") var wide_map_path: String = ""
@export var player_spawn: Vector2 = Vector2(0.0, 1200.0)
@export_range(0.0, 360.0) var player_heading: float = 0.0
## First enemy spawn (XZ).
@export var enemy_spawn: Vector2 = Vector2(0.0, -900.0)
@export_range(0.0, 360.0) var enemy_heading: float = 180.0
## Height at which both sides meet where the land is large and the air real (M8-101); 0 = the height band of the
## aircraft, as everywhere else.
@export_range(0.0, 12000.0, 100.0, "suffix:m") var meeting_height: float = 0.0
## Centre the AI patrols around (where the fight happens).
@export var arena_center: Vector2 = Vector2.ZERO
## World positions of AA sites (x, terrain height, z).
@export var aa_positions: PackedVector3Array = PackedVector3Array()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"" or name_key == "":
		errors.append("id and name_key are required")
	if picture == null:
		errors.append("picture is required")
	if not ResourceLoader.exists(map_path, "PackedScene"):
		errors.append("map_path does not name a scene: %s" % map_path)
	if wide_map_path != "" and not ResourceLoader.exists(wide_map_path, "PackedScene"):
		errors.append("wide_map_path does not name a scene: %s" % wide_map_path)
	return errors


## Height of the first and every later life here, m; 0 = that of the aircraft's band.
func start_height() -> float:
	return meeting_height if SlimBuild.has_new_flight() else 0.0


## The scene of a dogfight or a duel here.
func scene_path() -> String:
	return wide_map_path if wide_map_path != "" and SlimBuild.has_wide_land() else map_path
