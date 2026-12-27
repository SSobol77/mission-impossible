# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Automatic rear turret (M4-02, bomber primary): AI aim within `arc_deg` around the tail.
##
## Each tick the turret picks the best hittable hostile inside the rear arc and range
## (AimSolver.pick_target with half-angle arc/2 around −nose), aims along the intercept direction
## and fires its GunController while a target is held. No pilot input is involved.
class_name TurretController
extends RefCounted

var gun: GunController
var arc_deg: float
## Target engaged in the last tick (null when none).
var target: CombatTarget

var _muzzle: MuzzleState = MuzzleState.new()


func _init(p_weapon: WeaponDef, p_arc_deg: float) -> void:
	assert(p_weapon != null, "TurretController needs a WeaponDef")
	assert(p_arc_deg > 0.0 and p_arc_deg <= 360.0, "TurretController arc must be in (0, 360]")
	gun = GunController.new(p_weapon)
	arc_deg = p_arc_deg


func refill() -> void:
	gun.refill()


## Direction the tail points to for a nose `forward`.
static func rear_of(forward: Vector2) -> Vector2:
	return -forward.normalized()


## One tick. `muzzle` is the carrier's nose state; returns rounds fired.
func update(
	delta: float,
	muzzle: MuzzleState,
	targets: Array[CombatTarget],
	pool: ProjectilePool,
	rng: RandomNumberGenerator,
) -> int:
	var rear: Vector2 = rear_of(muzzle.forward)
	target = AimSolver.pick_target(muzzle, rear, gun.weapon, arc_deg * 0.5, gun.weapon.range_m, targets)
	if target != null and not target.is_fair_from(target.ground_pos.distance_to(muzzle.origin)):
		target = null
	_muzzle.origin = muzzle.origin
	_muzzle.velocity = muzzle.velocity
	_muzzle.band = muzzle.band
	_muzzle.height = muzzle.height
	_muzzle.climb = muzzle.climb
	_muzzle.team = muzzle.team
	_muzzle.shooter = muzzle.shooter
	_muzzle.relief = muzzle.relief
	_muzzle.forward = rear
	if target != null:
		var dir: Vector2 = AimSolver.intercept_direction(
			target.ground_pos - muzzle.origin, target.velocity - muzzle.velocity, gun.weapon.projectile_speed
		)
		if dir != Vector2.ZERO:
			_muzzle.forward = dir
	return gun.update(delta, target != null, _muzzle, targets, pool, rng)
