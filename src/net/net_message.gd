# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Decoded packets of the duel protocol (docs/12-multiplayer.md §4). `NetCodec` adds the header.
##
## Every body has a fixed layout and an exact size that follows from its first bytes at most, so a
## hostile packet can neither make the reader run past the end nor allocate more than MAX_PACKET_BYTES.
class_name NetMessage
extends RefCounted

enum Type { HELLO = 1, WELCOME, REJECT, READY, START, INPUT, SNAPSHOT, EVENT, PING, PONG, BYE }

## Session token of the packet header; 0 before WELCOME assigned one.
var token: int = 0


func type() -> Type:
	push_error("NetMessage.type() is abstract")
	return Type.BYE


## True when a body of `size` bytes can be read; `buffer` is at the start of the body.
func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
	return size == 0


func write(_buffer: StreamPeerBuffer) -> void:
	pass


## Returns false when a value is out of range.
func read(_buffer: StreamPeerBuffer) -> bool:
	return true


## Guest -> host: may we play together?
class Hello:
	extends NetMessage
	## Control assists of the guest; its guns are fired by the host.
	const OPTION_AIM_ASSIST: int = 1
	const OPTION_AUTO_FIRE: int = 2
	const OPTION_GROUND_ASSIST: int = 4

	var build_id: int = 0
	var content_hash: int = 0
	## Index into the fixed call-sign list; free text is never sent.
	var call_sign: int = 0
	var options: int = 0

	func type() -> Type:
		return Type.HELLO

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 10

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u32(build_id)
		buffer.put_u32(content_hash)
		buffer.put_u8(call_sign)
		buffer.put_u8(options)

	func read(buffer: StreamPeerBuffer) -> bool:
		build_id = buffer.get_u32()
		content_hash = buffer.get_u32()
		call_sign = buffer.get_u8()
		options = buffer.get_u8()
		return true


## Host -> guest: accepted; the header carries the new session token.
class Welcome:
	extends NetMessage
	var match_seed: int = 1
	var call_sign: int = 0
	## The host's choice: the side left for the guest and the index in `DuelDef.maps`.
	var guest_team: Team.Faction = Team.Faction.RED
	var map_index: int = 0

	func type() -> Type:
		return Type.WELCOME

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 11

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_64(match_seed)
		buffer.put_u8(call_sign)
		buffer.put_u8(guest_team)
		buffer.put_u8(map_index)

	func read(buffer: StreamPeerBuffer) -> bool:
		match_seed = buffer.get_64()
		call_sign = buffer.get_u8()
		var team_raw: int = buffer.get_u8()
		map_index = buffer.get_u8()
		if match_seed == 0 or (team_raw != Team.Faction.BLUE and team_raw != Team.Faction.RED):
			return false
		guest_team = team_raw as Team.Faction
		return true


## Host -> guest: refused.
class Reject:
	extends NetMessage

	enum Reason { VERSION, CONTENT, BUSY }

	var reason: Reason = Reason.BUSY

	func type() -> Type:
		return Type.REJECT

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 1

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u8(reason)

	func read(buffer: StreamPeerBuffer) -> bool:
		var raw: int = buffer.get_u8()
		if raw >= Reason.size():
			return false
		reason = raw as Reason
		return true


## Both directions: this side has loaded the arena.
class Ready:
	extends NetMessage

	func type() -> Type:
		return Type.READY


## Host -> guest: a match starts, with the sides of WELCOME.
class Start:
	extends NetMessage

	func type() -> Type:
		return Type.START


