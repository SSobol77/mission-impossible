# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Nine-patch style box whose picture has a higher resolution than the layout (M8-13).
##
## `StyleBoxTexture` draws its corners at one texture pixel per viewport unit, so a frame would blur on
## phones, where `UiScale` maps a unit to more than one screen pixel. This box draws the corners
## at `units_per_pixel` and stretches only the middle. The picture carries a transparent rim of `rim`
## pixels (shadow or glow), drawn outside the control's rectangle.
@tool
class_name FrameStyleBox
extends StyleBox

@export var texture: Texture2D
## Viewport units per texture pixel for corners and rim.
@export var units_per_pixel: float = 1.0
## Unstretched borders of the picture in texture pixels, rim included.
@export var border_left: float = 0.0
@export var border_top: float = 0.0
@export var border_right: float = 0.0
@export var border_bottom: float = 0.0
@export var rim: float = 0.0
## The picture reaches this far beyond the control's left edge (a plate that starts at the screen edge).
@export var bleed_left: float = 0.0
@export var tint: Color = Color.WHITE


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if texture == null:
		return
	var outer: Rect2 = _get_draw_rect(rect)
	var picture: Vector2 = texture.get_size()
	var source_x: PackedFloat32Array = [0.0, border_left, picture.x - border_right, picture.x]
	var source_y: PackedFloat32Array = [0.0, border_top, picture.y - border_bottom, picture.y]
	var target_x: PackedFloat32Array = spans(outer.position.x, outer.size.x, border_left, border_right, units_per_pixel)
	var target_y: PackedFloat32Array = spans(outer.position.y, outer.size.y, border_top, border_bottom, units_per_pixel)
	for row: int in 3:
		for column: int in 3:
			var from: Vector2 = Vector2(source_x[column], source_y[row])
			var to: Vector2 = Vector2(target_x[column], target_y[row])
			var source: Rect2 = Rect2(from, Vector2(source_x[column + 1], source_y[row + 1]) - from)
			var target: Rect2 = Rect2(to, Vector2(target_x[column + 1], target_y[row + 1]) - to)
			if source.has_area() and target.has_area():
				RenderingServer.canvas_item_add_texture_rect_region(
					to_canvas_item, target, texture.get_rid(), source, tint
				)


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(rim * units_per_pixel).grow_side(SIDE_LEFT, bleed_left)


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO


## The four edges (start, end of the first border, start of the last border, end) along one axis. Borders
## shrink together when the control is smaller than both of them.
static func spans(start: float, length: float, first: float, last: float, scale: float) -> PackedFloat32Array:
	var borders: float = (first + last) * scale
	var fit: float = scale if borders <= length else scale * length / borders
	return [start, start + first * fit, start + length - last * fit, start + length]
