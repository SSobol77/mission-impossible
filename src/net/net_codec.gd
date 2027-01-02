# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Binary framing of `NetMessage`s (docs/12-multiplayer.md §4), little-endian.
##
## Header (8 bytes): magic u16, protocol version u8, message type u8, session token u32.
## `decode` accepts only packets that are complete, of the exact size and in range; everything else
## yields null. It never decodes Variants or objects.
class_name NetCodec
extends RefCounted

const MAGIC: int = 0x4353  # "SC"
## Raise on every incompatible change of a layout or of the simulation rules.
const PROTOCOL_VERSION: int = 9
## Added while pilots fly the segment physics (M8-83): games with different physics cannot play together.
const SEGMENT_FLIGHT: int = 0x80
## Added while that flight has no helpers: the same stick then means something else (M8-85).
const BY_HAND_ONLY: int = 0x40
## Added since the engines have their real power and the lever cuts them off (M8-87): earlier slim versions are refused.
const REAL_POWER: int = 0x20
## Added since standing blades brake, the slipstream lifts the wing and the engine starts at once (M8-88).
const BLOWN_WING: int = 0x10
## Added to the number itself while pilots fly the segment physics, whose bits are all in use: 1 = the autopilot
## (M8-89), 2 = the trim follows the speed (M8-92), 3 = rolls along the path (M8-93),
## 4 = the rudder keeps the nose on the path (M8-94), 5 = rolls around the own axis (M8-95),
## 6 = thin air up to 12 km, and duels over the generated land (M8-100),
## 7 = every aircraft has its own ceiling and speed, and duels begin high up (M8-101),
## 8 = the game helps in a climb, and the flying area is 120 x 120 km (M8-102),
## 9 = the aircraft stays in the attitude in which the stick is let go (M8-103),
## 10 = height follows the path alone, and glides are steady and shorter (M8-104),
## 11 = a held pull stops before the stall and a push works at once (M8-105),
## 12 = livelier with power (M8-108), 13 = a pull with little power climbs (M8-109).
const SEGMENT_REVISION: int = 13
const HEADER_BYTES: int = 8


static func version() -> int:
	if not SlimBuild.has_new_flight():
		return PROTOCOL_VERSION
	var hand: int = 0 if SlimBuild.has_flight_aids() else BY_HAND_ONLY
	return (PROTOCOL_VERSION + SEGMENT_REVISION) | SEGMENT_FLIGHT | REAL_POWER | BLOWN_WING | hand


static func encode(message: NetMessage) -> PackedByteArray:
	var buffer: StreamPeerBuffer = StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.put_u16(MAGIC)
	buffer.put_u8(version())
	buffer.put_u8(message.type())
	buffer.put_u32(message.token)
	message.write(buffer)
	return buffer.data_array


## The message, or null for a foreign, damaged, oversized or out-of-range packet.
static func decode(bytes: PackedByteArray) -> NetMessage:
	if peek_version(bytes) != version() or bytes.size() > NetTransport.MAX_PACKET_BYTES:
		return null
	var message: NetMessage = _create(bytes.decode_u8(3))
	if message == null:
		return null
	var buffer: StreamPeerBuffer = StreamPeerBuffer.new()
	buffer.big_endian = false
	buffer.data_array = bytes
	buffer.seek(4)
	message.token = buffer.get_u32()
	if not message.accepts_size(bytes.size() - HEADER_BYTES, buffer):
		return null
	return message if message.read(buffer) else null


## Protocol version of a packet with our header, or -1. Lets the host answer an older or newer
## game with REJECT instead of silence.
static func peek_version(bytes: PackedByteArray) -> int:
	if bytes.size() < HEADER_BYTES or bytes.decode_u16(0) != MAGIC:
		return -1
	return bytes.decode_u8(2)


## True when 16-bit sequence `a` comes after `b`, across the wrap from 65535 to 0.
static func is_newer_sequence(a: int, b: int) -> bool:
	var distance: int = (a - b) & 0xFFFF
	return distance != 0 and distance < 0x8000


static func _create(type: int) -> NetMessage:
	var message: NetMessage = null
	match type:
		NetMessage.Type.HELLO:
			message = NetMessage.Hello.new()
		NetMessage.Type.WELCOME:
			message = NetMessage.Welcome.new()
		NetMessage.Type.REJECT:
			message = NetMessage.Reject.new()
		NetMessage.Type.READY:
			message = NetMessage.Ready.new()
		NetMessage.Type.START:
			message = NetMessage.Start.new()
		NetMessage.Type.INPUT:
			message = NetMessage.InputFrame.new()
		NetMessage.Type.SNAPSHOT:
			message = NetMessage.Snapshot.new()
		NetMessage.Type.EVENT:
			message = NetMessage.Event.new()
		NetMessage.Type.PING:
			message = NetMessage.Ping.new()
		NetMessage.Type.PONG:
			message = NetMessage.Pong.new()
		NetMessage.Type.BYE:
			message = NetMessage.Bye.new()
	return message
