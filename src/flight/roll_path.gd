# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name RollPath
extends RefCounted
## The way of an aircraft that rolls with the ailerons alone (M8-93, docs/17-flight-physics.md §4.3): remembers the
## direction of the path before the roll and tells which acceleration keeps the aircraft on it. It knows no forces;
## SegmentDynamics turns the answer into elevator and rudder. It is no part of a snapshot: both sides of a duel see the
## same stick, and a lost way only means that a roll sinks a little more.

## Roll rate, as a share of the highest, from which this works, and the pull or push that ends it.
const SHARE: Vector2 = Vector2(0.15, 0.4)
const STICK: float = 0.1
## Correction of the path (1/s), and the weight carried beyond a bank of 60 degrees: on edge the wing carries nothing,
## so it has to carry more before and after.
const GAIN: float = 2.0
const WEIGHT: float = 1.6
## Before the aircraft is on its back the path aims higher: share of the sink of a whole roll, and the most of it, rad.
const RISE: Vector2 = Vector2(0.25, 0.26)
## Cosine of the bank at which all of the rise counts, and at which it begins: a small bank does not raise the nose.
const RISE_BANK: Vector2 = Vector2(0.65, 0.96)
## Time by which the elevator looks ahead (s), its answer to the angle of attack and to the pitch rate, and the most
## angle of attack as a share of the critical one.
const LEAD_S: float = 0.12
const ANGLE_GAIN: float = 0.3
const RATE_GAIN: float = 2.4
const ANGLE: float = 0.85
## The same for the way back afterwards, 1/s.
const OUT_GAIN: float = 1.1
## Time for the way back to the old path after the roll (s).
const OUT_S: float = 3.0
## Cosine of the bank beyond which the roll counts as over the top, and at which the next one begins.
const OVER: Vector2 = Vector2(-0.95, 0.95)

## How much the aircraft is rolling, 0 .. 1.
var share: float = 0.0
## Time in which the trim still leads back to the old path (s).
var left: float = 0.0
## Direction of the path before the present roll.
var _way: Vector3 = Vector3.ZERO
var _is_over: bool = false


func reset() -> void:
	share = 0.0
	left = 0.0
	_way = Vector3.ZERO
	_is_over = false


## Once per tick, before the elevator is set. `rate` = roll rate as a share of the highest, `pull` = stick along,
## `upright` = cosine between the axis up of the body and the vertical. A pull or push leads the path elsewhere: then
## the way follows it.
func follow(air: Vector3, upright: float, rate: float, pull: float, delta: float) -> void:
	share = smoothstep(SHARE.x, SHARE.y, absf(rate))
	left = maxf(left - delta, 0.0)
	if absf(pull) > STICK or share <= 0.0 and left <= 0.0 or _way == Vector3.ZERO:
		_way = air / maxf(air.length(), 1.0)
		left = 0.0
		_is_over = false
	elif share > 0.0:
		left = OUT_S
		_is_over = upright < (OVER.y if _is_over else OVER.x)


## Climb angle before the roll, rad.
func climb() -> float:
	return asin(clampf(_way.y, -1.0, 1.0))


## Acceleration (m/s²) that the wing has to give, as far as it points there. `roll` = roll rate, rad/s.
func pull(air: Vector3, upright: float, roll: float, speed: float) -> Vector3:
	var steep: float = 1.0 - smoothstep(0.5, 0.87, upright)
	var way: Vector3 = _way
	if not _is_over:
		var sink: float = RISE.x * AirframeSizing.GRAVITY * TAU / maxf(absf(roll), 0.3) / maxf(speed, 5.0)
		sink = (
			minf(sink, RISE.y)
			* (1.0 - smoothstep(RISE_BANK.x, RISE_BANK.y, upright))
			* smoothstep(OVER.x, 0.2, upright)
		)
		way = (way + Vector3.UP * sink).normalized()
	var weight: float = AirframeSizing.GRAVITY * lerpf(1.0, WEIGHT, steep)
	return Vector3.UP * weight + (way - air / maxf(air.length(), 1.0)) * speed * GAIN
