# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Playable area of a mission on the ground plane (X/Z), with a soft push-back margin.
##
## Inside the last `soft_margin` metres the flight model bends the aircraft back toward the
## centre and raises an out-of-bounds warning; the outer edge is a hard clamp (docs/03 §4.2).
class_name MissionBoundsDef
extends Resource

## Centre of the area: x -> world X, y -> world Z.
@export var center: Vector2 = Vector2.ZERO
## Full extent: x -> along world X, y -> along world Z.
@export var size: Vector2 = Vector2(4000.0, 4000.0)
@export_range(0.0, 2000.0, 1.0, "suffix:m") var soft_margin: float = 150.0


## Area as a Rect2 in ground-plane coordinates (x = world X, y = world Z).
func rect() -> Rect2:
	return Rect2(center - size * 0.5, size)


## Distance from `p` to the nearest edge; positive inside, negative outside.
func edge_distance(p: Vector2) -> float:
	var half: Vector2 = size * 0.5
	var d: Vector2 = half - (p - center).abs()
	return minf(d.x, d.y)


## 0 outside the soft zone, rising linearly to 1 at (and beyond) the hard edge.
func push_back_factor(p: Vector2) -> float:
	if soft_margin <= 0.0:
		return 1.0 if edge_distance(p) <= 0.0 else 0.0
	return clampf((soft_margin - edge_distance(p)) / soft_margin, 0.0, 1.0)


## Clamps `p` onto the area (hard limit).
func clamp_point(p: Vector2) -> Vector2:
	var r: Rect2 = rect()
	return Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if size.x <= 0.0 or size.y <= 0.0:
		errors.append("size must be positive (got %s)" % size)
	if soft_margin < 0.0:
		errors.append("soft_margin must be >= 0 (got %s)" % soft_margin)
	elif soft_margin * 2.0 >= minf(size.x, size.y):
		errors.append("soft_margin (%s) must be < half the smallest side" % soft_margin)
	return errors
