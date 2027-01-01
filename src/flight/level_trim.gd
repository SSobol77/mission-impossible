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
const CLIMB_FROM: Vector2 = Vector2(400.0, 900.0)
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
## The same share when the climb is so steep that the aircraft would otherwise lose its climbing speed (M8-101): about
## as much as a pilot takes who pushes firmly. It begins when the speed at the end of that push, as a multiple of the
## climbing speed, would fall between these two.
const STEEP_EASE: float = 0.45
const STEEP_END: Vector2 = Vector2(1.0, 1.2)
## Speed, as a multiple of the stalling one, that a held pull needs to lead over the top, for a level path and per rad
## of climb; a jet, which gains no thrust when it is slow, needs JET_MORE. Below it the pull becomes the steepest climb
## that lasts, within this WIDTH. PULL_CLIMB = climb angles (rad) between which this begins, so that a slow aircraft
## can still turn; beyond the second of PULL_OVER the nose falls over the top anyway.
const PULL_LEVEL: float = 1.65
const PULL_SLOPE: float = 0.62
const JET_MORE: float = 0.15
const PULL_WIDTH: float = 0.08
const PULL_CLIMB: Vector2 = Vector2(0.07, 0.24)
const PULL_OVER: Vector2 = Vector2(1.2, 1.4)
const PULL_UPRIGHT: float = 0.2
## Ailerons per lean of the wings that keep a steep climb and a loop straight while the ailerons are free, the most of
## them, how steep the nose has to point (sine), and the leans (sine) beyond which the pilot wants a turn: only in a
## dive and on the back, because a steep climb on the side ends in a stall.
const STRAIGHT_GAIN: float = 1.6
const STRAIGHT_MOST: float = 0.45
## Share of a held pull that is given up while they work at their most: at the critical angle an aileron stalls its
## wing.
const STRAIGHT_RELIEF: float = 0.6
const STRAIGHT_NOSE: Vector2 = Vector2(0.12, 0.3)
const STRAIGHT_LEAN: Vector2 = Vector2(0.7, 0.9)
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
static func lift(path: float, upright: float, speed: float, roll: RollPath, climb: Vector4, high_up: float) -> float:
	var level: float = cos(path)
	var bank: float = upright / maxf(level, 0.05)
	var near: Vector2 = PATH * (lerpf(1.0, CLIMB_PATH, maxf(high_up, climb.y)) if path > 0.0 else 1.0)
	var wrong: float = path * (1.0 - smoothstep(near.x, near.y, absf(path)))
	if path > 0.0:
		var steep: float = path - maxf(climb.x, near.y * 1.05)
		var share: float = lerpf(maxf(high_up, climb.y) * CLIMB_EASE, STEEP_EASE, _urgency(steep, path, speed, climb))
		wrong = maxf(wrong, minf(steep, share * AirframeSizing.GRAVITY / (GAIN * maxf(speed, 1.0))))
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


## How much the nose has to go down at once, 0 .. 1: the time that takes and the weight meanwhile tell the speed that
## will be left.
static func _urgency(steep: float, path: float, speed: float, climb: Vector4) -> float:
	if steep <= 0.0:
		return 0.0
	var seconds: float = steep * speed / (STEEP_EASE * AirframeSizing.GRAVITY)
	var slower: float = AirframeSizing.GRAVITY * maxf(sin(path) - climb.z, 0.0) * 0.5 * seconds
	return smoothstep(STEEP_END.y, STEEP_END.x, (speed - slower) / climb.w)


## Steepest climb (rad) that lasts: thrust beyond the drag carries the weight, and speed beyond the climbing speed may
## be given for height. `push` = (thrust - drag) / weight, `speed` and `best`, the climbing speed, in m/s.
## y = how much that counts near the ground: only for an aircraft that has become slow, a quick one may zoom.
## z, w = `push` and `best`.
static func lasting_climb(push: float, speed: float, best: float) -> Vector4:
	var share: float = speed / best
	return Vector4(push + CLIMB_GAIN * (share - 1.0), smoothstep(CLIMB_SLOW.y, CLIMB_SLOW.x, share), push, best)


## Share of a held pull that the aircraft can follow (M8-101): 1 = it can go over the top or turn, 0 = it would only
## lose its speed and fall aside. `speed` as a multiple of the stalling one, `path` in rad, `up` = part of the vertical
## along the axis up of the body: on its back the aircraft is over the top already.
static func pull(speed: float, path: float, up: float, is_jet: bool) -> float:
	var needed: float = PULL_LEVEL + (JET_MORE if is_jet else 0.0) - PULL_SLOPE * path
	var weak: float = smoothstep(needed + PULL_WIDTH, needed - PULL_WIDTH, speed)
	weak *= smoothstep(PULL_CLIMB.x, PULL_CLIMB.y, path) * (1.0 - smoothstep(PULL_OVER.x, PULL_OVER.y, path))
	weak *= smoothstep(0.0, PULL_UPRIGHT, up)
	return 1.0 - weak


## Ailerons (share, + = to the right) that keep a steep climb, a dive and a loop straight while the pilot leaves them
## alone. `basis` = axes of the body (right, up, back).
static func straight(basis: Basis) -> float:
	var lean: float = basis.x.y
	var works: float = smoothstep(STRAIGHT_NOSE.x, STRAIGHT_NOSE.y, absf(basis.z.y))
	if basis.z.y > 0.0 or basis.y.y < 0.0:
		works *= 1.0 - smoothstep(STRAIGHT_LEAN.x, STRAIGHT_LEAN.y, absf(lean))
	# On its back the wings lean the other way round.
	var side: float = clampf(basis.y.y * 3.0, -1.0, 1.0)
	return clampf(lean * STRAIGHT_GAIN * side, -STRAIGHT_MOST, STRAIGHT_MOST) * works


## Share of the pull that is left while `ailerons` of `straight()` bring the wings back.
static func eased(ailerons: float) -> float:
	return 1.0 - STRAIGHT_RELIEF * absf(ailerons) / STRAIGHT_MOST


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
