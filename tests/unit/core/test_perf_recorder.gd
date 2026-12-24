# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-05: benchmark statistics and the CSV row.
extends GdUnitTestSuite


func _recorder(frames: Array[float]) -> PerfRecorder:
	var recorder: PerfRecorder = PerfRecorder.new()
	for i: int in frames.size():
		recorder.add_frame(frames[i], 40 + i % 3, 50000 + i, 80 * 1048576 + i, 30 * 1048576)
	return recorder


func test_percentiles_are_nearest_rank() -> void:
	var frames: Array[float] = []
	for i: int in 100:
		frames.append(float(i + 1))
	var recorder: PerfRecorder = _recorder(frames)
	assert_float(recorder.percentile(0.50)).is_equal(50.0)
	assert_float(recorder.percentile(0.95)).is_equal(95.0)
	assert_float(recorder.percentile(0.99)).is_equal(99.0)
	assert_float(recorder.percentile(1.0)).is_equal(100.0)


func test_summary_has_budget_columns() -> void:
	var frames: Array[float] = [16.0, 16.0, 17.0, 40.0]
	var recorder: PerfRecorder = _recorder(frames)
	recorder.note_peak("aircraft", 12)
	recorder.note_peak("aircraft", 16)
	recorder.note_peak("aircraft", 9)
	recorder.note_peak("ground_units", 60)
	var summary: Dictionary[String, Variant] = recorder.summary()
	assert_int(summary["frames"]).is_equal(4)
	assert_float(summary["duration_s"]).is_equal_approx(0.089, 0.001)
	assert_float(summary["max_ms"]).is_equal(40.0)
	assert_int(summary["max_draw_calls"]).is_equal(42)
	assert_int(summary["max_primitives"]).is_equal(50003)
	assert_float(summary["peak_static_mb"]).is_equal_approx(80.0, 0.05)
	assert_float(summary["peak_video_mb"]).is_equal_approx(30.0, 0.05)
	assert_int(summary["peak_aircraft"]).is_equal(16)
	assert_int(summary["peak_ground_units"]).is_equal(60)
	assert_int(summary["peak_projectiles"]).is_equal(0)


func test_empty_recorder_is_safe() -> void:
	var summary: Dictionary[String, Variant] = PerfRecorder.new().summary()
	assert_int(summary["frames"]).is_equal(0)
	assert_float(summary["p95_ms"]).is_equal(0.0)
	assert_float(summary["mean_fps"]).is_equal(0.0)


func test_csv_has_header_and_one_quoted_row() -> void:
	var frames: Array[float] = [16.0, 20.0]
	var csv: String = _recorder(frames).to_csv({"label": "benchmark", "adapter": 'Adreno (TM) 642L, "v2"'})
	var lines: PackedStringArray = csv.strip_edges().split("\n")
	assert_int(lines.size()).is_equal(2)
	assert_str(lines[0]).is_equal(",".join(PerfRecorder.COLUMNS))
	assert_str(lines[1]).starts_with("benchmark,")
	assert_str(lines[1]).contains('"Adreno (TM) 642L, ""v2"""')
