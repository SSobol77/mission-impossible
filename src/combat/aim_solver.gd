# SPDX-License-Identifier: GPL-2.0-only
## Pure aiming math on the ground plane (XZ as Vector2): intercept solution for a projectile whose
## velocity is muzzle speed along the aim direction plus the shooter's velocity, and target
## selection inside a cone. No state; shared by player guns, AI pilots and AA.
class_name AimSolver
extends RefCounted

## Shortest flight time used for elevation (s): keeps point-blank shots finite.
const MIN_FLIGHT_TIME: float = 0.02


## Earliest time t > 0 at which a projectile fired now hits a target moving at constant velocity.
## `rel_pos` = target - shooter, `rel_vel` = target velocity - shooter velocity (the projectile
## inherits the shooter's velocity), `speed` = muzzle speed. Returns INF when no solution exists.
static func intercept_time(rel_pos: Vector2, rel_vel: Vector2, speed: float) -> float:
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
	var best: float = INF
	for t: float in [t1, t2]:
		if t > 0.0 and t < best:
			best = t
	return best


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


## Climb rate (m/s) of a round that meets the target's height at its intercept time.
static func elevation_speed(height: float, target: CombatTarget, time: float) -> float:
	return (target.height - height) / maxf(time, MIN_FLIGHT_TIME) + target.vertical_speed


## True when `weapon` fired from `height` (NAN = unknown) in `band` can meet the target's height after
## `time` seconds: within the elevation limit for aircraft guns, else by the band rules.
static func in_vertical_reach(
	weapon: WeaponDef, band: AltitudeBand.Band, height: float, target: CombatTarget, time: float
) -> bool:
	if not weapon.uses_height(height, target.height, target.is_ground):
		return weapon.can_hit_band(band, target.band)
	if not weapon.targets_band(target.band):
		return false
	var miss: float = absf(elevation_speed(height, target, time)) - weapon.max_climb_speed()
	return miss * maxf(time, MIN_FLIGHT_TIME) <= target.radius + weapon.hit_height_m


## Unsigned angle in degrees between two non-zero directions.
static func angle_between_deg(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(absf(a.angle_to(b)))


## Hostile, alive target that `weapon` can hit, within `max_range` and whose intercept direction
## is within `cone_deg` of `forward`; the smallest angle wins (ties: nearest). Null if none.
## With `any_height` aircraft beyond the vertical reach count too.
static func pick_target(
	muzzle: MuzzleState,
	forward: Vector2,
	weapon: WeaponDef,
	cone_deg: float,
	max_range: float,
	targets: Array[CombatTarget],
	any_height: bool = false
) -> CombatTarget:
	var shooter_id: int = muzzle.shooter_id()
	var best: CombatTarget = null
	var best_angle: float = INF
	var best_dist: float = INF
	for target: CombatTarget in targets:
		if not target.is_alive() or not Team.is_hostile(muzzle.team, target.team()):
			continue
		if shooter_id != 0 and target.owner_id() == shooter_id:
			continue
		if (target.is_ground and not weapon.hits_ground) or (not target.is_ground and not weapon.hits_air):
			continue
		var rel: Vector2 = target.ground_pos - muzzle.origin
		var dist: float = rel.length()
		if dist > max_range:
			continue
		var rel_vel: Vector2 = target.velocity - muzzle.velocity
		var time: float = intercept_time(rel, rel_vel, weapon.projectile_speed)
		if time == INF:
			continue
		var dir: Vector2 = (rel + rel_vel * time).normalized()
		if dir == Vector2.ZERO:
			continue
		if (
			not (any_height and not target.is_ground)
			and not in_vertical_reach(weapon, muzzle.band, muzzle.height, target, time)
		):
			continue
		var angle: float = angle_between_deg(forward, dir)
		if angle > cone_deg:
			continue
		if angle < best_angle or (is_equal_approx(angle, best_angle) and dist < best_dist):
			best = target
			best_angle = angle
			best_dist = dist
	return best
