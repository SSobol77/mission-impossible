# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Jitter buffer for the guest's controls (M9-04).
extends GdUnitTestSuite


func _frame(newest: int, count: int) -> NetMessage.InputFrame:
	var frame: NetMessage.InputFrame = NetMessage.InputFrame.new()
	frame.newest_tick = newest
	for tick: int in range(newest - count + 1, newest + 1):
		var intent: ControlIntent = ControlIntent.new()
		intent.steer.x = tick / 1000.0
		frame.intents.append(intent)
	return frame


func test_consumes_every_guest_tick_once_despite_duplicates_and_reordering() -> void:
	var source: NetInputSource = NetInputSource.new()
	for newest: int in [2, 1, 4, 4, 3]:
		source.receive(_frame(newest, mini(newest, 2)))
	assert_bool(source.is_primed()).is_true()
	for tick: int in range(1, 5):
		source.advance()
		assert_int(source.acked_tick).is_equal(tick)
		assert_float(source.poll(0).steer.x).is_equal_approx(tick / 1000.0, 1e-6)


func test_missing_input_repeats_steering_without_edges_then_turns_neutral() -> void:
	var source: NetInputSource = NetInputSource.new()
	var frame: NetMessage.InputFrame = _frame(1, 1)
	frame.intents[0].altitude_request = 1
	frame.intents[0].loop = true
	frame.intents[0].roll = -1
	frame.intents[0].pitch = 1.0
	source.receive(frame)
	source.advance()
	assert_bool(source.poll(0).loop).is_true()
	assert_int(source.poll(0).roll).is_equal(-1)
	assert_int(source.poll(0).altitude_request).is_equal(1)
	source.advance()
	assert_int(source.acked_tick).is_equal(1)
	assert_int(source.poll(0).altitude_request).is_equal(0)
	assert_bool(source.poll(0).loop).is_false()
	assert_int(source.poll(0).roll).is_equal(0)
	assert_float(source.poll(0).pitch).is_equal(1.0)
	assert_float(source.poll(0).steer.x).is_greater(0.0)
	for i: int in NetInputSource.NEUTRAL_AFTER_TICKS:
		source.advance()
	assert_float(source.poll(0).steer.x).is_equal(0.0)


func test_burst_after_a_gap_is_shortened_and_keeps_button_presses() -> void:
	var source: NetInputSource = NetInputSource.new()
	for tick: int in range(1, 31):
		var frame: NetMessage.InputFrame = _frame(tick, 1)
		frame.intents[0].altitude_request = -1 if tick == 5 else 0
		frame.intents[0].special = tick == 6
		frame.intents[0].loop = tick == 7
		frame.intents[0].roll = -int(tick == 7)
		source.receive(frame)
	source.advance()
	assert_int(30 - source.acked_tick).is_equal(NetInputSource.SPARE_AFTER_DROP)
	assert_int(source.poll(0).altitude_request).is_equal(-1)
	assert_bool(source.poll(0).special).is_true()
	assert_bool(source.poll(0).loop).is_true()
	assert_int(source.poll(0).roll).is_equal(-1)


func test_input_far_in_the_future_is_ignored() -> void:
	var source: NetInputSource = NetInputSource.new()
	source.receive(_frame(4000000000, 8))
	assert_bool(source.is_primed()).is_false()
	source.advance()
	assert_int(source.acked_tick).is_equal(0)
