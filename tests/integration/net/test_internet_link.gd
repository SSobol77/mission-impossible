# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Internet link on 127.0.0.1 (M9-09): signalling client against a scripted service, and two
## WebRtcTransports that connect directly. tools/duel_probe.py --internet uses the real service.
extends GdUnitTestSuite

const WAIT_MS: int = 8000
const CODE: String = ScriptedSignalService.CODE

var _server: ScriptedSignalService
var _reasons: Array[StringName] = []
var _codes: Array[String] = []
var _packets: Array[PackedByteArray] = []
var _channels: Array[NetTransport.Channel] = []


func before_test() -> void:
	_reasons = []
	_codes = []
	_packets = []
	_channels = []
	_server = ScriptedSignalService.new()
	assert_int(_server.start()).is_equal(OK)


func after_test() -> void:
	_server.stop()


func _on_disconnected(reason: StringName) -> void:
	_reasons.append(reason)


func _on_packet(channel: NetTransport.Channel, bytes: PackedByteArray) -> void:
	_channels.append(channel)
	_packets.append(bytes)


## Polls until `done` or the time limit; returns whether `done` became true.
func _pump(transports: Array[WebRtcTransport], done: Callable, limit_ms: int = WAIT_MS) -> bool:
	var deadline: int = Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		_server.poll()
		for transport: WebRtcTransport in transports:
			transport.poll()
		if done.call():
			return true
		OS.delay_msec(2)
	return false


func _hosting() -> WebRtcTransport:
	var host: WebRtcTransport = WebRtcTransport.host(_server.url())
	host.room_opened.connect(func(code: String) -> void: _codes.append(code))
	host.disconnected.connect(_on_disconnected)
	return host


func _linked_pair() -> Array[WebRtcTransport]:
	var pair: Array[WebRtcTransport] = [_hosting()]
	assert_bool(_pump(pair, func() -> bool: return not _codes.is_empty())).is_true()
	pair.append(WebRtcTransport.join(_server.url(), _codes[0]))
	var is_up: Callable = func() -> bool: return pair[0].is_link_up() and pair[1].is_link_up()
	assert_bool(_pump(pair, is_up)).is_true()
	return pair


func test_extension_is_installed() -> void:
	assert_bool(WebRtcTransport.is_available()).is_true()


func test_two_sides_connect_by_code_and_leave_the_room() -> void:
	var pair: Array[WebRtcTransport] = _linked_pair()
	assert_array(_codes).is_equal([CODE])
	assert_array(_server.paths).is_equal([_server.url() + "/v1/host", _server.url() + "/v1/join/" + CODE])
	var is_empty: Callable = func() -> bool:
		return _server.sockets.all(
			func(socket: WebSocketPeer) -> bool: return socket.get_ready_state() == WebSocketPeer.STATE_CLOSED
		)
	assert_bool(_pump(pair, is_empty)).is_true()
	assert_array(_reasons).is_empty()
	assert_bool(pair[0].is_link_up()).is_true()


func test_packets_travel_on_both_channels() -> void:
	var pair: Array[WebRtcTransport] = _linked_pair()
	pair[0].packet_received.connect(_on_packet)
	var bytes: PackedByteArray = NetCodec.encode(NetMessage.Ready.new())
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, bytes)).is_equal(OK)
	assert_int(pair[1].send(NetTransport.Channel.UNRELIABLE, bytes)).is_equal(OK)
	assert_bool(_pump(pair, func() -> bool: return _packets.size() == 2)).is_true()
	assert_array(_channels).contains([NetTransport.Channel.RELIABLE, NetTransport.Channel.UNRELIABLE])
	assert_array(_packets[0]).is_equal(bytes)
	var large: PackedByteArray = PackedByteArray()
	large.resize(NetTransport.MAX_PACKET_BYTES + 1)
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, large)).is_equal(ERR_INVALID_PARAMETER)


func test_close_delivers_queued_packets() -> void:
	var pair: Array[WebRtcTransport] = _linked_pair()
	pair[0].packet_received.connect(_on_packet)
	for i: int in 20:
		pair[1].send(NetTransport.Channel.RELIABLE, NetCodec.encode(NetMessage.Bye.new()))
	pair[1].close(NetSession.REASON_QUIT)
	assert_int(pair[1].send(NetTransport.Channel.RELIABLE, PackedByteArray([1]))).is_equal(ERR_UNAVAILABLE)
	assert_bool(_pump(pair, func() -> bool: return pair[0].is_finished() and pair[1].is_finished())).is_true()
	assert_int(_packets.size()).is_equal(20)
	assert_array(_reasons).is_equal([WebRtcTransport.REASON_LOST])


