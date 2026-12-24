# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Host side of LAN discovery: answers probes from the local network while a game is open.
## It never sends anything on its own. If the port is taken, the host is still reachable by code.
class_name LanAnnouncer
extends RefCounted

const MAX_REPLIES_PER_POLL: int = 16

## What the host announces; the owner keeps it up to date.
var info: LanBeacon = LanBeacon.new()

var _socket: PacketPeerUDP = PacketPeerUDP.new()


func start() -> Error:
	return _socket.bind(LanBeacon.DISCOVERY_PORT, "0.0.0.0")


func stop() -> void:
	_socket.close()


func is_running() -> bool:
	return _socket.is_bound()


func poll() -> void:
	for i: int in MAX_REPLIES_PER_POLL:
		if not is_running() or _socket.get_available_packet_count() == 0:
			return
		var probe: LanBeacon = LanBeacon.decode(_socket.get_packet())
		var sender: String = _socket.get_packet_ip()
		if probe == null or probe.kind != LanBeacon.Kind.PROBE or not LanAddress.is_local(sender):
			continue
		info.kind = LanBeacon.Kind.REPLY
		info.nonce = probe.nonce
		_socket.set_dest_address(sender, _socket.get_packet_port())
		_socket.put_packet(info.encode())
