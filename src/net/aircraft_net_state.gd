# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Replicated state of one aircraft inside a snapshot (docs/12-multiplayer.md §3.1).
## Units follow FlightModel: metres, m/s, degrees [0, 360), band transition [0, 1).
class_name AircraftNetState
extends RefCounted

const BYTES: int = 68
## With the segment physics (M8-83): its state and the trim take the place of the four values that follow from them.
## A pilot of the segment physics never changes the band by itself, so the progress of that needs only a half float:
## two aircraft just fit into one packet.
const SEGMENT_BYTES: int = BYTES - 16 - 2 + 42
const STEER_SCALE: float = 127.0
## Range of the extra climb in a byte, m/s: steps of 0.5, from `-ClimbAid.GLIDE_MOST` on.
const CLIMB_SPAN: float = 127.5
## Sanity limits for received values; real limits are far below.
const MAX_COORDINATE: float = 100000.0
const MAX_SPEED: float = 5000.0
## Pilots of the slim version climb to 13 400 m (`HighAir.top`).
const MAX_HEIGHT: float = 20000.0
const MAX_HP: float = 1000000.0
## Gun ammunition value for "unlimited" (GunController uses -1).
const UNLIMITED_AMMO: int = 0xFFFF

var motion: FlightMotion = FlightMotion.new()
var hp: float = 0.0
## Rounds left, -1 = unlimited.
var gun_ammo: int = -1
var secondary_ammo: int = 0
var flares: int = 0
## Lives started so far, modulo 256: a change means a respawn.
var life: int = 0
## What the pilot was doing, so that the other side can continue the movement: steering, assistant and guns.
var steer: Vector2 = Vector2.ZERO
var stick: float = 0.0
var rudder: float = 0.0
var is_firing: bool = false
var has_assist: bool = true
var is_by_hand: bool = false
var trim: float = 0.0


static func size() -> int:
	return SEGMENT_BYTES if SlimBuild.has_new_flight() else BYTES


## State of `aircraft` after its physics tick.
static func capture(aircraft: Aircraft, life_number: int, firing: bool) -> AircraftNetState:
	var state: AircraftNetState = AircraftNetState.new()
	state.motion = FlightMotion.of(aircraft.flight)
	state.hp = aircraft.health.hp
	state.gun_ammo = aircraft.primary_gun.ammo_left if aircraft.primary_gun != null else 0
	state.secondary_ammo = aircraft.secondary_ammo_left()
	state.flares = aircraft.flare_charges
	state.life = life_number & 0xFF
	state.steer = aircraft.last_intent.steer
	state.stick = aircraft.last_intent.pitch
	state.rudder = aircraft.last_intent.yaw
	state.is_firing = firing
	state.has_assist = aircraft.last_intent.assist
	state.is_by_hand = aircraft.last_intent.by_hand
	state.trim = aircraft.last_intent.trim
	return state


func write(buffer: StreamPeerBuffer) -> void:
	buffer.put_float(motion.ground_pos.x)
	buffer.put_float(motion.ground_pos.y)
	buffer.put_float(motion.height)
	buffer.put_float(motion.heading)
	buffer.put_float(motion.speed)
	var with_segments: bool = SlimBuild.has_new_flight()
	if not with_segments:
		buffer.put_float(motion.turn_rate)
		buffer.put_float(motion.vertical_speed)
	if with_segments:
		buffer.put_half(motion.band_transition)
	else:
		buffer.put_float(motion.band_transition)
	buffer.put_float(motion.anchor_height)
	buffer.put_float(motion.pitch)
	buffer.put_float(motion.bank)
	if with_segments:
		_write_segments(buffer)
	else:
		buffer.put_float(motion.roll_rate)
		buffer.put_float(motion.pull_rate)
	buffer.put_float(hp)
	if with_segments:
		# Both bands share a byte; the other one carries the extra climb or sink (M8-102, M8-104).
		buffer.put_u8(motion.band | motion.target_band << 4)
		var climb: float = motion.segments[16] if motion.segments.size() == SegmentDynamics.STATE_SIZE else 0.0
		buffer.put_u8(roundi(clampf(climb + ClimbAid.GLIDE_MOST, 0.0, CLIMB_SPAN) / CLIMB_SPAN * 255.0))
	else:
		buffer.put_u8(motion.band)
		buffer.put_u8(motion.target_band)
	buffer.put_u16(UNLIMITED_AMMO if gun_ammo < 0 else mini(gun_ammo, UNLIMITED_AMMO - 1))
	buffer.put_u8(clampi(secondary_ammo, 0, 255))
	buffer.put_u8(clampi(flares, 0, 255))
	buffer.put_u8(life & 0xFF)
	var is_held: bool = with_segments and motion.has_autopilot
	var course: int = Autopilot.course_step(motion.held_course)
	if is_held:
		buffer.put_u8(course >> 8)
	else:
		buffer.put_8(roundi(clampf(steer.x, -1.0, 1.0) * STEER_SCALE))
	buffer.put_8(roundi(clampf(steer.y, -1.0, 1.0) * STEER_SCALE))
	if is_held:
		# Stick and rudder have no effect while the autopilot flies: their places carry what it holds.
		buffer.put_u8(course & 0xFF)
		buffer.put_u8(Autopilot.speed_step(motion.held_speed))
	else:
		buffer.put_8(roundi(clampf(stick, -1.0, 1.0) * STEER_SCALE))
		buffer.put_8(roundi(clampf(rudder, -1.0, 1.0) * STEER_SCALE))
	var by_hand: int = int(with_segments and is_by_hand) << 2
	buffer.put_u8(int(is_firing) | int(has_assist) << 1 | by_hand | int(is_held) << 3)


