# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name LevelTrim
extends RefCounted
## Lift that the trim of an aircraft with a running engine carries while nobody pulls or pushes (M8-92,
## docs/17-flight-physics.md §4.2). SegmentDynamics turns it into elevator.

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


## Acceleration (m/s²) along the axis up of the body. `path` = climb angle (rad), `upright` = share of the weight that
## acts against the lift.
static func lift(path: float, upright: float, speed: float, roll: RollPath) -> float:
	var level: float = cos(path)
	var bank: float = upright / maxf(level, 0.05)
	var wrong: float = path * (1.0 - smoothstep(PATH.x, PATH.y, absf(path)))
	if roll.left > 0.0:
		# Out of a roll back to the climb angle from which it began.
		wrong = lerpf(wrong, path - roll.climb(), minf(roll.left, 1.0))
	var weight: float = AirframeSizing.GRAVITY
	var straight: float = (level * weight - wrong * GAIN * speed) / maxf(upright, BANK.x)
	# On its back the aircraft needs the lift the other way round.
	var carried: float = level * weight * smoothstep(BACK.y, BACK.x, bank)
	carried += upright * weight * smoothstep(BACK.x, BACK.y, bank)
	return lerpf(carried, straight, smoothstep(BANK.x, BANK.y, bank))
