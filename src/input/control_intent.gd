# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One physics tick of player (or AI / replay) intent: the only thing gameplay reads from input.
##
## Contract (docs/03-architecture.md §4.1): produced once per physics tick by the active
## `InputSource`; consumed by FlightModel, weapons and abilities. Gameplay never reads devices.
## Invariants after `sanitize()`: steer components and pitch in [-1, 1], altitude_request in
## {-1, 0, +1}.
class_name ControlIntent
extends RefCounted

## Serialized record layout used by replays: [steer_x, steer_y, buttons_bitmask, altitude_request, pitch, yaw], and the
## trim after that when the pilot flies entirely by hand.
const RECORD_SIZE: int = 6
const TRIM_RECORD_SIZE: int = 7
## Records written before M8-10 have no pitch, those before M8-78 no yaw.
const OLD_RECORD_SIZE: int = 4
const BIT_FIRE_PRIMARY: int = 1
const BIT_FIRE_SECONDARY: int = 2
const BIT_SPECIAL: int = 4
## 8, 16 and 32 were the loop and the barrel rolls of old replays.
const BIT_MANUAL: int = 64
const BIT_NEXT_TARGET: int = 128
const BIT_BY_HAND: int = 256
const BIT_ENGINE: int = 512
const BIT_AUTOPILOT: int = 1024
## Entirely by hand the end of the way of key, mouse, gamepad and joystick pulls the stick this far (M8-86): none of
## them pushes back as a real stick does, which tells a pilot by its force where the wing gives up. A loop from the top
## speed stays below the stall, a pull at cruising speed does not. The pedals open the rest of the way, for a snap roll
## and a spin.
const PULL_BY_HAND: float = 0.5

## x: turn, without `assist` the ailerons (-1 = full left .. +1 = full right),
## y: throttle delta (-1 = slow down .. +1 = speed up).
var steer: Vector2 = Vector2.ZERO
## Elevator stick: +1 = pulled back (climb) .. -1 = pushed forward (dive), 0 = hold the height.
## Without `assist` this is the elevator itself.
var pitch: float = 0.0
## Rudder: -1 = nose to the left .. +1 = to the right. Only aircraft with a pilot have one.
var yaw: float = 0.0
## The flight assistant flies the turns and climbs that the stick asks for; off = the pilot has the controls (M8-78).
var assist: bool = true
## Without `assist`: nothing is trimmed or coordinated for the pilot either (level "Simulation", M8-83). Only
## `SegmentDynamics` knows the difference.
var by_hand: bool = false
## Trim wheel of the elevator, used with `by_hand`: +1 = nose up.
var trim: float = 0.0
## Aim at the next target. Edge-triggered: set only on the tick the request is made.
var next_target: bool = false
## Turns the switch of the engines (M8-86). Edge-triggered like `next_target`; only the segment physics has one.
var engine_switch: bool = false
## The autopilot flies as long as this is set (M8-89); it takes over course, height and speed when it is set first. Only
## the segment physics has one.
var autopilot: bool = false
var fire_primary: bool = false
var fire_secondary: bool = false
## One whole band down (-1) or up (+1), used by AI pilots; ignored while `pitch` is not 0.
## Edge-triggered: set only on the tick the request is made.
var altitude_request: int = 0
## Role ability (recon camera / flares / bomb release).
var special: bool = false


## Way of the stick for this pull of the device (1 = the end of its way) and these pedals.
static func pull_by_hand(pull: float, pedals: float) -> float:
	return pull * lerpf(PULL_BY_HAND, 1.0, minf(absf(pedals) * 2.0, 1.0)) if pull > 0.0 else pull


## Neutral intent (no input), the value used when no source is active.
static func neutral() -> ControlIntent:
	return ControlIntent.new()


## Clamps all fields into their contract ranges (NaN steer becomes 0) and returns self.
func sanitize() -> ControlIntent:
	steer = Vector2(_clamp_axis(steer.x), _clamp_axis(steer.y))
	pitch = _clamp_axis(pitch)
	altitude_request = signi(altitude_request)
	yaw = _clamp_axis(yaw)
	trim = _clamp_axis(trim)
	return self


func copy() -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.steer = steer
	c.pitch = pitch
	c.yaw = yaw
	c.assist = assist
	c.by_hand = by_hand
	c.trim = trim
	c.next_target = next_target
	c.engine_switch = engine_switch
	c.autopilot = autopilot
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
		and yaw == other.yaw
		and assist == other.assist
		and by_hand == other.by_hand
		and trim == other.trim
		and next_target == other.next_target
		and engine_switch == other.engine_switch
		and autopilot == other.autopilot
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
	if not assist:
		buttons |= BIT_MANUAL
	if next_target:
		buttons |= BIT_NEXT_TARGET
	if engine_switch:
		buttons |= BIT_ENGINE
	if autopilot:
		buttons |= BIT_AUTOPILOT
	if by_hand:
		return [steer.x, steer.y, buttons | BIT_BY_HAND, altitude_request, pitch, yaw, trim]
	return [steer.x, steer.y, buttons, altitude_request, pitch, yaw]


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
	c.assist = (buttons & BIT_MANUAL) == 0
	c.next_target = (buttons & BIT_NEXT_TARGET) != 0
	c.engine_switch = (buttons & BIT_ENGINE) != 0
	c.autopilot = (buttons & BIT_AUTOPILOT) != 0
	c.altitude_request = alt
	if record.size() > OLD_RECORD_SIZE:
		c.pitch = record[4]
	if record.size() >= RECORD_SIZE:
		c.yaw = record[5]
	c.by_hand = (buttons & BIT_BY_HAND) != 0
	if record.size() == TRIM_RECORD_SIZE:
		c.trim = record[6]
	return c.sanitize()


## True if `record` has the layout written by `to_record()`: four to seven numbers, the third and
## fourth integral (int or integral float, as produced by a JSON round trip).
static func is_valid_record(record: Array) -> bool:
	if record.size() < OLD_RECORD_SIZE or record.size() > TRIM_RECORD_SIZE:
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
		"ControlIntent(steer=%s, pitch=%s, yaw=%s, assist=%s, fire=%s/%s, alt=%d, special=%s)"
		% [steer, pitch, yaw, assist, fire_primary, fire_secondary, altitude_request, special]
	)


static func _clamp_axis(v: float) -> float:
	if is_nan(v):
		return 0.0
	return clampf(v, -1.0, 1.0)
