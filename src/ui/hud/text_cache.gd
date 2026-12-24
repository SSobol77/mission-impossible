# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shaped texts of a drawn HUD part, reused across frames: shaping a new text costs more than drawing it, and the
## rounded numbers of the HUD repeat.
class_name TextCache
extends RefCounted

const LIMIT: int = 128

var font: Font
var _lines: Dictionary[String, TextLine] = {}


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
