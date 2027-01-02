# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Packet codec (M9-02): every type survives a round trip, and no foreign, damaged or random
## packet is accepted with values out of range.
extends GdUnitTestSuite

const RANDOM_PACKETS: int = 4000


func after_test() -> void:
	SlimBuild.forces_new_flight = false


func _state(seed_value: int) -> AircraftNetState:
	var state: AircraftNetState = AircraftNetState.new()
	state.motion.ground_pos = Vector2(-1234.5 - seed_value, 987.25)
	state.motion.heading = 271.5
	state.motion.speed = 142.0
	state.motion.band_transition = 0.25
	state.motion.height = 87.5
	state.motion.turn_rate = -33.0
	state.motion.vertical_speed = 41.25
	state.motion.anchor_height = 30.0
	state.motion.pitch = -62.5
	state.motion.bank = 171.0
	state.motion.roll_rate = -140.0
	state.motion.pull_rate = 0.75
	state.rudder = 1.0
	state.has_assist = seed_value == 0
	state.stick = -1.0
	state.hp = 63.5
	state.motion.band = AltitudeBand.Band.LOW
	state.motion.target_band = AltitudeBand.Band.MID
	state.gun_ammo = -1 if seed_value == 0 else 450
	state.secondary_ammo = 2
	state.flares = 3
	state.life = 7
	return state


func _intent(x: float, y: float, altitude: int, buttons: int) -> ControlIntent:
	return ControlIntent.from_record([x, y, buttons, altitude, -y, x])


## One message of every type with non-default values.
func _samples() -> Array[NetMessage]:
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	hello.build_id = 0xDEADBEEF
	hello.content_hash = 0x01020304
	hello.call_sign = 9
	var welcome: NetMessage.Welcome = NetMessage.Welcome.new()
	welcome.match_seed = -5000000000
	welcome.call_sign = 4
	welcome.guest_team = Team.Faction.BLUE
	welcome.map_index = 2
	var reject: NetMessage.Reject = NetMessage.Reject.new()
	reject.reason = NetMessage.Reject.Reason.CONTENT
	var start: NetMessage.Start = NetMessage.Start.new()
	var input: NetMessage.InputFrame = NetMessage.InputFrame.new()
	input.newest_tick = 1200
	input.intents = [_intent(-1.0, 0.0, -1, 71), _intent(1.0, -1.0, 1, 130), _intent(0.0, 1.0, 0, 5)]
	var snapshot: NetMessage.Snapshot = NetMessage.Snapshot.new()
	snapshot.host_tick = 777
	snapshot.acked_guest_tick = 770
	snapshot.blue = _state(0)
	snapshot.red = _state(1)
	var event: NetMessage.Event = NetMessage.Event.new()
	event.sequence = 65535
	event.host_tick = 99
	event.kind = NetMessage.Event.Kind.MATCH_END
	event.team = Team.Faction.NEUTRAL
	event.blue_score = 5
	event.red_score = 4
	var ping: NetMessage.Ping = NetMessage.Ping.new()
	ping.stamp_ms = 123456
	var pong: NetMessage.Pong = NetMessage.Pong.new()
	pong.stamp_ms = 654321
	var bye: NetMessage.Bye = NetMessage.Bye.new()
	bye.reason = NetMessage.Bye.Reason.MATCH_OVER
	var out: Array[NetMessage] = [
		hello, welcome, reject, NetMessage.Ready.new(), start, input, snapshot, event, ping, pong, bye
	]
	for message: NetMessage in out:
		message.token = 0xCAFE0001
	return out


func test_every_type_survives_a_round_trip() -> void:
	var samples: Array[NetMessage] = _samples()
	assert_int(samples.size()).is_equal(NetMessage.Type.size())
	for message: NetMessage in samples:
		var bytes: PackedByteArray = NetCodec.encode(message)
		assert_int(bytes.size()).is_less_equal(NetTransport.MAX_PACKET_BYTES)
		var decoded: NetMessage = NetCodec.decode(bytes)
		assert_object(decoded).is_not_null()
		assert_int(decoded.type()).is_equal(message.type())
		assert_int(decoded.token).is_equal(0xCAFE0001)
		# Same bytes again = every encoded field was read back.
		assert_array(NetCodec.encode(decoded)).is_equal(bytes)