## Guest -> host: the last intents, oldest first; the last one belongs to `newest_tick`.
class InputFrame:
	extends NetMessage

	const MAX_INTENTS: int = 8
	const INTENT_BYTES: int = 5
	## Trim wheel and engine switch, sent only with the segment physics (M8-83, M8-86).
	const SEGMENT_BYTES: int = 2
	const BY_HAND: int = 8
	const STEER_SCALE: float = 127.0
	const ALTITUDE_SHIFT: int = 4
	const BUTTON_MASK: int = 7
	const MANUAL: int = 64
	const NEXT_TARGET: int = 128

	var newest_tick: int = 0
	var intents: Array[ControlIntent] = []

	func type() -> Type:
		return Type.INPUT

	func accepts_size(size: int, buffer: StreamPeerBuffer) -> bool:
		var each: int = INTENT_BYTES + (SEGMENT_BYTES if SlimBuild.has_new_flight() else 0)
		if size < 5 + each:
			return false
		var start: int = buffer.get_position()
		buffer.seek(start + 4)
		var count: int = buffer.get_u8()
		buffer.seek(start)
		return count >= 1 and count <= MAX_INTENTS and size == 5 + count * each

	func write(buffer: StreamPeerBuffer) -> void:
		var count: int = mini(intents.size(), MAX_INTENTS)
		buffer.put_u32(newest_tick)
		buffer.put_u8(count)
		for i: int in range(intents.size() - count, intents.size()):
			var intent: ControlIntent = intents[i].copy().sanitize()
			buffer.put_8(roundi(intent.steer.x * STEER_SCALE))
			buffer.put_8(roundi(intent.steer.y * STEER_SCALE))
			buffer.put_8(roundi(intent.pitch * STEER_SCALE))
			buffer.put_8(roundi(intent.yaw * STEER_SCALE))
			buffer.put_u8(_buttons(intent) | (intent.altitude_request + 1) << ALTITUDE_SHIFT)
			if SlimBuild.has_new_flight():
				buffer.put_8(roundi(intent.trim * STEER_SCALE))
				buffer.put_u8(int(intent.engine_switch) | int(intent.autopilot) << 1)

	func read(buffer: StreamPeerBuffer) -> bool:
		newest_tick = buffer.get_u32()
		var count: int = buffer.get_u8()
		if newest_tick < count - 1:
			return false
		intents = []
		for i: int in count:
			var intent: ControlIntent = ControlIntent.new()
			intent.steer.x = buffer.get_8() / STEER_SCALE
			intent.steer.y = buffer.get_8() / STEER_SCALE
			intent.pitch = buffer.get_8() / STEER_SCALE
			intent.yaw = buffer.get_8() / STEER_SCALE
			var bits: int = buffer.get_u8()
			var altitude: int = (bits >> ALTITUDE_SHIFT & 3) - 1
			if altitude > 1:
				return false
			intent.assist = (bits & MANUAL) == 0
			if SlimBuild.has_new_flight():
				intent.by_hand = (bits & BY_HAND) != 0
				intent.trim = buffer.get_8() / STEER_SCALE
				var switches: int = buffer.get_u8()
				if switches > 3:
					return false
				intent.engine_switch = (switches & 1) != 0
				intent.autopilot = (switches & 2) != 0
			intent.next_target = (bits & NEXT_TARGET) != 0
			intent.altitude_request = altitude
			intent.fire_primary = (bits & ControlIntent.BIT_FIRE_PRIMARY) != 0
			intent.fire_secondary = (bits & ControlIntent.BIT_FIRE_SECONDARY) != 0
			intent.special = (bits & ControlIntent.BIT_SPECIAL) != 0
			intents.append(intent.sanitize())
		return true

	## The intent as the host will see it. The guest must simulate this one, not the raw input,
	## or prediction and host drift apart.
	static func quantize(intent: ControlIntent) -> ControlIntent:
		var out: ControlIntent = intent.copy().sanitize()
		out.steer.x = roundi(out.steer.x * STEER_SCALE) / STEER_SCALE
		out.steer.y = roundi(out.steer.y * STEER_SCALE) / STEER_SCALE
		out.pitch = roundi(out.pitch * STEER_SCALE) / STEER_SCALE
		out.yaw = roundi(out.yaw * STEER_SCALE) / STEER_SCALE
		out.trim = roundi(out.trim * STEER_SCALE) / STEER_SCALE
		return out

	static func _buttons(intent: ControlIntent) -> int:
		var record: Array = intent.to_record()
		var buttons: int = record[2]
		buttons = buttons & BUTTON_MASK | (0 if intent.assist else MANUAL) | (NEXT_TARGET if intent.next_target else 0)
		return buttons | (BY_HAND if intent.by_hand and SlimBuild.has_new_flight() else 0)


