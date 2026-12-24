# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cyan corner brackets with a small ruler on both sides, drawn around its child (M8-20: aircraft swap,
## source_assets/ui/screens/ui_neu_swap_design.webp).
class_name TargetFrame
extends MarginContainer

const COLOR: Color = Color(0.36, 0.72, 0.86, 0.95)
const FAINT: Color = Color(0.36, 0.6, 0.72, 0.5)
## Length of a bracket's arms, the cut of its corner and its thickness.
const ARM: float = 27.0
const CUT: float = 6.0
const THICKNESS: float = 4.0
const RULER: float = 90.0
const TICKS: int = 13
## The frame reaches beyond the contents of the window, as in the picture.
const REACH: float = 12.0


func _init() -> void:
	theme_type_variation = UiReportTheme.TARGET


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var area: Rect2 = Rect2(-REACH, 0.0, size.x + 2.0 * REACH, size.y)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			_bracket(area.get_center() + area.size * 0.5 * Vector2(x, y), Vector2(-x, -y))
		_ruler(Vector2(area.get_center().x + area.size.x * 0.5 * x, area.get_center().y), -x)


## `inward` points from the corner into the frame.
func _bracket(corner: Vector2, inward: Vector2) -> void:
	var line: PackedVector2Array = [
		corner + inward * Vector2(0.0, ARM),
		corner + inward * Vector2(0.0, CUT),
		corner + inward * Vector2(CUT, 0.0),
		corner + inward * Vector2(ARM, 0.0),
	]
	draw_polyline(line, COLOR, THICKNESS, true)
	draw_line(corner + inward * Vector2(ARM, 0.0), corner + inward * Vector2(ARM + 24.0, 0.0), FAINT, 1.5)


func _ruler(center: Vector2, inward: float) -> void:
	var height: float = minf(RULER, size.y - 2.0 * ARM - 20.0)
	for i: int in TICKS:
		var y: float = center.y + height * (float(i) / float(TICKS - 1) - 0.5)
		var middle: bool = i * 2 == TICKS - 1
		var start: float = center.x - (8.0 * inward if middle else 0.0)
		var length: float = 20.0 if middle else (8.0 if i % 3 == 0 else 5.0)
		draw_line(Vector2(start, y), Vector2(start + length * inward, y), COLOR if middle else FAINT, 1.5)
