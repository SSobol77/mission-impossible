# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## NetTransport over WebRTC data channels for two devices anywhere (docs/12-multiplayer.md §2.2).
##
## A SignalClient brings the two sides together; then the game talks to the peer directly (or through a
## TURN relay when the service offers one), always encrypted (DTLS). The room is left as soon as both
## channels are open. Losing the service while the direct connection is being made is not fatal.
## After `close()` keep calling `poll()` until `is_finished()`.
class_name WebRtcTransport
extends NetTransport

## The room is open and waits for a guest (host only).
signal room_opened(code: String)

enum Phase { SIGNALLING, NEGOTIATING, UP, DRAINING, FINISHED }

const REASON_LOST: StringName = &"lost"
const REASON_NO_ROOM: StringName = &"no_room"
const REASON_EXPIRED: StringName = &"room_expired"
const REASON_BUSY: StringName = &"busy"
const REASON_PEER_LEFT: StringName = &"quit"
const REASON_VERSION: StringName = &"version"
const REASON_RATE: StringName = &"rate"
const REASON_NO_SERVICE: StringName = &"no_service"
const REASON_NO_ROUTE: StringName = &"no_route"
const CLOSE_REASONS: Dictionary[int, StringName] = {
	SignalClient.CLOSE_NO_ROOM: REASON_NO_ROOM,
	SignalClient.CLOSE_EXPIRED: REASON_EXPIRED,
	SignalClient.CLOSE_ROOM_BUSY: REASON_BUSY,
	SignalClient.CLOSE_PEER_LEFT: REASON_PEER_LEFT,
	SignalClient.CLOSE_OLD_CLIENT: REASON_VERSION,
	SignalClient.CLOSE_RATE: REASON_RATE,
}

## Class of the webrtc-native extension; without it the engine has only an empty interface.
const EXTENSION_CLASS: StringName = &"WebRTCLibPeerConnection"
const ROUTE_TIMEOUT_MS: int = 20000
## Left for the direct connection after the room is gone.
const ROUTE_GRACE_MS: int = 5000
const DRAIN_TIMEOUT_MS: int = 1000
## Time for the last reliable packets to cross after they left the send buffer.
const DRAIN_FLIGHT_MS: int = 400
## Upper bound of work per tick and channel, whatever the peer sends.
const MAX_PACKETS_PER_POLL: int = 64
## A peer that queues more than this between two ticks is dropped.
const MAX_QUEUED_PACKETS: int = 2048
const LABELS: Array[String] = ["fast", "sure"]

var _signal_client: SignalClient
var _connection: WebRTCPeerConnection
## Index = NetTransport.Channel.
var _channels: Array[WebRTCDataChannel] = []
var _is_host: bool = false
var _phase: Phase = Phase.SIGNALLING
var _deadline_ms: int = 0
var _flight_deadline_ms: int = 0


static func is_available() -> bool:
	return ClassDB.class_exists(EXTENSION_CLASS)


## Opens a room; `room_opened` brings the code. Null when the service cannot be called at all.
static func host(service_url: String) -> WebRtcTransport:
	return _create(SignalClient.host(service_url), true)


static func join(service_url: String, code: String) -> WebRtcTransport:
	return _create(SignalClient.join(service_url, code), false)


func poll() -> void:
	if _phase == Phase.FINISHED:
		return
	if _signal_client != null:
		_signal_client.poll()
	if _connection != null:
		_connection.poll()
	match _phase:
		Phase.NEGOTIATING:
			_check_route()
		Phase.UP:
			_receive()
		Phase.DRAINING:
			_drain()


func send(channel: Channel, bytes: PackedByteArray) -> Error:
	if not is_link_up() or not _is_open(_channels[channel]):
		return ERR_UNAVAILABLE
	if not NetTransport.is_valid_size(bytes):
		return ERR_INVALID_PARAMETER
	return _channels[channel].put_packet(bytes)


func close(reason: StringName) -> void:
	if _phase == Phase.DRAINING or _phase == Phase.FINISHED:
		return
	if _phase == Phase.UP:
		_phase = Phase.DRAINING
		_deadline_ms = Time.get_ticks_msec() + DRAIN_TIMEOUT_MS
	else:
		_finish()
	disconnected.emit(reason)


func is_link_up() -> bool:
	return _phase == Phase.UP


func is_finished() -> bool:
	return _phase == Phase.FINISHED


static func _create(client: SignalClient, as_host: bool) -> WebRtcTransport:
	if client == null or not is_available():
		return null
	var transport: WebRtcTransport = WebRtcTransport.new()
	transport._is_host = as_host
	transport._signal_client = client
	client.room_opened.connect(transport._on_room_opened)
	client.peer_joined.connect(transport._on_peer_joined)
	client.description_received.connect(transport._on_remote_description)
	client.candidate_received.connect(transport._on_remote_candidate)
	client.closed.connect(transport._on_signalling_closed)
	return transport


func _on_room_opened(code: String) -> void:
	if _is_host and _phase == Phase.SIGNALLING:
		room_opened.emit(code)