func test_decoded_values_are_the_sent_ones() -> void:
	var samples: Array[NetMessage] = _samples()
	var welcome: NetMessage.Welcome = NetCodec.decode(NetCodec.encode(samples[1])) as NetMessage.Welcome
	assert_int(welcome.match_seed).is_equal(-5000000000)
	var input: NetMessage.InputFrame = NetCodec.decode(NetCodec.encode(samples[5])) as NetMessage.InputFrame
	var sent: NetMessage.InputFrame = samples[5] as NetMessage.InputFrame
	assert_int(input.newest_tick).is_equal(1200)
	assert_int(input.intents.size()).is_equal(3)
	for i: int in 3:
		assert_bool(input.intents[i].equals(sent.intents[i])).is_true()
	var snapshot: NetMessage.Snapshot = NetCodec.decode(NetCodec.encode(samples[6])) as NetMessage.Snapshot
	assert_vector(snapshot.red.motion.ground_pos).is_equal(Vector2(-1235.5, 987.25))
	assert_bool(snapshot.red.motion.matches((samples[6] as NetMessage.Snapshot).red.motion, 0.0)).is_true()
	assert_float(snapshot.red.stick).is_equal(-1.0)
	assert_int(snapshot.blue.gun_ammo).is_equal(-1)
	assert_int(snapshot.red.gun_ammo).is_equal(450)
	assert_float(snapshot.blue.hp).is_equal(63.5)
	assert_int(snapshot.blue.motion.target_band).is_equal(AltitudeBand.Band.MID)


func test_segment_flight_travels_with_its_whole_state() -> void:
	SlimBuild.forces_new_flight = true
	var snapshot: NetMessage.Snapshot = _samples()[6] as NetMessage.Snapshot
	for i: int in SegmentDynamics.STATE_SIZE:
		snapshot.blue.motion.segments.append(0.5 if i >= 6 else 12.25 - i)
	snapshot.blue.trim = -1.0
	snapshot.blue.is_by_hand = true
	var bytes: PackedByteArray = NetCodec.encode(snapshot)
	assert_int(bytes.size()).is_less_equal(NetTransport.MAX_PACKET_BYTES)
	var received: NetMessage.Snapshot = NetCodec.decode(bytes) as NetMessage.Snapshot
	assert_object(received).is_not_null()
	assert_float(received.blue.motion.segments[16]).is_equal_approx(0.5, 0.06)
	for i: int in SegmentDynamics.STATE_SIZE - 1:
		assert_float(received.blue.motion.segments[i]).is_equal_approx(snapshot.blue.motion.segments[i], 0.003)
	assert_float(received.blue.trim).is_equal(-1.0)
	assert_bool(received.blue.is_by_hand).is_true()
	assert_array(NetCodec.encode(received)).is_equal(bytes)
	# The switch of the engine travels with the steering of its tick.
	var input: NetMessage.InputFrame = _samples()[5] as NetMessage.InputFrame
	input.intents[1].engine_switch = true
	var steering: NetMessage.InputFrame = NetCodec.decode(NetCodec.encode(input)) as NetMessage.InputFrame
	for i: int in 3:
		assert_bool(steering.intents[i].engine_switch).is_equal(i == 1)
	snapshot.blue.motion.segments[2] = NAN
	assert_object(NetCodec.decode(NetCodec.encode(snapshot))).is_null()


func test_both_flights_refuse_each_other() -> void:
	var old: PackedByteArray = NetCodec.encode(_samples()[0])
	SlimBuild.forces_new_flight = true
	var new: PackedByteArray = NetCodec.encode(_samples()[0])
	assert_object(NetCodec.decode(old)).is_null()
	assert_object(NetCodec.decode(new)).is_not_null()
	SlimBuild.forces_new_flight = false
	assert_object(NetCodec.decode(new)).is_null()


func test_quantized_intent_is_what_the_host_receives() -> void:
	var raw: ControlIntent = _intent(0.3337, -0.7771, 1, 3)
	var frame: NetMessage.InputFrame = NetMessage.InputFrame.new()
	frame.newest_tick = 10
	frame.intents = [raw]
	var received: NetMessage.InputFrame = NetCodec.decode(NetCodec.encode(frame)) as NetMessage.InputFrame
	var quantized: ControlIntent = NetMessage.InputFrame.quantize(raw)
	assert_bool(received.intents[0].equals(quantized)).is_true()
	assert_float(quantized.steer.x).is_equal_approx(raw.steer.x, 0.5 / 127.0 + 1e-6)


func test_input_frame_keeps_only_the_newest_intents() -> void:
	var frame: NetMessage.InputFrame = NetMessage.InputFrame.new()
	frame.newest_tick = 50
	for i: int in 12:
		frame.intents.append(_intent(0.0, 0.0, 0, i))
	var received: NetMessage.InputFrame = NetCodec.decode(NetCodec.encode(frame)) as NetMessage.InputFrame
	assert_int(received.intents.size()).is_equal(NetMessage.InputFrame.MAX_INTENTS)
	assert_bool(received.intents[7].equals(frame.intents[11])).is_true()


