# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Turning cyan rings: the game waits for the other device (M8-15).
class_name Spinner
extends Control

const TURNS_PER_SECOND: float = 0.6
const TRACK: Color = Color(0.36, 0.82, 0.95, 0.22)
const POINTS: int = 32

var _angle: float = 0.0


func _init(side: float) -> void:
	custom_minimum_size = Vector2.ONE * side
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_angle = fposmod(_angle + delta * TURNS_PER_SECOND * TAU, TAU)
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 1.5
	var width: float = maxf(radius * 0.14, 2.0)
	draw_arc(center, radius, 0.0, TAU, POINTS * 2, TRACK, width, true)
	draw_arc(center, radius, _angle, _angle + TAU * 0.3, POINTS, UiWindowTheme.CYAN, width, true)
	draw_arc(center, radius, _angle + PI, _angle + PI + TAU * 0.2, POINTS, UiWindowTheme.CYAN, width, true)
	draw_arc(center, radius * 0.62, -_angle, -_angle + TAU * 0.35, POINTS, UiWindowTheme.CYAN, width, true)