func _on_peer_joined(ice_servers: Array[Dictionary]) -> void:
	if _phase != Phase.SIGNALLING:
		return
	_phase = Phase.NEGOTIATING
	_deadline_ms = Time.get_ticks_msec() + ROUTE_TIMEOUT_MS
	_connection = WebRTCPeerConnection.new()
	var is_ready: bool = _connection.initialize({"iceServers": ice_servers}) == OK
	# Both sides declare the same channels, so none has to be announced and unknown ones are ignored.
	for channel: Channel in [Channel.UNRELIABLE, Channel.RELIABLE]:
		var options: Dictionary = {"negotiated": true, "id": channel + 1}
		if channel == Channel.UNRELIABLE:
			options["ordered"] = false
			options["maxRetransmits"] = 0
		var data_channel: WebRTCDataChannel = _connection.create_data_channel(LABELS[channel], options)
		is_ready = is_ready and data_channel != null
		_channels.append(data_channel)
	if not is_ready:
		_end(REASON_NO_ROUTE)
		return
	_connection.session_description_created.connect(_on_local_description)
	_connection.ice_candidate_created.connect(_on_local_candidate)
	if _is_host:
		_connection.create_offer()


func _on_local_description(type: String, sdp: String) -> void:
	_connection.set_local_description(type, sdp)
	if _signal_client != null:
		_signal_client.send_description(type, sdp)


func _on_local_candidate(media: String, _index: int, candidate: String) -> void:
	if _signal_client != null:
		_signal_client.send_candidate(media, candidate)


func _on_remote_description(type: String, sdp: String) -> void:
	if _phase == Phase.NEGOTIATING and type == ("answer" if _is_host else "offer"):
		if _connection.set_remote_description(type, sdp) != OK:
			_end(REASON_NO_ROUTE)


func _on_remote_candidate(mid: String, candidate: String) -> void:
	# A candidate that the library refuses is one route less, not an error.
	if _phase == Phase.NEGOTIATING:
		_connection.add_ice_candidate(mid, 0, candidate)


func _on_signalling_closed(close_code: int) -> void:
	_signal_client = null
	if _phase == Phase.SIGNALLING:
		var reason: StringName = CLOSE_REASONS.get(close_code, REASON_NO_SERVICE)
		_end(reason)
	elif _phase == Phase.NEGOTIATING:
		# The other side may already have its connection and has left the room.
		_deadline_ms = mini(_deadline_ms, Time.get_ticks_msec() + ROUTE_GRACE_MS)


func _check_route() -> void:
	if _channels.all(_is_open):
		_phase = Phase.UP
		_leave_room()
		connected.emit()
		return
	var state: WebRTCPeerConnection.ConnectionState = _connection.get_connection_state()
	if (
		Time.get_ticks_msec() >= _deadline_ms
		or state == WebRTCPeerConnection.STATE_FAILED
		or state == WebRTCPeerConnection.STATE_CLOSED
	):
		_end(REASON_NO_ROUTE)


func _receive() -> void:
	# Reliable first: a session message may explain the packets that follow it.
	for channel: Channel in [Channel.RELIABLE, Channel.UNRELIABLE]:
		var data_channel: WebRTCDataChannel = _channels[channel]
		if data_channel.get_available_packet_count() > MAX_QUEUED_PACKETS:
			_end(REASON_LOST)
			return
		for i: int in MAX_PACKETS_PER_POLL:
			if _phase != Phase.UP or data_channel.get_available_packet_count() == 0:
				break
			var bytes: PackedByteArray = data_channel.get_packet()
			if NetTransport.is_valid_size(bytes):
				packet_received.emit(channel, bytes)
	if _phase == Phase.UP and not _channels.all(_is_open) and not _has_packets():
		_end(REASON_LOST)


func _drain() -> void:
	var now: int = Time.get_ticks_msec()
	var reliable: WebRTCDataChannel = _channels[Channel.RELIABLE]
	if _flight_deadline_ms == 0 and _is_open(reliable) and reliable.get_buffered_amount() == 0:
		_flight_deadline_ms = now + DRAIN_FLIGHT_MS
	var has_landed: bool = _flight_deadline_ms > 0 and now >= _flight_deadline_ms
	if has_landed or now >= _deadline_ms or not _is_open(reliable):
		_finish()


func _has_packets() -> bool:
	return _channels.any(func(channel: WebRTCDataChannel) -> bool: return channel.get_available_packet_count() > 0)


func _leave_room() -> void:
	if _signal_client != null:
		_signal_client.close()
		_signal_client = null


func _end(reason: StringName) -> void:
	if _phase == Phase.DRAINING or _phase == Phase.FINISHED:
		return
	_finish()
	disconnected.emit(reason)


func _finish() -> void:
	_phase = Phase.FINISHED
	_leave_room()
	for channel: WebRTCDataChannel in _channels:
		if channel != null:
			channel.close()
	if _connection != null:
		_connection.close()


static func _is_open(channel: WebRTCDataChannel) -> bool:
	return channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN
