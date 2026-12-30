# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name LevelTrim
extends RefCounted
## What a pilot with a running engine does while nobody pulls, pushes or presses a pedal: the lift that the trim carries
## (M8-92, docs/17-flight-physics.md §4.2), which SegmentDynamics turns into elevator, and the rudder (M8-94, §4.4).

## Pull that leaves the trim behind (the end of the way of a key), and power from which it works. A push starts from
## it, so that a light one works at any speed.
const STICK: float = 0.5
const POWER: float = 0.12
## Climb angles (rad): up to the first the path is brought level, beyond the second it stays as it is. 1/s of that.
const PATH: Vector2 = Vector2(0.09, 0.18)
const GAIN: float = 0.5
## The long climb (M8-100, §4.5): between these heights (m) the paths that are brought level shrink to this share of
## PATH, because an aircraft climbs at a few degrees there.
const CLIMB_FROM: Vector2 = Vector2(700.0, 1500.0)
const CLIMB_PATH: float = 0.08
## Climbing speed between the stalling (0) and the cruising speed (1), and climb angle (rad) that the trim allows
## beyond the lasting one for each multiple of that speed above it.
const CLIMB_SPEED: float = 0.85
const CLIMB_GAIN: float = 0.6
## Speeds, as multiples of the climbing speed, at which a climb near the ground is too slow entirely, and begins to be
## so.
const CLIMB_SLOW: Vector2 = Vector2(0.9, 1.1)
## Most lift, as a share of the weight, that is taken away to end a climb that is too steep: the nose sinks gently.
const CLIMB_EASE: float = 0.085
## Ailerons per bank (1/rad) that keep the wings level in that climb, the most of them, the banks (rad) between which
## the pilot wants to fly a turn, and the climb angles (rad) between which this begins.
const WINGS_GAIN: float = 0.6
const WINGS_MOST: float = 0.12
const WINGS_BANK: Vector2 = Vector2(0.3, 0.5)
const WINGS_PATH: Vector2 = Vector2(0.01, 0.05)
## Cosine of the bank with no and with all of the lift that a level path needs.
const BANK: Vector2 = Vector2(0.5, 0.8)
## Cosine of the bank from which the trim begins to carry the aircraft on its back, and where it does so entirely.
const BACK: Vector2 = Vector2(-0.2, -0.7)
## Most angle of attack of the trim, as a share of the critical one.
const ANGLE: float = 0.6
## Rudder per slip angle (1/rad) and per wrong yaw rate (s) while the pedals are free (M8-94).
const SLIP_GAIN: float = 2.0
const YAW_GAIN: float = 11.0


## Acceleration (m/s²) along the axis up of the body. `path` = climb angle (rad), `upright` = share of the weight that
## acts against the lift. `climb` = `lasting_climb`, `high_up` = how much the rules of the long climb count
## (0 .. 1).
static func lift(path: float, upright: float, speed: float, roll: RollPath, climb: Vector2, high_up: float) -> float:
	var level: float = cos(path)
	var bank: float = upright / maxf(level, 0.05)
	var near: Vector2 = PATH * (lerpf(1.0, CLIMB_PATH, high_up) if path > 0.0 else 1.0)
	var wrong: float = path * (1.0 - smoothstep(near.x, near.y, absf(path)))
	if path > 0.0:
		var ease: float = maxf(high_up, climb.y) * CLIMB_EASE * AirframeSizing.GRAVITY / (GAIN * maxf(speed, 1.0))
		wrong = maxf(wrong, minf(path - maxf(climb.x, near.y * 1.05), ease))
	if roll.left > 0.0:
		# Out of a roll back to the climb angle from which it began.
		wrong = lerpf(wrong, path - roll.climb(), minf(roll.left, 1.0))
	var gain: float = lerpf(GAIN, RollPath.OUT_GAIN, minf(roll.left, 1.0))
	var weight: float = AirframeSizing.GRAVITY
	var straight: float = (level * weight - wrong * gain * speed) / maxf(upright, BANK.x)
	# On its back the aircraft needs the lift the other way round.
	var carried: float = level * weight * smoothstep(BACK.y, BACK.x, bank)
	carried += upright * weight * smoothstep(BACK.x, BACK.y, bank)
	return lerpf(carried, straight, smoothstep(BANK.x, BANK.y, bank))


## How much the rules of the long climb count at this height, 0 .. 1.
static func high(height: float) -> float:
	return smoothstep(CLIMB_FROM.x, CLIMB_FROM.y, height)


## Steepest climb (rad) that lasts: thrust beyond the drag carries the weight, and speed beyond the climbing speed may
## be given for height. `push` = (thrust - drag) / weight, `speed` as a multiple of the climbing speed.
## y = how much that counts near the ground: only for an aircraft that has become slow, a quick one may zoom.
static func lasting_climb(push: float, speed: float) -> Vector2:
	return Vector2(push + CLIMB_GAIN * (speed - 1.0), smoothstep(CLIMB_SLOW.y, CLIMB_SLOW.x, speed))


## Ailerons (share, + = to the right) of a long climb with the hands off: without them the torque of the engine tips the
## aircraft over within a minute. High up (`high_up`, as in `lift`) level flight needs them too. `bank` and `path` in
## rad.
static func wings(bank: float, path: float, high_up: float) -> float:
	var works: float = maxf(smoothstep(WINGS_PATH.x, WINGS_PATH.y, path), high_up)
	works *= 1.0 - smoothstep(WINGS_BANK.x, WINGS_BANK.y, absf(bank))
	return clampf(-bank * WINGS_GAIN, -WINGS_MOST, WINGS_MOST) * works


## Rudder (share, + = nose to the right) of a pilot whose feet follow the aircraft: the nose points along the path in
## rolls and turns and does not swing after them. `lean` = part of the vertical along the axis to the right of the body.
static func feet(rates: Vector3, slip: float, attack: float, lean: float, speed: float) -> float:
	var wanted: float = rates.z * tan(clampf(attack, -0.5, 0.5)) + AirframeSizing.GRAVITY * lean / maxf(speed, 10.0)
	return clampf(slip * SLIP_GAIN + (rates.y - wanted) * YAW_GAIN, -1.0, 1.0)
