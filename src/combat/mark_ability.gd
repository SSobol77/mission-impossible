# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runtime of one aircraft's Mark ability (MarkDef, M4-01, docs/04-aircraft-units.md §1).
##
## Contract:
## - `update()` runs once per physics tick of the owner. A press (rising edge of the special input)
##   with the cooldown ready marks the best candidate: alive, hostile, within `range_m` and inside
##   the nose cone (smallest angle first, then nearest). A press without a candidate does nothing
##   except emit `mark_rejected` (no cooldown is spent).
## - One mark per ability: marking a new unit clears the previous one. The mark ends after
##   `duration_s`, when the target dies, or on `cancel()` (owner destroyed or respawned).
## - The effect lives on the target's Health (`set_mark`); only damage from the owner's team is
##   amplified.
class_name MarkAbility
extends RefCounted

signal marked(target: CombatTarget)
signal mark_ended(target: CombatTarget)
## Pressed while cooling down (`on_cooldown` = true) or with no candidate in the cone.
signal mark_rejected(on_cooldown: bool)

var def: MarkDef
var target: CombatTarget
## Seconds the current mark still lasts (0 when none).
var time_left: float = 0.0
## Seconds until the ability can mark again (0 = ready).
var cooldown_left: float = 0.0
var marks_total: int = 0


func _init(p_def: MarkDef) -> void:
	assert(p_def != null, "MarkAbility needs a MarkDef")
	def = p_def


func is_ready() -> bool:
	return cooldown_left <= 0.0


## 0 = just used .. 1 = ready (HUD cooldown ring).
func cooldown_ratio() -> float:
	return 1.0 - clampf(cooldown_left / def.cooldown_s, 0.0, 1.0)


func update(delta: float, pressed: bool, muzzle: MuzzleState, targets: Array[CombatTarget]) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if target != null:
		time_left -= delta
		if time_left <= 0.0 or not target.is_alive():
			_end()
	if not pressed:
		return
	if not is_ready():
		mark_rejected.emit(true)
		return
	var best: CombatTarget = pick(muzzle, targets)
	if best == null:
		mark_rejected.emit(false)
		return
	if target != null:
		_end()
	target = best
	time_left = def.duration_s
	cooldown_left = def.cooldown_s
	marks_total += 1
	target.health.set_mark(def.damage_multiplier, muzzle.team)
	marked.emit(target)


## Best candidate for a mark from `muzzle` (null when none).
func pick(muzzle: MuzzleState, targets: Array[CombatTarget]) -> CombatTarget:
	var forward: Vector2 = muzzle.forward.normalized()
	if forward == Vector2.ZERO:
		return null
	var half_cone: float = deg_to_rad(def.cone_deg * 0.5)
	var shooter_id: int = muzzle.shooter_id()
	var best: CombatTarget = null
	var best_angle: float = INF
	var best_dist: float = INF
	for candidate: CombatTarget in targets:
		if not candidate.is_alive() or not Team.is_hostile(muzzle.team, candidate.team()):
			continue
		if candidate.is_ground and not def.marks_ground:
			continue
		if shooter_id != 0 and candidate.owner_id() == shooter_id:
			continue
		var rel: Vector2 = candidate.ground_pos - muzzle.origin
		var dist: float = rel.length()
		if dist > def.range_m:
			continue
		var angle: float = absf(forward.angle_to(rel)) if dist > 0.0 else 0.0
		if angle > half_cone:
			continue
		var better: bool = angle < best_angle - 1e-4 or (absf(angle - best_angle) <= 1e-4 and dist < best_dist)
		if better and muzzle.sees(candidate):
			best = candidate
			best_angle = angle
			best_dist = dist
	return best


## Ends the current mark (owner destroyed or respawned); `reset_cooldown` also makes it ready.
func cancel(reset_cooldown: bool = false) -> void:
	if target != null:
		_end()
	if reset_cooldown:
		cooldown_left = 0.0


func _end() -> void:
	var ended: CombatTarget = target
	target = null
	time_left = 0.0
	if is_instance_valid(ended.health):
		ended.health.clear_mark()
	mark_ended.emit(ended)
