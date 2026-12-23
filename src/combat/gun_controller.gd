# SPDX-License-Identifier: GPL-2.0-only
## Trigger logic of one gun (docs/04-aircraft-units.md §4): fire-rate accumulator, ammo, optional
## aim assist and auto-fire, and the lead indicator for the HUD. Runs inside the owner's physics
## tick; rounds are emitted into a ProjectilePool.
##
## Rules:
## - Rounds per tick follow `fire_rate` exactly over time (accumulator), also above the tick rate.
## - Aim assist: if a target's intercept direction is within `weapon.aim_assist_cone_deg` of the
##   nose, the muzzle aims along it; otherwise along the nose.
## - Auto-fire: fires only while such a target is inside the cone and in range.
## - Elevation (weapons with `max_elevation_deg`): rounds climb or dive toward the assist target, else
##   the lead target; without a target they fly level.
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

## Outputs of the last update (read-only for HUD and tests).
var lead_target: CombatTarget
var has_lead: bool = false
var lead_point: Vector2 = Vector2.ZERO
## Target inside the assist cone this tick (aim assist / auto-fire), or null.
var assist_target: CombatTarget
var aim_direction: Vector2 = Vector2(0.0, -1.0)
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
	var climb: float = _round_climb(muzzle) if _cooldown <= 0.0 else 0.0
	while _cooldown <= 0.0 and ammo_left != 0:
		if pool != null:
			# A full pool drops the round (counted by the pool); the cadence continues regardless.
			pool.fire(
				weapon,
				muzzle.origin,
				muzzle.band,
				aim_direction,
				muzzle.velocity,
				muzzle.team,
				muzzle.shooter,
				rng,
				muzzle.height,
				climb
			)
		fired += 1
		if ammo_left > 0:
			ammo_left -= 1
		_cooldown += interval
	rounds_fired_total += fired
	return fired


## Climb rate of a round fired now.
func _round_climb(muzzle: MuzzleState) -> float:
	var aimed: CombatTarget = assist_target if assist_target != null else lead_target
	if aimed == null or is_nan(muzzle.height) or weapon.max_elevation_deg <= 0.0:
		return 0.0
	var time: float = AimSolver.intercept_time(
		aimed.ground_pos - muzzle.origin, aimed.velocity - muzzle.velocity, weapon.projectile_speed
	)
	if time == INF:
		return 0.0
	var limit: float = weapon.max_climb_speed()
	if aimed.is_ground:
		# Ground hits follow the band rules; the slope only makes the tracers end on the ground.
		return clampf(-muzzle.height / maxf(time, AimSolver.MIN_FLIGHT_TIME), -limit, 0.0)
	if is_nan(aimed.height):
		return 0.0
	return clampf(AimSolver.elevation_speed(muzzle.height, aimed, time), -limit, limit)


func _update_targeting(muzzle: MuzzleState, targets: Array[CombatTarget]) -> void:
	var forward: Vector2 = muzzle.forward.normalized()
	aim_direction = forward
	assist_target = null
	if aim_assist_enabled or auto_fire_enabled:
		assist_target = AimSolver.pick_target(
			muzzle, forward, weapon, weapon.aim_assist_cone_deg, weapon.range_m, targets
		)
	if aim_assist_enabled and assist_target != null:
		var dir: Vector2 = AimSolver.intercept_direction(
			assist_target.ground_pos - muzzle.origin, assist_target.velocity - muzzle.velocity, weapon.projectile_speed
		)
		if dir != Vector2.ZERO:
			aim_direction = dir
	lead_target = AimSolver.pick_target(
		muzzle, forward, weapon, LEAD_CONE_DEG, weapon.range_m * LEAD_RANGE_FACTOR, targets
	)
	has_lead = lead_target != null
	if has_lead:
		lead_point = AimSolver.lead_point(
			muzzle.origin, muzzle.velocity, lead_target.ground_pos, lead_target.velocity, weapon.projectile_speed
		)
