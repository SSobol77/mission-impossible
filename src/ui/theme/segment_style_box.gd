# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Bar fill cut into equal segments (M8-14, stat bars of the hangar). A `ProgressBar` draws its fill over the
## filled part only; the segments keep their length and the last one is shorter.
@tool
class_name SegmentStyleBox
extends StyleBox

@export var color: Color = Color.WHITE
## Length of a segment with its gap, and the gap, in viewport units.
@export var pitch: float = 98.0
@export var gap: float = 4.0
## Distance of the fill from the border of the bar.
@export var inset: float = 4.0


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	for segment: Rect2 in segments(rect.grow(-inset), pitch, gap):
		RenderingServer.canvas_item_add_rect(to_canvas_item, segment, color)


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO


static func segments(rect: Rect2, pitch: float, gap: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if pitch <= gap or not rect.has_area():
		return out
	var x: float = rect.position.x
	while x < rect.end.x:
		out.append(Rect2(x, rect.position.y, minf(pitch - gap, rect.end.x - x), rect.size.y))
		x += pitch
	return out