func test_truncated_and_extended_packets_are_refused() -> void:
	for message: NetMessage in _samples():
		var bytes: PackedByteArray = NetCodec.encode(message)
		for size: int in bytes.size():
			assert_object(NetCodec.decode(bytes.slice(0, size))).is_null()
		var longer: PackedByteArray = bytes.duplicate()
		longer.append(0)
		assert_object(NetCodec.decode(longer)).is_null()


func test_foreign_header_is_refused() -> void:
	var bytes: PackedByteArray = NetCodec.encode(NetMessage.Ready.new())
	var foreign: PackedByteArray = bytes.duplicate()
	foreign[0] = 0
	assert_object(NetCodec.decode(foreign)).is_null()
	assert_int(NetCodec.peek_version(foreign)).is_equal(-1)
	var other_version: PackedByteArray = bytes.duplicate()
	other_version[2] = NetCodec.PROTOCOL_VERSION + 1
	assert_object(NetCodec.decode(other_version)).is_null()
	assert_int(NetCodec.peek_version(other_version)).is_equal(NetCodec.PROTOCOL_VERSION + 1)
	for type: int in [0, NetMessage.Type.size() + 1, 255]:
		var unknown: PackedByteArray = bytes.duplicate()
		unknown[3] = type
		assert_object(NetCodec.decode(unknown)).is_null()


func test_values_out_of_range_are_refused() -> void:
	var bad: Array[AircraftNetState] = []
	for i: int in 10:
		bad.append(_state(1))
	bad[0].motion.ground_pos.x = NAN
	bad[1].motion.speed = INF
	bad[2].motion.heading = -1.0
	bad[3].hp = -1.0
	bad[4].motion.band_transition = 1.5
	bad[5].motion.ground_pos.y = 2.0 * AircraftNetState.MAX_COORDINATE
	bad[6].motion.height = -1.0
	bad[7].motion.pitch = 100.0
	bad[8].motion.vertical_speed = NAN
	bad[9].motion.turn_rate = INF
	for state: AircraftNetState in bad:
		var snapshot: NetMessage.Snapshot = NetMessage.Snapshot.new()
		snapshot.red = state
		assert_object(NetCodec.decode(NetCodec.encode(snapshot))).is_null()
	var welcome: NetMessage.Welcome = NetMessage.Welcome.new()
	welcome.guest_team = Team.Faction.NEUTRAL
	assert_object(NetCodec.decode(NetCodec.encode(welcome))).is_null()


## Seeded fuzzing: random bodies behind a valid header. Accepted packets must obey the ranges.
func test_random_packets_never_yield_invalid_values() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 902
	var templates: Array[PackedByteArray] = []
	for message: NetMessage in _samples():
		templates.append(NetCodec.encode(message))
	var violations: int = 0
	var accepted: int = 0
	for i: int in RANDOM_PACKETS:
		var bytes: PackedByteArray = templates[i % templates.size()].duplicate()
		if i % 5 == 0:
			bytes.resize(rng.randi_range(0, NetTransport.MAX_PACKET_BYTES + 20))
		for change: int in rng.randi_range(1, 12):
			if bytes.size() > 3:
				bytes[rng.randi_range(3, bytes.size() - 1)] = rng.randi_range(0, 255)
		var message: NetMessage = NetCodec.decode(bytes)
		if message == null:
			continue
		accepted += 1
		if message is NetMessage.Snapshot:
			var snapshot: NetMessage.Snapshot = message
			violations += 0 if snapshot.blue.is_valid() and snapshot.red.is_valid() else 1
		elif message is NetMessage.InputFrame:
			var frame: NetMessage.InputFrame = message
			violations += 0 if frame.intents.size() <= NetMessage.InputFrame.MAX_INTENTS else 1
			for intent: ControlIntent in frame.intents:
				violations += 0 if intent.equals(intent.copy().sanitize()) else 1
	assert_int(violations).is_equal(0)
	assert_int(accepted).is_greater(100)


func test_sequence_comparison_wraps() -> void:
	assert_bool(NetCodec.is_newer_sequence(1, 0)).is_true()
	assert_bool(NetCodec.is_newer_sequence(0, 65535)).is_true()
	assert_bool(NetCodec.is_newer_sequence(65535, 0)).is_false()
	assert_bool(NetCodec.is_newer_sequence(7, 7)).is_false()
