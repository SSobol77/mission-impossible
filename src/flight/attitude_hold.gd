# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What a pilot does with a running engine while stick and pedals are free (M8-103, docs/17-flight-physics.md §4.7): the
## aircraft stays in the attitude in which it was let go, without a swing and without a turn of its own. Owner's wish of
## 2027-01-01.
##
## The last movement is stopped first, then direction of the nose and bank are remembered and held:
##   nose    stays; only when the path is about level does it follow the speed, so that the height is kept, and
## only when
##           the climb is steeper than the engine can keep up does it sink, evenly
##   bank    stays and the aircraft turns with it; a small rest of a bank is taken away, so that the course is kept
##
## It answers with turn rates of the body; `SegmentDynamics` makes the moments for them with its three controls, within
## their travel and speed. It is no part of a snapshot: a restored flight remembers the attitude it has.
class_name AttitudeHold
extends RefCounted

## Angular acceleration per turn rate that is missing (1/s): this multiple of the root of what the control can
## change in a
## second, so that heavy aircraft with slow controls do not swing either, and its most.
const RATE_GAIN: float = 4.0
const MOST_RATE_GAIN: float = 12.0
## Turn rate per angle that is missing, as a share of it. A quarter does not swing.
const ANGLE_SHARE: float = 0.25
## The movement counts as stopped below this turn rate (rad/s), or after this time (s).
const CALM: float = 0.035
const STOP_S: float = 0.8
## Path (rad) that counts as level, and lean of the wings (sine) that counts as upright, when the stick is let go.
const LEVEL: float = 0.052
const UPRIGHT: float = 0.14
## Level flight: the nose goes to its place with this share of the way per second and at most so fast (rad/s); share of
## a climb or descent left over that it takes away.
const LEVEL_GAIN: float = 1.0
const LEVEL_RATE: float = 0.2
const LEVEL_PATH: float = 0.3
## A climb that does not last: turn rate of the nose per angle that it is too steep (1/s), and its most (rad/s).
const SINK_GAIN: float = 0.8
const SINK_RATE: float = 0.16
## Turn rate of the nose into the wind per slip angle, 1/s.
const SLIP_GAIN: float = 0.5
## Turn rate per angle of attack beyond the allowed one, 1/s.
const ATTACK_GAIN: float = 1.0
## Most lift of a turn with the stick free, in weights, and angle of attack as a share of the critical one.
const MOST_LOAD: float = 2.0
const MOST_ANGLE: float = 0.6
## An aileron at the critical angle stalls its own wing: from the first share of that angle on it moves less, at
## the second
## only by AILERON_LEFT.
const AILERON_ANGLE: Vector2 = Vector2(0.7, 0.95)
const AILERON_LEFT: float = 0.15
## Just after a pull the wing may stand steeper while the path comes up to the nose: share of the critical angle,
## and time
## (s) in which this ends.
const PULLED_ANGLE: float = 0.85
const PULLED_S: float = 2.0
## Change of the attitude with the trim wheel at its stop, rad.
const TRIM: float = 0.1

## A stick or key goes back to the middle over some ticks. It counts as let go from RETURN on, when it loses more than
## RETURN_STEP of its way in a tick and was further out than TOUCH; a stick that is held near the middle does not.
const RETURN: float = 0.25
const RETURN_STEP: float = 0.04
const TOUCH: float = 0.05

## Trim wheel, -1 .. 1, and climb of the path before ailerons and pedals were used, rad. A roll is no descent: who
## was level before it is level after it, however far the nose came down meanwhile.
var trim: float = 0.0
var before: float = INF

## Direction of the nose and of the axis up of the body that are held, and whether they are.
var _nose: Vector3 = Vector3.FORWARD
var _top: Vector3 = Vector3.UP
var _is_held: bool = false
var _is_level: bool = false
## The nose was above level flight when the stick was let go.
var _is_climb: bool = false
var _waited: float = 0.0
var _wheel: float = 0.0
## Way of the stick in the last tick and the furthest since it last moved outwards; the pilot has let go.
var _way: float = 0.0
var _furthest: float = 0.0
var _is_let_go: bool = false
var _pulled: float = 1.0
## Angular acceleration per missing turn rate, 1/s, for the axes of the body.
var _gain: Vector3 = Vector3.ONE


func release() -> void:
	_is_held = false
	_waited = 0.0
	_pulled = 1.0
	before = INF


## Once per tick: nobody holds stick or pedals any more.
func is_let_go(stick: Vector2, feet: float) -> bool:
	var way: float = maxf(maxf(absf(stick.x), absf(stick.y)), absf(feet))
	if way > _way:
		_is_let_go = false
		_furthest = way
	elif way < RETURN and way < _way * (1.0 - RETURN_STEP) and _furthest > TOUCH:
		_is_let_go = true
	_way = way
	return _is_let_go or is_zero_approx(way)


