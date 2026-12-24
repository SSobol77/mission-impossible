# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_percentiles_nearest_rank() -> void:
	var s: FrameStats = FrameStats.new(100)
	for i: int in range(1, 101):
		s.push(float(i))
	assert_float(s.percentile(50.0)).is_equal(50.0)
	assert_float(s.percentile(95.0)).is_equal(95.0)
	assert_float(s.percentile(100.0)).is_equal(100.0)
	assert_float(s.percentile(0.0)).is_equal(1.0)


func test_window_keeps_last_samples_only() -> void:
	var s: FrameStats = FrameStats.new(300)
	for i: int in 300:
		s.push(100.0)
	for i: int in 300:
		s.push(16.0)
	assert_int(s.count()).is_equal(300)
	assert_float(s.percentile(95.0)).is_equal(16.0)


func test_empty_is_zero() -> void:
	assert_float(FrameStats.new().percentile(50.0)).is_equal(0.0)
