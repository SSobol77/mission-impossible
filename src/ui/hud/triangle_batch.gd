# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Collects coloured 2D shapes as one triangle list and submits them as a single canvas command
## (M6-06). Godot issues one draw call per polygon / wide-line command (draw_colored_polygon,
## draw_polyline / draw_arc with a width), so a HUD widget built from many such calls costs dozens
## of draw calls; through this batch it costs one. Shapes are not antialiased, except the soft ones (M8-82): their
## edges fade out over FEATHER units.
## Convex polygons only (fan triangulation); lines are quads per segment, rings are quad strips.
class_name TriangleBatch
extends RefCounted

## Width of the fading edge of the soft shapes.
const FEATHER: float = 1.0

var points: PackedVector2Array = PackedVector2Array()
var colors: PackedColorArray = PackedColorArray()
var indices: PackedInt32Array = PackedInt32Array()


func clear() -> void:
	points.clear()
	colors.clear()
	indices.clear()


func triangle_count() -> int:
	return indices.size() / 3


## Convex polygon (vertices in order).
func add_polygon(polygon: PackedVector2Array, color: Color) -> void:
	if polygon.size() < 3:
		return
	var base: int = points.size()
	for p: Vector2 in polygon:
		points.append(p)
		colors.append(color)
	for k: int in range(1, polygon.size() - 1):
		indices.append_array([base, base + k, base + k + 1])


## Convex polygon with one colour per vertex.
func add_shaded_polygon(polygon: PackedVector2Array, shades: PackedColorArray) -> void:
	var base: int = points.size()
	add_polygon(polygon, Color.WHITE)
	for k: int in points.size() - base:
		colors[base + k] = shades[k]


func add_rect(rect: Rect2, color: Color) -> void:
	add_polygon(
		PackedVector2Array(
			[rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		),
		color
	)


func add_circle(center: Vector2, radius: float, segments: int, color: Color) -> void:
	add_polygon(_circle(center, radius, segments), color)


## Rectangle border of `width` drawn inside `rect` (like draw_rect(filled = false)).
func add_rect_outline(rect: Rect2, width: float, color: Color) -> void:
	var w: float = minf(width, minf(rect.size.x, rect.size.y) * 0.5)
	add_rect(Rect2(rect.position, Vector2(rect.size.x, w)), color)
	add_rect(Rect2(Vector2(rect.position.x, rect.end.y - w), Vector2(rect.size.x, w)), color)
	add_rect(Rect2(Vector2(rect.position.x, rect.position.y + w), Vector2(w, rect.size.y - 2.0 * w)), color)
	add_rect(Rect2(Vector2(rect.end.x - w, rect.position.y + w), Vector2(w, rect.size.y - 2.0 * w)), color)


## Ring of `width` centred on `radius`.
func add_ring(center: Vector2, radius: float, width: float, segments: int, color: Color) -> void:
	var inner: float = maxf(radius - width * 0.5, 0.0)
	var outer: float = radius + width * 0.5
	var base: int = points.size()
	for k: int in segments:
		var dir: Vector2 = Vector2.from_angle(TAU * k / segments)
		points.append(center + dir * inner)
		points.append(center + dir * outer)
		colors.append(color)
		colors.append(color)
	for k: int in segments:
		var a: int = base + k * 2
		var b: int = base + ((k + 1) % segments) * 2
		indices.append_array([a, a + 1, b + 1, a, b + 1, b])


## Open polyline of `width` (one quad per segment, no joins).
func add_polyline(line: PackedVector2Array, width: float, color: Color) -> void:
	for k: int in range(line.size() - 1):
		var a: Vector2 = line[k]
		var b: Vector2 = line[k + 1]
		var along: Vector2 = b - a
		if along.length_squared() < 0.000001:
			continue
		var side: Vector2 = along.normalized().orthogonal() * (width * 0.5)
		add_polygon(PackedVector2Array([a + side, b + side, b - side, a - side]), color)


## Polyline of `width` with mitred joins and soft edges; `closed` joins the last point to the first.
func add_soft_polyline(line: PackedVector2Array, width: float, color: Color, closed: bool = false) -> void:
	var count: int = line.size()
	if count < 2:
		return
	var base: int = points.size()
	var clear_color: Color = Color(color, 0.0)
	for k: int in count:
		var before: Vector2 = line[posmod(k - 1, count)] if closed or k > 0 else line[k]
		var after: Vector2 = line[(k + 1) % count] if closed or k < count - 1 else line[k]
		var side_in: Vector2 = (line[k] - before).normalized().orthogonal()
		var side_out: Vector2 = (after - line[k]).normalized().orthogonal()
		var side: Vector2 = (side_in + side_out).normalized()
		# Longer across a bend, so that the line keeps its width; limited at sharp points.
		var stretch: float = 1.0 / maxf(side.dot(side_out if side_in == Vector2.ZERO else side_in), 0.4)
		for reach: float in [-width * 0.5 - FEATHER, -width * 0.5, width * 0.5, width * 0.5 + FEATHER]:
			points.append(line[k] + side * reach * stretch)
			colors.append(color if absf(reach) <= width * 0.5 else clear_color)
	for k: int in count if closed else count - 1:
		var a: int = base + k * 4
		var b: int = base + (k + 1) % count * 4
		for strip: int in 3:
			indices.append_array([a + strip, a + strip + 1, b + strip + 1, a + strip, b + strip + 1, b + strip])


func add_soft_line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	add_soft_polyline([from, to], width, color)


func add_soft_ring(center: Vector2, radius: float, width: float, segments: int, color: Color) -> void:
	add_soft_polyline(_circle(center, radius, segments), width, color, true)


func add_soft_circle(center: Vector2, radius: float, segments: int, color: Color) -> void:
	var base: int = points.size()
	add_polygon(_circle(center, radius, segments), color)
	points.append_array(_circle(center, radius + FEATHER, segments))
	for k: int in segments:
		colors.append(Color(color, 0.0))
		var next: int = (k + 1) % segments
		indices.append_array([base + k, base + segments + k, base + segments + next])
		indices.append_array([base + k, base + segments + next, base + next])


static func _circle(center: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in segments:
		out.append(center + Vector2.from_angle(TAU * k / segments) * radius)
	return out


## Adds a ready-made shape moved by `offset`. Cheaper than building the same shape again every frame.
func add_shape(shape: TriangleBatch, offset: Vector2) -> void:
	var base: int = points.size()
	points.append_array(Transform2D(0.0, offset) * shape.points)
	colors.append_array(shape.colors)
	for index: int in shape.indices:
		indices.append(base + index)


## Submits every collected triangle to `item` as one canvas command, then keeps the data.
func submit(item: CanvasItem) -> void:
	if indices.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), indices, points, colors)
