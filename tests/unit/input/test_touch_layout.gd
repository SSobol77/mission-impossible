# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

## Viewport sizes produced by stretch mode canvas_items/expand on phone and tablet aspect ratios,
## including landscape, portrait and typical safe-area insets (notch / rounded corners).
const CASES: Array[Dictionary] = [
	{"name": "16:9", "size": Vector2(1920, 1080), "safe": Rect2(0, 0, 1920, 1080)},
	{"name": "19.5:9 notch", "size": Vector2(2340, 1080), "safe": Rect2(96, 0, 2148, 1046)},
	# A 360 dp high phone at density 2.4.
	{"name": "20:9 small phone", "size": Vector2(1920, 864), "safe": Rect2(72, 0, 1776, 864)},
	# 320 dp high at density 2.4: a phone with a large display size setting.
	{"name": "19.5:9 enlarged", "size": Vector2(1664, 768), "safe": Rect2(72, 0, 1592, 768)},
	{"name": "4:3 tablet", "size": Vector2(1920, 1440), "safe": Rect2(0, 0, 1920, 1440)},
	{"name": "portrait phone", "size": Vector2(1080, 1920), "safe": Rect2(48, 80, 984, 1760)},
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


func test_lever_is_safe_clear_of_other_controls_and_large_enough() -> void:
	for l: TouchLayout in _all_layouts():
		var lever: Rect2 = l.lever_rect
		assert_bool(l.safe_rect.grow(0.5).encloses(lever)).override_failure_message(_describe(l)).is_true()
		assert_float(lever.size.x / l.px_per_dp).is_greater_equal(TouchLayout.MIN_TARGET_DP - 1e-3)
		assert_float(lever.size.y / l.px_per_dp).is_greater_equal(TouchLayout.LEVER_MIN_HEIGHT_DP - 1e-3)
		for button: TouchLayout.TouchButton in l.centers:
			var c: Vector2 = l.centers[button]
			var gap: float = c.distance_to(c.clamp(lever.position, lever.end)) - l.radii[button]
			assert_float(gap).override_failure_message("button %d: %s" % [button, _describe(l)]).is_greater_equal(0.0)
		var radar: Vector2 = l.radar_center
		assert_float(radar.distance_to(radar.clamp(lever.position, lever.end))).is_greater_equal(l.radar_radius)
		for notch: int in [-1, 0, 1]:
			assert_int(l.lever_notch(l.lever_knob(notch).y)).is_equal(notch)


func test_touch_targets_at_least_48_dp() -> void:
	for l: TouchLayout in _all_layouts():
		for button: TouchLayout.TouchButton in l.centers:
			assert_float(l.radii[button] * 2.0 / l.px_per_dp).is_greater_equal(TouchLayout.MIN_TARGET_DP - 1e-3)


func test_stick_zone_free_of_buttons_and_large_enough() -> void:
	for l: TouchLayout in _all_layouts():
		for button: TouchLayout.TouchButton in l.centers:
			assert_bool(l.in_stick_zone(l.centers[button])).is_false()
		# The joystick occupies the inner ring of the larger radar control.
		assert_float(l.radar_radius).is_greater(l.stick_radius)
		assert_float(l.stick_radius).is_greater(0.0)


func test_radar_and_stick_are_concentric_safe_and_clear_of_buttons() -> void:
	for l: TouchLayout in _all_layouts():
		var radar_bounds: Rect2 = Rect2(
			l.radar_center - Vector2.ONE * l.radar_radius, Vector2.ONE * l.radar_radius * 2.0
		)
		assert_bool(l.safe_rect.encloses(radar_bounds)).is_true()
		assert_vector(l.stick_center).is_equal(l.radar_center)
		assert_float(l.radar_radius).is_greater(l.stick_radius)
		for button: TouchLayout.TouchButton in l.centers:
			var clearance: float = l.radar_radius + l.radii[button]
			assert_float(l.radar_center.distance_to(l.centers[button])).is_greater_equal(clearance)


func test_left_handed_mirrors_combat_controls() -> void:
	var right: TouchLayout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.6)
	var left: TouchLayout = TouchLayout.new(Vector2(1920, 1080), Rect2(), 1.6, 1.0, true)
	assert_float(left.centers[TouchLayout.TouchButton.FIRE].x).is_equal_approx(
		1920.0 - right.centers[TouchLayout.TouchButton.FIRE].x, 1e-3
	)
	assert_float(left.stick_center.x).is_greater(960.0)
	assert_float(left.stick_center.x).is_equal_approx(1920.0 - right.stick_center.x, 1e-3)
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


func test_combined_control_hugs_safe_bottom_corner_at_all_scales() -> void:
	for layout: TouchLayout in _all_layouts():
		var safe: Rect2 = layout.safe_rect
		var unit: float = layout.px_per_dp
		var centre: Vector2 = layout.stick_center
		var edge: float = safe.end.x - centre.x if layout.left_handed else centre.x - safe.position.x
		# In the corner on every screen (M8-26).
		assert_float(edge - layout.radar_radius).is_equal_approx(4.0 * unit, 0.01)
		assert_float(safe.end.y - centre.y - layout.radar_radius).is_between(2.0 * unit, 4.0 * unit + 0.001)
		assert_bool(layout.in_stick_zone(centre)).is_true()


## A phone 320 dp high with a camera hole in the middle of its left edge: the owner's phone in M8-26.
func test_left_controls_stand_beside_a_camera_hole() -> void:
	var size: Vector2 = Vector2(1280.0, 591.0)
	var hole: Array[Rect2] = [Rect2(0.0, 275.0, 41.0, 41.0)]
	var safe: Rect2 = Rect2(41.0, 0.0, 1239.0, 591.0)
	var kept: TouchLayout = TouchLayout.new(size, safe, 591.0 / 320.0)
	var moved: TouchLayout = TouchLayout.new(size, safe, 591.0 / 320.0, 1.0, false, hole)
	assert_float(kept.radar_center.x - kept.radar_radius).is_greater(41.0)
	assert_float(moved.radar_center.x - moved.radar_radius).is_between(0.0, 12.0)
	assert_vector(moved.stick_center).is_equal(moved.radar_center)
	for button: TouchLayout.TouchButton in [TouchLayout.TouchButton.PAUSE, TouchLayout.TouchButton.VIEW]:
		assert_float(moved.centers[button].x).is_equal_approx(kept.centers[button].x - 41.0, 0.01)
	assert_vector(moved.centers[TouchLayout.TouchButton.FIRE]).is_equal(kept.centers[TouchLayout.TouchButton.FIRE])


func test_controls_keep_clear_of_a_long_notch() -> void:
	var size: Vector2 = Vector2(1280.0, 591.0)
	var notch: Array[Rect2] = [Rect2(1239.0, 60.0, 41.0, 470.0)]
	var safe: Rect2 = Rect2(0.0, 0.0, 1239.0, 591.0)
	var layout: TouchLayout = TouchLayout.new(size, safe, 591.0 / 320.0, 1.0, true, notch)
	var nearest: Vector2 = layout.radar_center.clamp(notch[0].position, notch[0].end)
	var clear: float = layout.radar_radius * TouchLayout.CUTOUT_CLEAR_SHARE
	assert_float(layout.radar_center.distance_to(nearest)).is_greater_equal(clear)
	for button: TouchLayout.TouchButton in [TouchLayout.TouchButton.PAUSE, TouchLayout.TouchButton.VIEW]:
		var room: float = layout.radar_radius + layout.radii[button]
		assert_float(layout.radar_center.distance_to(layout.centers[button])).is_greater_equal(room - 0.01)