func test_a_session_shakes_hands_and_says_goodbye() -> void:
	var pair: Array[WebRtcTransport] = _linked_pair()
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	var host: NetSession = NetSession.new(pair[0], true, hello)
	var guest: NetSession = NetSession.new(pair[1], false, hello)
	var none: Array[WebRtcTransport] = []
	var step: Callable = func(state: NetSession.State) -> bool:
		host.poll()
		guest.poll()
		return host.state == state and guest.state == state
	assert_bool(_pump(none, step.bind(NetSession.State.LOADING))).is_true()
	host.ended.connect(_on_disconnected)
	_reasons = []
	guest.close(NetSession.REASON_BACKGROUND)
	assert_bool(_pump(none, step.bind(NetSession.State.ENDED))).is_true()
	assert_array(_reasons).contains([NetSession.REASON_BACKGROUND])
	assert_bool(_pump(pair, func() -> bool: return pair[0].is_finished() and pair[1].is_finished())).is_true()


func test_every_refusal_has_its_reason() -> void:
	var expected: Dictionary[int, StringName] = {
		4404: WebRtcTransport.REASON_NO_ROOM,
		4408: WebRtcTransport.REASON_EXPIRED,
		4409: WebRtcTransport.REASON_BUSY,
		4426: WebRtcTransport.REASON_VERSION,
		4429: WebRtcTransport.REASON_RATE,
		4400: WebRtcTransport.REASON_NO_SERVICE,
	}
	for close_code: int in expected:
		_server.stop()
		before_test()
		_server.refuse_with = close_code
		var guest: WebRtcTransport = WebRtcTransport.join(_server.url(), CODE)
		guest.disconnected.connect(_on_disconnected)
		assert_bool(_pump([guest], guest.is_finished)).is_true()
		assert_array(_reasons).is_equal([expected[close_code]])


func test_no_service_is_reported() -> void:
	_server.stop()
	var host: WebRtcTransport = _hosting()
	assert_bool(_pump([host], host.is_finished, SignalClient.CONNECT_TIMEOUT_MS + 2000)).is_true()
	assert_array(_reasons).is_equal([WebRtcTransport.REASON_NO_SERVICE])


func test_a_failed_connection_is_tried_again() -> void:
	_server.stop()
	var host: WebRtcTransport = _hosting()
	assert_bool(_pump([host], func() -> bool: return not _codes.is_empty(), 1200)).is_false()
	assert_array(_reasons).is_empty()
	assert_int(_server.start()).is_equal(OK)
	assert_bool(_pump([host], func() -> bool: return not _codes.is_empty())).is_true()


func test_a_guest_that_vanishes_during_the_negotiation_ends_the_attempt() -> void:
	var host: WebRtcTransport = _hosting()
	assert_bool(_pump([host], func() -> bool: return not _codes.is_empty())).is_true()
	_server.send(0, {"t": "peer", "ice": []})
	assert_bool(_pump([host], func() -> bool: return host._phase == WebRtcTransport.Phase.NEGOTIATING)).is_true()
	_server.sockets[0].close(4410)
	assert_bool(_pump([host], host.is_finished)).is_true()
	assert_array(_reasons).is_equal([WebRtcTransport.REASON_NO_ROUTE])


func test_nonsense_from_the_service_is_ignored() -> void:
	var host: WebRtcTransport = _hosting()
	assert_bool(_pump([host], func() -> bool: return not _codes.is_empty())).is_true()
	for message: Variant in [
		"no json", "[]", "7", {"t": "room", "code": "../x"}, {"t": "room", "code": 5}, {"t": "sdp", "type": "answer"}
	]:
		_server.send(0, message)
	_server.send(0, {"t": "sdp", "type": "answer", "sdp": "before a guest"})
	_pump([host], func() -> bool: return false, 200)
	assert_array(_codes).is_equal([CODE])
	assert_array(_reasons).is_empty()
	host.close(NetSession.REASON_QUIT)


func test_only_encrypted_or_local_services_and_valid_codes_are_called() -> void:
	assert_object(WebRtcTransport.host("ws://example.com")).is_null()
	assert_object(WebRtcTransport.host("https://example.com")).is_null()
	assert_object(WebRtcTransport.host("")).is_null()
	assert_bool(SignalClient.is_allowed_url("wss://example.com")).is_true()
	for code: String in ["", "ABC23", "ABC2345", "ABC23U", "../../"]:
		assert_object(WebRtcTransport.join(_server.url(), code)).is_null()


func test_ice_servers_are_filtered() -> void:
	var raw: Array = [
		{"urls": ["stun:a.example:3478", "file:///etc/passwd", 7]},
		{"urls": ["turn:b.example:3478?transport=udp"], "username": "u", "credential": "c"},
		{"urls": "stun:not-a-list"},
		{"urls": ["http://c.example"]},
		"text",
	]
	var clean: Array[Dictionary] = SignalClient.clean_ice_servers(raw)
	assert_array(clean).has_size(2)
	assert_array(clean[0]["urls"]).is_equal(["stun:a.example:3478"])
	assert_str(clean[1]["username"]).is_equal("u")
	assert_array(SignalClient.clean_ice_servers("text")).is_empty()
