# SPDX-License-Identifier: GPL-2.0-only
## Touch-control geometry the mission HUD lays itself out around (M3-06): the rectangles of the
## on-screen buttons in TouchLayout coordinates and where the status panel goes beside them.
## Pure functions, no state; MissionHud converts the results into its frame units.
class_name HudTouchGeometry
extends RefCounted


## Rectangles of the action controls (every button but pause, and the throttle lever), layout coordinates.
static func action_rects(layout: TouchLayout) -> Array[Rect2]:
	var rects: Array[Rect2] = [layout.lever_rect]
	for button: TouchLayout.TouchButton in layout.centers:
		if button != TouchLayout.TouchButton.PAUSE:
			rects.append(button_rect(layout, button))
	return rects


## Bounding rectangle of the action controls, layout coordinates.
static func action_cluster_rect(layout: TouchLayout) -> Rect2:
	var rect: Rect2 = layout.lever_rect
	for control: Rect2 in action_rects(layout):
		rect = rect.merge(control)
	return rect


## Centre of the wingman toggle: in the gap between the loop button and the throttle lever.
static func wingman_toggle(loop: Rect2, lever: Rect2, toggle: Vector2) -> Vector2:
	var left: Rect2 = loop if loop.position.x < lever.position.x else lever
	var right: Rect2 = lever if left == loop else loop
	if right.position.x - left.end.x < toggle.x:
		# Portrait: the controls stand in one column.
		return Vector2(minf(loop.position.x, lever.position.x) - toggle.x, lever.get_center().y)
	return Vector2((left.end.x + right.position.x) * 0.5, loop.get_center().y)


## Centre of the first of the wingman options, which stand in a column `step` apart beside the cluster, on
## the side facing the screen centre, level with the loop button but not above `highest`.
static func wingman_options(cluster: Rect2, frame_width: float, loop_y: float, highest: float, step: float) -> Vector2:
	var side: float = -1.0 if cluster.get_center().x >= frame_width * 0.5 else 1.0
	var edge: float = cluster.position.x if side < 0.0 else cluster.end.x
	return Vector2(edge + side * step * 0.6, maxf(loop_y - step, highest))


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


## Direction in which a status panel wider than planned (larger text) grows: away from the buttons.
static func growth_beside(cluster: Rect2, frame_size: Vector2) -> Control.GrowDirection:
	if cluster.get_center().x >= frame_size.x * 0.5:
		return Control.GROW_DIRECTION_BEGIN
	return Control.GROW_DIRECTION_END


## Free horizontal span (x = from, y = to; frame units) for a box between the heights `top` and
## `bottom`: each obstacle that reaches into that strip cuts off the side of the frame it is on
## (`gap` is the horizontal distance kept from it).
## Controls below the strip do not narrow it, so the box can use the width above them.
static func free_span(obstacles: Array[Rect2], frame_width: float, top: float, bottom: float, gap: float) -> Vector2:
	var span: Vector2 = Vector2(0.0, frame_width)
	for rect: Rect2 in obstacles:
		if rect.end.y <= top or rect.position.y >= bottom:
			continue
		if rect.get_center().x < frame_width * 0.5:
			span.x = maxf(span.x, rect.end.x + gap)
		else:
			span.y = minf(span.y, rect.position.x - gap)
	return span


## Radio box rectangle (frame units): `top` units below the frame's top edge, inside the free `span`
## and as close to the middle of the frame as that allows. It never gets narrower than `min_width`.
static func radio_rect_in(span: Vector2, frame_width: float, top: float, size: Vector2, min_width: float) -> Rect2:
	var width: float = clampf(span.y - span.x, min_width, size.x)
	var left: float = clampf((frame_width - width) * 0.5, span.x, maxf(span.y - width, span.x))
	return Rect2(Vector2(left, top), Vector2(width, size.y))


## Top edge of a radio box of `height` that should end above `limit` (the player's aircraft): `normal`
## when it fits there, else higher, but not above `highest`.
static func radio_top_above(normal: float, highest: float, limit: float, height: float) -> float:
	return clampf(limit - height, minf(highest, normal), normal)
