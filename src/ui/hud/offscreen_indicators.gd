# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Off-screen indicators (M3-06, UI-HUD-OFFSCREEN): enemy aircraft (red) and active objective
## markers (yellow) outside the view get an edge arrow with distance; objective markers on screen
## get a diamond. Placement follows the camera every frame (presentation only, ThreatMarkers.place).
## Shape differs per kind (arrow + letter / diamond), so colour is never the only cue.
## An arrow whose shape or label would cover HUD text (`avoid`) moves inwards along its direction.
## Units that the active objectives ask to destroy (M8-38) get a red bracket with the distance where they really are,
## and an arrow at the edge while they are outside the view, in every view.
## The unit painted by the player's Mark (M4-01) gets corner brackets while on screen.
class_name OffscreenIndicators
extends Control

const ARROW_SIZE: float = 22.0
const BAND_LETTERS: PackedStringArray = ["L", "M", "H"]
## Ring around an enemy aircraft in the view from behind, where a distant one is only a dot.
const ENEMY_RING: float = 20.0
## Half side of the bracket around a unit to destroy, and length of its arms.
const TARGET_HALF: float = 30.0
const TARGET_ARM: float = 13.0
## Half width of the camera at a place to photograph.
const PHOTO_HALF: float = 17.0
const TARGET_SIGN: String = "✖"
## An objective marker this close to a marked unit is not drawn: the unit says it better.
const POINT_AT_UNIT_M: float = 150.0
## The camera looks along the ground when its axis is flatter than this (sine of the angle).
const FLAT_VIEW: float = 0.6
const LABEL_SIZE: int = 25
const LABEL_GAP: float = 2.0
const FINE_DISTANCE_M: float = 200.0
const LABEL_OUTLINE: int = 6
## Shaped labels kept for reuse; cleared when full (labels are short and repeat).
const LABEL_CACHE_MAX: int = 256
## Inward search for a free place: step (viewport units) and largest share of the way to the centre.
const AVOID_STEP: float = 8.0
const AVOID_MAX_SHARE: float = 0.6
## Free circle around the centre (share of the view height): the player's aircraft is there.
const AVOID_CENTER_SHARE: float = 0.25

## Half size of the room kept free around the player's aircraft, as a share of the screen height.
const AIRCRAFT_SHARE: float = 0.15

var contacts: HudContacts
var camera: Camera3D
## False: no arrows at the edges, because a compass shows the directions (view from behind, M8-21). Then objectives
## are marked on the ground and enemy aircraft at their own height.
var edge_arrows: bool = true
var drawn: int = 0
## Canvas rectangles of HUD text the arrows and their labels must not cover (set by MissionHud).
var avoid: Array[Rect2] = []
## Canvas rectangles (arrow with label) of the arrows drawn last.
var placed: Array[Rect2] = []

## `avoid` and the player's aircraft, once per frame.
var _obstacles: Array[Rect2] = []
var _batch: TriangleBatch = TriangleBatch.new()
## Mark of a unit to destroy around the origin, built once per colour.
var _target_shape: TriangleBatch = TriangleBatch.new()
var _target_color: Color
## Deferred label draws: [TextLine, position, colour].
var _texts: Array[Array] = []
var _labels: Dictionary[String, TextLine] = {}

var _draw_usec: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


## CPU time spent in `_draw` since the last call (HUD budget accounting).
func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _draw() -> void:
	var t0: int = Time.get_ticks_usec()
	_draw_content()
	_draw_usec += Time.get_ticks_usec() - t0


## Shapes go into one triangle batch and the labels are drawn after it, so the indicators cost two
## draw calls (shapes, text) instead of one per arrow, label and line (M6-06).
func _draw_content() -> void:
	drawn = 0
	placed.clear()
	_batch.clear()
	_texts.clear()
	_draw_shapes()
	_batch.submit(self)
	for text: Array in _texts:
		var line: TextLine = text[0]
		var at: Vector2 = text[1]
		var color: Color = text[2]
		line.draw_outline(get_canvas_item(), at, LABEL_OUTLINE, UiTheme.INK)
		line.draw(get_canvas_item(), at, color)


