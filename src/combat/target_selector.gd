# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The one target of a pilot (M8-79): guns, gunsight, missile seeker and HUD all follow this choice, so what is framed
## on the screen is what the weapons aim at.
##
## The target closest to the nose is chosen by itself, near ones first. It stays chosen while the nose passes over
## others, and gives way only to one that the pilot has kept clearly closer to the nose for DWELL_S. NEXT_TARGET takes
## the next one ahead; that choice holds until the target is destroyed, out of reach or far behind.
class_name TargetSelector
extends RefCounted

signal changed(target: CombatTarget)

## Angle from the nose at which targets are looked for, and at which the present one is let go: chosen by itself or by
## the pilot.
const CONE_DEG: float = 40.0
const LOSE_DEG: float = 65.0
const LOSE_CHOSEN_DEG: float = 120.0
const LOSE_AFTER_S: float = 1.0
## Another target must be this much closer to the nose, for this long.
const CLOSER_DEG: float = 5.0
const DWELL_S: float = 0.35
## Degrees that the full reach counts, so that of two targets in line the near one is chosen.
const DISTANCE_DEG: float = 12.0
const REACH_KEPT: float = 1.2
const SEARCH_TICKS: int = 6
## Pressing again within this time goes on to targets not shown yet.
const ROUND_S: float = 3.0

var target: CombatTarget
## The pilot chose the target.
var is_chosen: bool = false

var _ticks: int = 0
var _lost_s: float = 0.0
var _dwell_s: float = 0.0
var _closer: CombatTarget
var _since_press: float = INF
var _seen: Array[CombatTarget] = []


func reset() -> void:
	_take(null, false)
	_seen.clear()
	_since_press = INF


## The target as a list, for searches that must not find another one.
func as_list() -> Array[CombatTarget]:
	var out: Array[CombatTarget] = []
	if target != null:
		out.append(target)
	return out


## One tick. `reach` = range of the farthest weapon in metres.
func update(delta: float, next_pressed: bool, muzzle: MuzzleState, reach: float, targets: Array[CombatTarget]) -> void:
	_since_press += delta
	if target != null and not target.is_alive():
		_take(null, false)
	if next_pressed:
		_take_next(muzzle, reach, targets)
	if target != null:
		_lost_s = _lost_s + delta if _is_lost(muzzle, reach) else 0.0
		if _lost_s >= LOSE_AFTER_S:
			_take(null, false)
	_ticks += 1
	if is_chosen or (target != null and _ticks % SEARCH_TICKS != 0):
		return
	var best: CombatTarget = _best(muzzle, reach, targets, [])
	if target == null:
		if best != null:
			_take(best, false)
		return
	if best == null or best == target or _score(muzzle, reach, best) + CLOSER_DEG > _score(muzzle, reach, target):
		_closer = null
		return
	if best != _closer:
		_closer = best
		_dwell_s = 0.0
	_dwell_s += delta * SEARCH_TICKS
	if _dwell_s >= DWELL_S:
		_take(best, false)


func _take_next(muzzle: MuzzleState, reach: float, targets: Array[CombatTarget]) -> void:
	if _since_press > ROUND_S:
		_seen.clear()
	_since_press = 0.0
	if target != null and not _seen.has(target):
		_seen.append(target)
	var next: CombatTarget = _best(muzzle, reach, targets, _seen)
	if next == null and target != null:
		# Once around: start again with the first one.
		_seen = [target]
		next = _best(muzzle, reach, targets, _seen)
	if next == null:
		is_chosen = target != null
		return
	_seen.append(next)
	_take(next, true)


func _take(next: CombatTarget, chosen: bool) -> void:
	is_chosen = chosen
	_lost_s = 0.0
	_dwell_s = 0.0
	_closer = null
	if next == target:
		return
	target = next
	changed.emit(target)


func _is_lost(muzzle: MuzzleState, reach: float) -> bool:
	if muzzle.origin.distance_to(target.ground_pos) > reach * REACH_KEPT:
		return true
	return angle_deg(muzzle, target) > (LOSE_CHOSEN_DEG if is_chosen else LOSE_DEG)


func _best(
	muzzle: MuzzleState, reach: float, targets: Array[CombatTarget], without: Array[CombatTarget]
) -> CombatTarget:
	var best: CombatTarget = null
	var best_score: float = INF
	for other: CombatTarget in targets:
		if not other.is_alive() or not Team.is_hostile(muzzle.team, other.team()) or without.has(other):
			continue
		if muzzle.origin.distance_to(other.ground_pos) > reach or angle_deg(muzzle, other) > CONE_DEG:
			continue
		var score: float = _score(muzzle, reach, other)
		if score < best_score and muzzle.sees(other):
			best = other
			best_score = score
	return best


static func _score(muzzle: MuzzleState, reach: float, other: CombatTarget) -> float:
	return angle_deg(muzzle, other) + DISTANCE_DEG * muzzle.origin.distance_to(other.ground_pos) / maxf(reach, 1.0)


## Angle in space between the nose and `other`, degrees.
static func angle_deg(muzzle: MuzzleState, other: CombatTarget) -> float:
	var flat: Vector2 = other.ground_pos - muzzle.origin
	var up: float = 0.0
	if not is_nan(other.aim_height()):
		up = other.aim_height() - muzzle.height
	var ahead: Vector3 = Vector3(muzzle.forward.x, tan(muzzle.elevation), muzzle.forward.y)
	return rad_to_deg(ahead.angle_to(Vector3(flat.x, up, flat.y)))
