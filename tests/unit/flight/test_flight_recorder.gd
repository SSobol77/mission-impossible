# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-105: the flight log and what it finds by itself.
extends GdUnitTestSuite

const DIR: String = "user://test_flight_logs"
const TICK_S: float = 1.0 / 60.0


func after_test() -> void:
	for file: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file))


## Names of what `FlightWatch` finds when stick and pitch rate (deg/s) follow these functions of the time.
func _found(stick: Callable, rate: Callable, seconds: float = 6.0, buffet: float = 0.0) -> Array[String]:
	var watch: FlightWatch = FlightWatch.new()
	var names: Array[String] = []
	var state: PackedFloat32Array = []
	state.resize(SegmentDynamics.STATE_SIZE)
	for i: int in roundi(seconds / TICK_S):
		var time: float = i * TICK_S
		var intent: ControlIntent = ControlIntent.new()
		intent.pitch = stick.call(time)
		var now: float = rate.call(time)
		state[3] = deg_to_rad(now)
		for found: Array in watch.tick(time, intent, state, buffet):
			names.append(str(found[0]))
	return names


func test_a_nose_that_swings_under_a_held_stick_is_found() -> void:
	var held: Callable = func(_t: float) -> float: return 0.5
	var swings: Callable = func(t: float) -> float: return 10.0 + 8.0 * sin(t * TAU / 1.5)
	assert_array(_found(held, swings)).contains(["swing"])
	assert_array(_found(held, func(_t: float) -> float: return 10.0)).is_empty()
	# A pilot who moves the stick moves the nose.
	var moves: Callable = func(t: float) -> float: return 0.5 * sin(t * TAU / 1.5)
	assert_array(_found(moves, func(t: float) -> float: return 15.0 * sin(t * TAU / 1.5))).is_empty()


func test_a_stick_without_an_answer_a_stall_and_a_slow_frame_are_found() -> void:
	var push: Callable = func(_t: float) -> float: return -0.6
	assert_array(_found(push, func(_t: float) -> float: return 4.0, 1.0)).is_equal(["no_answer"])
	assert_array(_found(push, func(_t: float) -> float: return -9.0, 1.0)).is_empty()
	# A stick on its way back lets the nose come to rest (M8-106).
	var back: Callable = func(t: float) -> float: return -maxf(1.0 - t, 0.0)
	assert_array(_found(back, func(_t: float) -> float: return 4.0, 1.0)).is_empty()
	var rest: Callable = func(_t: float) -> float: return 0.0
	assert_array(_found(rest, rest, 1.0, 0.8)).is_equal(["stall"])
	var watch: FlightWatch = FlightWatch.new()
	assert_array(watch.frame(1.0, 0.016)).is_empty()
	assert_int(watch.frame(2.0, 0.08).size()).is_equal(1)
	assert_int(watch.frame(2.1, 0.08).size()).is_equal(0)


func test_every_value_of_a_tick_has_a_name() -> void:
	var before: bool = SlimBuild.forces_new_flight
	SlimBuild.forces_new_flight = true
	var aircraft: Aircraft = auto_free((load("res://src/flight/aircraft.tscn") as PackedScene).instantiate())
	aircraft.definition = load("res://content/aircraft/blue_fighter_t1.tres")
	add_child(aircraft)
	aircraft.set_piloted()
	aircraft.place(Vector2.ZERO, 0.0)
	var physics: SegmentDynamics = aircraft.flight.airframe as SegmentDynamics
	SlimBuild.forces_new_flight = before
	assert_object(physics).is_not_null()
	var values: PackedStringArray = ("T," + FlightRecorder.row(1.0, aircraft, physics)).split(",")
	assert_int(values.size()).is_equal(FlightRecorder.TICK.split(",").size())
	for i: int in range(1, values.size()):
		assert_bool(values[i].is_valid_float()).is_true()


func test_logs_are_packed_and_the_oldest_go() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for i: int in 5:
		var file: FileAccess = FileAccess.open("%s/flight_2027010%d.csv" % [DIR, i], FileAccess.WRITE)
		file.store_string("T,%d\n" % i)
		file.close()
	FlightRecorder.tidy(DIR, 3)
	assert_array(DirAccess.get_files_at(DIR)).is_equal(
		PackedStringArray(["flight_20270102.csv", "flight_20270103.csv", "flight_20270104.csv"])
	)
	var packed: String = FlightRecorder.pack(DIR + "/flight_20270104.csv")
	assert_str(packed).ends_with(".csv.gz")
	assert_bool(FileAccess.file_exists(DIR + "/flight_20270104.csv")).is_false()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(packed)
	var text: String = bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	assert_str(text).is_equal("T,4\n")
