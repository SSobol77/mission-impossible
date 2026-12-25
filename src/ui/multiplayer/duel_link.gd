# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Sockets of the multiplayer screens: hosting, searching, joining and an orderly close
## (docs/12-multiplayer.md §2.1, §2.2). Nothing is open before a call of `host…()`, `search()` or
## `join…()`, nor after `stop()` apart from the last packets to the peer. `poll()` runs once per physics tick.
class_name DuelLink
extends RefCounted

## The handshake is done; the owner may build the DuelGame.
signal accepted
## The current session is over (`NetSession.REASON_*`, EnetTransport.REASON_UNREACHABLE).
signal ended(reason: StringName)
signal hosts_changed
## The internet room is open; the other player needs this code.
signal room_opened(code: String)

const REASON_NO_NETWORK: StringName = &"no_network"
const REASON_NO_SOCKET: StringName = &"no_socket"

var hello: NetMessage.Hello
## The host's choice for the next opened game (`NetSession.guest_team`, `map_index`).
var guest_team: Team.Faction = Team.Faction.RED
var map_index: int = 0
## Local network addresses of this device; tests replace them.
var own_addresses: PackedStringArray = PackedStringArray()
## Signalling service for internet play; "" = this build has none.
var service_url: String = SignalClient.service_url()
var session: NetSession
## True once a DuelGame polls the session.
var is_session_driven: bool = false

## Protocol version of the last peer when it differed from ours, else -1.
var last_peer_version: int = -1

var _transport: NetTransport
var _announcer: LanAnnouncer = LanAnnouncer.new()
var _scanner: LanScanner = LanScanner.new()
var _closing: Array[NetTransport] = []


func _init(p_hello: NetMessage.Hello) -> void:
	hello = p_hello
	_scanner.hosts_changed.connect(hosts_changed.emit)


func refresh_addresses() -> void:
	own_addresses = LanAddress.own_addresses(IP.get_local_interfaces())


## Opens a game. "" or the reason why it is not possible.
func host() -> StringName:
	stop()
	if own_addresses.is_empty():
		return REASON_NO_NETWORK
	var transport: EnetTransport = EnetTransport.host()
	if transport == null:
		return REASON_NO_SOCKET
	_announcer.info.build_id = hello.build_id
	_announcer.info.content_hash = hello.content_hash
	_announcer.info.call_sign = hello.call_sign
	_announcer.info.game_port = transport.port()
	# Without the discovery port the host is still reachable by code.
	_announcer.start()
	_open(transport, true)
	return &""


## Address codes of the open game, one per local network.
func codes() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var lan: EnetTransport = _transport as EnetTransport
	if lan == null:
		return out
	for address: String in own_addresses:
		var code: String = LanAddress.encode(address, lan.port())
		if code != "":
			out.append(code)
	return out


## Looks for open games. "" or the reason why it is not possible.
func search() -> StringName:
	stop()
	match _scanner.start(own_addresses):
		OK:
			return &""
		ERR_UNAVAILABLE:
			return REASON_NO_NETWORK
	return REASON_NO_SOCKET


func hosts() -> Array[LanScanner.Host]:
	return _scanner.hosts()


func join(address: String, port: int) -> StringName:
	stop()
	var transport: EnetTransport = EnetTransport.join(address, port)
	if transport == null:
		return REASON_NO_SOCKET
	_open(transport, false)
	return &""


## True when this build has a signalling service and the WebRTC extension.
func is_internet_available() -> bool:
	return service_url != "" and WebRtcTransport.is_available()


## Opens a room on the signalling service; `room_opened` brings its code. "" or the reason why it is
## not possible.
func host_online() -> StringName:
	stop()
	return _open_online(WebRtcTransport.host(service_url), true)


## Enters the room of another player.
func join_online(code: String) -> StringName:
	stop()
	return _open_online(WebRtcTransport.join(service_url, code), false)


func poll() -> void:
	if _announcer.is_running():
		_announcer.info.is_busy = session == null or session.state != NetSession.State.CONNECTING
		_announcer.poll()
	_scanner.poll()
	if session != null and not is_session_driven:
		session.poll()
	for transport: NetTransport in _closing.duplicate():
		transport.poll()
		if transport.is_finished():
			_closing.erase(transport)


## Ends everything; the peer is told `reason`. `ended` is not emitted.
func stop(reason: StringName = NetSession.REASON_QUIT) -> void:
	_announcer.stop()
	_scanner.stop()
	var old: NetSession = session
	_release()
	if old != null:
		old.close(reason)


## True while any socket is open.
func is_open() -> bool:
	return session != null or _announcer.is_running() or _scanner.is_running() or not _closing.is_empty()


func _open_online(transport: WebRtcTransport, as_host: bool) -> StringName:
	if transport == null:
		return WebRtcTransport.REASON_NO_SERVICE
	transport.room_opened.connect(room_opened.emit)
	_open(transport, as_host)
	return &""


func _open(transport: NetTransport, as_host: bool) -> void:
	last_peer_version = -1
	_transport = transport
	session = NetSession.new(transport, as_host, hello)
	session.guest_team = guest_team
	session.map_index = map_index
	session.accepted.connect(accepted.emit)
	session.ended.connect(_on_ended)


## Forgets the session; its transport is polled until the last packets are out.
func _release() -> void:
	if _transport != null:
		_closing.append(_transport)
	_transport = null
	session = null
	is_session_driven = false


func _on_ended(reason: StringName) -> void:
	# `stop()` has already forgotten the session that it closes.
	if session == null:
		return
	last_peer_version = session.peer_version
	_announcer.stop()
	_release()
	ended.emit(reason)
