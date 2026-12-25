# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## SAM site (M4-05, docs/04-aircraft-units.md §3): locks the nearest hostile aircraft in range (any
## band the missile may hit) and launches radar-guided missiles into the MissilePool.
##
## Rules:
## - Lock time is `lock_time_s` while a linked radar station (`RadarStation`, same team, alive, within
##   `radar_link_range_m`) exists, else `lock_time_without_radar_s`; destroying the radar slows locks.
##   Progress is kept only while the same target stays valid; a new target restarts it.
## - While locked, the target's `sam_locks` (and `locks`) count is held: HUD "SAM LOCK" + lock tone.
## - A locked site fires after `reaction_time`, then every `fire_interval()` of its missile.
## - The launcher yaws towards the target at `traverse_speed` (presentation; lock is omnidirectional).
class_name SamSite
extends GroundSite

## Emitted once per lock (after the lock time).
signal locked(target: CombatTarget)
signal launched(target: CombatTarget)

var weapon: WeaponDef
var current_target: CombatTarget
var lock_progress: float = 0.0
var is_locked: bool = false
## Radar station providing the fast lock, or null (re-linked whenever it is gone or dead).
var linked_radar: RadarStation
var missiles_launched: int = 0

var _cooldown: float = 0.0


func _configure() -> void:
	weapon = load(WEAPON_PATH % definition.weapon_id)


func _on_activated() -> void:
	_drop_target()
	missiles_launched = 0
	_cooldown = 0.0
	linked_radar = null


func _on_deactivated() -> void:
	_drop_target()


func _on_destroyed() -> void:
	_drop_target()


## Lock time now: fast with a living linked radar, slow without.
func current_lock_time() -> float:
	return definition.lock_time_s if has_radar() else definition.lock_time_without_radar_s


## True while a linked radar station of the same team is alive (re-links when needed).
func has_radar() -> bool:
	if linked_radar != null and is_instance_valid(linked_radar) and linked_radar.is_operational():
		return true
	linked_radar = RadarStation.nearest_operational(self, definition.team, definition.radar_link_range_m)
	return linked_radar != null


## 0..1 lock progress (HUD, debugging).
func lock_ratio() -> float:
	return clampf(lock_progress / current_lock_time(), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if health.is_dead() or projectile_pool == null:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	var target: CombatTarget = current_target
	var decoy: CombatTarget = nearest_decoy(weapon.range_m, weapon)
	if decoy != null and (target == null or not target.is_decoy or not _is_valid(target)):
		target = decoy
	elif target == null or not _is_valid(target):
		target = nearest_hostile_aircraft(weapon.range_m, weapon)
	if target != current_target:
		_drop_target()
		current_target = target
	if target == null:
		return
	var to_target: Vector2 = target.ground_pos - _muzzle.origin
	if to_target != Vector2.ZERO:
		slew_towards(FlightModel.heading_of(to_target), delta)
	lock_progress += delta
	if not is_locked and lock_progress >= current_lock_time():
		is_locked = true
		target.change_sam_lock(1)
		locked.emit(target)
	if is_locked and _cooldown <= 0.0 and lock_progress >= definition.reaction_time and missile_pool != null:
		_launch(target, to_target)


func _launch(target: CombatTarget, to_target: Vector2) -> void:
	_muzzle.forward = to_target.normalized() if to_target != Vector2.ZERO else Vector2(0.0, -1.0)
	# Missiles fly at the target's band; band rules still apply on every hit test.
	_muzzle.band = target.band
	_muzzle.height = target.height
	if projectile_pool.relief != null and not is_nan(target.height):
		_muzzle.height = maxf(target.height, global_position.y + SIGHT_HEIGHT)
	if missile_pool.fire(weapon, _muzzle, target) < 0:
		return
	missiles_launched += 1
	_cooldown = weapon.fire_interval()
	launched.emit(target)


func _is_valid(t: CombatTarget) -> bool:
	return is_hostile_aircraft(t, weapon) and t.ground_pos.distance_to(_muzzle.origin) <= weapon.range_m and sees(t)


func _drop_target() -> void:
	if current_target != null and is_locked:
		current_target.change_sam_lock(-1)
	current_target = null
	is_locked = false
	lock_progress = 0.0
