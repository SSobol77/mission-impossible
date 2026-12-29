# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_shapes_add_expected_triangles() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_rect(Rect2(0, 0, 10, 5), Color.RED)
	assert_int(batch.triangle_count()).is_equal(2)
	batch.add_circle(Vector2.ZERO, 4.0, 12, Color.RED)
	assert_int(batch.triangle_count()).is_equal(2 + 10)
	batch.add_ring(Vector2.ZERO, 10.0, 2.0, 16, Color.RED)
	assert_int(batch.triangle_count()).is_equal(12 + 32)
	batch.add_rect_outline(Rect2(0, 0, 20, 20), 2.0, Color.RED)
	assert_int(batch.triangle_count()).is_equal(44 + 8)
	# Three points = two segments; a zero-length segment adds nothing.
	batch.add_polyline(PackedVector2Array([Vector2.ZERO, Vector2(5, 0), Vector2(5, 0), Vector2(5, 5)]), 1.0, Color.RED)
	assert_int(batch.triangle_count()).is_equal(52 + 4)
	assert_int(batch.points.size()).is_equal(batch.colors.size())
	for index: int in batch.indices:
		assert_int(index).is_less(batch.points.size())


func test_degenerate_polygon_is_ignored_and_clear_resets() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_polygon(PackedVector2Array([Vector2.ZERO, Vector2.ONE]), Color.WHITE)
	assert_int(batch.triangle_count()).is_equal(0)
	assert_int(batch.points.size()).is_equal(0)
	batch.add_rect(Rect2(0, 0, 1, 1), Color.WHITE)
	batch.clear()
	assert_int(batch.triangle_count()).is_equal(0)
	assert_int(batch.points.size()).is_equal(0)
	assert_int(batch.colors.size()).is_equal(0)


func test_outline_stays_inside_rect_and_ring_spans_width() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	var rect: Rect2 = Rect2(10, 20, 30, 40)
	batch.add_rect_outline(rect, 3.0, Color.WHITE)
	for p: Vector2 in batch.points:
		assert_bool(rect.grow(0.001).has_point(p)).is_true()
	batch.clear()
	batch.add_ring(Vector2(5, 5), 10.0, 4.0, 8, Color.WHITE)
	for i: int in batch.points.size():
		var r: float = batch.points[i].distance_to(Vector2(5, 5))
		assert_float(r).is_equal_approx(8.0 if i % 2 == 0 else 12.0, 0.001)


func test_submit_is_one_canvas_command() -> void:
	var item: Node2D = auto_free(Node2D.new())
	add_child(item)
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_rect(Rect2(0, 0, 4, 4), Color.WHITE)
	batch.add_ring(Vector2(10, 10), 5.0, 1.0, 12, Color.WHITE)
	# Submitting outside _draw is allowed through RenderingServer; an empty batch is a no-op.
	batch.submit(item)
	TriangleBatch.new().submit(item)
	assert_int(batch.triangle_count()).is_equal(2 + 24)


func test_ready_made_shape_is_added_at_its_place() -> void:
	var shape: TriangleBatch = TriangleBatch.new()
	shape.add_rect(Rect2(0.0, 0.0, 2.0, 1.0), Color.RED)
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_rect(Rect2(5.0, 5.0, 1.0, 1.0), Color.BLUE)
	batch.add_shape(shape, Vector2(10.0, 20.0))
	var expected: TriangleBatch = TriangleBatch.new()
	expected.add_rect(Rect2(5.0, 5.0, 1.0, 1.0), Color.BLUE)
	expected.add_rect(Rect2(10.0, 20.0, 2.0, 1.0), Color.RED)
	assert_array(Array(batch.points)).is_equal(Array(expected.points))
	assert_array(Array(batch.colors)).is_equal(Array(expected.colors))
	assert_array(Array(batch.indices)).is_equal(Array(expected.indices))


func test_soft_shapes_fade_out_and_keep_their_width() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_soft_line(Vector2.ZERO, Vector2(10.0, 0.0), 4.0, Color.WHITE)
	assert_int(batch.triangle_count()).is_equal(6)
	for i: int in batch.points.size():
		var inside: bool = absf(batch.points[i].y) < 2.001
		assert_float(batch.colors[i].a).is_equal(1.0 if inside else 0.0)
		assert_float(absf(batch.points[i].y)).is_less_equal(2.0 + TriangleBatch.FEATHER)
	batch.clear()
	batch.add_soft_circle(Vector2.ZERO, 5.0, 12, Color.WHITE)
	assert_int(batch.triangle_count()).is_equal(10 + 24)
	assert_int(batch.points.size()).is_equal(batch.colors.size())
	batch.clear()
	batch.add_soft_ring(Vector2.ZERO, 5.0, 2.0, 16, Color.WHITE)
	assert_int(batch.triangle_count()).is_equal(16 * 6)
	for index: int in batch.indices:
		assert_int(index).is_less(batch.points.size())


func test_shaded_polygon_has_a_colour_per_corner() -> void:
	var batch: TriangleBatch = TriangleBatch.new()
	batch.add_rect(Rect2(0.0, 0.0, 1.0, 1.0), Color.GREEN)
	batch.add_shaded_polygon([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN], [Color.RED, Color.BLUE, Color.WHITE])
	assert_array(Array(batch.colors.slice(4))).is_equal([Color.RED, Color.BLUE, Color.WHITE])
