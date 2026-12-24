# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Handshake, keep-alive and packet hygiene of a duel session (M9-04).
extends GdUnitTestSuite

var _links: Array[LoopbackTransport] = []
var _ends: Array[StringName] = []


func before_test() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	_links = LoopbackTransport.create_pair(rng)
	_ends = []


func _hello(build: int = 1, content: int = 1) -> NetMessage.Hello:
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	hello.build_id = build
	hello.content_hash = content
	hello.call_sign = 7
	return hello


func _sessions(guest_hello: NetMessage.Hello) -> Array[NetSession]:
	var host: NetSession = NetSession.new(_links[0], true, _hello())
	var guest: NetSession = NetSession.new(_links[1], false, guest_hello)
	return [host, guest]


func _poll(sessions: Array[NetSession], ticks: int) -> void:
	for i: int in ticks:
		for session: NetSession in sessions:
			session.poll()


func _running() -> Array[NetSession]:
	var pair: Array[NetSession] = _sessions(_hello())
	for session: NetSession in pair:
		session.accepted.connect(session.set_ready)
	_poll(pair, 10)
	return pair


func test_handshake_waits_until_both_arenas_are_loaded() -> void:
	var pair: Array[NetSession] = _sessions(_hello())
	_poll(pair, 6)
	assert_int(pair[0].state).is_equal(NetSession.State.LOADING)
	assert_int(pair[1].state).is_equal(NetSession.State.LOADING)
	assert_int(pair[1].match_seed).is_equal(pair[0].match_seed)
	assert_int(pair[1].peer_call_sign).is_equal(7)
	pair[1].set_ready()
	_poll(pair, 6)
	assert_int(pair[0].state).is_equal(NetSession.State.LOADING)
	pair[0].set_ready()
	_poll(pair, 6)
	assert_int(pair[0].state).is_equal(NetSession.State.RUNNING)
	assert_int(pair[1].state).is_equal(NetSession.State.RUNNING)


func test_other_build_or_content_is_refused_on_both_sides() -> void:
	for hello: NetMessage.Hello in [_hello(2, 1), _hello(1, 2)]:
		before_test()
		var pair: Array[NetSession] = _sessions(hello)
		pair[0].ended.connect(_ends.append)
		pair[1].ended.connect(_ends.append)
		_poll(pair, 10)
		var expected: StringName = NetSession.REASON_VERSION if hello.build_id == 2 else NetSession.REASON_CONTENT
		assert_array(_ends).is_equal([expected, expected])


func test_other_protocol_version_is_refused_and_named() -> void:
	var host: NetSession = NetSession.new(_links[0], true, _hello())
	host.ended.connect(_ends.append)
	host.poll()
	_links[1].poll()
	var bytes: PackedByteArray = NetCodec.encode(_hello())
	bytes[2] = NetCodec.PROTOCOL_VERSION + 1
	_links[1].send(NetTransport.Channel.RELIABLE, bytes)
	_poll([host], 3)
	assert_array(_ends).is_equal([NetSession.REASON_VERSION])
	assert_int(host.peer_version).is_equal(NetCodec.PROTOCOL_VERSION + 1)


func test_packets_with_a_foreign_token_are_ignored() -> void:
	var pair: Array[NetSession] = _running()
	var received: Array[NetMessage] = []
	pair[0].message_received.connect(received.append)
	var frame: NetMessage.InputFrame = NetMessage.InputFrame.new()
	frame.newest_tick = 1
	frame.intents = [ControlIntent.new()]
	frame.token = 12345
	_links[1].send(NetTransport.Channel.RELIABLE, NetCodec.encode(frame))
	_poll(pair, 3)
	assert_int(received.size()).is_equal(0)
	pair[1].send(frame, NetTransport.Channel.RELIABLE)
	_poll(pair, 3)
	assert_int(received.size()).is_equal(1)


func test_garbage_ends_the_session_after_the_limit() -> void:
	var pair: Array[NetSession] = _running()
	pair[0].ended.connect(_ends.append)
	pair[1].ended.connect(_ends.append)
	for i: int in NetSession.MAX_BAD_PACKETS:
		_links[1].send(NetTransport.Channel.UNRELIABLE, PackedByteArray([1, 2, 3]))
	_poll(pair, 3)
	assert_array(_ends).is_empty()
	_links[1].send(NetTransport.Channel.UNRELIABLE, PackedByteArray([1, 2, 3]))
	_poll(pair, 3)
	assert_array(_ends).is_equal([NetSession.REASON_PROTOCOL, NetSession.REASON_PROTOCOL])


func test_silent_peer_raises_trouble_then_ends_the_match() -> void:
	var pair: Array[NetSession] = _running()
	var trouble: Array[bool] = []
	pair[0].trouble_changed.connect(trouble.append)
	pair[0].ended.connect(_ends.append)
	_poll([pair[0]], NetSession.TROUBLE_TICKS + 5)
	assert_array(trouble).is_equal([true])
	_poll(pair, NetSession.PING_INTERVAL_TICKS + 5)
	assert_array(trouble).is_equal([true, false])
	assert_array(_ends).is_empty()
	_poll([pair[0]], NetSession.LOST_TICKS + 5)
	assert_array(_ends).is_equal([NetSession.REASON_LOST])


func test_close_tells_the_peer_why() -> void:
	var pair: Array[NetSession] = _running()
	pair[0].ended.connect(_ends.append)
	pair[1].ended.connect(_ends.append)
	pair[1].close(NetSession.REASON_BACKGROUND)
	_poll(pair, 5)
	assert_array(_ends).is_equal([NetSession.REASON_BACKGROUND, NetSession.REASON_BACKGROUND])
