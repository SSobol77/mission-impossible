# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pure aiming math on the ground plane (XZ as Vector2), and in space for guns that hit by height:
## intercept solution for a projectile whose velocity is muzzle speed along the aim direction plus the
## shooter's velocity, and target selection inside a cone. No state; shared by player guns, AI pilots and AA.
class_name AimSolver
extends RefCounted

## How far a gun can bring its rounds up or down (weapons that hit by height only).
enum Reach {
	## Up to `WeaponDef.max_elevation_deg` from the horizon: turrets and AI pilots.
	SWINGING,
	## Within the assist cone around the flight path: guns of a pilot.
	ALONG_PATH,
	## No limit: targets the pilot can still turn, climb or dive onto.
	ANY_HEIGHT,
}

## Aircraft that the pilot can still turn onto come before ground units.
const GROUND_PENALTY_DEG: float = 180.0


## Earliest time t > 0 at which a projectile fired now hits a target moving at constant velocity.
## `rel_pos` = target - shooter, `rel_vel` = target velocity - shooter velocity (the projectile
## inherits the shooter's velocity), `speed` = muzzle speed. Returns INF when no solution exists.
static func intercept_time(rel_pos: Vector2, rel_vel: Vector2, speed: float) -> float:
	return intercept_time_3d(Vector3(rel_pos.x, 0.0, rel_pos.y), Vector3(rel_vel.x, 0.0, rel_vel.y), speed)


static func intercept_time_3d(rel_pos: Vector3, rel_vel: Vector3, speed: float) -> float:
	# |rel_pos + rel_vel t| = speed t  ->  (w.w - s^2) t^2 + 2 (r.w) t + r.r = 0
	var a: float = rel_vel.length_squared() - speed * speed
	var b: float = 2.0 * rel_pos.dot(rel_vel)
	var c: float = rel_pos.length_squared()
	if c == 0.0:
		return 0.0
	if absf(a) < 1e-9:
		# Target speed equals projectile speed relative to shooter: linear equation.
		return -c / b if b < 0.0 else INF
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return INF
	var root: float = sqrt(disc)
	var t1: float = (-b - root) / (2.0 * a)
	var t2: float = (-b + root) / (2.0 * a)
	if t1 > 0.0 and t2 > 0.0:
		return minf(t1, t2)
	if t1 > 0.0:
		return t1
	return t2 if t2 > 0.0 else INF


## Unit aim direction that intercepts the target, or Vector2.ZERO when there is no solution.
static func intercept_direction(rel_pos: Vector2, rel_vel: Vector2, speed: float) -> Vector2:
	var t: float = intercept_time(rel_pos, rel_vel, speed)
	if t == INF:
		return Vector2.ZERO
	var aim: Vector2 = rel_pos + rel_vel * t
	return aim.normalized() if aim != Vector2.ZERO else Vector2.ZERO


## World point where the target will be when the projectile arrives (lead indicator). Falls back
## to the target's current position when `intercept_time` has no solution.
static func lead_point(
	shooter_pos: Vector2, shooter_vel: Vector2, target_pos: Vector2, target_vel: Vector2, speed: float
) -> Vector2:
	var t: float = intercept_time(target_pos - shooter_pos, target_vel - shooter_vel, speed)
	return target_pos if t == INF else target_pos + target_vel * t


## Unit direction (x, up, z) in which `weapon` must fire from `muzzle` to meet `target`, relative to
## the shooter; Vector3.ZERO without a solution. Unknown heights count as equal.
static func aim_direction(muzzle: MuzzleState, weapon: WeaponDef, target: CombatTarget) -> Vector3:
	var offset: Vector3 = _offset(muzzle, weapon, target)
	var closing: Vector3 = _closing(muzzle, weapon, target)
	var time: float = intercept_time_3d(offset, closing, weapon.projectile_speed)
	return Vector3.ZERO if time == INF else (offset + closing * time).normalized()


## Flight time of a round that meets `target`, or INF.
static func meeting_time(muzzle: MuzzleState, weapon: WeaponDef, target: CombatTarget) -> float:
	return intercept_time_3d(_offset(muzzle, weapon, target), _closing(muzzle, weapon, target), weapon.projectile_speed)


static func _offset(muzzle: MuzzleState, weapon: WeaponDef, target: CombatTarget) -> Vector3:
	var flat: Vector2 = target.ground_pos - muzzle.origin
	var up: float = 0.0
	if weapon.uses_height(muzzle.height, target.aim_height()):
		up = target.aim_height() - muzzle.height
	return Vector3(flat.x, up, flat.y)


static func _closing(muzzle: MuzzleState, weapon: WeaponDef, target: CombatTarget) -> Vector3:
	var flat: Vector2 = target.velocity - muzzle.velocity
	var up: float = 0.0
	if weapon.uses_height(muzzle.height, target.aim_height()):
		up = target.vertical_speed - muzzle.climb
	return Vector3(flat.x, up, flat.y)


## Angle of a direction above the horizon, radians.
static func elevation_of(direction: Vector3) -> float:
	return atan2(direction.y, Vector2(direction.x, direction.z).length())


## Horizontal unit part of a direction (x, z); ZERO when it is vertical.
static func flat_of(direction: Vector3) -> Vector2:
	return Vector2(direction.x, direction.z).normalized()


## True when a round can meet the height of `target`, for a barrel that may swing `limit` radians away
## from the elevation `base`; the size of the target is taken into account.
static func in_vertical_reach(
	weapon: WeaponDef, muzzle: MuzzleState, target: CombatTarget, direction: Vector3, base: float, limit: float
) -> bool:
	if not weapon.uses_height(muzzle.height, target.aim_height()):
		return weapon.can_hit_band(muzzle.band, target.band) and weapon.reaches_up(target.aim_height() - muzzle.height)
	if not weapon.targets_band(target.band):
		return false
	var miss: float = absf(elevation_of(direction) - base) - limit
	return miss * _offset(muzzle, weapon, target).length() <= target.radius + weapon.hit_height_m


## Unsigned angle in degrees between two non-zero directions.
static func angle_between_deg(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(absf(a.angle_to(b)))


## Hostile, alive target that `weapon` can hit, within `max_range` and whose intercept direction
## is within `cone_deg` of `forward`; the smallest angle wins (ties: nearest). Null if none.
## Targets behind a hill do not count.
static func pick_target(
	muzzle: MuzzleState,
	forward: Vector2,
	weapon: WeaponDef,
	cone_deg: float,
	max_range: float,
	targets: Array[CombatTarget],
	reach: Reach = Reach.SWINGING
) -> CombatTarget:
	var shooter_id: int = muzzle.shooter_id()
	var best: CombatTarget = null
	var best_angle: float = INF
	var best_dist: float = INF
	for target: CombatTarget in targets:
		# Most units are out of range, so the cheapest check comes first (M8-82).
		var dist: float = target.ground_pos.distance_to(muzzle.origin)
		if dist > max_range:
			continue
		if (target.is_ground and not weapon.hits_ground) or (not target.is_ground and not weapon.hits_air):
			continue
		if not target.is_alive() or not Team.is_hostile(muzzle.team, target.team()):
			continue
		if shooter_id != 0 and target.owner_id() == shooter_id:
			continue
		var dir: Vector3 = aim_direction(muzzle, weapon, target)
		var flat: Vector2 = flat_of(dir)
		if flat == Vector2.ZERO:
			continue
		var angle: float = angle_between_deg(forward, flat)
		if angle > cone_deg or not _reaches(reach, muzzle, weapon, target, dir, cone_deg):
			continue
		if reach != Reach.SWINGING:
			angle = Vector2(angle, rad_to_deg(elevation_of(dir) - muzzle.elevation)).length()
		if reach == Reach.ANY_HEIGHT and target.is_ground:
			angle += GROUND_PENALTY_DEG
		var better: bool = angle < best_angle or (is_equal_approx(angle, best_angle) and dist < best_dist)
		if better and muzzle.sees(target):
			best = target
			best_angle = angle
			best_dist = dist
	return best


static func _reaches(
	reach: Reach, muzzle: MuzzleState, weapon: WeaponDef, target: CombatTarget, dir: Vector3, cone_deg: float
) -> bool:
	match reach:
		Reach.ALONG_PATH:
			return in_vertical_reach(weapon, muzzle, target, dir, muzzle.elevation, deg_to_rad(cone_deg))
		Reach.ANY_HEIGHT:
			return (
				weapon.uses_height(muzzle.height, target.aim_height()) or weapon.can_hit_band(muzzle.band, target.band)
			)
	return in_vertical_reach(weapon, muzzle, target, dir, 0.0, deg_to_rad(weapon.max_elevation_deg))
