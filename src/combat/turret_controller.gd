# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Automatic gun turret (M4-02, M8-53): AI aim within `arc_deg` around `facing_deg` from the nose.
##
## Each tick the turret picks the best hittable hostile inside its arc and range
## (AimSolver.pick_target with half-angle arc/2 around the facing), aims along the intercept direction
## and fires its GunController while a target is held. No pilot input is involved.
class_name TurretController
extends RefCounted

var gun: GunController
var arc_deg: float
## Middle of the arc, clockwise from the nose.
var facing_deg: float
## Target engaged in the last tick (null when none).
var target: CombatTarget
## Unit XZ direction of the barrels in the last tick, and their place from the middle of the aircraft (tracers).
var direction: Vector2 = Vector2.ZERO
var mount: Vector3 = Vector3.ZERO

var _muzzle: MuzzleState = MuzzleState.new()


func _init(p_weapon: WeaponDef, p_arc_deg: float, p_facing_deg: float = 180.0) -> void:
	assert(p_weapon != null, "TurretController needs a WeaponDef")
	assert(p_arc_deg > 0.0 and p_arc_deg <= 360.0, "TurretController arc must be in (0, 360]")
	gun = GunController.new(p_weapon)
	arc_deg = p_arc_deg
	facing_deg = p_facing_deg


func refill() -> void:
	gun.refill()


## Middle of the arc for a nose `forward`.
func facing(forward: Vector2) -> Vector2:
	return forward.normalized().rotated(deg_to_rad(facing_deg))


## One tick. `muzzle` is the carrier's nose state; returns rounds fired.
func update(
	delta: float,
	muzzle: MuzzleState,
	targets: Array[CombatTarget],
	pool: ProjectilePool,
	rng: RandomNumberGenerator,
) -> int:
	var middle: Vector2 = facing(muzzle.forward)
	target = AimSolver.pick_target(muzzle, middle, gun.weapon, arc_deg * 0.5, gun.weapon.range_m, targets)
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
	_muzzle.mount = mount
	_muzzle.forward = middle
	if target != null:
		var dir: Vector2 = AimSolver.intercept_direction(
			target.ground_pos - muzzle.origin, target.velocity - muzzle.velocity, gun.weapon.projectile_speed
		)
		if dir != Vector2.ZERO:
			_muzzle.forward = dir
	direction = _muzzle.forward
	return gun.update(delta, target != null, _muzzle, targets, pool, rng)