func _draw_shapes() -> void:
	if contacts == null or camera == null or contacts.player == null or contacts.player.is_destroyed():
		return
	var view: Vector2 = get_viewport_rect().size
	var font: Font = get_theme_font(&"font", UiFlightTheme.VALUE)
	var height: float = contacts.player.flight.position.y
	_obstacles = avoid.duplicate()
	_obstacles.append(aircraft_rect(camera.unproject_position(contacts.player.flight.position), view))
	# Seen from behind, a mark at the wrong height is far from its unit.
	var flat: bool = not edge_arrows or absf(camera.global_basis.z.y) < FLAT_VIEW
	var red: Color = HudContacts.color(HudContacts.Kind.ENEMY)
	for unit: Node3D in contacts.units:
		var aircraft: Aircraft = unit as Aircraft
		if aircraft == null or not HudContacts.unit_alive(unit) or contacts.kind_of(unit) != HudContacts.Kind.ENEMY:
			continue
		if contacts.objective_units.has(unit):
			continue
		var level: float = aircraft.flight.position.y if flat else height
		var placed: Array = ThreatMarkers.place(camera, view, level, aircraft.flight.position)
		if placed[1] and flat:
			var middle: Vector2 = placed[0]
			_batch.add_ring(middle, ENEMY_RING, 2.5, 20, red)
			drawn += 1
		elif not placed[1] and edge_arrows:
			var edge: Vector2 = placed[0]
			var letter: String = BAND_LETTERS[aircraft.combat_target.band]
			_arrow(edge, view, font, red, letter, aircraft.flight.position)
	for unit: Node3D in contacts.objective_units:
		if HudContacts.unit_alive(unit):
			_draw_target(unit, view, font, red)
	_draw_mark(view, height)
	for marker_id: StringName in contacts.objective_points:
		var ground: Vector2 = contacts.objective_points[marker_id]
		if _is_at_target(ground):
			continue
		var level: float = 0.0 if flat else height
		var world: Vector3 = Vector3(ground.x, level, ground.y)
		var placed: Array = ThreatMarkers.place(camera, view, level, world)
		var kind: HudContacts.Kind = contacts.point_kind(marker_id)
		var color: Color = HudContacts.color(kind)
		if placed[1] and kind == HudContacts.Kind.PHOTO:
			var middle: Vector2 = placed[0]
			PhotoMark.add(_batch, middle, PHOTO_HALF, color)
			drawn += 1
		elif placed[1]:
			var at: Vector2 = placed[0]
			var d: float = 12.0
			var diamond: PackedVector2Array = [
				at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0), at + Vector2(0, -d)
			]
			_batch.add_polyline(diamond, 3.0, color)
			drawn += 1
		elif edge_arrows:
			var edge_point: Vector2 = placed[0]
			_arrow(edge_point, view, font, color, "◆", world)


## Unit to destroy: bracket and distance at its place on screen, else an arrow at the edge.
func _draw_target(unit: Node3D, view: Vector2, font: Font, color: Color) -> void:
	var world: Vector3 = HudContacts.unit_position(unit)
	var placed: Array = ThreatMarkers.place(camera, view, world.y, world)
	var at: Vector2 = placed[0]
	if not placed[1]:
		_arrow(at, view, font, color, TARGET_SIGN, world)
		return
	if _target_shape.indices.is_empty() or _target_color != color:
		_target_color = color
		_target_shape.clear()
		_add_bracket(_target_shape, Vector2.ZERO, TARGET_HALF, TARGET_ARM, 7.0, Color(UiTheme.INK, 0.55))
		_add_bracket(_target_shape, Vector2.ZERO, TARGET_HALF, TARGET_ARM, 3.5, color)
		_target_shape.add_circle(Vector2.ZERO, 4.0, 12, color)
	_batch.add_shape(_target_shape, at)
	var line: TextLine = shaped(font, distance_text(contacts.player.flight.position.distance_to(world)))
	var below: Vector2 = at + Vector2(-line.get_size().x * 0.5, TARGET_HALF + LABEL_GAP)
	_texts.append([line, below, color])
	drawn += 1


