# SPDX-License-Identifier: GPL-2.0-only
## One physics tick of player (or AI / replay) intent: the only thing gameplay reads from input.
##
## Contract (docs/03-architecture.md §4.1): produced once per physics tick by the active
## `InputSource`; consumed by FlightModel, weapons and abilities. Gameplay never reads devices.
## Invariants after `sanitize()`: steer components in [-1, 1], altitude_request in {-1, 0, +1}.
class_name ControlIntent
extends RefCounted

## Serialized record layout used by replays: [steer_x, steer_y, buttons_bitmask, altitude_request].
const RECORD_SIZE: int = 4
const BIT_FIRE_PRIMARY: int = 1
const BIT_FIRE_SECONDARY: int = 2
const BIT_SPECIAL: int = 4

## x: turn (-1 = full left .. +1 = full right), y: throttle delta (-1 = slow down .. +1 = speed up).
var steer: Vector2 = Vector2.ZERO
var fire_primary: bool = false
var fire_secondary: bool = false
## -1 down, 0 none, +1 up. Edge-triggered: set only on the tick the request is made.
var altitude_request: int = 0
## Role ability (recon camera / flares / bomb release).
var special: bool = false


## Neutral intent (no input), the value used when no source is active.
static func neutral() -> ControlIntent:
	return ControlIntent.new()


## Clamps all fields into their contract ranges (NaN steer becomes 0) and returns self.
func sanitize() -> ControlIntent:
	steer = Vector2(_clamp_axis(steer.x), _clamp_axis(steer.y))
	altitude_request = signi(altitude_request)
	return self


func copy() -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.steer = steer
	c.fire_primary = fire_primary
	c.fire_secondary = fire_secondary
	c.altitude_request = altitude_request
	c.special = special
	return c


## Exact field-wise equality (replays must reproduce intents bit-for-bit).
func equals(other: ControlIntent) -> bool:
	return (
		other != null
		and steer == other.steer
		and fire_primary == other.fire_primary
		and fire_secondary == other.fire_secondary
		and altitude_request == other.altitude_request
		and special == other.special
	)


## Compact record for replay files: see `RECORD_SIZE`.
func to_record() -> Array:
	var buttons: int = 0
	if fire_primary:
		buttons |= BIT_FIRE_PRIMARY
	if fire_secondary:
		buttons |= BIT_FIRE_SECONDARY
	if special:
		buttons |= BIT_SPECIAL
	return [steer.x, steer.y, buttons, altitude_request]


## Inverse of `to_record()`. A malformed record (see `is_valid_record`) yields a neutral intent,
## so a corrupt replay degrades to "no input" instead of crashing.
static func from_record(record: Array) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	if not is_valid_record(record):
		return c
	var sx: float = record[0]
	var sy: float = record[1]
	# JSON decodes every number as float, so integer fields accept integral floats too.
	var buttons_num: float = record[2]
	var alt_num: float = record[3]
	var buttons: int = roundi(buttons_num)
	var alt: int = roundi(alt_num)
	c.steer = Vector2(sx, sy)
	c.fire_primary = (buttons & BIT_FIRE_PRIMARY) != 0
	c.fire_secondary = (buttons & BIT_FIRE_SECONDARY) != 0
	c.special = (buttons & BIT_SPECIAL) != 0
	c.altitude_request = alt
	return c.sanitize()


## True if `record` has the layout written by `to_record()`: four numbers, the last two integral
## (int or integral float, as produced by a JSON round trip).
static func is_valid_record(record: Array) -> bool:
	if record.size() != RECORD_SIZE:
		return false
	for i: int in RECORD_SIZE:
		if typeof(record[i]) != TYPE_FLOAT and typeof(record[i]) != TYPE_INT:
			return false
	for i: int in [2, 3]:
		var v: float = record[i]
		if v != floorf(v):
			return false
	return true


func _to_string() -> String:
	return (
		"ControlIntent(steer=%s, fire=%s/%s, alt=%d, special=%s)"
		% [steer, fire_primary, fire_secondary, altitude_request, special]
	)


static func _clamp_axis(v: float) -> float:
	if is_nan(v):
		return 0.0
	return clampf(v, -1.0, 1.0)
