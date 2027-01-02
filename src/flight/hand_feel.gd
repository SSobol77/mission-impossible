# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name HandFeel
extends RefCounted
## What the hand of a pilot feels and a key does not tell (M8-105, docs/17-flight-physics.md §4.8). Two rules for the
## elevator while the pilot moves the stick and leaves the pedals alone:
##
##   edge    a held pull stops short of the critical angle. Without it the wing stalls, the nose drops, the flow comes
##           back and the nose jumps up again, about once a second, with the shake of the stall every time
##   answer  a push lowers the nose at once. The elevator that holds an attitude (`AttitudeHold`) can stand further
##           down than the one of a light push: the nose rose first and the push did nothing. And a pull never lets
##           the nose sink below the edge: the help of `LevelTrim.pull` took so much of it that the nose nodded
##
## The pedals take both away: a snap roll and a spin are still flown with stick and pedals.

## Angle of attack that a pull or a push reaches, as a share of the critical one, and turn rate per angle missing to
## it, 1/s.
const EDGE: float = 0.84
const EDGE_GAIN: float = 3.0
## Turn rate (rad/s) at which a full push lowers the nose at least (a light one much slower), and the angles of attack
## (shares of the critical one) between which that ends.
const ANSWER: float = 0.5
## Turn rate (rad/s) at which a full pull raises it at least.
const PULL_ANSWER: float = 0.07
const ANSWER_ENDS: Vector2 = Vector2(0.35, 0.6)
## Way of the stick from which the edge counts entirely.
const TOUCH: float = 0.1


## The elevator (rad, + = nose down) in place of `along`, the one of the stick.
## `stick` = pull (+) or push (-), `strain` = angle of attack as a share of the critical one, `critical` in rad,
## `bend` = turn rate of the path and `level` = the one that keeps the nose where it is, both around the axis to the
## right (rad/s). `holds` = elevator that leads to the turn rate 0, `per_rate` = elevator (rad) per rad/s more,
## `vigor` = `Vigor.forces`, by which the nose answers faster.
static func elevator(
	along: float,
	stick: float,
	strain: float,
	critical: float,
	bend: float,
	level: float,
	holds: float,
	per_rate: float,
	vigor: float = 1.0
) -> float:
	var sure: float = smoothstep(0.0, TOUCH, absf(stick))
	if stick < 0.0:
		var rate: float = level + stick * absf(stick) * ANSWER * vigor
		var answer: float = holds + rate * per_rate
		along = lerpf(along, maxf(along, answer), sure * (1.0 - smoothstep(ANSWER_ENDS.x, ANSWER_ENDS.y, -strain)))
	else:
		along = lerpf(along, minf(along, holds + (level + stick * PULL_ANSWER * vigor) * per_rate), sure)
	var side: float = signf(stick)
	var edge: float = holds + (bend + (side * EDGE - strain) * critical * EDGE_GAIN) * per_rate
	return lerpf(along, maxf(along, edge) if stick > 0.0 else minf(along, edge), sure)


## Angle of attack (rad, from zero lift) that an assisted stick asks for; 0 = trimmed flight at `rest`.
static func angle_of_stick(stick: float, rest: float, critical: float) -> float:
	if stick < 0.0:
		return lerpf(rest, critical * SegmentDynamics.PUSH_ANGLE, -stick)
	var edge: float = maxf(critical * SegmentDynamics.EDGE_ANGLE, rest)
	return lerpf(rest, edge, minf(stick / SegmentDynamics.BUFFET_STICK, 1.0))


## Way of the stick behind the edge of the buffet, 0 .. 1.
static func over(stick: float) -> float:
	return clampf((stick - SegmentDynamics.BUFFET_STICK) / (1.0 - SegmentDynamics.BUFFET_STICK), 0.0, 1.0)
