# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shaped texts of a drawn HUD part, reused across frames: shaping a new text costs more than drawing it, and the
## rounded numbers of the HUD repeat.
## Outline and fill lie in different glyph textures, so texts drawn one by one cost two draw calls each. Texts that are
## first put down with `add` and then drawn together by `flush` cost two for every font size (M8-82).
class_name TextCache
extends RefCounted

const LIMIT: int = 128

var font: Font
var _lines: Dictionary[String, TextLine] = {}
# Texts waiting for `flush`, by font size: [line, place, colour].
var _waiting: Dictionary[int, Array] = {}


func _init(p_font: Font) -> void:
	font = p_font


func line(text: String, font_size: int) -> TextLine:
	var key: String = "%d|%s" % [font_size, text]
	var shaped: TextLine = _lines.get(key, null)
	if shaped == null:
		if _lines.size() >= LIMIT:
			_lines.clear()
		shaped = TextLine.new()
		shaped.add_string(text, font, font_size)
		_lines[key] = shaped
	return shaped


## Draws `text` on `item`: `at` is its top left corner, or with `align` 0.5 / 1.0 the middle / right end of its top.
func draw(item: CanvasItem, text: String, font_size: int, at: Vector2, color: Color, align: float = 0.0) -> void:
	var shaped: TextLine = line(text, font_size)
	var place: Vector2 = at - Vector2(shaped.get_size().x * align, 0.0)
	shaped.draw_outline(item.get_canvas_item(), place, 5, Color(UiFlightTheme.DARK, 0.85))
	shaped.draw(item.get_canvas_item(), place, color)


## Like `draw`, but the text appears with the next `flush`, above everything drawn before that.
func add(text: String, font_size: int, at: Vector2, color: Color, align: float = 0.0) -> void:
	var shaped: TextLine = line(text, font_size)
	if not _waiting.has(font_size):
		_waiting[font_size] = []
	_waiting[font_size].append([shaped, at - Vector2(shaped.get_size().x * align, 0.0), color])


## Draws the texts put down since the last call: every outline of a font size, then every fill.
func flush(item: CanvasItem) -> void:
	var canvas: RID = item.get_canvas_item()
	for font_size: int in _waiting:
		for text: Array in _waiting[font_size]:
			var shaped: TextLine = text[0]
			var place: Vector2 = text[1]
			shaped.draw_outline(canvas, place, 5, Color(UiFlightTheme.DARK, 0.85))
		for text: Array in _waiting[font_size]:
			var shaped: TextLine = text[0]
			var place: Vector2 = text[1]
			var color: Color = text[2]
			shaped.draw(canvas, place, color)
	_waiting.clear()
