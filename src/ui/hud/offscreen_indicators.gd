# SPDX-License-Identifier: GPL-2.0-only
## Off-screen indicators (M3-06, UI-HUD-OFFSCREEN): enemy aircraft (red) and active objective
## markers (yellow) outside the view get an edge arrow with distance; objective markers on screen
## get a diamond. Placement follows the camera every frame (presentation only, ThreatMarkers.place).
## Shape differs per kind (arrow + letter / diamond), so colour is never the only cue.
## The unit painted by the player's Mark (M4-01) gets corner brackets while on screen.
class_name OffscreenIndicators
extends Control

const ARROW_SIZE: float = 22.0
const BAND_LETTERS: PackedStringArray = ["L", "M", "H"]
const LABEL_SIZE: int = 20
## Shaped labels kept for reuse; cleared when full (labels are short and repeat).
const LABEL_CACHE_MAX: int = 256

var contacts: HudContacts
var camera: Camera3D
var drawn: int = 0

var _batch: TriangleBatch = TriangleBatch.new()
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
	_batch.clear()
	_texts.clear()
	_draw_shapes()
	_batch.submit(self)
	for text: Array in _texts:
		var line: TextLine = text[0]
		var at: Vector2 = text[1]
		var color: Color = text[2]
		line.draw(get_canvas_item(), at, color)


func _draw_shapes() -> void:
	if contacts == null or camera == null or contacts.player == null or contacts.player.is_destroyed():
		return
	var view: Vector2 = get_viewport_rect().size
	var font: Font = get_theme_default_font()
	var height: float = contacts.player.flight.position.y
	for unit: Node3D in contacts.units:
		var aircraft: Aircraft = unit as Aircraft
		if aircraft == null or not HudContacts.unit_alive(unit) or contacts.kind_of(unit) != HudContacts.Kind.ENEMY:
			continue
		var placed: Array = ThreatMarkers.place(camera, view, height, aircraft.flight.position)
		if not placed[1]:
			var edge: Vector2 = placed[0]
			var letter: String = BAND_LETTERS[aircraft.combat_target.band]
			_arrow(edge, view, font, HudContacts.COLORS[HudContacts.Kind.ENEMY], letter, aircraft.flight.position)
	_draw_mark(view, height)
	for marker_id: StringName in contacts.objective_points:
		var ground: Vector2 = contacts.objective_points[marker_id]
		var world: Vector3 = Vector3(ground.x, height, ground.y)
		var placed: Array = ThreatMarkers.place(camera, view, height, world)
		var color: Color = HudContacts.COLORS[HudContacts.Kind.OBJECTIVE]
		if placed[1]:
			var at: Vector2 = placed[0]
			var d: float = 12.0
			var diamond: PackedVector2Array = [
				at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0), at + Vector2(0, -d)
			]
			_batch.add_polyline(diamond, 3.0, color)
			drawn += 1
		else:
			var edge_point: Vector2 = placed[0]
			_arrow(edge_point, view, font, color, "◆", world)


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
	var color: Color = HudContacts.COLORS[HudContacts.Kind.OBJECTIVE]
	var d: float = 26.0
	var arm: float = 10.0
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c: Vector2 = at + corner * d
		_batch.add_polyline(PackedVector2Array([c - Vector2(corner.x * arm, 0.0), c]), 3.0, color)
		_batch.add_polyline(PackedVector2Array([c, c - Vector2(0.0, corner.y * arm)]), 3.0, color)
	drawn += 1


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


## Distance quantised (10 m below 1 km, 0.1 km above) so the label text changes rarely: every new
## string is re-shaped, which dominated the HUD cost when the label changed each frame.
static func distance_text(metres: float) -> String:
	if metres < 1000.0:
		return "%dm" % (roundi(metres / 10.0) * 10)
	return "%.1fkm" % (roundf(metres / 100.0) / 10.0)


func _arrow(at: Vector2, view: Vector2, font: Font, color: Color, label: String, world: Vector3) -> void:
	var dir: Vector2 = (at - view * 0.5).normalized()
	var tip: Vector2 = at + dir * ARROW_SIZE * 0.5
	var side: Vector2 = dir.orthogonal() * ARROW_SIZE * 0.6
	var base: Vector2 = at - dir * ARROW_SIZE
	_batch.add_polygon(PackedVector2Array([tip, base + side, base - side]), color)
	var dist: String = distance_text(contacts.player.flight.position.distance_to(world))
	var label_pos: Vector2 = at - dir * (ARROW_SIZE + 26.0) + Vector2(-24.0, 8.0)
	var line: TextLine = shaped(font, "%s %s" % [label, dist])
	_texts.append([line, label_pos - Vector2(0, line.get_line_ascent()), color])
	drawn += 1
