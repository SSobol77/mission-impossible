# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Trigger logic of one gun (docs/04-aircraft-units.md §4): fire-rate accumulator, ammo, optional
## aim assist and auto-fire, and the lead indicator for the HUD. Runs inside the owner's physics
## tick; rounds are emitted into a ProjectilePool.
##
## Rules:
## - Rounds per tick follow `fire_rate` exactly over time (accumulator), also above the tick rate.
## - Aim assist: if a target's intercept direction is within `weapon.aim_assist_cone_deg` of the
##   nose, the muzzle aims along it; otherwise along the nose.
## - Auto-fire: fires only while such a target is inside the cone and in range.
## - Elevation (weapons with `max_elevation_deg`): with `follows_path` (pilots) rounds leave along the
##   flight path of the aircraft, bent by aim assist only inside its cone. Otherwise (turrets, AI pilots,
##   which fly level at the height of a band) the gun swings toward the assist or lead target.
## - Lead indicator: intercept point of the best target within LEAD_CONE_DEG and LEAD_RANGE_FACTOR
##   × range (wider than the assist cone so the player can steer onto it).
class_name GunController
extends RefCounted

const LEAD_CONE_DEG: float = 35.0
const LEAD_RANGE_FACTOR: float = 1.5

var weapon: WeaponDef
## Rounds left; -1 = unlimited.
var ammo_left: int
var aim_assist_enabled: bool = false
var auto_fire_enabled: bool = false
## True for a pilot, who aims with the whole aircraft.
var follows_path: bool = false

## Outputs of the last update (read-only for HUD and tests).
var lead_target: CombatTarget
var has_lead: bool = false
var lead_point: Vector2 = Vector2.ZERO
## Target inside the assist cone this tick (aim assist / auto-fire), or null.
var assist_target: CombatTarget
var aim_direction: Vector2 = Vector2(0.0, -1.0)
## Angle of the aim above the horizon, radians.
var aim_elevation: float = 0.0
var rounds_fired_total: int = 0

var _cooldown: float = 0.0


func _init(p_weapon: WeaponDef) -> void:
	assert(p_weapon != null, "GunController needs a WeaponDef")
	weapon = p_weapon
	ammo_left = weapon.ammo if weapon.ammo > 0 else -1


func refill() -> void:
	ammo_left = weapon.ammo if weapon.ammo > 0 else -1
	_cooldown = 0.0


## One tick. `trigger` is the pilot's fire input. Returns rounds fired this tick.
func update(
	delta: float,
	trigger: bool,
	muzzle: MuzzleState,
	targets: Array[CombatTarget],
	pool: ProjectilePool,
	rng: RandomNumberGenerator,
) -> int:
	_update_targeting(muzzle, targets)
	var firing: bool = trigger or (auto_fire_enabled and assist_target != null)
	_cooldown -= delta
	if not firing:
		# No stored-up burst: a released trigger cannot bank rounds.
		_cooldown = maxf(_cooldown, 0.0)
		return 0
	var fired: int = 0
	var interval: float = weapon.fire_interval()
	while _cooldown <= 0.0 and ammo_left != 0:
		if pool != null:
			# A full pool drops the round (counted by the pool); the cadence continues regardless.
			pool.fire_from(weapon, muzzle, aim_direction, aim_elevation, rng)
		fired += 1
		if ammo_left > 0:
			ammo_left -= 1
		_cooldown += interval
	rounds_fired_total += fired
	return fired


func _update_targeting(muzzle: MuzzleState, targets: Array[CombatTarget]) -> void:
	var forward: Vector2 = muzzle.forward.normalized()
	var reach: AimSolver.Reach = AimSolver.Reach.ALONG_PATH if follows_path else AimSolver.Reach.SWINGING
	aim_direction = forward
	aim_elevation = muzzle.elevation if weapon.max_elevation_deg > 0.0 else 0.0
	assist_target = null
	if aim_assist_enabled or auto_fire_enabled:
		assist_target = AimSolver.pick_target(
			muzzle, forward, weapon, weapon.aim_assist_cone_deg, weapon.range_m, targets, reach
		)
	if aim_assist_enabled and assist_target != null:
		var dir: Vector3 = AimSolver.aim_direction(muzzle, weapon, assist_target)
		aim_direction = AimSolver.flat_of(dir)
		if follows_path and weapon.max_elevation_deg > 0.0:
			var limit: float = deg_to_rad(weapon.aim_assist_cone_deg)
			aim_elevation = clampf(AimSolver.elevation_of(dir), muzzle.elevation - limit, muzzle.elevation + limit)
	if follows_path:
		reach = AimSolver.Reach.ANY_HEIGHT
	lead_target = AimSolver.pick_target(
		muzzle, forward, weapon, LEAD_CONE_DEG, weapon.range_m * LEAD_RANGE_FACTOR, targets, reach
	)
	has_lead = lead_target != null
	if has_lead:
		lead_point = AimSolver.lead_point(
			muzzle.origin, muzzle.velocity, lead_target.ground_pos, lead_target.velocity, weapon.projectile_speed
		)
	if not follows_path:
		_swing(muzzle, assist_target if assist_target != null else lead_target)


## Points the barrel up or down at `target` within the weapon's limit.
func _swing(muzzle: MuzzleState, target: CombatTarget) -> void:
	if target == null or not weapon.uses_height(muzzle.height, target.aim_height()):
		return
	var limit: float = deg_to_rad(weapon.max_elevation_deg)
	aim_elevation = clampf(AimSolver.elevation_of(AimSolver.aim_direction(muzzle, weapon, target)), -limit, limit)
