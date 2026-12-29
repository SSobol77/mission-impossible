# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Compass band at the top edge of the view behind the aircraft (M8-21): the flight direction is in the middle and
## the whole horizon fits the band. Triangles show where the objectives (yellow, blue = photograph) and enemy
## aircraft (red) are; the nearest objectives carry their distance. The scale is drawn once and only moved, so a
## turn costs no drawing.
class_name CompassBand
extends Control

const HEIGHT: float = 88.0
const WIDEST: float = 706.0
const NARROWEST: float = 380.0
## Degrees from the middle of the band to its end.
const REACH_DEG: float = 188.0
## Lower line of the glass at the ends of the band, and how much lower it lies in the middle.
const LINE_Y: float = 58.0
const SAG: float = 14.0
const TICK_DEG: float = 7.5
const LETTER_SIZE: int = 26
const LABEL_SIZE: int = 21
const MARK: Vector2 = Vector2(22.0, 28.0)
const MAX_LABELS: int = 4
## Farthest place of a distance from its mark.
const LABEL_SHIFT: float = 130.0
const MAX_ENEMIES: int = 8
const LABEL_STEP_S: float = 0.1
## Directions clockwise from north: i18n keys.
const LETTERS: Array[StringName] = [
	&"COMPASS_N", &"COMPASS_NE", &"COMPASS_E", &"COMPASS_SE", &"COMPASS_S", &"COMPASS_SW", &"COMPASS_W", &"COMPASS_NW"
]
const TAPE_SHADER: String = "res://src/ui/hud/pilot/compass_tape.gdshader"

var contacts: HudContacts
## Heading in the middle, degrees.
var heading: float = 0.0
## Marks shown now: [direction in degrees, colour, distance text or "", offset of the text from the mark, is a photo].
var marks: Array[Array] = []

var _glass: Texture2D
var _tape: Control
var _ends: Control
var _marks: Control
var _texts: TextCache
var _batch: TriangleBatch = TriangleBatch.new()
var _since: float = LABEL_STEP_S
var _draw_usec: int = 0


func _init() -> void:
	name = "Compass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_glass = UiFlightTheme.picture("compass")
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))
	_tape = _layer(_draw_scale, false)
	_ends = _layer(_draw_between, true)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	resized.connect(_on_resized)
	_on_resized()


## Units per degree.
func degree() -> float:
	return size.x * 0.5 / REACH_DEG


## Bearing of `point` seen from `origin` relative to `p_heading`, -180..180 degrees, positive = right.
static func bearing(origin: Vector2, p_heading: float, point: Vector2) -> float:
	return wrapf(FlightModel.heading_of(point - origin) - p_heading, -180.0, 180.0)


## Smallest way that a label `half` units to each side of `x` has to move to overlap none of the `taken` spans and
## stay within `limit` of the middle; INF when that is farther than LABEL_SHIFT.
static func free_shift(x: float, half: float, taken: Array[Vector2], limit: float) -> float:
	for step: int in range(0, int(LABEL_SHIFT / 10.0) + 1):
		for side: float in [1.0, -1.0]:
			var at: float = x + side * step * 10.0
			var free: bool = absf(at) + half < limit
			for span: Vector2 in taken:
				free = free and (at + half < span.x or at - half > span.y)
			if free:
				return at - x
	return INF


## Lower line of the glass at `x` units from the middle.
func line_at(x: float) -> float:
	var off: float = x / maxf(size.x * 0.5, 1.0)
	return LINE_Y + SAG * maxf(1.0 - off * off, 0.0)


func take_draw_usec() -> int:
	var spent: int = _draw_usec
	_draw_usec = 0
	return spent


func _process(delta: float) -> void:
	if contacts == null or contacts.player == null or not is_visible_in_tree():
		return
	var t0: int = Time.get_ticks_usec()
	heading = contacts.player.flight.heading
	_since += delta
	if _since >= LABEL_STEP_S:
		_since = 0.0
		_find_marks()
	_move_tape()
	_marks.queue_redraw()
	_draw_usec += Time.get_ticks_usec() - t0


func _layer(paint: Callable, outer: bool) -> Control:
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = load(TAPE_SHADER)
	look.set_shader_parameter(&"sag", SAG)
	look.set_shader_parameter(&"outer", outer)
	layer.material = look
	layer.draw.connect(paint)
	add_child(layer)
	return layer


func _on_resized() -> void:
	for layer: Control in [_tape, _ends]:
		(layer.material as ShaderMaterial).set_shader_parameter(&"half_width", size.x * 0.5)
		layer.queue_redraw()
	_move_tape()
	queue_redraw()


func _move_tape() -> void:
	var middle: float = heading * degree()
	for layer: Control in [_tape, _ends]:
		layer.position.x = size.x * 0.5 - middle
		(layer.material as ShaderMaterial).set_shader_parameter(&"middle", middle)


