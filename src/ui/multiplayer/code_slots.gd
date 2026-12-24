# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Entered code in brackets with one mark per character (M8-15): `[AB_ - _ _ _ _]`. The mark of the next
## character is bright. Uses the font of `UiWindowTheme.ENTRY`.
class_name CodeSlots
extends Control

const DIM: Color = Color(0.56, 0.7, 0.76, 0.85)
const BRIGHT: Color = Color(0.93, 0.97, 0.98, 1.0)
## Width of a character's place and of the dash, height and thickness of the marks, as shares of the font size.
const CELL: float = 0.8
const DASH: float = 0.72
const MARK: Vector2 = Vector2(0.6, 0.085)
const BRACKET_ARM: float = 0.2

var text: String = ""
var length: int = 0
var group: int = 0

var _type: StringName


func _init(p_length: int, p_group: int, compact: bool) -> void:
	length = p_length
	group = p_group
	_type = UiScreenTheme.small(UiWindowTheme.ENTRY, compact)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_text(value: String) -> void:
	text = value
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
		update_minimum_size()
		queue_redraw()


func _get_minimum_size() -> Vector2:
	var font_size: float = _font_size()
	return Vector2(length * CELL + DASH + 2.0 * CELL, 1.15) * font_size


func _font_size() -> float:
	return float(get_theme_font_size(&"font_size", _type))


func _draw() -> void:
	var font: Font = get_theme_font(&"font", _type)
	var units: float = _font_size()
	var thick: float = MARK.y * units
	var width: float = (length * CELL + DASH + CELL) * units
	var left: float = (size.x - width) * 0.5
	var bottom: float = size.y - thick
	for side: int in 2:
		var x: float = left if side == 0 else left + width - thick
		draw_rect(Rect2(x, 0.0, thick, size.y), DIM)
		var arm: float = left if side == 0 else left + width - BRACKET_ARM * units
		for y: float in [0.0, bottom]:
			draw_rect(Rect2(arm, y, BRACKET_ARM * units, thick), DIM)
	var x: float = left + CELL * 0.5 * units
	for i: int in length:
		if i == group:
			draw_rect(Rect2(x + DASH * 0.36 * units, size.y * 0.5 - thick * 0.5, DASH * 0.28 * units, thick), DIM)
			x += DASH * units
		if i < text.length():
			var baseline: float = (
				size.y * 0.5 + font.get_ascent(roundi(units)) * 0.5 - font.get_descent(roundi(units)) * 0.5
			)
			draw_string(
				font, Vector2(x, baseline), text[i], HORIZONTAL_ALIGNMENT_CENTER, CELL * units, roundi(units), BRIGHT
			)
		else:
			var mark: Vector2 = MARK * units
			var place: Rect2 = Rect2(x + (CELL * units - mark.x) * 0.5, bottom - thick, mark.x, mark.y)
			draw_rect(place, BRIGHT if i == text.length() else DIM)
		x += CELL * units
