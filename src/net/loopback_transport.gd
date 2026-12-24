# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## In-process NetTransport pair with seeded network conditions, for tests and probes.
##
## Time is counted in polls of the receiving side, so runs are reproducible for a fixed seed and
## call order. A lost RELIABLE packet is modelled as a retransmission: it arrives one round trip
## (at least RETRANSMIT_MIN_TICKS) later, and later reliable packets wait for it.
class_name LoopbackTransport
extends NetTransport

const RETRANSMIT_MIN_TICKS: int = 3
## Undelivered packets kept per receiver; an unreliable packet above the limit is dropped.
const MAX_QUEUE: int = 1024


## One packet, or the end of the link (`is_close`), waiting for its delivery tick.
class Pending:
	extends RefCounted
	var due: int = 0
	var channel: Channel = Channel.UNRELIABLE
	var bytes: PackedByteArray = PackedByteArray()
	var is_close: bool = false
	var reason: StringName = &""


## One-way delay in ticks.
var delay_ticks: int = 0
## Extra random delay per packet, 0..jitter_ticks; reorders unreliable packets.
var jitter_ticks: int = 0
## Probability [0, 1] that a packet is lost.
var loss: float = 0.0
## Probability [0, 1] that an unreliable packet arrives twice.
var duplication: float = 0.0
var sent_packets: int = 0
var sent_bytes: int = 0
var lost_packets: int = 0

var _rng: RandomNumberGenerator
var _peer: WeakRef
var _clock: int = 0
var _up: bool = false
var _closed: bool = false
var _inbox: Array[Pending] = []
var _last_reliable_due: int = 0


func _init(rng: RandomNumberGenerator) -> void:
	assert(rng != null, "LoopbackTransport needs a seeded generator")
	_rng = rng


## Two linked endpoints. The caller keeps both references; each holds only a weak one to the other.
static func create_pair(rng: RandomNumberGenerator) -> Array[LoopbackTransport]:
	var a: LoopbackTransport = LoopbackTransport.new(rng)
	var b: LoopbackTransport = LoopbackTransport.new(rng)
	a._peer = weakref(b)
	b._peer = weakref(a)
	return [a, b]


## Applies the same conditions to this direction of the link (what this side sends).
func set_conditions(delay: int, jitter: int, p_loss: float, p_duplication: float) -> void:
	delay_ticks = maxi(delay, 0)
	jitter_ticks = maxi(jitter, 0)
	loss = clampf(p_loss, 0.0, 1.0)
	duplication = clampf(p_duplication, 0.0, 1.0)


func poll() -> void:
	if _closed:
		return
	_clock += 1
	if not _up:
		_up = true
		connected.emit()
	while not _closed:
		var index: int = _next_due()
		if index < 0:
			return
		var item: Pending = _inbox[index]
		_inbox.remove_at(index)
		if item.is_close:
			_shut(item.reason)
			return
		packet_received.emit(item.channel, item.bytes)


func send(channel: Channel, bytes: PackedByteArray) -> Error:
	if not is_link_up():
		return ERR_UNAVAILABLE
	if not NetTransport.is_valid_size(bytes):
		return ERR_INVALID_PARAMETER
	var peer: LoopbackTransport = _linked_peer()
	if peer == null:
		return ERR_UNAVAILABLE
	sent_packets += 1
	sent_bytes += bytes.size()
	var dropped: bool = loss > 0.0 and _rng.randf() < loss
	if dropped:
		lost_packets += 1
	if channel == Channel.RELIABLE:
		peer._enqueue(channel, bytes, _draw_delay() + (_retransmit_ticks() if dropped else 0))
		return OK
	if dropped:
		return OK
	peer._enqueue(channel, bytes, _draw_delay())
	if duplication > 0.0 and _rng.randf() < duplication:
		peer._enqueue(channel, bytes, _draw_delay())
	return OK


func close(reason: StringName) -> void:
	if _closed:
		return
	var peer: LoopbackTransport = _linked_peer()
	if peer != null and not peer._closed:
		var item: Pending = Pending.new()
		item.is_close = true
		item.reason = reason
		item.channel = Channel.RELIABLE
		peer._push_reliable(item, _draw_delay())
	_shut(reason)


func is_link_up() -> bool:
	return _up and not _closed


func is_finished() -> bool:
	return _closed


func round_trip_ms() -> float:
	return 2.0 * delay_ticks * 1000.0 / Engine.physics_ticks_per_second


func _linked_peer() -> LoopbackTransport:
	var object: Object = _peer.get_ref() if _peer != null else null
	return object as LoopbackTransport


func _shut(reason: StringName) -> void:
	_closed = true
	_inbox.clear()
	disconnected.emit(reason)


func _draw_delay() -> int:
	return delay_ticks + (_rng.randi_range(0, jitter_ticks) if jitter_ticks > 0 else 0)


func _retransmit_ticks() -> int:
	return maxi(2 * delay_ticks, RETRANSMIT_MIN_TICKS)


func _enqueue(channel: Channel, bytes: PackedByteArray, delay: int) -> void:
	if _closed:
		return
	var item: Pending = Pending.new()
	item.channel = channel
	item.bytes = bytes.duplicate()
	if channel == Channel.RELIABLE:
		_push_reliable(item, delay)
	elif _inbox.size() < MAX_QUEUE:
		item.due = _clock + delay
		_inbox.append(item)


func _push_reliable(item: Pending, delay: int) -> void:
	_last_reliable_due = maxi(_last_reliable_due, _clock + delay)
	item.due = _last_reliable_due
	_inbox.append(item)


## Index of the earliest due packet (insertion order breaks ties), or -1.
func _next_due() -> int:
	var best: int = -1
	for i: int in _inbox.size():
		if _inbox[i].due > _clock:
			continue
		if best < 0 or _inbox[i].due < _inbox[best].due:
			best = i
	return best
