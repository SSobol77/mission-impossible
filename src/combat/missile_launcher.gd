# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Secondary launcher for guided missiles: seeker lock (LockOnTracker), ammo, launch cadence.
## A missile leaves only on a trigger press (edge) while locked; holding the trigger does not
## ripple-fire. The launched missile guides on the locked target inside a MissilePool.
class_name MissileLauncher
extends RefCounted

signal launched(target: CombatTarget)

var weapon: WeaponDef
var tracker: LockOnTracker
var ammo_left: int

var _cooldown: float = 0.0
var _initial_ammo: int


func _init(p_weapon: WeaponDef, p_ammo: int) -> void:
	weapon = p_weapon
	tracker = LockOnTracker.new(p_weapon)
	ammo_left = maxi(p_ammo, 0)
	_initial_ammo = ammo_left


func refill() -> void:
	ammo_left = _initial_ammo
	_cooldown = 0.0
	tracker.reset()


## One tick. `trigger_pressed` must be true only on the tick the button goes down.
## Returns the MissilePool slot of a launched missile, or -1.
func update(
	delta: float, trigger_pressed: bool, muzzle: MuzzleState, targets: Array[CombatTarget], pool: MissilePool
) -> int:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if ammo_left <= 0:
		tracker.reset()
		return -1
	tracker.update(delta, muzzle, targets)
	if not trigger_pressed or not tracker.is_locked or _cooldown > 0.0 or pool == null:
		return -1
	var target: CombatTarget = tracker.candidate
	var slot: int = pool.fire(weapon, muzzle, target)
	if slot < 0:
		return -1
	ammo_left -= 1
	_cooldown = weapon.fire_interval()
	launched.emit(target)
	return slot
