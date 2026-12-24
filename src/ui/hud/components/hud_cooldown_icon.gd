# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ability icon with a cooldown radial (UI-HUD-AMMO "cooldown radial on special", M4-01): the
## part still cooling down is shaded clockwise from 12 o'clock; a ready ability shows a thin accent
## ring. Presentation only.
class_name HudCooldownIcon
extends Control

const SEGMENTS: int = 32

var texture: Texture2D
## 0 = just used .. 1 = ready.
var ratio: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_ratio(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 1.0)
	if not is_equal_approx(clamped, ratio):
		ratio = clamped
		queue_redraw()


func is_ready() -> bool:
	return ratio >= 1.0


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	if texture != null:
		draw_texture_rect(texture, rect, false, Color(1, 1, 1, 1.0 if is_ready() else 0.55))
	var centre: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5
	if is_ready():
		draw_arc(centre, radius, 0.0, TAU, SEGMENTS, UiTheme.ACCENT, 2.0)
		return
	# Shade the remaining (1 - ratio) clockwise from 12 o'clock, starting where the ready part ends.
	var start: float = -PI * 0.5 + TAU * ratio
	var points: PackedVector2Array = [centre]
	var steps: int = maxi(ceili(SEGMENTS * (1.0 - ratio)), 2)
	for i: int in steps + 1:
		var angle: float = lerpf(start, -PI * 0.5 + TAU, float(i) / steps)
		points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, Color(UiTheme.INK, 0.65))
