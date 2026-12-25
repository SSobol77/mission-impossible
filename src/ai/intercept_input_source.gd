# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scripted interception pilot (M8-37): the standard AI pilot, but it goes for the aircraft that decide the mission
## (raid bombers, fighters near an escorted unit) instead of the nearest hostile, as a player does who follows the
## target arrows of the HUD. Used as the defender of `StrikeInputSource` in the role probe.
## - `priority_provider.call()` returns an `Array[CombatTarget]` in priority order; without a living entry the pilot
##   chooses like any other AI pilot. A chosen target is kept while it stays in the list.
## - Two AI pilots of equal skill can circle each other for minutes without a shot. After `STALEMATE_S` of that this
##   pilot leaves the circle: straight on at full throttle for `EXTEND_S`, then it chooses a target again.
## - It does not stay in the fire of a tail gunner: after losing `BREAK_HP` it turns away for `BREAK_S` and comes back.
class_name InterceptInputSource
extends AiInputSource

## Turning fight: closer than this to the target ...
const STALEMATE_M: float = 250.0
## ... for this long without a firing solution.
const STALEMATE_S: float = 5.0
const EXTEND_S: float = 2.5
const BREAK_HP: float = 24.0
const BREAK_S: float = 2.0

var priority_provider: Callable
## True: flies the same way but never shoots (control run of the probe).
var hold_fire: bool = false
## Turning fights left without a result (probe report, tests).
var stalemates: int = 0

var _no_shot_s: float = 0.0
var _extend_s: float = 0.0
## Stick while leaving a fight (x = turn, y = throttle).
var _extend_steer: Vector2 = Vector2.ZERO
## Hit points when the pilot last broke off (or was repaired).
var _hp_mark: float = 0.0


func poll(tick: int) -> ControlIntent:
	var intent: ControlIntent = _fly(tick)
	if hold_fire:
		intent.fire_primary = false
		intent.fire_secondary = false
	return intent


func _fly(tick: int) -> ControlIntent:
	var intent: ControlIntent = super.poll(tick)
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	_hp_mark = maxf(_hp_mark, aircraft.health.hp) if aircraft.health.hp > 0.0 else 0.0
	if _extend_s > 0.0:
		_extend_s -= dt
		if state != State.EVADE:
			intent.steer = _extend_steer
		return intent
	if _hp_mark - aircraft.health.hp >= BREAK_HP and target != null:
		_hp_mark = aircraft.health.hp
		_extend_s = BREAK_S
		# Away from the side on which the target is.
		var bearing: float = FlightModel.heading_of(target.ground_pos - aircraft.combat_target.ground_pos)
		var side: float = wrapf(bearing - aircraft.flight.heading, -180.0, 180.0)
		_extend_steer = Vector2(-1.0 if side >= 0.0 else 1.0, 1.0)
		return intent
	var circling: bool = state == State.ATTACK and target != null and not intent.fire_primary
	if circling:
		circling = target.ground_pos.distance_to(aircraft.combat_target.ground_pos) <= STALEMATE_M
	_no_shot_s = _no_shot_s + dt if circling else 0.0
	if _no_shot_s >= STALEMATE_S:
		_no_shot_s = 0.0
		_extend_s = EXTEND_S
		_extend_steer = Vector2(0.0, 1.0)
		stalemates += 1
		target = null
	return intent


func _select_target() -> CombatTarget:
	if not priority_provider.is_valid():
		return super()
	var provided: Array = priority_provider.call()
	var wanted: Array[CombatTarget] = []
	wanted.assign(provided)
	if target != null and target.is_alive() and wanted.has(target):
		return target
	for candidate: CombatTarget in wanted:
		if _is_candidate(candidate):
			return candidate
	return super()