## Gains for controls that can add `change` (rad/s²) of angular acceleration in a second.
static func gain_for(change: Vector3) -> Vector3:
	var root: Vector3 = Vector3(sqrt(change.x), sqrt(change.y), sqrt(change.z))
	return (root * RATE_GAIN).min(Vector3.ONE * MOST_RATE_GAIN)


## How much of a pull is left, 1 .. 0, for the angle of attack that is allowed.
func pulled(delta: float) -> float:
	_pulled *= exp(-delta / PULLED_S)
	return _pulled


## Share of the travel of the ailerons at this angle of attack, as a share of the critical one.
static func ailerons(strain: float) -> float:
	return lerpf(1.0, AILERON_LEFT, smoothstep(AILERON_ANGLE.x, AILERON_ANGLE.y, strain))


## Turn rates of the body (rad/s) for this tick.
## `turn` = rate (rad/s, world, + = to the left) at which the lift turns the path, `slip` in rad, `attack` = angle of
## attack and its most (rad), `rest` = angle of the nose above the horizon in level flight now, `climb` = path and
## steepest path that lasts (rad), `gain` = `gain_for`.
func rates_for(
	basis: Basis,
	rates: Vector3,
	turn: float,
	slip: float,
	attack: Vector2,
	rest: float,
	climb: Vector2,
	gain: Vector3,
	delta: float
) -> Vector3:
	_gain = gain
	var along: Vector3 = Vector3.UP * turn - basis.y * (slip * SLIP_GAIN)
	var steady: Vector3 = along * basis
	if not _is_held:
		_waited += delta
		var moving: Vector3 = rates - steady
		if moving.length() > CALM and _waited < STOP_S:
			return steady
		_remember(basis, moving, rest)
	_lead(along, rest, climb, delta)
	var beyond: float = attack.x - clampf(attack.x, -attack.y, attack.y)
	if beyond != 0.0:
		_raise(-beyond * ATTACK_GAIN * delta * signf(basis.y.y + 0.001))
	var nose: Vector3 = _nose * basis
	var top: Vector3 = _top * basis
	return steady + Vector3(nose.y, -nose.x, atan2(-top.x, top.y)) * gain * ANGLE_SHARE


func _remember(basis: Basis, moving: Vector3, rest: float) -> void:
	_is_held = true
	# The body comes to rest this much further on.
	var way: Vector3 = moving / _gain
	var angle: float = way.length()
	var still: Basis = basis
	if angle > 1e-6:
		still = (basis * Basis(way.normalized(), angle)).orthonormalized()
	_nose = -still.z
	_top = still.y
	var above: float = asin(clampf(_nose.y, -1.0, 1.0)) - rest
	_is_level = minf(absf(above), absf(before)) < LEVEL
	_is_climb = above > 0.0
	_wheel = 0.0
	if still.y.y > 0.0 and absf(still.x.y) < UPRIGHT:
		var side: Vector3 = _nose.cross(Vector3.UP)
		if side.length_squared() > 1e-4:
			_top = side.normalized().cross(_nose)


## Moves the held attitude along with the turn and to the climb that lasts.
func _lead(along: Vector3, rest: float, climb: Vector2, delta: float) -> void:
	var angle: float = along.length() * delta
	if angle > 1e-9:
		var turned: Basis = Basis(along.normalized(), angle)
		_nose = (turned * _nose).normalized()
		_top = (turned * _top).normalized()
	var height: float = asin(clampf(_nose.y, -1.0, 1.0))
	# A climb that has come to its end goes over into level flight, not into a dive.
	_is_level = _is_level or _is_climb and height < rest
	if trim != _wheel:
		_raise((trim - _wheel) * TRIM)
		_wheel = trim
	if _is_level:
		# Without the power for level flight the path goes down as far as the speed needs it, and no further.
		var path: float = minf(climb.y, 0.0)
		var wanted: float = (rest + trim * TRIM + path - (climb.x - path) * LEVEL_PATH - height) * LEVEL_GAIN
		_raise(clampf(wanted, -LEVEL_RATE, LEVEL_RATE) * delta)
	elif climb.x > climb.y and (height > 0.0 or climb.y < 0.0):
		_raise(-minf((climb.x - climb.y) * SINK_GAIN, SINK_RATE) * delta)


## Turns the held attitude up by `angle` (rad) without turning it aside.
func _raise(angle: float) -> void:
	var side: Vector3 = _nose.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = _nose.cross(_top)
	var turned: Basis = Basis(side.normalized(), angle)
	_nose = (turned * _nose).normalized()
	_top = (turned * _top).normalized()
