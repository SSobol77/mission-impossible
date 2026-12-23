# SPDX-License-Identifier: GPL-2.0-only
## Replicated state of one aircraft inside a snapshot (docs/12-multiplayer.md §3.1).
## Units follow FlightModel: metres, m/s, degrees [0, 360), band transition [0, 1).
class_name AircraftNetState
extends RefCounted

const BYTES: int = 34
const STEER_SCALE: float = 127.0
## Sanity limits for received values; real limits are far below.
const MAX_COORDINATE: float = 100000.0
const MAX_SPEED: float = 5000.0
const MAX_HP: float = 1000000.0
## Gun ammunition value for "unlimited" (GunController uses -1).
const UNLIMITED_AMMO: int = 0xFFFF

var ground_pos: Vector2 = Vector2.ZERO
var heading: float = 0.0
var speed: float = 0.0
var band_transition: float = 0.0
var hp: float = 0.0
var band: AltitudeBand.Band = AltitudeBand.Band.MID
var target_band: AltitudeBand.Band = AltitudeBand.Band.MID
## Rounds left, -1 = unlimited.
var gun_ammo: int = -1
var secondary_ammo: int = 0
var flares: int = 0
## Lives started so far, modulo 256: a change means a respawn.
var life: int = 0
## What the pilot was doing, so that the other side can continue the movement: steering and guns.
var steer: Vector2 = Vector2.ZERO
var is_firing: bool = false


## State of `aircraft` after its physics tick.
static func capture(aircraft: Aircraft, life_number: int, firing: bool) -> AircraftNetState:
	var state: AircraftNetState = AircraftNetState.new()
	var flight: FlightModel = aircraft.flight
	state.ground_pos = Vector2(flight.position.x, flight.position.z)
	state.heading = flight.heading
	state.speed = flight.speed
	state.band = flight.band
	state.target_band = flight.target_band
	state.band_transition = flight.band_transition
	state.hp = aircraft.health.hp
	state.gun_ammo = aircraft.primary_gun.ammo_left if aircraft.primary_gun != null else 0
	state.secondary_ammo = aircraft.secondary_ammo_left()
	state.flares = aircraft.flare_charges
	state.life = life_number & 0xFF
	state.steer = aircraft.last_intent.steer
	state.is_firing = firing
	return state


func apply_motion(flight: FlightModel) -> void:
	flight.set_motion(ground_pos, heading, speed, band, target_band, band_transition)


func write(buffer: StreamPeerBuffer) -> void:
	buffer.put_float(ground_pos.x)
	buffer.put_float(ground_pos.y)
	buffer.put_float(heading)
	buffer.put_float(speed)
	buffer.put_float(band_transition)
	buffer.put_float(hp)
	buffer.put_u8(band)
	buffer.put_u8(target_band)
	buffer.put_u16(UNLIMITED_AMMO if gun_ammo < 0 else mini(gun_ammo, UNLIMITED_AMMO - 1))
	buffer.put_u8(clampi(secondary_ammo, 0, 255))
	buffer.put_u8(clampi(flares, 0, 255))
	buffer.put_u8(life & 0xFF)
	buffer.put_8(roundi(clampf(steer.x, -1.0, 1.0) * STEER_SCALE))
	buffer.put_8(roundi(clampf(steer.y, -1.0, 1.0) * STEER_SCALE))
	buffer.put_u8(1 if is_firing else 0)


## Reads BYTES bytes (the caller checked the length). Returns false when a value is out of range.
func read(buffer: StreamPeerBuffer) -> bool:
	ground_pos.x = buffer.get_float()
	ground_pos.y = buffer.get_float()
	heading = buffer.get_float()
	speed = buffer.get_float()
	band_transition = buffer.get_float()
	hp = buffer.get_float()
	var band_raw: int = buffer.get_u8()
	var target_raw: int = buffer.get_u8()
	var ammo_raw: int = buffer.get_u16()
	secondary_ammo = buffer.get_u8()
	flares = buffer.get_u8()
	life = buffer.get_u8()
	steer.x = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	steer.y = clampf(buffer.get_8() / STEER_SCALE, -1.0, 1.0)
	var firing_raw: int = buffer.get_u8()
	is_firing = firing_raw == 1
	if band_raw >= AltitudeBand.COUNT or target_raw >= AltitudeBand.COUNT or firing_raw > 1:
		return false
	band = band_raw as AltitudeBand.Band
	target_band = target_raw as AltitudeBand.Band
	gun_ammo = -1 if ammo_raw == UNLIMITED_AMMO else ammo_raw
	return is_valid()


## True when every number is finite and in range (comparisons with NaN are false).
func is_valid() -> bool:
	return (
		absf(ground_pos.x) <= MAX_COORDINATE
		and absf(ground_pos.y) <= MAX_COORDINATE
		and heading >= 0.0
		and heading <= 360.0
		and speed >= 0.0
		and speed <= MAX_SPEED
		and band_transition >= 0.0
		and band_transition <= 1.0
		and hp >= 0.0
		and hp <= MAX_HP
	)
