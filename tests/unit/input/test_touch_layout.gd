# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

## Viewport sizes produced by stretch mode canvas_items/expand (base 1920x1080) on
## 16:9, 19.5:9 and 4:3 screens, with typical safe-area insets (notch / rounded corners).
const CASES: Array[Dictionary] = [
	{"name": "16:9", "size": Vector2(1920, 1080), "safe": Rect2(0, 0, 1920, 1080)},
	{"name": "19.5:9 notch", "size": Vector2(2340, 1080), "safe": Rect2(96, 0, 2148, 1046)},
	{"name": "4:3 tablet", "size": Vector2(1920, 1440), "safe": Rect2(0, 0, 1920, 1440)},
]
const DENSITIES: Array[float] = [1.0, 1.6, 2.4]
const SCALES: Array[float] = [0.8, 1.0, 1.3]


func _all_layouts() -> Array[TouchLayout]:
	var out: Array[TouchLayout] = []
	for c: Dictionary in CASES:
		var size: Vector2 = c["size"]
		var safe: Rect2 = c["safe"]
		for d: float in DENSITIES:
			for s: float in SCALES:
				for mirror: bool in [false, true]:
					out.append(TouchLayout.new(size, safe, d, s, mirror))
	return out


func test_buttons_inside_safe_area_and_not_overlapping() -> void:
	for l: TouchLayout in _all_layouts():
		var keys: Array = l.centers.keys()
		for i: int in keys.size():
			var a: TouchLayout.TouchButton = keys[i]
			var ca: Vector2 = l.centers[a]
			var ra: float = l.radii[a]
			(
				assert_bool(l.safe_rect.grow(0.5).encloses(Rect2(ca - Vector2.ONE * ra, Vector2.ONE * ra * 2.0)))
				. override_failure_message("button %d outside safe area: %s" % [a, _describe(l)])
				. is_true()
			)
			for j: int in range(i + 1, keys.size()):
				var b: TouchLayout.TouchButton = keys[j]
				var dist: float = ca.distance_to(l.centers[b])
				(
					assert_bool(dist >= ra + l.radii[b])
					. override_failure_message("buttons %d and %d overlap: %s" % [a, b, _describe(l)])
					. is_true()
				)


func test_touch_targets_at_least_48_dp() -> void:
	for l: TouchLayout in _all_layouts():
		for button: TouchLayout.TouchButton in l.centers:
			assert_float(l.radii[button] * 2.0 / l.px_per_dp).is_greater_equal(TouchLayout.MIN_TARGET_DP - 1e-3)


func test_stick_zone_free_of_buttons_and_large_enough() -> void:
	for l: TouchLayout in _all_layouts():
		for button: TouchLayout.TouchButton in l.centers:
			assert_bool(l.in_stick_zone(l.centers[button])).is_false()
		# The full stick base fits into the zone at least once.
		assert_float(l.stick_zone.size.x).is_greater(l.stick_radius * 2.0)
		assert_float(l.stick_zone.size.y).is_greater(l.stick_radius * 2.0)


func test_left_handed_mirrors_combat_controls() -> void:
	var right: TouchLayout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.6)
	var left: TouchLayout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.6, 1.0, true)
	assert_float(left.centers[TouchLayout.TouchButton.FIRE].x).is_equal_approx(
		1920.0 - right.centers[TouchLayout.TouchButton.FIRE].x, 1e-3
	)
	assert_float(left.stick_zone.position.x).is_greater(960.0)
	assert_float(left.centers[TouchLayout.TouchButton.PAUSE].x).is_greater(960.0)
	assert_float(right.centers[TouchLayout.TouchButton.PAUSE].x).is_less(960.0)


func test_scale_is_clamped_to_spec_range() -> void:
	assert_float(TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.0, 3.0).scale).is_equal(1.3)
	assert_float(TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.0, 0.1).scale).is_equal(0.8)


func test_density_conversion() -> void:
	# 480 dpi phone, window 1080 px tall, viewport 1080 units: 3 px per dp.
	assert_float(TouchLayout.density(480, 1080.0, 1080.0)).is_equal_approx(3.0, 1e-5)
	# Same phone, viewport scaled down to half: 1.5 viewport units per dp.
	assert_float(TouchLayout.density(480, 2160.0, 1080.0)).is_equal_approx(1.5, 1e-5)
	assert_float(TouchLayout.density(0, 1080.0, 1080.0)).is_equal_approx(1.0, 1e-5)


func _describe(l: TouchLayout) -> String:
	return (
		"size %s safe %s density %s scale %s mirror %s"
		% [l.viewport_size, l.safe_rect, l.px_per_dp, l.scale, l.left_handed]
	)
