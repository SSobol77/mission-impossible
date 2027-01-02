# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Help of the game for gaining height (M8-102, docs/17-flight-physics.md §4.6). Owner's decision of 2027-01-01: here
## the game goes before realism. With a running engine an aircraft whose nose points up always climbs, slowly with
## little power and quickly with much; the time to reach a height is shortened without showing it.
##
##   push    an unseen force along the path that keeps the climbing speed up to the climb angle of `steepest()`
##   scale   the height won is a multiple (TIMES) of the one of the physics, and a glide without an engine loses more
##           (GLIDE). It follows from the path of this moment alone: whatever the stick does, the aircraft never
##           rises or sinks in jumps (M8-104)
##
## The push rests while the pilot pulls or pushes: a loop is flown by the physics. Only an aircraft that is too slow to
## follow a pull is carried until it climbs (M8-109): a heavy bomber with little power answered a held pull by sinking.
class_name ClimbAid
extends RefCounted

const GRAVITY: float = AirframeSizing.GRAVITY
## Climb angle (sine) that lasts with the engine just running and with full power.
const STEEPEST: Vector2 = Vector2(0.3, 0.82)
## Multiple of the climb with the engine just running and with full power, and multiple of the sink without an engine.
const TIMES: Vector2 = Vector2(1.3, 2.0)
const GLIDE: float = 1.6
## Most sink (m/s) that is multiplied: a dive is the pilot's.
const GLIDE_MOST: float = 15.0
## Most extra climb, m/s (snapshots are written for it).
const MOST: float = 110.0
## Heights (m) between which the multiple grows from 1: close to the ground a light touch stays a light touch.
const FROM: Vector2 = Vector2(150.0, 700.0)
## Climb (sine) between which both begin.
const PATH: Vector2 = Vector2(0.02, 0.08)
## Speeds, as multiples of the climbing speed, at which the push carries the aircraft entirely and not at all, and
## between which it also makes a slow one faster, with up to SPEED_UP of the weight.
const CARRIES: Vector2 = Vector2(0.98, 1.1)
## The same speeds grow by this share at full power: with more power the climb is also flown faster.
const FASTER: float = 0.2
const SLOW: Vector2 = Vector2(0.7, 0.9)
const SPEED_UP: float = 0.15
## The push may exceed the weight along the steepest climb by this share of the weight: the drag.
const RESERVE: float = 0.2
## Speeds, as multiples of the climbing speed, at which a pull is carried entirely and not at all, the most of that as a
## share of the weight, and the climbs (sine) between which it ends: from there on the rules of a climb count.
const PULLED: Vector2 = Vector2(0.72, 0.95)
const PULLED_MOST: float = 0.4
const PULLED_PATH: Vector2 = Vector2(0.2, 0.4)
## Share of the climbing speed from which the trim has to lower the nose at once while the push works.
const KEEPS: float = 0.88
## Time (s) in which the scale follows a change of the engine, and the one in which it may at most need to reach the
## ceiling.
const FOLLOW_S: float = 0.6
const LEVEL_OFF_S: float = 8.0
## On this way (m) below the place where the engine begins to lose its power, and above it up to the ceiling, the
## steepest climb becomes flat: the nose comes down evenly and the aircraft arrives level.
const END_M: Vector2 = Vector2(500.0, HighAir.FADE_BELOW)

## Extra climb (or sink) of this moment, m/s. The only state; the rest is worked out anew in every tick.
var lift: float = 0.0
## How much the aid works in this tick, 0 .. 1: an engine runs and the stick is free.
var share: float = 0.0
## How much the scale works, 0 .. 1, whatever the stick does: with a running engine, and in a glide without one.
var climbs: float = 0.0
var glides: float = 0.0

## How much the pilot pulls while an engine runs, 0 .. 1.
var pulled: float = 0.0
## Further drag of this tick, N (`Vigor`).
var loss: float = 0.0

var _push: float = 0.0
var _power: float = 0.0
var _steepest: float = 0.0
var _best: float = 1.0
var _room: float = 0.0


## Sine of the climb angle that lasts with this `power` (0 .. 1).
static func steepest(power: float) -> float:
	return lerpf(STEEPEST.x, STEEPEST.y, clampf(power, 0.0, 1.0))


## Climb (m/s) that is flown in place of `climb`, the one of the physics. `up` = part of the vertical along the
## axis up of the body: the steeper the nose, the nearer to 1, so a loop stays round and a pull always climbs faster.
static func climb_with(climb: float, up: float, power: float) -> float:
	var times: float = lerpf(TIMES.x, TIMES.y, clampf(power, 0.0, 1.0)) - 1.0
	return climb * (1.0 + times * clampf(up, 0.0, 1.0))


