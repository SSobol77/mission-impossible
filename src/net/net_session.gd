# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Handshake, keep-alive and packet hygiene of one duel over any NetTransport
## (docs/12-multiplayer.md §4, §5). It knows nothing about aircraft.
##
## HELLO -> WELCOME -> READY from both sides -> START -> running -> `finish_match()` on both sides ->
## READY again for a rematch. Every START moves both sides to the next session token, so late packets
## of the previous match are ignored. `poll()` runs once per physics
## tick; all time limits are counted in ticks. `ended` is emitted exactly once.
class_name NetSession
extends RefCounted

## Handshake done; load the arena and call `set_ready()`.
signal accepted
signal started
## Validated packet of the running match (INPUT, SNAPSHOT or EVENT).
signal message_received(message: NetMessage)
## One side is ready for the next match, or a match ended.
signal readiness_changed
## The peer has been silent for a second, or is back.
signal trouble_changed(active: bool)
signal ended(reason: StringName)

enum State { CONNECTING, HANDSHAKE, LOADING, RUNNING, ENDED }

const REASON_LOST: StringName = &"lost"
const REASON_VERSION: StringName = &"version"
const REASON_CONTENT: StringName = &"content"
const REASON_BUSY: StringName = &"busy"
const REASON_PROTOCOL: StringName = &"protocol"
const REASON_QUIT: StringName = &"quit"
const REASON_BACKGROUND: StringName = &"background"
const REASON_MATCH_OVER: StringName = &"match_over"
const BYE_REASONS: Array[StringName] = [REASON_QUIT, REASON_BACKGROUND, REASON_PROTOCOL, REASON_MATCH_OVER]

const TROUBLE_TICKS: int = 60
const LOST_TICKS: int = 300
const PING_INTERVAL_TICKS: int = 30
## Bad packets tolerated per window before the peer is dropped.
const MAX_BAD_PACKETS: int = 20
const BAD_PACKET_WINDOW_TICKS: int = 600
const RTT_SMOOTHING: float = 0.2

var is_host: bool = false
var state: State = State.CONNECTING
var in_trouble: bool = false
var match_seed: int = 0
## Side of the guest and index in `DuelDef.maps` for all matches of this session. The host sets both before
## the guest arrives; the guest learns them from WELCOME.
var guest_team: Team.Faction = Team.Faction.RED
var map_index: int = 0
## Peer's HELLO (host side) or WELCOME (guest side) data.
var peer_call_sign: int = 0
var peer_options: int = 0
## Protocol version of the peer when it differs from ours (tells which side is older), else -1.
var peer_version: int = -1
var round_trip_ms: float = 0.0
var bad_packets: int = 0
## Traffic of this side, for the budgets of docs/12 §3.3.
var sent_bytes: int = 0
var largest_packet: int = 0

var _transport: NetTransport
var _hello: NetMessage.Hello
var _token: int = 0
var _self_ready: bool = false
var _peer_ready: bool = false
var _silent_ticks: int = 0
var _ticks: int = 0


## `hello` describes this side: build id, content hash, call sign, options.
func _init(transport: NetTransport, host: bool, hello: NetMessage.Hello) -> void:
	_transport = transport
	is_host = host
	_hello = hello
	_transport.connected.connect(_on_connected)
	_transport.packet_received.connect(_on_packet)
	_transport.disconnected.connect(_end)
	if _transport.is_link_up():
		_on_connected()


func poll() -> void:
	_transport.poll()
	if state == State.CONNECTING or state == State.ENDED:
		return
	_ticks += 1
	_silent_ticks += 1
	if _ticks % BAD_PACKET_WINDOW_TICKS == 0:
		bad_packets = 0
	if _silent_ticks >= LOST_TICKS:
		_transport.close(REASON_LOST)
		_end(REASON_LOST)
		return
	if in_trouble != (_silent_ticks >= TROUBLE_TICKS):
		in_trouble = not in_trouble
		trouble_changed.emit(in_trouble)
	if _ticks % PING_INTERVAL_TICKS == 0:
		var ping: NetMessage.Ping = NetMessage.Ping.new()
		ping.stamp_ms = Time.get_ticks_msec() & 0xFFFFFFFF
		send(ping, NetTransport.Channel.UNRELIABLE)


func send(message: NetMessage, channel: NetTransport.Channel) -> void:
	message.token = _token
	var bytes: PackedByteArray = NetCodec.encode(message)
	if _transport.send(channel, bytes) == OK:
		sent_bytes += bytes.size()
		largest_packet = maxi(largest_packet, bytes.size())


## This side has loaded the arena.
func set_ready() -> void:
	if state != State.LOADING or _self_ready:
		return
	_self_ready = true
	readiness_changed.emit()
	send(NetMessage.Ready.new(), NetTransport.Channel.RELIABLE)
	_start_when_ready()


## The match is decided; the link stays open and waits for `set_ready()` from both sides.
func finish_match() -> void:
	if state != State.RUNNING:
		return
	_self_ready = false
	_peer_ready = false
	state = State.LOADING
	readiness_changed.emit()


func is_self_ready() -> bool:
	return _self_ready


func is_peer_ready() -> bool:
	return _peer_ready


## Leaves the duel and tells the peer why.
func close(reason: StringName) -> void:
	if state == State.ENDED:
		return
	var bye: NetMessage.Bye = NetMessage.Bye.new()
	bye.reason = maxi(BYE_REASONS.find(reason), 0) as NetMessage.Bye.Reason
	send(bye, NetTransport.Channel.RELIABLE)
	# Set first: the transport reports its own disconnect from inside close().
	state = State.ENDED
	_transport.close(reason)
	ended.emit(reason)


