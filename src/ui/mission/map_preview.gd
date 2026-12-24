# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Framed reconnaissance picture of the briefing (M3-07, M8-14 after the owner's design): the mission's real
## terrain from above (`tools/gen_briefing_art.gd`; plain ground for missions without a picture) under a
## live overlay read from the map scene (`MapMarkers.points_in_packed_scene`, no instantiation). North (-Z) up.
## Player spawn: white aircraft, with a dashed route through the targets; targets of the shown objectives:
## golden rings with a numbered tag (their order in `highlighted`, M8-09: never the raw marker id, which is not
## player text); other spawns: small team-coloured triangles; other areas: thin circles.
## Rulers count metres from the middle of the map. Everything fits the picture with a margin.
class_name MapPreview
extends Control

const MARGIN: float = 0.15
## Terrain picture of a campaign mission (tools/gen_briefing_art.gd), "%s" = mission folder name.
const PICTURE: String = "res://assets/ui/briefing/ui_neu_briefing_%s.jpg"
const LAND: Color = Color(0.24, 0.36, 0.22)
## Darkens the daylight picture to the design's green dusk.
const PICTURE_TINT: Color = Color(0.56, 0.62, 0.55)
## Haze over the picture: calms the fields so the overlay stays readable.
const HAZE: Color = Color(0.13, 0.19, 0.14, 0.38)
const GOLD: Color = Color(0.95, 0.75, 0.42)
const PALE: Color = Color(0.85, 0.88, 0.82, 0.85)
const TARGET_RED: Color = Color(0.78, 0.2, 0.12)
## Width / height of the frame and its opening as a part of it (ui_neu_briefing_frame, rim left out).
const FRAME_ASPECT: float = 1104.0 / 1244.0
const FRAME_RIM: Vector2 = Vector2(10.0 / 1104.0, 10.0 / 1244.0)
const OPENING: Rect2 = Rect2(0.031, 0.026, 0.938, 0.944)
## Width of the opening in units on the 1080-unit design; the overlay scales with it.
const DESIGN_WIDTH: float = 790.0
const RULER_STEPS_M: Array[float] = [50.0, 100.0, 200.0, 250.0, 500.0, 1000.0, 2000.0, 5000.0]
const MAX_ROUTE_STOPS: int = 8

var points: Array[Dictionary] = []
## Marker ids of the targets, in objective order.
var highlighted: Array[StringName] = []
var player_marker: StringName = &"spawn_blue_player"

var _mission: MissionDef
var _photo: Texture2D
var _side_view: Texture2D
var _recon: ReconTargetsDef
var _frame: Texture2D = UiScreenTheme.picture("briefing_frame")
var _camera_icon: Texture2D = UiScreenTheme.picture("icon_camera")
var _aim_icon: Texture2D = UiScreenTheme.picture("icon_crosshair")
## Scale of the overlay: 1 on the 1080-unit design.
var _unit: float = 1.0


func set_mission(mission: MissionDef) -> void:
	_mission = mission
	points = MapMarkers.points_in_packed_scene(mission.map_scene)
	highlighted = targets_of(mission)
	_recon = null
	for objective: ObjectiveDef in BriefingScreen.shown_objectives(mission):
		if objective is ReconTargetsDef and _recon == null:
			_recon = objective
	var path: String = picture_path(mission.resource_path)
	_photo = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if not mission.allowed_aircraft.is_empty():
		_side_view = BriefingScreen.side_view(mission.allowed_aircraft[0])
	queue_redraw()


## Markers of the objectives the briefing shows: places to photograph, reach, protect or destroy (a group of
## targets counts as its spawn marker). Optional objectives count only when the others have no place.
static func targets_of(mission: MissionDef) -> Array[StringName]:
	var needed: Array[ObjectiveDef] = []
	var optional: Array[ObjectiveDef] = []
	for objective: ObjectiveDef in BriefingScreen.shown_objectives(mission):
		if objective.role in [ObjectiveDef.Role.PRIMARY, ObjectiveDef.Role.STAGE]:
			needed.append(objective)
		else:
			optional.append(objective)
	var out: Array[StringName] = _places_of(mission, needed)
	return out if not out.is_empty() else _places_of(mission, optional)


