# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## NetTransport over ENet (UDP) for two devices on one local network (docs/12-multiplayer.md §2.1).
##
## The host side binds the first free port of GAME_PORT .. GAME_PORT + PORT_COUNT - 1 and accepts one
## guest; a second one is refused with REASON_BUSY. A peer that stays silent is dropped after at most
## TIMEOUT_MAX_MS. After `close()` keep calling `poll()` until `is_finished()`, so that the peer gets
## the packets already queued and the reason; without that it only sees a timeout.
class_name EnetTransport
extends NetTransport

enum Phase { WAITING, UP, DRAINING, FINISHED }

const GAME_PORT: int = 47620
const PORT_COUNT: int = 4

const REASON_LOST: StringName = &"lost"
const REASON_QUIT: StringName = &"quit"
const REASON_BUSY: StringName = &"busy"
const REASON_UNREACHABLE: StringName = &"unreachable"
## Reasons that travel to the peer, sent as an index; anything else is sent as REASON_QUIT.
const WIRE_REASONS: Array[StringName] = [REASON_LOST, REASON_QUIT, REASON_BUSY]

const TIMEOUT_LIMIT: int = 32
const TIMEOUT_MIN_MS: int = 3000
const TIMEOUT_MAX_MS: int = 5000
const CONNECT_TIMEOUT_MS: int = 5000
const DRAIN_TIMEOUT_MS: int = 1000
const CHANNEL_COUNT: int = 2
## One guest, plus one slot to answer another caller with REASON_BUSY.
const HOST_SLOTS: int = 2
## Upper bound of work per tick, whatever the peer sends.
const MAX_EVENTS_PER_POLL: int = 64
var _enet: ENetConnection
var _peer: ENetPacketPeer
var _is_host: bool = false
var _phase: Phase = Phase.WAITING
var _deadline_ms: int = 0
var _port: int = 0


## Waits for a guest. Null when every port is taken or the system refuses the socket.
static func host() -> EnetTransport:
	for offset: int in PORT_COUNT:
		var enet: ENetConnection = ENetConnection.new()
		if enet.create_host_bound("*", GAME_PORT + offset, HOST_SLOTS, CHANNEL_COUNT) == OK:
			var transport: EnetTransport = EnetTransport.new()
			transport._enet = enet
			transport._is_host = true
			transport._port = GAME_PORT + offset
			return transport
	return null


## Connects to a host on the local network. Null for an address outside the private IPv4 ranges
## (loopback is allowed), a port that is not ours, or when the system refuses the socket.
static func join(address: String, port: int) -> EnetTransport:
	if not LanAddress.is_local(address) or port < GAME_PORT or port >= GAME_PORT + PORT_COUNT:
		return null
	var enet: ENetConnection = ENetConnection.new()
	if enet.create_host(1, CHANNEL_COUNT) != OK:
		return null
	var peer: ENetPacketPeer = enet.connect_to_host(address, port, CHANNEL_COUNT)
	if peer == null:
		enet.destroy()
		return null
	var transport: EnetTransport = EnetTransport.new()
	transport._enet = enet
	transport._peer = peer
	transport._port = port
	transport._deadline_ms = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	return transport


func poll() -> void:
	for i: int in MAX_EVENTS_PER_POLL:
		if _phase == Phase.FINISHED:
			return
		var event: Array = _enet.service(0)
		var kind: ENetConnection.EventType = event[0]
		if kind == ENetConnection.EVENT_NONE:
			break
		if kind == ENetConnection.EVENT_ERROR:
			_end(REASON_LOST)
			return
		var peer: ENetPacketPeer = event[1]
		var data: int = event[2]
		var channel: int = event[3]
		_handle(kind, peer, data, channel)
	if _deadline_ms > 0 and Time.get_ticks_msec() >= _deadline_ms:
		if _phase == Phase.WAITING:
			_end(REASON_UNREACHABLE)
		elif _phase == Phase.DRAINING:
			_finish()


func send(channel: Channel, bytes: PackedByteArray) -> Error:
	if not is_link_up():
		return ERR_UNAVAILABLE
	if not NetTransport.is_valid_size(bytes):
		return ERR_INVALID_PARAMETER
	var flags: int = ENetPacketPeer.FLAG_RELIABLE if channel == Channel.RELIABLE else 0
	return _peer.send(channel, bytes, flags)


func close(reason: StringName) -> void:
	if _phase == Phase.DRAINING or _phase == Phase.FINISHED:
		return
	if _phase == Phase.UP:
		_phase = Phase.DRAINING
		_deadline_ms = Time.get_ticks_msec() + DRAIN_TIMEOUT_MS
		_peer.peer_disconnect_later(_wire_reason(reason))
		_enet.flush()
	else:
		_finish()
	disconnected.emit(reason)


func is_link_up() -> bool:
	return _phase == Phase.UP


## True when the socket is closed and the object can be dropped.
func is_finished() -> bool:
	return _phase == Phase.FINISHED


func round_trip_ms() -> float:
	return _peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if is_link_up() else 0.0


## Port of the host, on both sides.
func port() -> int:
	return _port


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _enet != null and _phase != Phase.FINISHED:
		_enet.destroy()


func _handle(kind: ENetConnection.EventType, peer: ENetPacketPeer, data: int, channel: int) -> void:
	match kind:
		ENetConnection.EVENT_CONNECT:
			_on_connect(peer)
		ENetConnection.EVENT_DISCONNECT:
			if peer != _peer:
				return
			if _phase == Phase.DRAINING:
				_finish()
			else:
				_end(_reason_from_wire(data) if _phase == Phase.UP else REASON_UNREACHABLE)
		ENetConnection.EVENT_RECEIVE:
			# Always take the packet, or ENet keeps it queued.
			var bytes: PackedByteArray = peer.get_packet()
			if peer == _peer and _phase == Phase.UP and channel < CHANNEL_COUNT and NetTransport.is_valid_size(bytes):
				packet_received.emit(channel as Channel, bytes)


func _on_connect(peer: ENetPacketPeer) -> void:
	if _phase != Phase.WAITING or (_is_host and _peer != null):
		peer.peer_disconnect(_wire_reason(REASON_BUSY))
		return
	_peer = peer
	_peer.set_timeout(TIMEOUT_LIMIT, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	_phase = Phase.UP
	_deadline_ms = 0
	connected.emit()


func _end(reason: StringName) -> void:
	var was_open: bool = _phase == Phase.WAITING or _phase == Phase.UP
	_finish()
	if was_open:
		disconnected.emit(reason)


func _finish() -> void:
	_phase = Phase.FINISHED
	_peer = null
	_enet.destroy()


static func _wire_reason(reason: StringName) -> int:
	var index: int = WIRE_REASONS.find(reason)
	return index if index >= 0 else WIRE_REASONS.find(REASON_QUIT)


## ENet reports 0 for a timeout, which is REASON_LOST.
static func _reason_from_wire(data: int) -> StringName:
	return WIRE_REASONS[data] if data >= 0 and data < WIRE_REASONS.size() else REASON_QUIT
