# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Abstract packet link between the two devices of a duel (docs/12-multiplayer.md §4, ADR-012).
##
## Contract:
## - `poll()` is called once per physics tick; all signals are emitted from `poll()` or `close()`.
## - `connected` is emitted once, before the first packet. `disconnected` is emitted at most once and
##   nothing follows it; a closed transport is not reused.
## - RELIABLE packets arrive exactly once and in order. UNRELIABLE packets may be lost, duplicated
##   or reordered.
## - `send` never blocks and refuses packets that are empty or larger than MAX_PACKET_BYTES.
class_name NetTransport
extends RefCounted

signal connected
signal disconnected(reason: StringName)
signal packet_received(channel: Channel, bytes: PackedByteArray)

enum Channel { UNRELIABLE, RELIABLE }

## Payload budget of docs/12 §3.3; larger incoming packets are dropped by the receiver.
const MAX_PACKET_BYTES: int = 200


func poll() -> void:
	push_error("NetTransport.poll() is abstract")


## OK, ERR_UNAVAILABLE without a link, ERR_INVALID_PARAMETER for a bad size, or a transport error.
func send(_channel: Channel, _bytes: PackedByteArray) -> Error:
	push_error("NetTransport.send() is abstract")
	return ERR_UNAVAILABLE


## Ends the link. The peer receives `reason` when the link still allows it.
func close(_reason: StringName) -> void:
	push_error("NetTransport.close() is abstract")


func is_link_up() -> bool:
	return false


## True when nothing is left to send after `close()` and the object can be dropped. Until then its
## owner keeps calling `poll()`.
func is_finished() -> bool:
	push_error("NetTransport.is_finished() is abstract")
	return true


## Smoothed round-trip time in milliseconds; 0 before the first measurement
## and for links that do not measure it (NetSession has its own).
func round_trip_ms() -> float:
	return 0.0


static func is_valid_size(bytes: PackedByteArray) -> bool:
	return not bytes.is_empty() and bytes.size() <= MAX_PACKET_BYTES