static func _places_of(mission: MissionDef, objectives: Array[ObjectiveDef]) -> Array[StringName]:
	var out: Array[StringName] = []
	for objective: ObjectiveDef in objectives:
		var ids: Array[StringName] = objective.referenced_markers()
		if objective is DestroyTargetsDef:
			var destroy: DestroyTargetsDef = objective
			var groups: Array[StringName] = destroy.extra_groups.duplicate()
			groups.push_front(destroy.target_group)
			for group_id: StringName in groups:
				var group: SpawnGroupDef = mission.spawn_group(group_id)
				if group != null:
					ids.append(group.spawn_marker)
		for id: StringName in ids:
			if id != &"" and not out.has(id):
				out.append(id)
	return out


static func picture_path(mission_path: String) -> String:
	return PICTURE % mission_path.get_base_dir().get_file()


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


## Largest frame that fits `view`, centred.
static func frame_rect(view: Vector2) -> Rect2:
	var width: float = minf(view.x, view.y * FRAME_ASPECT)
	var box: Vector2 = Vector2(width, width / FRAME_ASPECT)
	return Rect2((view - box) * 0.5, box)


## The visible picture inside the frame.
static func opening(view: Vector2) -> Rect2:
	var frame: Rect2 = frame_rect(view)
	return Rect2(frame.position + OPENING.position * frame.size, OPENING.size * frame.size)


## Distance of the ruler's numbers in metres: a round step with at most four of them on each side.
static func ruler_step(half_m: float) -> float:
	for step: float in RULER_STEPS_M:
		if half_m / step <= 4.0:
			return step
	return RULER_STEPS_M[-1]


## Number shown next to a target ("1", "2", ...), "" for other markers.
func label_of(marker_id: StringName) -> String:
	var index: int = highlighted.find(marker_id)
	return str(index + 1) if index >= 0 else ""


## Targets in flying order: from the player's spawn always to the nearest one left.
static func route(from: Vector2, stops: Array[Vector2]) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([from])
	var left: Array[Vector2] = stops.duplicate()
	while not left.is_empty():
		var at: Vector2 = out[-1]
		var best: int = 0
		for i: int in left.size():
			if at.distance_squared_to(left[i]) < at.distance_squared_to(left[best]):
				best = i
		out.append(left[best])
		left.remove_at(best)
	return out


func _draw() -> void:
	var view: Rect2 = opening(size)
	if not view.has_area():
		return
	_unit = view.size.x / DESIGN_WIDTH
	var under_frame: Rect2 = view.grow(4.0)
	if _photo != null:
		draw_texture_rect(_photo, view, false, PICTURE_TINT)
		draw_rect(view, HAZE)
	else:
		draw_rect(under_frame, LAND * PICTURE_TINT)
	var ground: Rect2 = bounds_of(points)
	var origin: Vector2 = view.position + to_view(Vector2.ZERO, ground, view.size)
	var scale: float = to_view(Vector2.RIGHT, ground, view.size).x - to_view(Vector2.ZERO, ground, view.size).x
	_draw_grid(view, scale)
	_draw_range(view)
	_draw_markers(origin, scale)
	_draw_route(origin, scale)
	_draw_targets(origin, scale, view)
	_draw_compass(view.position + Vector2(view.size.x - 98.0 * _unit, 116.0 * _unit), 48.0 * _unit)
	_draw_captions(view)
	for piece: Rect2 in BracketStyleBox.pieces(view.grow(-24.0 * _unit), 50.0 * _unit, 4.0 * _unit):
		draw_rect(piece, GOLD)
	var frame: Rect2 = frame_rect(size)
	draw_texture_rect(
		_frame,
		frame.grow_individual(
			FRAME_RIM.x * frame.size.x,
			FRAME_RIM.y * frame.size.y,
			FRAME_RIM.x * frame.size.x,
			FRAME_RIM.y * frame.size.y
		),
		false
	)


