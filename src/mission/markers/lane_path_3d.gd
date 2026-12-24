# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A ground or air route (convoys, ground pushes, bomber lanes). A `Path3D`, so it cannot inherit
## MapMarker3D; it implements the same marker contract (`map_marker_id()`, unique id warning).
@tool
class_name LanePath3D
extends Path3D

@export var marker_id: StringName = &"":
	set(value):
		marker_id = value
		MapMarkers.refresh_scene_warnings(self)
@export var team: Team.Faction = Team.Faction.NEUTRAL:
	set(value):
		team = value
		_refresh_visual()
## Followers loop back to the start instead of stopping at the end.
@export var looped: bool = false


func _ready() -> void:
	if Engine.is_editor_hint() and not curve_changed.is_connected(_refresh_visual):
		curve_changed.connect(_refresh_visual)
	_refresh_visual()


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		MapMarkers.refresh_scene_warnings(self)


func map_marker_id() -> StringName:
	return marker_id


func team_color() -> Color:
	return MapMarkers.team_color(team)


## World-space points of the baked curve.
func world_points() -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if curve == null:
		return out
	for p: Vector3 in curve.get_baked_points():
		out.append(global_transform * p)
	return out


func length() -> float:
	return curve.get_baked_length() if curve != null else 0.0


## World position at `distance` metres along the lane (clamped, or wrapped when looped).
func position_at(distance: float) -> Vector3:
	if curve == null or curve.point_count == 0:
		return global_position
	var total: float = curve.get_baked_length()
	var d: float = fposmod(distance, total) if looped and total > 0.0 else clampf(distance, 0.0, total)
	return global_transform * curve.sample_baked(d)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = MapMarkers.warnings_for(self)
	if curve == null or curve.point_count < 2:
		warnings.append("A lane needs a curve with at least 2 points.")
	return warnings


func _refresh_visual() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree() or curve == null or curve.point_count < 2:
		return
	var mesh: ImmediateMesh = ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p: Vector3 in curve.get_baked_points():
		mesh.surface_add_vertex(p + Vector3.UP * 2.0)
	mesh.surface_end()
	MapMarkers.set_visual(self, mesh, team_color())
	update_configuration_warnings()