func _is_at_target(point: Vector2) -> bool:
	for unit: Node3D in contacts.objective_units:
		var place: Vector3 = HudContacts.unit_position(unit)
		if point.distance_to(Vector2(place.x, place.z)) <= POINT_AT_UNIT_M:
			return true
	return false


func _add_bracket(batch: TriangleBatch, at: Vector2, half: float, arm: float, width: float, color: Color) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c: Vector2 = at + corner * half
		batch.add_polyline(PackedVector2Array([c - Vector2(corner.x * arm, 0.0), c]), width, color)
		batch.add_polyline(PackedVector2Array([c, c - Vector2(0.0, corner.y * arm)]), width, color)


## Corner brackets around the marked unit when it is on screen.
func _draw_mark(view: Vector2, height: float) -> void:
	var marked: CombatTarget = contacts.marked_target()
	if marked == null or not marked.is_alive():
		return
	var unit: Node3D = marked.health.get_parent() as Node3D
	if unit == null:
		return
	var placed: Array = ThreatMarkers.place(camera, view, height, HudContacts.unit_position(unit))
	if not placed[1]:
		return
	var at: Vector2 = placed[0]
	var color: Color = HudContacts.color(HudContacts.Kind.OBJECTIVE)
	_add_bracket(_batch, at, 26.0, 10.0, 3.0, color)
	drawn += 1


## Room of the player's aircraft at `at`, which no arrow may cover.
static func aircraft_rect(at: Vector2, view: Vector2) -> Rect2:
	var half: Vector2 = Vector2.ONE * view.y * AIRCRAFT_SHARE
	return Rect2(at - half, half * 2.0)


## Shaped text for `text`, shaped once and reused across frames.
func shaped(font: Font, text: String) -> TextLine:
	var line: TextLine = _labels.get(text, null)
	if line != null:
		return line
	if _labels.size() >= LABEL_CACHE_MAX:
		_labels.clear()
	line = TextLine.new()
	line.add_string(text, font, LABEL_SIZE)
	_labels[text] = line
	return line


## Distance quantised (10 m below 200 m, 50 m below 1 km, 0.1 km above) so the label text changes rarely: every new
## string is shaped again (about 1 ms), which dominates the HUD cost when labels change often.
static func distance_text(metres: float) -> String:
	if metres < FINE_DISTANCE_M:
		return "%dm" % (roundi(metres / 10.0) * 10)
	if metres < 975.0:
		return "%dm" % (roundi(metres / 50.0) * 50)
	return "%.1fkm" % (roundf(metres / 100.0) / 10.0)


## Rectangle covered by an arrow at `at` pointing along `dir` together with its label.
static func arrow_rect(at: Vector2, dir: Vector2, label_size: Vector2) -> Rect2:
	var arrow: Rect2 = Rect2(at - Vector2.ONE * ARROW_SIZE, Vector2.ONE * ARROW_SIZE * 2.0)
	return arrow.merge(Rect2(_label_position(at, dir, label_size), label_size))


## Top left corner of the label: behind the arrow, as close as its box allows without touching it.
static func _label_position(at: Vector2, dir: Vector2, label_size: Vector2) -> Vector2:
	var half: Vector2 = label_size * 0.5
	var reach: float = absf(dir.x) * half.x + absf(dir.y) * half.y
	return at - dir * (ARROW_SIZE + LABEL_GAP + reach) - half