## 42 bytes: velocity and rates in full, controls and engine as half floats, shares and trim as bytes.
func _write_segments(buffer: StreamPeerBuffer) -> void:
	var s: PackedFloat32Array = motion.segments
	if s.size() != SegmentDynamics.STATE_SIZE:
		s = PackedFloat32Array()
		s.resize(SegmentDynamics.STATE_SIZE)
	for i: int in 6:
		buffer.put_float(s[i])
	for i: int in range(6, 13):
		buffer.put_half(s[i])
	# An engine that its switch has stopped is a state of its own.
	buffer.put_u8(255 if s[13] < 0.0 else roundi(minf(s[13], 1.0) * 254.0))
	for i: int in range(14, 16):
		buffer.put_u8(roundi(clampf(s[i], 0.0, 1.0) * 255.0))
	buffer.put_8(roundi(clampf(trim, -1.0, 1.0) * STEER_SCALE))


func _read_segments(buffer: StreamPeerBuffer) -> void:
	var s: PackedFloat32Array = PackedFloat32Array()
	for i: int in 6:
		s.append(buffer.get_float())
	for i: int in range(6, 13):
		s.append(buffer.get_half())
	var ignition: int = buffer.get_u8()
	s.append(PowerPlant.SWITCHED_OFF if ignition == 255 else ignition / 254.0)
	for i: int in range(14, 16):
		s.append(buffer.get_u8() / 255.0)
	# The extra climb comes later, beside the bands.
	s.append(0.0)
	motion.segments = s
	motion.vertical_speed = s[1]
	trim = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)


## The places of stick and rudder from `start` on carry what the autopilot holds; goes back to the present place.
func _read_held(buffer: StreamPeerBuffer, start: int) -> void:
	var here: int = buffer.get_position()
	buffer.seek(start)
	var high: int = buffer.get_u8()
	buffer.get_8()
	motion.held_course = Autopilot.course_of(high << 8 | buffer.get_u8())
	motion.held_speed = Autopilot.speed_of(buffer.get_u8())
	buffer.seek(here)
	steer.x = 0.0
	stick = 0.0
	rudder = 0.0


## Reads size() bytes (the caller checked the length). Returns false when a value is out of range.
func read(buffer: StreamPeerBuffer) -> bool:
	motion.ground_pos.x = buffer.get_float()
	motion.ground_pos.y = buffer.get_float()
	motion.height = buffer.get_float()
	motion.heading = buffer.get_float()
	motion.speed = buffer.get_float()
	var with_segments: bool = SlimBuild.has_new_flight()
	if not with_segments:
		motion.turn_rate = buffer.get_float()
		motion.vertical_speed = buffer.get_float()
	motion.band_transition = buffer.get_half() if with_segments else buffer.get_float()
	motion.anchor_height = buffer.get_float()
	motion.pitch = buffer.get_float()
	motion.bank = buffer.get_float()
	if with_segments:
		_read_segments(buffer)
	else:
		motion.roll_rate = buffer.get_float()
		motion.pull_rate = buffer.get_float()
	hp = buffer.get_float()
	var band_raw: int = buffer.get_u8()
	var target_raw: int = buffer.get_u8()
	if with_segments:
		motion.segments[16] = target_raw / 255.0 * CLIMB_SPAN - ClimbAid.GLIDE_MOST
		target_raw = band_raw >> 4
		band_raw &= 15
	var ammo_raw: int = buffer.get_u16()
	secondary_ammo = buffer.get_u8()
	flares = buffer.get_u8()
	life = buffer.get_u8()
	var controls: int = buffer.get_position()
	steer.x = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	steer.y = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	stick = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	rudder = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	var flags: int = buffer.get_u8()
	is_firing = (flags & 1) != 0
	has_assist = (flags & 2) != 0
	is_by_hand = (flags & 4) != 0
	motion.has_autopilot = with_segments and (flags & 8) != 0
	if motion.has_autopilot:
		_read_held(buffer, controls)
	if band_raw >= AltitudeBand.COUNT or target_raw >= AltitudeBand.COUNT or flags > (15 if with_segments else 3):
		return false
	motion.band = band_raw as AltitudeBand.Band
	motion.target_band = target_raw as AltitudeBand.Band
	gun_ammo = -1 if ammo_raw == UNLIMITED_AMMO else ammo_raw
	return is_valid()


## True when every number is finite and in range (comparisons with NaN are false).
func is_valid() -> bool:
	for value: float in motion.segments:
		if not absf(value) <= MAX_SPEED:
			return false
	return (
		absf(motion.ground_pos.x) <= MAX_COORDINATE
		and absf(motion.ground_pos.y) <= MAX_COORDINATE
		and motion.height >= 0.0
		and motion.height <= MAX_HEIGHT
		and motion.anchor_height >= 0.0
		and motion.anchor_height <= MAX_HEIGHT
		and absf(motion.turn_rate) <= MAX_SPEED
		and absf(motion.vertical_speed) <= MAX_SPEED
		and absf(motion.pitch) <= 90.01
		and absf(motion.bank) <= 180.01
		and absf(motion.roll_rate) <= MAX_SPEED
		and absf(motion.pull_rate) <= MAX_SPEED
		and motion.heading >= 0.0
		and motion.heading <= 360.0
		and motion.speed >= 0.0
		and motion.speed <= MAX_SPEED
		and motion.band_transition >= 0.0
		and motion.band_transition <= 1.0
		and hp >= 0.0
		and hp <= MAX_HP
	)