## Grid lines, tick marks and numbers along the four sides, in metres from the middle.
func _draw_grid(view: Rect2, scale: float) -> void:
	var middle: Vector2 = view.get_center()
	var step_m: float = ruler_step(view.size.y * 0.5 * 0.72 / scale)
	var step: float = step_m * scale
	var line: Color = Color(PALE, 0.09)
	var tick: Color = Color(PALE, 0.5)
	var inset: float = 30.0 * _unit
	for i: int in range(-24, 25):
		var major: bool = i % 5 == 0
		var length: float = (22.0 if major else 11.0) * _unit
		var x: float = middle.x + i * step / 5.0
		var y: float = middle.y + i * step / 5.0
		if absf(x - middle.x) < view.size.x * 0.5 - 60.0 * _unit:
			for edge: float in [view.position.y + inset, view.end.y - inset]:
				var inward: float = length if edge < middle.y else -length
				draw_line(Vector2(x, edge), Vector2(x, edge + inward), tick, 1.5 * _unit)
			if major:
				draw_line(Vector2(x, view.position.y), Vector2(x, view.end.y), line, 1.5 * _unit)
		if absf(y - middle.y) < view.size.y * 0.5 - 170.0 * _unit:
			for edge: float in [view.position.x + inset, view.end.x - inset]:
				var inward: float = length if edge < middle.x else -length
				draw_line(Vector2(edge, y), Vector2(edge + inward, y), tick, 1.5 * _unit)
			if major:
				draw_line(Vector2(view.position.x, y), Vector2(view.end.x, y), line, 1.5 * _unit)
				var text: String = str(roundi(absf(i / 5.0 * step_m)))
				_text(Vector2(view.position.x + inset + 28.0 * _unit, y), text, HORIZONTAL_ALIGNMENT_LEFT)
				# The compass takes the upper right corner.
				if y > view.position.y + 210.0 * _unit:
					_text(Vector2(view.end.x - inset - 28.0 * _unit, y), text, HORIZONTAL_ALIGNMENT_RIGHT)
		if major and absf(i) <= 5:
			var number: String = str(roundi(i / 5.0 * step_m))
			_text(Vector2(x, view.position.y + inset + 36.0 * _unit), number, HORIZONTAL_ALIGNMENT_CENTER)


## Range rings around the middle with the camera's field of view, as on an instrument.
func _draw_range(view: Rect2) -> void:
	var middle: Vector2 = view.get_center()
	var reach: float = view.size.x * 0.37
	var faint: Color = Color(GOLD, 0.35)
	for side: float in [0.0, PI]:
		draw_arc(middle, reach, side - 0.9, side + 0.9, 48, Color(GOLD, 0.75), 3.0 * _unit, true)
		draw_arc(middle, reach * 0.66, side - 1.0, side + 1.0, 40, Color(PALE, 0.25), 2.0 * _unit, true)
	draw_line(middle - Vector2(reach * 1.08, 0), middle + Vector2(reach * 1.08, 0), faint, 2.0 * _unit)
	var cone: PackedVector2Array = PackedVector2Array([middle])
	var shades: PackedColorArray = PackedColorArray([Color(GOLD, 0.1)])
	for i: int in 13:
		cone.append(middle + Vector2.from_angle(PI + 0.78 * i / 12.0) * reach)
		shades.append(Color(1.0, 0.85, 0.3, 0.34))
	draw_polygon(cone, shades)
	draw_line(middle, cone[-1], Color(GOLD, 0.7), 2.0 * _unit, true)


func _draw_markers(origin: Vector2, scale: float) -> void:
	for point: Dictionary in points:
		var id: StringName = point["id"]
		if id == player_marker or highlighted.has(id):
			continue
		var at: Vector2 = _place(point, origin, scale)
		var team: int = point["team"]
		var radius_m: float = point["radius"]
		var kind: String = point["kind"]
		var color: Color = Color(MapMarkers.team_color(team as Team.Faction), 0.85)
		if kind == "SpawnMarker3D":
			var half: float = 9.0 * _unit
			draw_colored_polygon(
				PackedVector2Array([at + Vector2(0, -half), at + Vector2(half, half), at + Vector2(-half, half)]), color
			)
		elif kind != "":
			draw_arc(at, maxf(radius_m * scale, 6.0), 0.0, TAU, 40, Color(color, 0.5), 2.0 * _unit, true)


