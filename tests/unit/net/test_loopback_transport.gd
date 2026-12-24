# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Loopback transport (M9-02): the NetTransport contract under delay, jitter, loss and duplication.
extends GdUnitTestSuite

const COUNT: int = 400

var _received: Dictionary[int, PackedInt32Array] = {}
var _reasons: Array[StringName] = []


func before_test() -> void:
	_received = {
		NetTransport.Channel.UNRELIABLE: PackedInt32Array(),
		NetTransport.Channel.RELIABLE: PackedInt32Array(),
	}
	_reasons = []


func _pair(seed_value: int) -> Array[LoopbackTransport]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	pair[1].packet_received.connect(_on_packet)
	pair[1].disconnected.connect(_on_disconnected)
	pair[0].poll()
	pair[1].poll()
	return pair


func _on_packet(channel: NetTransport.Channel, bytes: PackedByteArray) -> void:
	_received[channel].append(bytes.decode_u32(0))


func _on_disconnected(reason: StringName) -> void:
	_reasons.append(reason)


func _packet(value: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, value)
	return bytes


func _send_all(pair: Array[LoopbackTransport], channel: NetTransport.Channel) -> void:
	for i: int in COUNT:
		pair[0].send(channel, _packet(i))
		pair[1].poll()
	for i: int in 200:
		pair[1].poll()


func test_send_needs_a_link_and_a_valid_size() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	assert_int(pair[0].send(NetTransport.Channel.RELIABLE, _packet(1))).is_equal(ERR_UNAVAILABLE)
	pair[0].poll()
	assert_bool(pair[0].is_link_up()).is_true()
	assert_int(pair[0].send(NetTransport.Channel.RELIABLE, PackedByteArray())).is_equal(ERR_INVALID_PARAMETER)
	var large: PackedByteArray = PackedByteArray()
	large.resize(NetTransport.MAX_PACKET_BYTES + 1)
	assert_int(pair[0].send(NetTransport.Channel.RELIABLE, large)).is_equal(ERR_INVALID_PARAMETER)
	large.resize(NetTransport.MAX_PACKET_BYTES)
	assert_int(pair[0].send(NetTransport.Channel.RELIABLE, large)).is_equal(OK)


func test_delay_is_counted_in_receiver_polls() -> void:
	var pair: Array[LoopbackTransport] = _pair(1)
	pair[0].set_conditions(5, 0, 0.0, 0.0)
	pair[0].send(NetTransport.Channel.UNRELIABLE, _packet(42))
	for i: int in 4:
		pair[1].poll()
	assert_int(_received[NetTransport.Channel.UNRELIABLE].size()).is_equal(0)
	pair[1].poll()
	assert_array(_received[NetTransport.Channel.UNRELIABLE]).is_equal(PackedInt32Array([42]))


func test_reliable_packets_arrive_once_and_in_order() -> void:
	var pair: Array[LoopbackTransport] = _pair(2)
	pair[0].set_conditions(4, 6, 0.3, 0.3)
	_send_all(pair, NetTransport.Channel.RELIABLE)
	assert_array(_received[NetTransport.Channel.RELIABLE]).is_equal(PackedInt32Array(range(COUNT)))
	assert_int(pair[0].lost_packets).is_greater(0)


func test_unreliable_packets_are_lost_duplicated_and_reordered() -> void:
	var pair: Array[LoopbackTransport] = _pair(3)
	pair[0].set_conditions(4, 6, 0.1, 0.1)
	_send_all(pair, NetTransport.Channel.UNRELIABLE)
	var got: PackedInt32Array = _received[NetTransport.Channel.UNRELIABLE]
	var unique: Dictionary[int, bool] = {}
	var reordered: int = 0
	for i: int in got.size():
		unique[got[i]] = true
		if i > 0 and got[i] < got[i - 1]:
			reordered += 1
	assert_int(unique.size()).is_equal(COUNT - pair[0].lost_packets)
	assert_int(unique.size()).is_between(int(COUNT * 0.8), COUNT - 1)
	assert_int(got.size()).is_greater(unique.size())
	assert_int(reordered).is_greater(0)


func test_same_seed_gives_the_same_deliveries() -> void:
	var runs: Array[PackedInt32Array] = []
	for run: int in 2:
		before_test()
		var pair: Array[LoopbackTransport] = _pair(77)
		pair[0].set_conditions(3, 5, 0.2, 0.2)
		_send_all(pair, NetTransport.Channel.UNRELIABLE)
		runs.append(_received[NetTransport.Channel.UNRELIABLE])
	assert_array(runs[0]).is_equal(runs[1])


func test_close_reaches_the_peer_after_pending_reliable_packets() -> void:
	var pair: Array[LoopbackTransport] = _pair(4)
	pair[0].set_conditions(3, 0, 0.0, 0.0)
	pair[0].send(NetTransport.Channel.RELIABLE, _packet(7))
	pair[0].close(&"quit")
	pair[0].close(&"again")
	assert_bool(pair[0].is_link_up()).is_false()
	for i: int in 10:
		pair[1].poll()
	assert_array(_received[NetTransport.Channel.RELIABLE]).is_equal(PackedInt32Array([7]))
	assert_array(_reasons).is_equal([&"quit"])
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, _packet(1))).is_equal(ERR_UNAVAILABLE)
