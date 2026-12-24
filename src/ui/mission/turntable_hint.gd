# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Caption of the hangar's turntable (M8-14): "ROTATE 3D MODEL 360°" over an arc with arrowheads. Drawn only;
## the drag itself is handled by `HangarStage`.
class_name TurntableHint
extends Control

const INK: Color = Color(0.86, 0.88, 0.88, 0.9)
## Space between the number and the arrowhead beside it.
const NUMBER_GAP: float = 22.0
const TURN: String = "360°"


func _init() -> void:
	custom_minimum_size = Vector2(0, 84)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var font: Font = get_theme_font(&"font", UiScreenTheme.NOTE)
	var middle: float = size.x * 0.5
	_centred(font, tr(&"HANGAR_ROTATE"), Vector2(middle, 30.0), 22)
	_centred(font, TURN, Vector2(middle, 58.0), 20)
	# The arc is the front of a circle around the turntable, broken in the middle for the number.
	var reach: float = minf(size.x * 0.48, 220.0)
	var number: float = font.get_string_size(TURN, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var gap: float = asin(clampf((number * 0.5 + NUMBER_GAP) / maxf(reach, 1.0), 0.0, 0.9))
	for side: float in [-1.0, 1.0]:
		var arc: PackedVector2Array = PackedVector2Array()
		for i: int in 17:
			var angle: float = lerpf(gap, 1.42, i / 16.0)
			arc.append(Vector2(middle + side * sin(angle) * reach, 10.0 + cos(angle) * 44.0))
		draw_polyline(arc, INK, 3.0, true)
		var tip: Vector2 = arc[0] if side < 0.0 else arc[-1]
		var along: Vector2 = (tip - (arc[2] if side < 0.0 else arc[-3])).normalized()
		var across: Vector2 = along.orthogonal() * 6.0
		draw_colored_polygon(PackedVector2Array([tip + along * 14.0, tip + across, tip - across]), INK)


func _centred(font: Font, text: String, at: Vector2, font_size: int) -> void:
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var start: Vector2 = at - Vector2(width * 0.5, 0.0)
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.6))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
