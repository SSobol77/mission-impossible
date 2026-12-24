# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The signalling service of server/signal reduced to one room without limits, for tests in one process:
## it relays text frames between its two sockets.
class_name ScriptedSignalService
extends RefCounted

const CODE: String = "ABC234"
const PORT: int = 47691
var sockets: Array[WebSocketPeer] = []
var paths: Array[String] = []
## Sent instead of the normal answer: close code for every caller, or 0.
var refuse_with: int = 0
var _tcp: TCPServer = TCPServer.new()
var _greeted: int = 0


func start() -> Error:
	return _tcp.listen(PORT, "127.0.0.1")


func url() -> String:
	return "ws://127.0.0.1:%d" % PORT


func poll() -> void:
	while _tcp.is_connection_available():
		var socket: WebSocketPeer = WebSocketPeer.new()
		socket.accept_stream(_tcp.take_connection())
		sockets.append(socket)
	for socket: WebSocketPeer in sockets:
		socket.poll()
	if _greeted < sockets.size() and sockets[_greeted].get_ready_state() == WebSocketPeer.STATE_OPEN:
		_greet(sockets[_greeted])
		_greeted += 1
	if sockets.size() == 2:
		_relay(sockets[0], sockets[1])
		_relay(sockets[1], sockets[0])


func send(index: int, message: Variant) -> void:
	sockets[index].send_text(str(message) if message is String else JSON.stringify(message))


func stop() -> void:
	for socket: WebSocketPeer in sockets:
		socket.close()
	_tcp.stop()


func _greet(socket: WebSocketPeer) -> void:
	paths.append(socket.get_requested_url())
	if refuse_with > 0:
		socket.close(refuse_with)
	elif _greeted == 0:
		socket.send_text(JSON.stringify({"t": "room", "code": CODE}))
	else:
		for each: WebSocketPeer in sockets:
			each.send_text(JSON.stringify({"t": "peer", "ice": []}))


func _relay(from: WebSocketPeer, to: WebSocketPeer) -> void:
	while from.get_available_packet_count() > 0:
		var text: String = from.get_packet().get_string_from_utf8()
		if to.get_ready_state() == WebSocketPeer.STATE_OPEN:
			to.send_text(text)
