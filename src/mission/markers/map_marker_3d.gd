# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Base of point/area markers placed in mission maps (M3-02). `marker_id` must be unique per map.
## In the editor the marker draws a team-coloured visual (`_build_visual`) and warns about empty or
## duplicate ids; at runtime it is a plain Node3D with data.
@tool
class_name MapMarker3D
extends Node3D

@export var marker_id: StringName = &"":
	set(value):
		marker_id = value
		MapMarkers.refresh_scene_warnings(self)
@export var team: Team.Faction = Team.Faction.NEUTRAL:
	set(value):
		team = value
		_refresh_visual()


func _ready() -> void:
	_refresh_visual()


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		MapMarkers.refresh_scene_warnings(self)


func _exit_tree() -> void:
	if Engine.is_editor_hint() and is_inside_tree():
		MapMarkers.refresh_scene_warnings(self)


func map_marker_id() -> StringName:
	return marker_id


func team_color() -> Color:
	return MapMarkers.team_color(team)


## Position on the ground plane (x, z).
func ground_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func _get_configuration_warnings() -> PackedStringArray:
	return MapMarkers.warnings_for(self)


func _refresh_visual() -> void:
	if Engine.is_editor_hint() and is_inside_tree():
		MapMarkers.set_visual(self, _build_visual(), team_color())


## Subclass hook: editor mesh of this marker.
func _build_visual() -> Mesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 6.0
	mesh.height = 12.0
	return mesh
