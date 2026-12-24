# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flat field with corner brackets (M8-14): the mission title on the campaign map and the frames of the
## briefing picture. The brackets are drawn as rectangles, so they stay sharp at every scale.
@tool
class_name BracketStyleBox
extends StyleBox

@export var fill: Color = Color(0, 0, 0, 0)
@export var color: Color = Color.WHITE
## Length and thickness of a bracket's arms in viewport units.
@export var arm: float = 16.0
@export var thickness: float = 2.0
@export var left: bool = true
@export var right: bool = true


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_rect(to_canvas_item, rect, fill)
	for piece: Rect2 in pieces(rect, arm, thickness, left, right):
		RenderingServer.canvas_item_add_rect(to_canvas_item, piece, color)


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO


## Rectangles of the brackets inside `rect`: two arms per corner.
static func pieces(rect: Rect2, arm: float, thickness: float, left: bool = true, right: bool = true) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var reach: Vector2 = Vector2(minf(arm, rect.size.x * 0.5), minf(arm, rect.size.y * 0.5))
	for side: int in 2:
		if not (left if side == 0 else right):
			continue
		for edge: int in 2:
			var x: float = rect.position.x if side == 0 else rect.end.x - reach.x
			var y: float = rect.position.y if edge == 0 else rect.end.y - thickness
			out.append(Rect2(x, y, reach.x, thickness))
			x = rect.position.x if side == 0 else rect.end.x - thickness
			y = rect.position.y if edge == 0 else rect.end.y - reach.y
			out.append(Rect2(x, y, thickness, reach.y))
	return out
