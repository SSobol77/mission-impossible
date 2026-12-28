# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Seeker lock-on for one missile launcher (docs/04-aircraft-units.md §4).
## The best hittable hostile inside `weapon.seeker_cone_deg` of the nose and within range is the
## candidate; progress accumulates while the same candidate stays in the cone and the lock is
## acquired after `weapon.lock_time`. Changing or losing the candidate resets progress. While
## locked, the target's `locks` counter is held (lock warning on the target side).
class_name LockOnTracker
extends RefCounted

signal lock_started(target: CombatTarget)
signal locked(target: CombatTarget)
signal lock_lost(target: CombatTarget)

var weapon: WeaponDef
var candidate: CombatTarget
var progress: float = 0.0
var is_locked: bool = false
## The only target to look for: the pilot's choice; null = search all.
var wanted: CombatTarget


func _init(p_weapon: WeaponDef) -> void:
	assert(p_weapon != null and p_weapon.kind == WeaponDef.Kind.MISSILE, "LockOnTracker needs a missile")
	weapon = p_weapon


## 0..1 lock progress for the HUD.
func progress_ratio() -> float:
	return clampf(progress / weapon.lock_time, 0.0, 1.0) if weapon.lock_time > 0.0 else 1.0


func update(delta: float, muzzle: MuzzleState, targets: Array[CombatTarget]) -> void:
	var searched: Array[CombatTarget] = targets
	if wanted != null:
		searched = [wanted]
	var best: CombatTarget = AimSolver.pick_target(
		muzzle, muzzle.forward.normalized(), weapon, weapon.seeker_cone_deg, weapon.range_m, searched
	)
	if best != candidate:
		reset()
		candidate = best
		if candidate != null:
			lock_started.emit(candidate)
	if candidate == null:
		return
	# Hostile jammer drones (M4-11) stretch the lock time.
	progress += delta / DroneEffects.lock_time_factor(muzzle.origin, muzzle.team, targets)
	if not is_locked and progress >= weapon.lock_time:
		is_locked = true
		candidate.change_threat(1, 0)
		locked.emit(candidate)


## Drops the current candidate (and its lock, if any).
func reset() -> void:
	if candidate != null and is_locked:
		candidate.change_threat(-1, 0)
		lock_lost.emit(candidate)
	candidate = null
	is_locked = false
	progress = 0.0
