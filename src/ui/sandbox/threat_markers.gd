# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Screen placement of the markers of units (`OffscreenIndicators`).
##
## A unit is placed by its ground position at the player's height, so aircraft in another band
## (e.g. HIGH, above the camera) are still placed correctly on the ground plane.
class_name ThreatMarkers
extends RefCounted

const EDGE_MARGIN: float = 48.0


## Screen-space placement of `enemy`: [position, on_screen]. Off-screen positions are clamped to
## the screen rectangle inset by EDGE_MARGIN along the direction from the screen centre.
static func place(cam: Camera3D, viewport_size: Vector2, ground_height: float, enemy_pos: Vector3) -> Array:
	var anchor: Vector3 = Vector3(enemy_pos.x, ground_height, enemy_pos.z)
	var center: Vector2 = viewport_size * 0.5
	var behind: bool = cam.is_position_behind(anchor)
	var screen: Vector2 = cam.unproject_position(anchor)
	if behind:
		screen = center - (screen - center)
	var inset: Rect2 = Rect2(Vector2.ONE * EDGE_MARGIN, viewport_size - Vector2.ONE * EDGE_MARGIN * 2.0)
	if not behind and inset.has_point(screen):
		return [screen, true]
	var dir: Vector2 = (screen - center).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var half: Vector2 = inset.size * 0.5
	var scale_x: float = half.x / absf(dir.x) if dir.x != 0.0 else INF
	var scale_y: float = half.y / absf(dir.y) if dir.y != 0.0 else INF
	return [center + dir * minf(scale_x, scale_y), false]
