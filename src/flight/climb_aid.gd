# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Help of the game for gaining height (M8-102, docs/17-flight-physics.md §4.6). Owner's decision of 2027-01-01: here
## the game goes before realism. With a running engine an aircraft whose nose points up always climbs, slowly with
## little power and quickly with much; the time to reach a height is shortened without showing it.
##
##   push    an unseen force along the path that keeps the climbing speed up to the climb angle of `steepest()`
##   lift    extra height, a multiple (TIMES) of the climb of the physics; speed, attitude and instruments stay those
##           of the physics
##
## Neither works while the pilot pulls or pushes: a loop is flown by the physics alone and stays round.
class_name ClimbAid
extends RefCounted

const GRAVITY: float = AirframeSizing.GRAVITY
## Climb angle (sine) that lasts with the engine just running and with full power.
const STEEPEST: Vector2 = Vector2(0.3, 0.82)
## Multiple of the climb with the engine just running and with full power.
const TIMES: Vector2 = Vector2(2.0, 6.0)
## The fastest climb in m/s is approached, never reached: twice as much climb is not twice as fast any more.
const MOST: float = 300.0
## Heights (m) between which the multiple grows from 1: close to the ground a light touch stays a light touch.
const FROM: Vector2 = Vector2(150.0, 700.0)
## Climb (sine) between which both begin.
const PATH: Vector2 = Vector2(0.02, 0.08)
## Speeds, as multiples of the climbing speed, at which the push carries the aircraft entirely and not at all, and
## between which it also makes a slow one faster, with up to SPEED_UP of the weight.
const CARRIES: Vector2 = Vector2(0.98, 1.1)
const SLOW: Vector2 = Vector2(0.7, 0.9)
const SPEED_UP: float = 0.15
## The push may exceed the weight along the steepest climb by this share of the weight: the drag.
const RESERVE: float = 0.2
## Share of the climbing speed from which the trim has to lower the nose at once while the push works.
const KEEPS: float = 0.88
## Time (s) in which the extra climb comes and goes, and the one in which it may at most need to reach the ceiling.
const COMES_S: float = 2.0
const GOES_S: float = 0.5
## The same while the pilot pulls in the climb: a short touch of the stick leaves no gap.
const PULLED_S: float = 6.0
const LEVEL_OFF_S: float = 8.0
## On this way (m) below the place where the engine begins to lose its power, and above it up to the ceiling, the
## steepest climb becomes flat: the nose comes down evenly and the aircraft arrives level.
const END_M: Vector2 = Vector2(500.0, HighAir.FADE_BELOW)

## Extra climb of this moment, m/s. The only state; the rest is worked out anew in every tick.
var lift: float = 0.0
## How much the aid works in this tick, 0 .. 1: an engine runs and the stick is free.
var share: float = 0.0

var _push: float = 0.0
var _steepest: float = 0.0
var _best: float = 1.0
var _room: float = 0.0


## Sine of the climb angle that lasts with this `power` (0 .. 1).
static func steepest(power: float) -> float:
	return lerpf(STEEPEST.x, STEEPEST.y, clampf(power, 0.0, 1.0))


## Climb (m/s) that is flown in place of `climb`, the one of the physics.
static func climb_with(climb: float, power: float) -> float:
	var times: float = lerpf(TIMES.x, TIMES.y, clampf(power, 0.0, 1.0)) * climb
	return maxf(times / (1.0 + times / MOST), climb)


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
	push -= pressure * (sizing.parasite + sizing.induced * load * load)
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, LevelTrim.CLIMB_SPEED) * stretch
	return begin(engine, plant.power, push / weight, flight.speed, best, room)


## Begins a tick. `engine` = how much the engine counts (0 .. 1), `push` = (thrust - drag) / weight, `best` = climbing
## speed, `room` = height left below the last metres (`HighAir.fade_from`). Returns the steepest climb
## that lasts, as `LevelTrim.lasting_climb`; the push keeps the speed, so the nose need not go down for that.
func begin(engine: float, power: float, push: float, speed: float, best: float, room: float) -> Vector4:
	share = 0.0
	_push = push
	_best = best
	_room = room
	_steepest = steepest(power) * engine * smoothstep(-END_M.y, END_M.x, room)
	var lasting: Vector4 = LevelTrim.lasting_climb(maxf(push, _steepest), speed, best)
	lasting.w *= lerpf(1.0, KEEPS, _steepest / steepest(power))
	return lasting


## Acceleration (m/s²) along the path at the velocity `air`; `up` = part of the vertical along the axis up of the body.
func along(air: Vector3, up: float) -> float:
	var speed: float = air.length()
	if share <= 0.0 or speed < 1.0 or _steepest <= 0.0:
		return 0.0
	var sine: float = air.y / speed
	var pace: float = speed / _best
	var carried: float = clampf(sine - _push, 0.0, _steepest + RESERVE) * smoothstep(CARRIES.y, CARRIES.x, pace)
	carried += SPEED_UP * smoothstep(SLOW.y, SLOW.x, pace)
	return carried * GRAVITY * _works(sine, up)


## Extra height (m) of a tick for an aircraft that climbs with `air`.
func raise(air: Vector3, up: float, height: float, power: float, delta: float) -> float:
	var works: float = _climbs(air.y / maxf(air.length(), 1.0), up) * smoothstep(FROM.x, FROM.y, height)
	var climb: float = maxf(air.y, 0.0)
	var most: float = minf((climb_with(climb, power) - climb) * works, maxf(_room, 0.0) / LEVEL_OFF_S)
	var wanted: float = most * share
	if lift > most:
		lift = lerpf(lift, most, 1.0 - exp(-delta / GOES_S))
	else:
		lift = lerpf(lift, wanted, 1.0 - exp(-delta / (COMES_S if wanted > lift else PULLED_S)))
	if lift < 0.01 and wanted <= 0.0:
		lift = 0.0
	return lift * delta


func _works(sine: float, up: float) -> float:
	return share * _climbs(sine, up)


## How much this counts as a climb: the nose is up and the aircraft is not on its back.
static func _climbs(sine: float, up: float) -> float:
	return smoothstep(PATH.x, PATH.y, sine) * smoothstep(0.0, 0.3, up)