## Marks of the active objectives, nearest first, and of the enemy aircraft.
func _find_marks() -> void:
	marks.clear()
	var origin: Vector2 = contacts.player_ground()
	# [distance, bearing, kind]
	var found: Array[Array] = []
	for id: StringName in contacts.objective_points:
		var point: Vector2 = contacts.objective_points[id]
		found.append([origin.distance_to(point), bearing(origin, heading, point), contacts.point_kind(id)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var enemies: int = 0
	for unit: Node3D in contacts.units:
		if enemies >= MAX_ENEMIES:
			break
		var wanted: bool = contacts.objective_units.has(unit)
		if not (unit is Aircraft or wanted) or not HudContacts.unit_alive(unit):
			continue
		if contacts.kind_of(unit) != HudContacts.Kind.ENEMY:
			continue
		var place: Vector3 = HudContacts.unit_position(unit)
		var angle: float = bearing(origin, heading, Vector2(place.x, place.z))
		marks.append([wrapf(angle + heading, 0.0, 360.0), HudContacts.color(HudContacts.Kind.ENEMY), "", 0.0, false])
		enemies += 1
	var taken: Array[Vector2] = []
	for entry: Array in found:
		var distance: float = entry[0]
		var angle: float = entry[1]
		var kind: HudContacts.Kind = entry[2]
		var text: String = OffscreenIndicators.distance_text(distance)
		var x: float = angle * degree()
		var half: float = (_texts.line(text, LABEL_SIZE).get_size().x + MARK.x + 14.0) * 0.5
		var shift: float = free_shift(x, half, taken, size.x * 0.5) if taken.size() < MAX_LABELS else INF
		var free: bool = is_finite(shift)
		if free:
			taken.append(Vector2(x + shift - half, x + shift + half))
		var label: String = text if free else ""
		var is_photo: bool = kind == HudContacts.Kind.PHOTO
		marks.append(
			[wrapf(angle + heading, 0.0, 360.0), HudContacts.color(kind), label, shift if free else 0.0, is_photo]
		)


func _draw() -> void:
	draw_texture_rect(_glass, Rect2(Vector2.ZERO, Vector2(size.x, HEIGHT)), false)


func _draw_scale() -> void:
	var step: float = degree()
	var batch: TriangleBatch = TriangleBatch.new()
	var count: int = roundi((360.0 + REACH_DEG * 2.0) / TICK_DEG)
	for i: int in count + 1:
		var index: int = i - ceili(REACH_DEG / TICK_DEG)
		var x: float = index * TICK_DEG * step
		var main: bool = posmod(index, 6) == 0
		var length: float = 17.0 if main else 9.0
		var width: float = 2.6 if posmod(index, 12) == 0 else 1.8
		var color: Color = Color(UiFlightTheme.WHITE, 0.95 if main else 0.6)
		batch.add_rect(Rect2(x - width * 0.5, LINE_Y - 8.0 - length, width, length), color)
	batch.submit(_tape)
	_draw_letters(_tape, 0, LETTER_SIZE, UiFlightTheme.WHITE)


func _draw_between() -> void:
	_draw_letters(_ends, 1, LETTER_SIZE - 4, Color(UiFlightTheme.WHITE, 0.7))


## Every second direction from `first` on, over the range that the band can reach.
func _draw_letters(layer: Control, first: int, font_size: int, color: Color) -> void:
	for turn: int in range(-1, 2):
		for i: int in range(first, LETTERS.size(), 2):
			var angle: float = turn * 360.0 + i * 45.0
			if angle < -REACH_DEG - 10.0 or angle > 370.0 + REACH_DEG:
				continue
			_texts.add(tr(LETTERS[i]), font_size, Vector2(angle * degree(), 0.0), color, 0.5)
	_texts.flush(layer)


func _draw_marks() -> void:
	var t0: int = Time.get_ticks_usec()
	var middle: float = size.x * 0.5
	_batch.clear()
	# Notch at the top edge and caret under the line: the flight direction.
	_batch.add_polygon([Vector2(middle - 12, 0), Vector2(middle + 12, 0), Vector2(middle, 11)], UiFlightTheme.CYAN)
	var foot: float = line_at(0.0)
	_batch.add_polyline(
		[Vector2(middle - 11, foot + 11), Vector2(middle, foot - 1), Vector2(middle + 11, foot + 11)],
		3.0,
		UiFlightTheme.WHITE
	)
	for mark: Array in marks:
		var angle: float = mark[0]
		var x: float = clampf(wrapf(angle - heading, -180.0, 180.0) * degree(), -middle * 0.94, middle * 0.94)
		var color: Color = mark[1]
		var base: float = line_at(x) + 3.0
		var tip: Vector2 = Vector2(middle + x, base - MARK.y)
		var triangle: PackedVector2Array = [
			tip, Vector2(middle + x + MARK.x * 0.5, base), Vector2(middle + x - MARK.x * 0.5, base)
		]
		_batch.add_polygon(triangle, color)
		var text: String = mark[2]
		if text != "":
			var shift: float = mark[3]
			var is_photo: bool = mark[4]
			_add_label(Vector2(middle + x + shift, base + 6.0), text, color, is_photo)
	_batch.submit(_marks)
	_texts.flush(_marks)
	_draw_usec += Time.get_ticks_usec() - t0


## Diamond, or camera of a place to photograph, and distance under a mark.
func _add_label(top: Vector2, text: String, color: Color, is_photo: bool) -> void:
	var line: Vector2 = _texts.line(text, LABEL_SIZE).get_size()
	var left: float = top.x - (line.x + 24.0) * 0.5
	var at: Vector2 = Vector2(left + 8.0, top.y + line.y * 0.5)
	var diamond: PackedVector2Array = [
		at + Vector2(0, -9), at + Vector2(9, 0), at + Vector2(0, 9), at + Vector2(-9, 0), at + Vector2(0, -9)
	]
	if is_photo:
		PhotoMark.add(_batch, at, 10.0, color)
		color = color.lightened(0.35)
	else:
		_batch.add_polyline(diamond, 5.0, UiFlightTheme.DARK)
		_batch.add_polygon(diamond.slice(0, 4), color)
	_texts.add(text, LABEL_SIZE, Vector2(left + 24.0, top.y), color)
