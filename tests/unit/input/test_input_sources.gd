# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


## Deterministic pseudo-recording covering every field and edge value.
func _recording(count: int) -> Array[ControlIntent]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1234
	var out: Array[ControlIntent] = []
	for i: int in count:
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		c.fire_primary = rng.randi() % 2 == 0
		c.fire_secondary = i % 7 == 0
		c.special = i % 11 == 0
		c.altitude_request = [-1, 0, 0, 0, 1][i % 5]
		c.pitch = rng.randf_range(-1.0, 1.0)
		c.next_target = i % 13 == 0
		c.engine_switch = i % 17 == 0
		c.assist = i % 3 != 0
		c.yaw = rng.randf_range(-1.0, 1.0)
		out.append(c)
	return out


func test_null_source_is_always_neutral() -> void:
	var src: NullInputSource = NullInputSource.new()
	for tick: int in [0, 1, 1000]:
		assert_bool(src.poll(tick).equals(ControlIntent.neutral())).is_true()


func test_replay_yields_identical_intents_per_tick() -> void:
	var recorded: Array[ControlIntent] = _recording(600)
	var replay: ReplayInputSource = ReplayInputSource.new(recorded)
	for tick: int in recorded.size():
		var got: ControlIntent = replay.poll(tick)
		if not got.equals(recorded[tick]):
			fail("tick %d: expected %s got %s" % [tick, recorded[tick], got])
			return
	assert_int(replay.length()).is_equal(600)


func test_replay_twice_is_identical() -> void:
	var replay: ReplayInputSource = ReplayInputSource.new(_recording(120))
	for tick: int in 120:
		assert_bool(replay.poll(tick).equals(replay.poll(tick))).is_true()


func test_replay_round_trips_through_records_and_json() -> void:
	var recorded: Array[ControlIntent] = _recording(200)
	var json: String = JSON.stringify(ReplayInputSource.new(recorded).to_records())
	var parsed: Variant = JSON.parse_string(json)
	assert_bool(parsed is Array).is_true()
	# JSON turns ints into floats; records must still decode to the same intents.
	var records: Array = parsed
	assert_int(ReplayInputSource.invalid_count(records)).is_equal(0)
	var replay: ReplayInputSource = ReplayInputSource.from_records(records)
	for tick: int in recorded.size():
		var a: ControlIntent = replay.poll(tick)
		var b: ControlIntent = recorded[tick]
		assert_bool(a.fire_primary == b.fire_primary and a.altitude_request == b.altitude_request).is_true()
		assert_bool(a.next_target == b.next_target and a.assist == b.assist).is_true()
		assert_bool(a.engine_switch).is_equal(b.engine_switch)
		assert_float(a.yaw).is_equal_approx(b.yaw, 1e-6)
		assert_float(a.steer.distance_to(b.steer)).is_less_equal(1e-6)
		assert_float(a.pitch).is_equal_approx(b.pitch, 1e-6)


func test_replay_respects_start_tick_and_end() -> void:
	var recorded: Array[ControlIntent] = _recording(10)
	var replay: ReplayInputSource = ReplayInputSource.new(recorded, 100)
	assert_bool(replay.poll(99).equals(ControlIntent.neutral())).is_true()
	assert_bool(replay.poll(100).equals(recorded[0])).is_true()
	assert_bool(replay.poll(109).equals(recorded[9])).is_true()
	assert_bool(replay.poll(110).equals(ControlIntent.neutral())).is_true()
	assert_bool(replay.is_finished(109)).is_false()
	assert_bool(replay.is_finished(110)).is_true()


func test_replay_returns_copies() -> void:
	var replay: ReplayInputSource = ReplayInputSource.new(_recording(3))
	var first: ControlIntent = replay.poll(0)
	var before: ControlIntent = first.copy()
	first.steer = Vector2(9.0, 9.0)
	assert_bool(replay.poll(0).equals(before)).is_true()


func test_malformed_records_become_neutral() -> void:
	var records: Array = [[0.5, 0.0, 1, 0], "junk", [1, 2], [0.1, 0.2, 0, 1], [0.0, 0.0, 1.5, 0]]
	assert_int(ReplayInputSource.invalid_count(records)).is_equal(3)
	var replay: ReplayInputSource = ReplayInputSource.from_records(records)
	assert_int(replay.length()).is_equal(5)
	assert_bool(replay.poll(1).equals(ControlIntent.neutral())).is_true()
	assert_bool(replay.poll(0).fire_primary).is_true()


func test_records_without_pitch_still_play() -> void:
	var old: ControlIntent = ControlIntent.from_record([0.5, -0.5, 1, 1])
	assert_vector(old.steer).is_equal(Vector2(0.5, -0.5))
	assert_int(old.altitude_request).is_equal(1)
	assert_float(old.pitch).is_equal(0.0)
	assert_bool(old.assist and not old.next_target).is_true()


func test_sanitize_clamps_contract_ranges() -> void:
	var c: ControlIntent = ControlIntent.new()
	c.steer = Vector2(3.0, NAN)
	c.altitude_request = -7
	c.pitch = -4.0
	c.sanitize()
	assert_vector(c.steer).is_equal(Vector2(1.0, 0.0))
	assert_int(c.altitude_request).is_equal(-1)
	assert_float(c.pitch).is_equal(-1.0)
