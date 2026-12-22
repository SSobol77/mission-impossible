# SPDX-License-Identifier: GPL-2.0-only
## Top-down mission map preview for the briefing (M3-07): markers of the mission map read from its
## PackedScene state (`MapMarkers.points_in_packed_scene`, no instantiation). North (-Z) up.
## Player spawn: white triangle; spawns: team-coloured triangles; areas and capture points:
## circles; objective markers of the mission get a ring and a number (their order in
## `MissionDef.referenced_markers()`, M8-09: never the raw marker id, which is not player text).
## Fits all markers with a margin.
class_name MapPreview
extends Control

const MARGIN: float = 0.12
const LAND: Color = Color(0.24, 0.36, 0.22)

var points: Array[Dictionary] = []
var highlighted: Array[StringName] = []
var player_marker: StringName = &"spawn_blue_player"


func set_mission(mission: MissionDef) -> void:
	points = MapMarkers.points_in_packed_scene(mission.map_scene)
	highlighted = mission.referenced_markers()
	queue_redraw()


## Ground rectangle covering all points and their radii.
static func bounds_of(p_points: Array[Dictionary]) -> Rect2:
	if p_points.is_empty():
		return Rect2(-500, -500, 1000, 1000)
	var first: Vector2 = p_points[0]["position"]
	var rect: Rect2 = Rect2(first, Vector2.ZERO)
	for point: Dictionary in p_points:
		var pos: Vector2 = point["position"]
		var radius: float = point["radius"]
		rect = rect.merge(Rect2(pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))
	return rect


## Maps a ground point into `view` (aspect kept, centred, MARGIN on every side).
static func to_view(point: Vector2, ground: Rect2, view: Vector2) -> Vector2:
	var inner: Vector2 = view * (1.0 - 2.0 * MARGIN)
	var scale: float = minf(inner.x / maxf(ground.size.x, 1.0), inner.y / maxf(ground.size.y, 1.0))
	var offset: Vector2 = (view - ground.size * scale) * 0.5
	return offset + (point - ground.position) * scale


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LAND)
	var ground: Rect2 = bounds_of(points)
	var scale: float = (
		to_view(ground.position + Vector2(1, 0), ground, size).x - to_view(ground.position, ground, size).x
	)
	var font: Font = get_theme_default_font()
	for point: Dictionary in points:
		var ground_pos: Vector2 = point["position"]
		var at: Vector2 = to_view(ground_pos, ground, size)
		var team: int = point["team"]
		var color: Color = MapMarkers.team_color(team as Team.Faction)
		var kind: String = point["kind"]
		var marker_id: StringName = point["id"]
		var radius_m: float = point["radius"]
		var radius_px: float = maxf(radius_m * scale, 6.0)
		if marker_id == player_marker:
			_triangle(at, 14.0, Color.WHITE)
		elif kind == "SpawnMarker3D":
			_triangle(at, 10.0, color)
		elif kind != "":
			draw_arc(at, radius_px, 0.0, TAU, 32, color, 3.0)
		if highlighted.has(marker_id):
			draw_arc(at, radius_px + 8.0, 0.0, TAU, 32, HudContacts.color(HudContacts.Kind.OBJECTIVE), 3.0)
			var label: String = label_of(marker_id)
			draw_string(font, at + Vector2(radius_px + 10.0, 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)


## Number shown next to an objective marker ("1", "2", ...), "" for other markers.
func label_of(marker_id: StringName) -> String:
	var index: int = highlighted.find(marker_id)
	return str(index + 1) if index >= 0 else ""


func _triangle(at: Vector2, half: float, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array([at + Vector2(0, -half), at + Vector2(half, half), at + Vector2(-half, half)]), color
	)