## Host -> guest: authoritative state after `host_tick`.
class Snapshot:
	extends NetMessage
	var host_tick: int = 0
	## Newest guest tick already applied by the host.
	var acked_guest_tick: int = 0
	var blue: AircraftNetState = AircraftNetState.new()
	var red: AircraftNetState = AircraftNetState.new()

	func type() -> Type:
		return Type.SNAPSHOT

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 8 + 2 * AircraftNetState.size()

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u32(host_tick)
		buffer.put_u32(acked_guest_tick)
		blue.write(buffer)
		red.write(buffer)

	func read(buffer: StreamPeerBuffer) -> bool:
		host_tick = buffer.get_u32()
		acked_guest_tick = buffer.get_u32()
		return blue.read(buffer) and red.read(buffer)


## Host -> guest on the reliable channel: something that must be applied exactly once.
class Event:
	extends NetMessage

	enum Kind { DEATH, MISSILE_LAUNCH, FLARES, MATCH_END }

	## Counts up by 1 per event, modulo 65536.
	var sequence: int = 0
	var host_tick: int = 0
	var kind: Kind = Kind.DEATH
	## The side the event is about; NEUTRAL for a draw.
	var team: Team.Faction = Team.Faction.NEUTRAL
	var blue_score: int = 0
	var red_score: int = 0
	## FLARES: number of missiles decoyed.
	var value: int = 0

	func type() -> Type:
		return Type.EVENT

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 11

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u16(sequence & 0xFFFF)
		buffer.put_u32(host_tick)
		buffer.put_u8(kind)
		buffer.put_u8(team)
		buffer.put_u8(blue_score)
		buffer.put_u8(red_score)
		buffer.put_u8(value)

	func read(buffer: StreamPeerBuffer) -> bool:
		sequence = buffer.get_u16()
		host_tick = buffer.get_u32()
		var kind_raw: int = buffer.get_u8()
		var team_raw: int = buffer.get_u8()
		blue_score = buffer.get_u8()
		red_score = buffer.get_u8()
		value = buffer.get_u8()
		if kind_raw >= Kind.size() or team_raw >= Team.Faction.size():
			return false
		kind = kind_raw as Kind
		team = team_raw as Team.Faction
		return true


## Latency probe; PONG returns the same `stamp_ms` (sender's clock, modulo 2^32).
class Ping:
	extends NetMessage
	var stamp_ms: int = 0

	func type() -> Type:
		return Type.PING

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 4

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u32(stamp_ms & 0xFFFFFFFF)

	func read(buffer: StreamPeerBuffer) -> bool:
		stamp_ms = buffer.get_u32()
		return true


class Pong:
	extends Ping

	func type() -> Type:
		return Type.PONG


## Both directions: this side leaves.
class Bye:
	extends NetMessage

	enum Reason { QUIT, BACKGROUND, PROTOCOL_ERROR, MATCH_OVER }

	var reason: Reason = Reason.QUIT

	func type() -> Type:
		return Type.BYE

	func accepts_size(size: int, _buffer: StreamPeerBuffer) -> bool:
		return size == 1

	func write(buffer: StreamPeerBuffer) -> void:
		buffer.put_u8(reason)

	func read(buffer: StreamPeerBuffer) -> bool:
		var raw: int = buffer.get_u8()
		if raw >= Reason.size():
			return false
		reason = raw as Reason
		return true
