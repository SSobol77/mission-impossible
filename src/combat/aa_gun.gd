# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Light AA gun (docs/04-aircraft-units.md §3): static turret that tracks the nearest hostile
## aircraft it can hit, leads it and fires flak rounds into the ProjectilePool.
##
## Rules:
## - Only aircraft in bands allowed by the weapon's `target_band_mask` are engaged (flak: LOW, MID);
##   the pool enforces the same mask on every round, so HIGH is never hit.
## - The turret yaws at most `traverse_speed`; it fires only when within `fire_tolerance_deg` of
##   the lead solution and `reaction_time` after acquiring the target.
## - Each round gets a random aim error (half-angle by difficulty, seeded `Rng.stream(&"aa")`).
## - The first `ranging_rounds` at a newly engaged target are ranging shots (M8-42): they pass it left and right by
##   `ranging_miss_m` and cannot hurt an aircraft, even one that turns into them. They start again after the target was
##   lost (out of range, HIGH band, behind a hill) or another one was chosen.
## - On death the model is swapped for rubble and a scorch decal (pre-built hidden children, no
##   instantiation in combat) and the gun stops.
## Life cycle, pooling and rubble swap come from GroundSite.
class_name AaGun
extends GroundSite

var gun: GunController
var current_target: CombatTarget

var _engage_time: float = 0.0
var _ranging_left: int = 0
## The gun's weapon without effect on aircraft, for the ranging shots.
var _ranging_weapon: WeaponDef
var _live_weapon: WeaponDef
var _no_assist_targets: Array[CombatTarget] = []


func _configure() -> void:
	var weapon: WeaponDef = load(WEAPON_PATH % definition.weapon_id)
	gun = GunController.new(weapon)
	_live_weapon = weapon
	_ranging_weapon = weapon.duplicate()
	_ranging_weapon.hits_air = false


func _on_activated() -> void:
	gun.refill()
	gun.weapon = _live_weapon
	current_target = null
	_engage_time = 0.0


func _on_deactivated() -> void:
	current_target = null


func _on_destroyed() -> void:
	current_target = null


func _physics_process(delta: float) -> void:
	if health.is_dead() or projectile_pool == null:
		return
	var targets: Array[CombatTarget] = projectile_pool.targets()
	var target: CombatTarget = _select_target(targets)
	if target != current_target:
		current_target = target
		_engage_time = 0.0
		_ranging_left = definition.ranging_rounds
	if target == null:
		return
	_engage_time += delta
	var weapon: WeaponDef = gun.weapon
	var dir: Vector2 = AimSolver.intercept_direction(
		target.ground_pos - _muzzle.origin, target.velocity, weapon.projectile_speed
	)
	if dir == Vector2.ZERO:
		return
	var desired: float = FlightModel.heading_of(dir)
	var remaining: float = slew_towards(desired, delta)
	var aligned: bool = absf(remaining) <= definition.fire_tolerance_deg and _engage_time >= definition.reaction_time
	var rng: RandomNumberGenerator = Rng.stream(&"aa")
	var max_error: float = definition.aim_error_for(difficulty)
	if max_error > 0.0 and projectile_pool != null:
		# An alerted watcher drone of this team (M4-11) sharpens the aim.
		max_error /= DroneEffects.accuracy_factor(_muzzle.origin, _muzzle.team, projectile_pool.targets())
	var aim_error: float = rng.randf_range(-max_error, max_error) if max_error > 0.0 else 0.0
	if _ranging_left > 0:
		aim_error = _ranging_offset(target)
	var aim_heading: float = deg_to_rad(yaw + aim_error)
	_muzzle.forward = Vector2(sin(aim_heading), -cos(aim_heading))
	# Rounds fly at the target's height; the weapon's band mask still applies on every hit test.
	_muzzle.band = target.band
	_muzzle.height = target.height
	_muzzle.climb = 0.0
	if _is_among_hills() and not is_nan(target.height):
		_rise_to(target)
	gun.weapon = _ranging_weapon if _ranging_left > 0 else _live_weapon
	var fired: int = gun.update(delta, aligned, _muzzle, _no_assist_targets, projectile_pool, Rng.stream(&"weapons"))
	gun.weapon = _live_weapon
	_ranging_left = maxi(_ranging_left - fired, 0)


## Aim error of a ranging shot, degrees: past the hull of the target, by turns on either side.
func _ranging_offset(target: CombatTarget) -> float:
	var distance: float = maxf(target.ground_pos.distance_to(_muzzle.origin), 1.0)
	var miss: float = target.radius + _live_weapon.projectile_radius + definition.ranging_miss_m
	var side: float = 1.0 if _ranging_left % 2 == 0 else -1.0
	return side * (rad_to_deg(atan2(miss, distance)) + _live_weapon.spread_deg * 0.5)


## On a map with hills the rounds climb or sink from the gun to the height of the target.
func _rise_to(target: CombatTarget) -> void:
	_muzzle.height = global_position.y + SIGHT_HEIGHT
	var time: float = AimSolver.intercept_time(
		target.ground_pos - _muzzle.origin, target.velocity, gun.weapon.projectile_speed
	)
	_muzzle.climb = (target.height - _muzzle.height) / time if time > 0.0 and time < INF else 0.0


## Nearest alive hostile aircraft in range whose band the weapon may hit; keeps the current target
## while it stays valid to avoid flicking between equidistant targets.
## A decoy in range (M4-08) takes over from a real aircraft.
func _select_target(targets: Array[CombatTarget]) -> CombatTarget:
	# A decoy that burnt out unhurt has left the pool but is still "alive".
	if current_target != null and not targets.has(current_target):
		current_target = null
	if current_target == null or not current_target.is_decoy or not _is_valid_target(current_target):
		var decoy: CombatTarget = nearest_decoy(gun.weapon.range_m, gun.weapon)
		if decoy != null:
			return decoy
	if current_target != null and _is_valid_target(current_target) and sees(current_target):
		return current_target
	var best: CombatTarget = null
	var best_dist: float = INF
	for t: CombatTarget in targets:
		if not _is_valid_target(t):
			continue
		var dist: float = t.ground_pos.distance_squared_to(_muzzle.origin)
		if dist < best_dist and sees(t):
			best_dist = dist
			best = t
	return best


func _is_valid_target(t: CombatTarget) -> bool:
	if t == combat_target or t.is_ground or not t.is_alive():
		return false
	if not Team.is_hostile(definition.team, t.team()):
		return false
	if not gun.weapon.can_hit_band(t.band, t.band) or not gun.weapon.reaches_up(t.height - global_position.y):
		return false
	return t.ground_pos.distance_to(_muzzle.origin) <= gun.weapon.range_m