## Climb (m/s) of `flight` as the altimeter shows it, with the scale.
static func shown(flight: FlightModel) -> float:
	return flight.vertical_speed + (flight.airframe.extra_climb if flight.airframe != null else 0.0)


## Begins a tick of `flight` with what its airframe feels: `begin` with the thrust and the drag of level flight.
func measure(
	flight: FlightModel,
	plant: PowerPlant,
	sizing: AirframeSizing,
	density: float,
	stretch: float,
	fade: float,
	engine: float,
	room: float
) -> Vector4:
	var weight: float = sizing.mass * GRAVITY
	var pressure: float = 0.5 * density * flight.speed * flight.speed * sizing.area
	var load: float = weight / maxf(pressure, 1.0)
	var push: float = plant.thrust * HighAir.thrust_left(fade)
	push -= pressure * (sizing.parasite + sizing.induced * load * load) + loss
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, LevelTrim.CLIMB_SPEED) * stretch
	return begin(engine, plant.power, push / weight, flight.speed, best, room)


## Begins a tick. `engine` = how much the engine counts (0 .. 1), `push` = (thrust - drag) / weight, `best` = climbing
## speed, `room` = height left below the last metres (`HighAir.fade_from`). Returns the steepest climb
## that lasts, as `LevelTrim.lasting_climb`; the push keeps the speed, so the nose need not go down for that.
func begin(engine: float, power: float, push: float, speed: float, best: float, room: float) -> Vector4:
	share = 0.0
	climbs = 0.0
	glides = 0.0
	pulled = 0.0
	_push = push
	_power = clampf(power, 0.0, 1.0)
	_best = best
	_room = room
	_steepest = steepest(power) * engine * smoothstep(-END_M.y, END_M.x, room)
	var lasting: Vector4 = LevelTrim.lasting_climb(maxf(push, _steepest), speed, best)
	lasting.w *= lerpf(1.0, KEEPS, _steepest / steepest(power))
	return lasting


## Acceleration (m/s²) along the path at the velocity `air`; `up` = part of the vertical along the axis up of the body.
func along(air: Vector3, up: float) -> float:
	var speed: float = air.length()
	if share <= 0.0 and pulled <= 0.0 or speed < 1.0 or _steepest <= 0.0:
		return 0.0
	var sine: float = air.y / speed
	var pace: float = speed / (_best * (1.0 + FASTER * _power))
	var carried: float = clampf(sine - _push, 0.0, _steepest + RESERVE) * smoothstep(CARRIES.y, CARRIES.x, pace)
	carried += SPEED_UP * smoothstep(SLOW.y, SLOW.x, pace)
	return (carried * _works(sine, up) + _carry(sine, up, speed / _best)) * GRAVITY


## Extra height (m) of a tick for an aircraft that moves with `air`.
func raise(air: Vector3, up: float, height: float, power: float, delta: float) -> float:
	var wanted: float = (climb_with(maxf(air.y, 0.0), up, power) - maxf(air.y, 0.0)) * climbs
	wanted = minf(minf(wanted, MOST), maxf(_room, 0.0) / LEVEL_OFF_S)
	wanted -= clampf(-air.y, 0.0, GLIDE_MOST) * (GLIDE - 1.0) * smoothstep(0.0, 0.3, up) * glides
	wanted *= smoothstep(FROM.x, FROM.y, height)
	lift = lerpf(lift, wanted, 1.0 - exp(-delta / FOLLOW_S))
	return lift * delta


## Whose flight this is: of a pilot by hand with `engine` (0 .. 1) of a running engine, or `is_gliding` without one.
## `pull` = way of the stick to the pilot.
func follow(by_hand: bool, engine: float, is_gliding: bool, pull: float = 0.0) -> void:
	climbs = engine if by_hand else 0.0
	pulled = climbs * smoothstep(0.0, LevelTrim.STICK, pull)
	glides = 1.0 if by_hand and is_gliding else 0.0


## Acceleration, as a share of the weight, that keeps a pulled aircraft fast enough to answer.
func _carry(sine: float, up: float, pace: float) -> float:
	var slow: float = smoothstep(PULLED.y, PULLED.x, pace) * smoothstep(0.0, 0.3, up)
	return pulled * slow * PULLED_MOST * (1.0 - smoothstep(PULLED_PATH.x, PULLED_PATH.y, sine))


func _works(sine: float, up: float) -> float:
	return share * _climbs(sine, up)


## How much this counts as a climb: the nose is up and the aircraft is not on its back.
static func _climbs(sine: float, up: float) -> float:
	return smoothstep(PATH.x, PATH.y, sine) * smoothstep(0.0, 0.3, up)
