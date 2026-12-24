# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Guest side of LAN discovery (docs/12-multiplayer.md §2.1): asks every address of the own /24
## network, one datagram each, spread over about a second and repeated while the search is open.
##
## Unicast only: iOS allows broadcast and multicast only with a special entitlement. With several
## local networks each sweep covers the next one, so a sweep never exceeds MAX_PROBES_PER_SWEEP.
class_name LanScanner
extends RefCounted

signal hosts_changed


## A host that answered.
class Host:
	extends RefCounted
	var address: String = ""
	var info: LanBeacon
	var last_seen_ms: int = 0


const MAX_PROBES_PER_SWEEP: int = 254
const PROBES_PER_POLL: int = 5
const SWEEP_INTERVAL_MS: int = 3000
## A host is dropped after missing about three sweeps.
const HOST_EXPIRY_MS: int = 10000
const MAX_HOSTS: int = 16
const MAX_REPLIES_PER_POLL: int = 32

var probes_sent: int = 0

var _socket: PacketPeerUDP = PacketPeerUDP.new()
var _own: PackedStringArray = PackedStringArray()
var _probe: LanBeacon = LanBeacon.new()
var _targets: PackedStringArray = PackedStringArray()
var _next_target: int = 0
var _sweeps: int = 0
var _next_sweep_ms: int = 0
var _hosts: Dictionary[String, Host] = {}


## `own_addresses` = `LanAddress.own_addresses(IP.get_local_interfaces())`; anything that is not
## local is ignored. ERR_UNAVAILABLE without a local network.
func start(own_addresses: PackedStringArray) -> Error:
	stop()
	for address: String in own_addresses:
		if LanAddress.is_local(address):
			_own.append(address)
	if _own.is_empty():
		return ERR_UNAVAILABLE
	_probe.nonce = Crypto.new().generate_random_bytes(4).decode_u32(0)
	return _socket.bind(0, "0.0.0.0")


func stop() -> void:
	_socket.close()
	_own = PackedStringArray()
	_targets = PackedStringArray()
	_next_target = 0
	_sweeps = 0
	_next_sweep_ms = 0
	_hosts.clear()


func is_running() -> bool:
	return _socket.is_bound()


## Known hosts, ordered by address.
func hosts() -> Array[Host]:
	var keys: Array[String] = _hosts.keys()
	keys.sort()
	var out: Array[Host] = []
	for key: String in keys:
		out.append(_hosts[key])
	return out


func poll() -> void:
	if not is_running():
		return
	var now: int = Time.get_ticks_msec()
	_send_probes(now)
	var changed: bool = _receive(now)
	for key: String in _hosts.keys():
		if now - _hosts[key].last_seen_ms > HOST_EXPIRY_MS:
			_hosts.erase(key)
			changed = true
	if changed:
		hosts_changed.emit()


## Every other address of the /24 network around `own_address`; loopback is probed directly.
static func sweep_targets(own_address: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not LanAddress.is_local(own_address):
		return out
	if not LanAddress.is_private(own_address):
		out.append(own_address)
		return out
	var own: int = LanAddress.parse(own_address)
	for last: int in range(1, MAX_PROBES_PER_SWEEP + 1):
		var address: int = own & ~0xFF | last
		if address != own:
			out.append(LanAddress.format(address))
	return out


func _send_probes(now: int) -> void:
	if _next_target >= _targets.size():
		if now < _next_sweep_ms:
			return
		_targets = sweep_targets(_own[_sweeps % _own.size()])
		_next_target = 0
		_sweeps += 1
		_next_sweep_ms = now + SWEEP_INTERVAL_MS
	var bytes: PackedByteArray = _probe.encode()
	for i: int in mini(PROBES_PER_POLL, _targets.size() - _next_target):
		_socket.set_dest_address(_targets[_next_target], LanBeacon.DISCOVERY_PORT)
		# Errors are expected: unreachable addresses, or a local-network permission not yet granted.
		_socket.put_packet(bytes)
		_next_target += 1
		probes_sent += 1


func _receive(now: int) -> bool:
	var changed: bool = false
	for i: int in MAX_REPLIES_PER_POLL:
		if _socket.get_available_packet_count() == 0:
			break
		var reply: LanBeacon = LanBeacon.decode(_socket.get_packet())
		var sender: String = _socket.get_packet_ip()
		if reply == null or reply.kind != LanBeacon.Kind.REPLY or reply.nonce != _probe.nonce:
			continue
		if not LanAddress.is_local(sender):
			continue
		var known: Host = _hosts.get(sender)
		if known == null:
			if _hosts.size() >= MAX_HOSTS:
				continue
			known = Host.new()
			known.address = sender
			_hosts[sender] = known
			changed = true
		elif known.info.encode() != reply.encode():
			changed = true
		known.info = reply
		known.last_seen_ms = now
	return changed