func _draw_route(origin: Vector2, scale: float) -> void:
	var start: Vector2 = Vector2.INF
	var stops: Array[Vector2] = []
	for point: Dictionary in points:
		var id: StringName = point["id"]
		if id == player_marker:
			start = _place(point, origin, scale)
		elif highlighted.has(id):
			stops.append(_place(point, origin, scale))
	if start == Vector2.INF:
		return
	var heading: Vector2 = Vector2.UP
	if not stops.is_empty() and stops.size() <= MAX_ROUTE_STOPS:
		var path: PackedVector2Array = route(start, stops)
		heading = (path[1] - path[0]).normalized() if path[0] != path[1] else Vector2.UP
		for i: int in path.size() - 1:
			draw_dashed_line(path[i], path[i + 1], Color(1, 1, 1, 0.9), 3.5 * _unit, 14.0 * _unit, true, true)
	_draw_aircraft(start, heading)


## White aircraft seen from above, flying along `heading`.
func _draw_aircraft(at: Vector2, heading: Vector2) -> void:
	var outline: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0, -34),
			Vector2(5, -28),
			Vector2(6, -14),
			Vector2(41, -10),
			Vector2(41, -1),
			Vector2(6, 3),
			Vector2(4, 22),
			Vector2(15, 27),
			Vector2(15, 33),
			Vector2(0, 31)
		]
	)
	for i: int in range(outline.size() - 2, 0, -1):
		outline.append(Vector2(-outline[i].x, outline[i].y))
	var turn: Transform2D = Transform2D(heading.angle() + PI * 0.5, Vector2.ONE * _unit, 0.0, at)
	draw_colored_polygon(turn.translated(Vector2(4, 6) * _unit) * outline, Color(0, 0, 0, 0.45))
	draw_colored_polygon(turn * outline, Color(0.93, 0.95, 0.94))


func _draw_targets(origin: Vector2, scale: float, view: Rect2) -> void:
	var tags: Array[Rect2] = []
	for point: Dictionary in points:
		var id: StringName = point["id"]
		if not highlighted.has(id):
			continue
		var at: Vector2 = _place(point, origin, scale)
		var recon: bool = _recon != null and _recon.target_markers.has(id)
		var radius_m: float = point["radius"]
		if recon:
			radius_m = _recon.photo_range_m
		var radius: float = clampf(radius_m * scale, 34.0 * _unit, 78.0 * _unit)
		draw_arc(at, radius, 0.0, TAU, 64, Color(GOLD, 0.25), 8.0 * _unit, true)
		draw_arc(at, radius, 0.0, TAU, 64, GOLD, 3.0 * _unit, true)
		draw_arc(at, radius * 0.86, 0.0, TAU, 64, Color(GOLD, 0.7), 2.0 * _unit, true)
		for i: int in 4:
			var along: Vector2 = Vector2.from_angle(i * PI * 0.5)
			draw_line(at + along * radius * 0.9, at + along * (radius + 10.0 * _unit), GOLD, 4.0 * _unit)
			draw_line(at + along * 16.0 * _unit, at + along * 27.0 * _unit, GOLD, 2.0 * _unit)
		draw_circle(at, 17.0 * _unit, Color(TARGET_RED, 0.9), true, -1.0, true)
		draw_arc(at, 19.0 * _unit, 0.0, TAU, 32, GOLD, 2.0 * _unit, true)
		draw_circle(at, 6.0 * _unit, Color(1.0, 0.82, 0.66), true, -1.0, true)
		tags.append(_draw_tag(at, radius, label_of(id), recon, view, tags))