func _on_connected() -> void:
	if state != State.CONNECTING:
		return
	state = State.HANDSHAKE
	if not is_host:
		send(_hello, NetTransport.Channel.RELIABLE)


func _on_packet(_channel: NetTransport.Channel, bytes: PackedByteArray) -> void:
	if state == State.ENDED or state == State.CONNECTING:
		return
	var version: int = NetCodec.peek_version(bytes)
	if version >= 0 and version != NetCodec.PROTOCOL_VERSION:
		peer_version = version
		if is_host:
			_reject(NetMessage.Reject.Reason.VERSION, REASON_VERSION)
		else:
			_transport.close(REASON_VERSION)
			_end(REASON_VERSION)
		return
	var message: NetMessage = NetCodec.decode(bytes)
	if message == null:
		bad_packets += 1
		if bad_packets > MAX_BAD_PACKETS:
			close(REASON_PROTOCOL)
		return
	if not _has_valid_token(message):
		return
	_silent_ticks = 0
	_dispatch(message)


## Before WELCOME the token is 0 on both sides; afterwards every packet must carry it.
func _has_valid_token(message: NetMessage) -> bool:
	return message.token == _token or (not is_host and state == State.HANDSHAKE and message is NetMessage.Welcome)


func _dispatch(message: NetMessage) -> void:
	match message.type():
		NetMessage.Type.HELLO:
			_on_hello(message as NetMessage.Hello)
		NetMessage.Type.WELCOME:
			_on_welcome(message as NetMessage.Welcome)
		NetMessage.Type.REJECT:
			_on_reject(message as NetMessage.Reject)
		NetMessage.Type.READY:
			if state == State.LOADING:
				_peer_ready = true
				readiness_changed.emit()
				_start_when_ready()
		NetMessage.Type.START:
			if not is_host and state == State.LOADING and _self_ready:
				_run()
		NetMessage.Type.PING:
			var pong: NetMessage.Pong = NetMessage.Pong.new()
			pong.stamp_ms = (message as NetMessage.Ping).stamp_ms
			send(pong, NetTransport.Channel.UNRELIABLE)
		NetMessage.Type.PONG:
			_on_pong(message as NetMessage.Pong)
		NetMessage.Type.BYE:
			var reason: StringName = BYE_REASONS[(message as NetMessage.Bye).reason]
			_end(reason)
			_transport.close(reason)
		_:
			if state == State.RUNNING:
				message_received.emit(message)


func _on_hello(hello: NetMessage.Hello) -> void:
	if not is_host or state != State.HANDSHAKE:
		return
	if hello.build_id != _hello.build_id:
		_reject(NetMessage.Reject.Reason.VERSION, REASON_VERSION)
		return
	if hello.content_hash != _hello.content_hash:
		_reject(NetMessage.Reject.Reason.CONTENT, REASON_CONTENT)
		return
	peer_call_sign = hello.call_sign
	peer_options = hello.options
	var random: PackedByteArray = Crypto.new().generate_random_bytes(12)
	match_seed = maxi(random.decode_s64(0) & 0x7FFFFFFFFFFFFFFF, 1)
	var welcome: NetMessage.Welcome = NetMessage.Welcome.new()
	welcome.match_seed = match_seed
	welcome.call_sign = _hello.call_sign
	welcome.guest_team = guest_team
	welcome.map_index = map_index
	_token = maxi(random.decode_u32(8), 1)
	send(welcome, NetTransport.Channel.RELIABLE)
	state = State.LOADING
	accepted.emit()


func _on_welcome(welcome: NetMessage.Welcome) -> void:
	if is_host or state != State.HANDSHAKE:
		return
	_token = welcome.token
	match_seed = welcome.match_seed
	peer_call_sign = welcome.call_sign
	guest_team = welcome.guest_team
	map_index = welcome.map_index
	state = State.LOADING
	accepted.emit()


func _on_reject(reject: NetMessage.Reject) -> void:
	if is_host or state != State.HANDSHAKE:
		return
	var reasons: Array[StringName] = [REASON_VERSION, REASON_CONTENT, REASON_BUSY]
	_end(reasons[reject.reason])
	_transport.close(reasons[reject.reason])


func _on_pong(pong: NetMessage.Pong) -> void:
	var sample: float = (Time.get_ticks_msec() - pong.stamp_ms) & 0xFFFFFFFF
	# A stamp from the future is not ours; ignore it.
	if sample < 60000.0:
		round_trip_ms = sample if round_trip_ms <= 0.0 else lerpf(round_trip_ms, sample, RTT_SMOOTHING)


func _reject(wire: NetMessage.Reject.Reason, reason: StringName) -> void:
	var reject: NetMessage.Reject = NetMessage.Reject.new()
	reject.reason = wire
	send(reject, NetTransport.Channel.RELIABLE)
	_end(reason)
	_transport.close(reason)


func _start_when_ready() -> void:
	if is_host and _self_ready and _peer_ready:
		send(NetMessage.Start.new(), NetTransport.Channel.RELIABLE)
		_run()


func _run() -> void:
	_token = maxi((_token + 1) & 0xFFFFFFFF, 1)
	state = State.RUNNING
	started.emit()


func _end(reason: StringName) -> void:
	if state == State.ENDED:
		return
	state = State.ENDED
	ended.emit(reason)
