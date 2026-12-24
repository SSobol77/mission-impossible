# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-05: the benchmark mission and how recording is requested.
extends GdUnitTestSuite

const FLAG: String = "user://test_perf_record.flag"


func after_test() -> void:
	if FileAccess.file_exists(FLAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FLAG))


func test_benchmark_mission_is_the_worst_case() -> void:
	var mission: MissionDef = load(BenchmarkLauncher.MISSION) as MissionDef
	assert_array(Array(mission.validate())).is_empty()
	var aircraft: int = 1 + mission.wingmen
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.unit is AircraftDef:
			aircraft += group.count
	assert_int(aircraft).is_equal(16)
	assert_object(mission.ground_battle).is_not_null()
	# Both sides fill their cap of 30 quickly: 60 ground units.
	assert_int(mission.ground_battle.max_units_per_side).is_equal(30)
	assert_int(mission.ground_battle.initial_waves * mission.ground_battle.red_wave.size()).is_greater_equal(30)
	assert_int(mission.ground_battle.initial_waves * mission.ground_battle.blue_wave.size()).is_greater_equal(30)
	var survive: SurviveForDef = mission.objectives[0] as SurviveForDef
	assert_float(survive.duration_s).is_greater(PerfCapture.DEFAULT_SECONDS)


func test_launcher_params_fly_on_autopilot_and_quit_after_recording() -> void:
	var params: Dictionary = BenchmarkLauncher.params()
	assert_str(str(params[MissionController.PARAMS_KEY])).is_equal(BenchmarkLauncher.MISSION)
	assert_bool(params[MissionController.AUTOPILOT_KEY]).is_true()
	assert_int(PerfCapture.mode_for(params[MissionController.PERF_KEY], [], FLAG)).is_equal(PerfCapture.Mode.BENCHMARK)
	assert_bool(BenchmarkLauncher.requested(["--benchmark"])).is_true()


func test_recording_is_requested_by_argument_or_flag_file() -> void:
	assert_int(PerfCapture.mode_for(0, [], FLAG)).is_equal(PerfCapture.Mode.OFF)
	assert_int(PerfCapture.mode_for(0, ["--perf-record"], FLAG)).is_equal(PerfCapture.Mode.RECORD)
	var file: FileAccess = FileAccess.open(FLAG, FileAccess.WRITE)
	file.close()
	assert_int(PerfCapture.mode_for(0, [], FLAG)).is_equal(PerfCapture.Mode.RECORD)


func test_perf_seconds_argument() -> void:
	assert_float(PerfCapture.seconds_from([], 120.0)).is_equal(120.0)
	assert_float(PerfCapture.seconds_from(["--perf-seconds=30"], 120.0)).is_equal(30.0)
	assert_float(PerfCapture.seconds_from(["--perf-seconds=-4"], 120.0)).is_equal(120.0)


func test_capture_writes_a_csv_with_metadata() -> void:
	var capture: PerfCapture = PerfCapture.new()
	capture.label = "unit_test"
	add_child(capture)
	capture.recorder.add_frame(16.0, 40, 50000, 1048576, 0)
	capture.recorder.add_frame(18.0, 42, 51000, 1048576, 0)
	var path: String = capture.finish()
	assert_str(path).contains("user://perf/unit_test_")
	var text: String = FileAccess.get_file_as_string(path)
	assert_str(text).starts_with(",".join(PerfRecorder.COLUMNS))
	assert_str(text).contains("unit_test,")
	assert_str(text).contains("MEDIUM")
	assert_str(capture.finish()).is_empty()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	capture.free()
