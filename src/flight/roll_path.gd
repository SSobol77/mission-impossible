# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name RollPath
extends RefCounted
## A roll with the ailerons alone (M8-93, M8-95, docs/17-flight-physics.md §4.3): the aircraft turns around its
## own axis. Remembers where the nose pointed before the roll and tells the turn rates that keep it there. The path
## may sink meanwhile; nothing pulls the aircraft back to its old course. It knows no forces; SegmentDynamics turns the
## answer into elevator and rudder. It is no part of a snapshot: both sides of a duel see the same stick, and a lost
## direction only means that the nose moves a little.

## Roll rate, as a share of the highest, from which this works, and the pull or push that ends it.
const SHARE: Vector2 = Vector2(0.15, 0.4)
const STICK: float = 0.1
## Turn rate per angle that the nose is off (1/s), and per turn rate that is missing (1/s).
const NOSE_GAIN: float = 1.5
const RATE_GAIN: float = 12.0
## Most angle between the path and the nose above it, as a share of the travel of the rudder: on its side the aircraft
## has nothing else to hold the nose up.
const ABOVE: float = 0.9
## Most angle of attack in the roll, as a share of the critical one, and turn rate per angle beyond it (1/s).
const ANGLE: float = 0.85
const ANGLE_GAIN: float = 3.0
## Time for the way back to the old climb angle after the roll (s), and how hard, 1/s.
const OUT_S: float = 3.0
const OUT_GAIN: float = 1.0

## How much the aircraft is rolling around its axis, 0 .. 1.
var share: float = 0.0
## Time in which the trim still leads back to the old climb angle (s).
var left: float = 0.0
## Direction of the nose and climb angle (rad) before the present roll.
var _nose: Vector3 = Vector3.ZERO
var _climb: float = 0.0


func reset() -> void:
	share = 0.0
	left = 0.0
	_nose = Vector3.ZERO
	_climb = 0.0


## Once per tick, before the elevator is set. `rate` = roll rate as a share of the highest, `pull` = stick along. A pull
## or push leads the aircraft elsewhere: then the remembered direction follows it.
func follow(air: Vector3, nose: Vector3, rate: float, pull: float, delta: float) -> void:
	share = smoothstep(SHARE.x, SHARE.y, absf(rate))
	left = maxf(left - delta, 0.0)
	if absf(pull) > STICK or share <= 0.0 or _nose == Vector3.ZERO:
		_nose = nose
	if absf(pull) > STICK or share <= 0.0 and left <= 0.0:
		_climb = asin(clampf(air.y / maxf(air.length(), 1.0), -1.0, 1.0))
		left = 0.0
	elif share > 0.0:
		left = OUT_S


## Climb angle before the roll, rad.
func climb() -> float:
	return _climb


## Turn rates that keep the nose where it was: up (x) and to the left (y), rad/s. When the path sinks far
## below the nose, the nose follows it straight down; it never moves aside.
func turn(basis: Basis, air: Vector3, most: float) -> Vector2:
	var path: float = asin(clampf(air.y / maxf(air.length(), 1.0), -1.0, 1.0))
	var height: float = minf(asin(clampf(_nose.y, -1.0, 1.0)), path + most)
	var level: Vector2 = Vector2(_nose.x, _nose.z).normalized() * cos(height)
	var aim: Vector3 = Vector3(level.x, sin(height), level.y) * basis
	return Vector2(aim.y, -aim.x) * NOSE_GAIN


## Elevator (x) and rudder (y) for that. `moment` = what air and engine do now with the present `controls`, `tail` =
## dynamic pressure at the tail times its arm. The wing stays below its critical angle.
func hold(
	basis: Basis,
	air: Vector3,
	rates: Vector3,
	attack: float,
	moment: Vector3,
	controls: Vector3,
	tail: float,
	sizing: AirframeSizing
) -> Vector2:
	var wanted: Vector2 = turn(basis, air, sizing.rudder * ABOVE)
	var most: float = sizing.critical * ANGLE
	wanted.x += (clampf(attack, -most, most) - attack) * ANGLE_GAIN
	var missing: Vector3 = Vector3(wanted.x - rates.x, wanted.y - rates.y, 0.0) * RATE_GAIN * sizing.inertia
	missing += rates.cross(sizing.inertia * rates) - moment
	return Vector2(
		controls.y - missing.x / (tail * sizing.tail_lift * sizing.elevator),
		clampf(controls.z - missing.y / (tail * sizing.fin_lift * sizing.rudder), -1.0, 1.0)
	)
