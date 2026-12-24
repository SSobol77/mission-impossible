# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Status panel at the bottom of the mission and duel HUD: health, altitude band and ammunition in the free room
## between the flight stick and the action buttons (M8-19). A panel wider than that room is drawn smaller, so
## that it covers neither the stick nor a button on a phone with an enlarged display.
class_name HudStatusPanel
extends VBoxContainer

## Widest panel and its least height, viewport units.
const WIDEST: Vector2 = Vector2(476.0, 165.0)
## Widest panel on a phone: the picture under the aircraft stays free.
const WIDEST_ON_PHONE: float = 330.0
const SMALLEST_SCALE: float = 0.55
const GAP: float = 16.0

## Free room, coordinates of the parent; no width = not placed between controls.
var _room: Rect2 = Rect2()
var _keep_right: bool = true


func _init() -> void:
	name = "Status"
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	pivot_offset_ratio = Vector2(0.0, 1.0)
	minimum_size_changed.connect(_fit)


## Bottom right corner, for a HUD without flight controls.
func place_in_corner() -> void:
	_room = Rect2()
	scale = Vector2.ONE
	# Enlarged text widens the panel towards the middle of the screen.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_anchor_bottom(1.0, -WIDEST.x, 0.0)


## Between the stick (`radar`) and the action buttons (`cluster`), next to the buttons.
func place_between(radar: Rect2, cluster: Rect2) -> void:
	_keep_right = radar.position.x < cluster.position.x
	var left: Rect2 = radar if _keep_right else cluster
	var right: Rect2 = cluster if _keep_right else radar
	grow_horizontal = Control.GROW_DIRECTION_END
	_room = Rect2(left.end.x + GAP, 0.0, maxf(right.position.x - left.end.x - 2.0 * GAP, 1.0), 0.0)
	_fit()


func _fit() -> void:
	if _room.size.x <= 0.0:
		return
	var phone: bool = is_inside_tree() and UiScreenTheme.is_compact(get_viewport_rect().size)
	var needed: float = maxf(get_combined_minimum_size().x, 1.0)
	# Enlarged text (accessibility) may take more, up to the whole room.
	var widest: float = WIDEST_ON_PHONE * Accessibility.text_scale if phone else WIDEST.x
	var width: float = minf(_room.size.x, maxf(widest, needed * SMALLEST_SCALE))
	var factor: float = clampf(width / needed, SMALLEST_SCALE, 1.0)
	scale = Vector2.ONE * factor
	var left: float = _room.end.x - width if _keep_right else _room.position.x
	_anchor_bottom(0.0, left, left + width / factor)


func _anchor_bottom(side: float, left: float, right: float) -> void:
	anchor_left = side
	anchor_right = side
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = left
	offset_right = right
	offset_top = -WIDEST.y
	offset_bottom = 0.0
