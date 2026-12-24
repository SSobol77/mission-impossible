# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite
## StrikeInputSource.wind_corrected_heading (M7-03): bomb runs crab into the wind so that the
## ground track passes upwind of the drop point by the bomb's own drift.


func test_calm_air_keeps_the_aim() -> void:
	var aim: Vector2 = Vector2(0.0, -400.0)
	var h: Vector2 = StrikeInputSource.wind_corrected_heading(aim, Vector2.ZERO, 0.6, 5.0, 60.0)
	assert_bool(h.is_equal_approx(aim)).is_true()


func test_ground_velocity_runs_along_the_upwind_track() -> void:
	var aim: Vector2 = Vector2(0.0, -400.0)
	var wind: Vector2 = Vector2(8.0, 0.0)
	var drift: float = 0.6
	var fall: float = 5.0
	var speed: float = 60.0
	var nose: Vector2 = StrikeInputSource.wind_corrected_heading(aim, wind, drift, fall, speed)
	# The nose vector is the air velocity: its length is the airspeed.
	assert_float(nose.length()).is_equal_approx(speed, 0.01)
	# Air velocity plus wind gives the ground velocity, which must point along the track.
	var track: Vector2 = aim - wind * drift * fall
	var ground: Vector2 = nose + wind
	assert_float(ground.normalized().dot(track.normalized())).is_equal_approx(1.0, 0.0001)
	# The track passes upwind (west) of the aim point, and the nose crabs into the wind.
	assert_float(track.x).is_less(0.0)
	assert_float(nose.x).is_less(track.normalized().x * speed)


func test_wind_stronger_than_airspeed_falls_back_to_the_track() -> void:
	var aim: Vector2 = Vector2(0.0, -400.0)
	var wind: Vector2 = Vector2(80.0, 0.0)
	var h: Vector2 = StrikeInputSource.wind_corrected_heading(aim, wind, 0.5, 4.0, 30.0)
	var track: Vector2 = aim - wind * 0.5 * 4.0
	assert_bool(h.is_equal_approx(track)).is_true()


func test_zero_airspeed_keeps_the_aim() -> void:
	var aim: Vector2 = Vector2(100.0, 0.0)
	var h: Vector2 = StrikeInputSource.wind_corrected_heading(aim, Vector2(5.0, 5.0), 0.5, 4.0, 0.0)
	assert_bool(h.is_equal_approx(aim)).is_true()
