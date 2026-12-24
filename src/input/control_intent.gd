# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One physics tick of player (or AI / replay) intent: the only thing gameplay reads from input.
##
## Contract (docs/03-architecture.md §4.1): produced once per physics tick by the active
## `InputSource`; consumed by FlightModel, weapons and abilities. Gameplay never reads devices.
## Invariants after `sanitize()`: steer components and pitch in [-1, 1], altitude_request and
## roll in {-1, 0, +1}.
class_name ControlIntent
extends RefCounted

## Serialized record layout used by replays: [steer_x, steer_y, buttons_bitmask, altitude_request, pitch].
const RECORD_SIZE: int = 5
## Records written before M8-10 have no pitch.
const OLD_RECORD_SIZE: int = 4
const BIT_FIRE_PRIMARY: int = 1
const BIT_FIRE_SECONDARY: int = 2
const BIT_SPECIAL: int = 4
const BIT_LOOP: int = 8
const BIT_ROLL_LEFT: int = 16
const BIT_ROLL_RIGHT: int = 32

## x: turn (-1 = full left .. +1 = full right), y: throttle delta (-1 = slow down .. +1 = speed up).
var steer: Vector2 = Vector2.ZERO
## Elevator stick: +1 = pulled back (climb) .. -1 = pushed forward (dive), 0 = hold the height.
var pitch: float = 0.0
## Starts a loop. Edge-triggered: set only on the tick the request is made.
var loop: bool = false
## Starts a barrel roll to the left (-1) or right (+1). Edge-triggered like `loop`.
var roll: int = 0
var fire_primary: bool = false
var fire_secondary: bool = false
## One whole band down (-1) or up (+1), used by AI pilots; ignored while `pitch` is not 0.
## Edge-triggered: set only on the tick the request is made.
var altitude_request: int = 0
## Role ability (recon camera / flares / bomb release).
var special: bool = false


## Neutral intent (no input), the value used when no source is active.
static func neutral() -> ControlIntent:
	return ControlIntent.new()


## Clamps all fields into their contract ranges (NaN steer becomes 0) and returns self.
func sanitize() -> ControlIntent:
	steer = Vector2(_clamp_axis(steer.x), _clamp_axis(steer.y))
	pitch = _clamp_axis(pitch)
	altitude_request = signi(altitude_request)
	roll = signi(roll)
	return self


func copy() -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.steer = steer
	c.pitch = pitch
	c.loop = loop
	c.roll = roll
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
		and pitch == other.pitch
		and loop == other.loop
		and roll == other.roll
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
	if loop:
		buttons |= BIT_LOOP
	if roll < 0:
		buttons |= BIT_ROLL_LEFT
	elif roll > 0:
		buttons |= BIT_ROLL_RIGHT
	return [steer.x, steer.y, buttons, altitude_request, pitch]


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
	c.loop = (buttons & BIT_LOOP) != 0
	c.roll = int((buttons & BIT_ROLL_RIGHT) != 0) - int((buttons & BIT_ROLL_LEFT) != 0)
	c.altitude_request = alt
	if record.size() == RECORD_SIZE:
		c.pitch = record[4]
	return c.sanitize()


## True if `record` has the layout written by `to_record()`: four or five numbers, the third and
## fourth integral (int or integral float, as produced by a JSON round trip).
static func is_valid_record(record: Array) -> bool:
	if record.size() != RECORD_SIZE and record.size() != OLD_RECORD_SIZE:
		return false
	for i: int in record.size():
		if typeof(record[i]) != TYPE_FLOAT and typeof(record[i]) != TYPE_INT:
			return false
	for i: int in [2, 3]:
		var v: float = record[i]
		if v != floorf(v):
			return false
	return true


func _to_string() -> String:
	return (
		"ControlIntent(steer=%s, pitch=%s, loop=%s, roll=%d, fire=%s/%s, alt=%d, special=%s)"
		% [steer, pitch, loop, roll, fire_primary, fire_secondary, altitude_request, special]
	)


static func _clamp_axis(v: float) -> float:
	if is_nan(v):
		return 0.0
	return clampf(v, -1.0, 1.0)
