# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_head_on_segment_hits_at_analytic_fraction() -> void:
	# From x = -10 to x = +10 through a circle of radius 2: entry at x = -2 -> s = 0.4.
	var s: float = ProjectilePool.swept_circle_hit(Vector2(-10, 0), Vector2(10, 0), 2.0)
	assert_float(s).is_equal_approx(0.4, 1e-6)


func test_tangent_and_miss() -> void:
	assert_float(ProjectilePool.swept_circle_hit(Vector2(-10, 2), Vector2(10, 2), 2.0)).is_equal_approx(0.5, 1e-4)
	assert_float(ProjectilePool.swept_circle_hit(Vector2(-10, 2.01), Vector2(10, 2.01), 2.0)).is_equal(INF)


func test_start_inside_is_zero_and_moving_away_misses() -> void:
	assert_float(ProjectilePool.swept_circle_hit(Vector2(1, 0), Vector2(30, 0), 2.0)).is_equal(0.0)
	assert_float(ProjectilePool.swept_circle_hit(Vector2(3, 0), Vector2(30, 0), 2.0)).is_equal(INF)


func test_segment_ending_before_circle_misses() -> void:
	assert_float(ProjectilePool.swept_circle_hit(Vector2(-10, 0), Vector2(-2.5, 0), 2.0)).is_equal(INF)
	assert_float(ProjectilePool.swept_circle_hit(Vector2(-10, 0), Vector2(-10, 0), 2.0)).is_equal(INF)
