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
## acts against the lift.
static func lift(path: float, upright: float, speed: float, roll: RollPath) -> float:
	var level: float = cos(path)
	var bank: float = upright / maxf(level, 0.05)
	var wrong: float = path * (1.0 - smoothstep(PATH.x, PATH.y, absf(path)))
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


## Rudder (share, + = nose to the right) of a pilot whose feet follow the aircraft: the nose points along the path in
## rolls and turns and does not swing after them. `lean` = part of the vertical along the axis to the right of the body.
static func feet(rates: Vector3, slip: float, attack: float, lean: float, speed: float) -> float:
	var wanted: float = rates.z * tan(clampf(attack, -0.5, 0.5)) + AirframeSizing.GRAVITY * lean / maxf(speed, 10.0)
	return clampf(slip * SLIP_GAIN + (rates.y - wanted) * YAW_GAIN, -1.0, 1.0)