## `at`, or the nearest place on the way to `center` where arrow and label cover none of `obstacles`.
## Without such a place it goes beside or below the obstacles (`_beside`).
static func clear_of(at: Vector2, center: Vector2, label_size: Vector2, obstacles: Array[Rect2]) -> Vector2:
	var way: Vector2 = center - at
	var dir: Vector2 = -way.normalized()
	var travelled: float = 0.0
	while travelled <= way.length() * AVOID_MAX_SHARE:
		var candidate: Vector2 = at - dir * travelled
		var rect: Rect2 = arrow_rect(candidate, dir, label_size)
		if not _covers_any(rect, obstacles):
			return candidate
		travelled += AVOID_STEP
	return _beside(at, center, label_size, obstacles)


static func _covers_any(rect: Rect2, obstacles: Array[Rect2]) -> bool:
	for obstacle: Rect2 in obstacles:
		if obstacle.intersects(rect):
			return true
	return false


## Place nearest to `at` right next to the edges of `obstacles` where arrow and label are free, inside
## the view and off its centre; `at` when there is none. The arrow keeps pointing along the same direction.
static func _beside(at: Vector2, center: Vector2, label_size: Vector2, obstacles: Array[Rect2]) -> Vector2:
	var dir: Vector2 = (at - center).normalized()
	var own: Rect2 = arrow_rect(at, dir, label_size)
	var shifts_x: Array[float] = [0.0]
	var shifts_y: Array[float] = [0.0]
	for obstacle: Rect2 in obstacles:
		shifts_x.append(obstacle.end.x + AVOID_STEP - own.position.x)
		shifts_x.append(obstacle.position.x - AVOID_STEP - own.end.x)
		shifts_y.append(obstacle.end.y + AVOID_STEP - own.position.y)
		shifts_y.append(obstacle.position.y - AVOID_STEP - own.end.y)
	var view: Rect2 = Rect2(Vector2.ZERO, center * 2.0)
	var best: Vector2 = at
	var best_distance: float = INF
	for x: float in shifts_x:
		for y: float in shifts_y:
			var shift: Vector2 = Vector2(x, y)
			var rect: Rect2 = Rect2(own.position + shift, own.size)
			if shift.length() >= best_distance or not view.encloses(rect):
				continue
			if rect.get_center().distance_to(center) < view.size.y * AVOID_CENTER_SHARE:
				continue
			if _covers_any(rect, obstacles):
				continue
			best = at + shift
			best_distance = shift.length()
	return best


## Arrow head with a notched foot: dark rim, clear fill and a bright outline.
func _add_arrow(at: Vector2, dir: Vector2, color: Color) -> void:
	var tip: Vector2 = at + dir * ARROW_SIZE * 0.7
	var side: Vector2 = dir.orthogonal() * ARROW_SIZE * 0.62
	var foot: Vector2 = at - dir * ARROW_SIZE * 0.85
	var notch: Vector2 = at - dir * ARROW_SIZE * 0.4
	var outline: PackedVector2Array = [tip, foot + side, notch, foot - side, tip]
	_batch.add_polyline(outline, 6.5, Color(UiTheme.INK, 0.55))
	_batch.add_polygon(PackedVector2Array([tip, foot + side, notch, foot - side]), Color(color, 0.6))
	_batch.add_polyline(outline, 3.0, color.lightened(0.15))


func _arrow(edge: Vector2, view: Vector2, font: Font, color: Color, label: String, world: Vector3) -> void:
	var dist: String = distance_text(contacts.player.flight.position.distance_to(world))
	var line: TextLine = shaped(font, "%s %s" % [label, dist])
	var at: Vector2 = clear_of(edge, view * 0.5, line.get_size(), _obstacles)
	var dir: Vector2 = (edge - view * 0.5).normalized()
	_add_arrow(at, dir, color)
	_texts.append([line, _label_position(at, dir, line.get_size()), color])
	var rect: Rect2 = arrow_rect(at, dir, line.get_size())
	placed.append(rect)
	# The next arrow goes beside this one, so that their distances stay readable.
	_obstacles.append(rect)
	drawn += 1
