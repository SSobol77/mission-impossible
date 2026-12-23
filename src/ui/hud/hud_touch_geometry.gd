# SPDX-License-Identifier: GPL-2.0-only
## Touch-control geometry the mission HUD lays itself out around (M3-06): the rectangles of the
## on-screen buttons in TouchLayout coordinates and where the status panel goes beside them.
## Pure functions, no state; MissionHud converts the results into its frame units.
class_name HudTouchGeometry
extends RefCounted


## Bounding rectangle of the action buttons (fire, 2nd, special, altitude), layout coordinates.
static func action_cluster_rect(layout: TouchLayout) -> Rect2:
	var rect: Rect2 = Rect2()
	var first: bool = true
	for button: TouchLayout.TouchButton in layout.centers:
		if button == TouchLayout.TouchButton.PAUSE:
			continue
		var r: Rect2 = button_rect(layout, button)
		rect = r if first else rect.merge(r)
		first = false
	return rect


static func button_rect(layout: TouchLayout, button: TouchLayout.TouchButton) -> Rect2:
	var radius: float = layout.radii.get(button, 0.0)
	var center: Vector2 = layout.centers.get(button, Vector2.ZERO)
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


## Status panel rectangle (frame units) at the bottom of the frame, beside the action buttons on
## the side facing the screen centre, so no button is covered whichever hand the layout is for.
static func status_rect_beside(cluster: Rect2, frame_size: Vector2, panel: Vector2, gap: float) -> Rect2:
	var y: float = frame_size.y - panel.y
	if cluster.get_center().x >= frame_size.x * 0.5:
		return Rect2(Vector2(cluster.position.x - gap - panel.x, y), panel)
	return Rect2(Vector2(cluster.end.x + gap, y), panel)


## Radio box rectangle (frame units): `top` units below the frame's top edge, horizontally in the
## gap between the radar and the action buttons (whichever side each is on), as close to the middle
## of the frame as that allows. It never gets narrower than `min_width`.
static func radio_rect_between(
	radar: Rect2, cluster: Rect2, frame_size: Vector2, top: float, size: Vector2, gap: float, min_width: float
) -> Rect2:
	var radar_is_left: bool = radar.get_center().x <= cluster.get_center().x
	var from: float = (radar if radar_is_left else cluster).end.x + gap
	var to: float = (cluster if radar_is_left else radar).position.x - gap
	var width: float = clampf(to - from, min_width, size.x)
	var left: float = clampf((frame_size.x - width) * 0.5, from, maxf(to - width, from))
	return Rect2(Vector2(left, top), Vector2(width, size.y))


## Top edge of a radio box of `height` that should end above `limit` (the player's aircraft): `normal`
## when it fits there, else higher, but not above `highest`.
static func radio_top_above(normal: float, highest: float, limit: float, height: float) -> float:
	return clampf(limit - height, minf(highest, normal), normal)
