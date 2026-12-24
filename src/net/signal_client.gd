# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Connection to the signalling service (server/signal, docs/12-multiplayer.md §2.2): one WebSocket
## that opens or enters a room and exchanges session descriptions and ICE candidates with the peer.
## The service is not trusted with more than that: everything it sends is checked here.
##
## `poll()` runs once per physics tick and emits all signals; `closed` is emitted once and is the last.
class_name SignalClient
extends RefCounted

signal room_opened(code: String)
## The other player is in the room; `ice_servers` is ready for WebRTCPeerConnection.
signal peer_joined(ice_servers: Array[Dictionary])
signal description_received(type: String, sdp: String)
signal candidate_received(mid: String, candidate: String)
signal closed(close_code: int)

const PROTOCOL: String = "v1"
const SERVICE_SETTING: String = "sky_clans/network/signal_url"
## Debug builds only: another service, for tools/duel_probe.py --internet.
const SERVICE_ENV: String = "SKY_CLANS_SIGNAL_URL"

## Close codes of server/signal/src/protocol.js.
const CLOSE_NO_ROOM: int = 4404
const CLOSE_EXPIRED: int = 4408
const CLOSE_ROOM_BUSY: int = 4409
const CLOSE_PEER_LEFT: int = 4410
const CLOSE_OLD_CLIENT: int = 4426
const CLOSE_RATE: int = 4429
## The service did not answer, or it did not speak our protocol.
const CLOSE_UNREACHABLE: int = -1

## Attempts are repeated until the timeout: one lost connection or slow DNS answer is no reason to give up.
const CONNECT_TIMEOUT_MS: int = 10000
const RETRY_PAUSE_MS: int = 500
const HEARTBEAT_S: float = 20.0
const MAX_MESSAGE_BYTES: int = 8192
const MAX_MESSAGES_PER_POLL: int = 32
const MAX_ICE_SERVERS: int = 4
const MAX_URLS: int = 4

var _socket: WebSocketPeer = WebSocketPeer.new()
var _url: String = ""
var _deadline_ms: int = 0
var _retry_at_ms: int = 0
var _was_open: bool = false
var _is_closed: bool = false


## Address of the service, or "" when this build has none.
static func service_url() -> String:
	var url: String = ProjectSettings.get_setting(SERVICE_SETTING, "")
	if OS.is_debug_build() and OS.has_environment(SERVICE_ENV):
		url = OS.get_environment(SERVICE_ENV)
	return url if is_allowed_url(url) else ""


## Encrypted connections only, except to this device (tests).
static func is_allowed_url(url: String) -> bool:
	return url.begins_with("wss://") or url.begins_with("ws://127.0.0.1:")


static func host(url: String) -> SignalClient:
	return _open(url, "host")


## Null for a malformed code.
static func join(url: String, code: String) -> SignalClient:
	return _open(url, "join/" + code) if RoomCode.is_valid(code) else null


func poll() -> void:
	if _is_closed:
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			if Time.get_ticks_msec() >= _deadline_ms:
				_end(CLOSE_UNREACHABLE)
		WebSocketPeer.STATE_OPEN:
			_was_open = true
			_read()
		WebSocketPeer.STATE_CLOSED:
			# Messages that arrived together with the close frame come first.
			_read()
			var close_code: int = _socket.get_close_code()
			if _was_open or close_code != CLOSE_UNREACHABLE or Time.get_ticks_msec() >= _deadline_ms:
				_end(close_code)
			else:
				_retry()


func send_description(type: String, sdp: String) -> void:
	_send({"t": "sdp", "type": type, "sdp": sdp})


func send_candidate(mid: String, candidate: String) -> void:
	_send({"t": "ice", "mid": mid, "cand": candidate})


## Leaves the room without a signal. The socket closes within the next moments even without `poll()`.
func close() -> void:
	if _is_closed:
		return
	_is_closed = true
	_socket.close()
	# Sends the close frame now; the service ends the room when it arrives.
	_socket.poll()


## Only STUN and TURN servers, with string credentials. Anything else is dropped.
static func clean_ice_servers(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	var servers: Array = raw
	for item: Variant in servers.slice(0, MAX_ICE_SERVERS):
		if not item is Dictionary:
			continue
		var server: Dictionary = item
		var urls: Array[String] = []
		if server.get("urls") is Array:
			var listed: Array = server["urls"]
			for url: Variant in listed.slice(0, MAX_URLS):
				if url is String and (str(url).begins_with("stun:") or str(url).begins_with("turn:")):
					urls.append(url)
		if urls.is_empty():
			continue
		var clean: Dictionary = {"urls": urls}
		if server.get("username") is String and server.get("credential") is String:
			clean["username"] = server["username"]
			clean["credential"] = server["credential"]
		out.append(clean)
	return out


static func _open(url: String, path: String) -> SignalClient:
	if not is_allowed_url(url):
		return null
	var client: SignalClient = SignalClient.new()
	client._url = "%s/%s/%s" % [url.trim_suffix("/"), PROTOCOL, path]
	client._deadline_ms = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	client._connect()
	return client


func _connect() -> void:
	_retry_at_ms = 0
	_socket = WebSocketPeer.new()
	_socket.heartbeat_interval = HEARTBEAT_S
	_socket.inbound_buffer_size = 4 * MAX_MESSAGE_BYTES
	# An error leaves the socket closed; `poll()` tries again.
	_socket.connect_to_url(_url)


## The connection was never open, so the service holds no room for it.
func _retry() -> void:
	if _retry_at_ms == 0:
		_retry_at_ms = Time.get_ticks_msec() + RETRY_PAUSE_MS
	elif Time.get_ticks_msec() >= _retry_at_ms:
		# The engine keeps the first DNS answer, also one with only IPv6 addresses that this network
		# cannot reach.
		IP.clear_cache(_url.get_slice("/", 2).get_slice(":", 0))
		_connect()


func _send(message: Dictionary) -> void:
	if not _is_closed and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))


func _read() -> void:
	for i: int in MAX_MESSAGES_PER_POLL:
		if _is_closed or _socket.get_available_packet_count() == 0:
			return
		var bytes: PackedByteArray = _socket.get_packet()
		var parser: JSON = JSON.new()
		if bytes.size() <= MAX_MESSAGE_BYTES and parser.parse(bytes.get_string_from_utf8()) == OK:
			if parser.data is Dictionary:
				var message: Dictionary = parser.data
				_dispatch(message)


func _dispatch(message: Dictionary) -> void:
	match message.get("t"):
		"room":
			var code: String = _text(message, "code")
			if RoomCode.is_valid(code):
				room_opened.emit(code)
		"peer":
			peer_joined.emit(clean_ice_servers(message.get("ice")))
		"sdp":
			description_received.emit(_text(message, "type"), _text(message, "sdp"))
		"ice":
			candidate_received.emit(_text(message, "mid"), _text(message, "cand"))


## The field as text; "" when it is missing or something else. Receivers refuse "" themselves.
static func _text(message: Dictionary, key: String) -> String:
	var value: Variant = message.get(key)
	return str(value) if value is String else ""


func _end(close_code: int) -> void:
	if _is_closed:
		return
	_is_closed = true
	_socket.close()
	closed.emit(close_code)