## Tag with an icon and the target's number beside its ring, where no other tag stands.
func _draw_tag(at: Vector2, radius: float, text: String, recon: bool, view: Rect2, tags: Array[Rect2]) -> Rect2:
	var box: Vector2 = Vector2(68.0, 40.0) * _unit
	var gap: float = radius + 14.0 * _unit
	var places: Array[Vector2] = [
		Vector2(gap, -radius * 0.5 - box.y * 0.5),
		Vector2(-gap - box.x, -radius * 0.5 - box.y * 0.5),
		Vector2(gap, radius * 0.5),
		Vector2(-gap - box.x, radius * 0.5),
	]
	var rect: Rect2 = Rect2(at + places[0], box)
	for place: Vector2 in places:
		var candidate: Rect2 = Rect2(at + place, box)
		if view.encloses(candidate) and not tags.any(func(other: Rect2) -> bool: return other.intersects(candidate)):
			rect = candidate
			break
	draw_rect(rect, Color(0.13, 0.12, 0.08, 0.88))
	draw_rect(rect, Color(GOLD, 0.8), false, 1.5 * _unit)
	var icon: Texture2D = _camera_icon if recon else _aim_icon
	var side: float = 30.0 * _unit
	draw_texture_rect(
		icon, Rect2(rect.position + Vector2(6.0 * _unit, (box.y - side) * 0.5), Vector2(side, side)), false
	)
	_text(rect.position + Vector2(52.0 * _unit, box.y * 0.5), text, HORIZONTAL_ALIGNMENT_CENTER, 26.0, GOLD)
	return rect


func _draw_compass(at: Vector2, radius: float) -> void:
	var pale: Color = Color(PALE, 0.8)
	draw_arc(at, radius, 0.0, TAU, 48, Color(PALE, 0.5), 2.0 * _unit, true)
	draw_arc(at, radius * 0.72, 0.0, TAU, 40, Color(PALE, 0.35), 1.5 * _unit, true)
	for i: int in 8:
		var length: float = radius * (0.98 if i % 2 == 0 else 0.55)
		var along: Vector2 = Vector2.from_angle(i * PI * 0.25 - PI * 0.5)
		var across: Vector2 = along.orthogonal() * radius * 0.13
		var root: Vector2 = at + along * radius * 0.16
		draw_colored_polygon(PackedVector2Array([at, root + across, at + along * length]), pale)
		draw_colored_polygon(PackedVector2Array([at, at + along * length, root - across]), Color(0.25, 0.29, 0.27, 0.9))
	var letters: PackedStringArray = tr("BRIEFING_COMPASS").split(" ")
	for i: int in mini(letters.size(), 4):
		_text(
			at + Vector2.from_angle(i * PI * 0.5 - PI * 0.5) * (radius + 15.0 * _unit),
			letters[i],
			HORIZONTAL_ALIGNMENT_CENTER
		)


func _draw_captions(view: Rect2) -> void:
	var left: float = view.position.x + 50.0 * _unit
	var bottom: float = view.end.y - 64.0 * _unit
	if _side_view != null:
		draw_texture_rect(
			_side_view,
			Rect2(Vector2(left, view.position.y + 44.0 * _unit), Vector2(96, 48) * _unit),
			false,
			Color(PALE, 0.5)
		)
	if _mission != null and _mission.id != &"":
		_text(Vector2(left, view.position.y + 106.0 * _unit), String(_mission.id).to_upper(), HORIZONTAL_ALIGNMENT_LEFT)
	var zone: String = tr("BRIEFING_ZONE_RECON" if _recon != null else "BRIEFING_ZONE")
	if _recon != null:
		_text(Vector2(left, bottom), tr("BRIEFING_RANGE") % roundi(_recon.photo_range_m), HORIZONTAL_ALIGNMENT_LEFT)
		bottom -= 27.0 * _unit
	_text(Vector2(left, bottom), zone.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 20.0, GOLD)
	if not highlighted.is_empty():
		var goals: String = (tr("BRIEFING_TARGETS") % highlighted.size()).to_upper()
		_text(Vector2(view.end.x - 50.0 * _unit, view.end.y - 64.0 * _unit), goals, HORIZONTAL_ALIGNMENT_RIGHT)


static func _place(point: Dictionary, origin: Vector2, scale: float) -> Vector2:
	var ground: Vector2 = point["position"]
	return origin + ground * scale


## Text with its middle line at `at.y`; readable down to small phones.
func _text(at: Vector2, text: String, align: HorizontalAlignment, units: float = 20.0, color: Color = PALE) -> void:
	var font: Font = get_theme_font(&"font", UiScreenTheme.NOTE)
	var font_size: int = maxi(roundi(units * _unit), 13)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var start: Vector2 = at + Vector2(0, font_size * 0.36)
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		start.x -= width * 0.5
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.45))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
