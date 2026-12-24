# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _rng: RandomNumberGenerator
var _muzzle: MuzzleState
var _targets: Array[CombatTarget] = []


func before_test() -> void:
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 256
	add_child(_pool)
	_pool.set_physics_process(false)
	_rng = RandomNumberGenerator.new()
	_rng.seed = 3
	_muzzle = MuzzleState.new()
	_muzzle.team = Team.Faction.BLUE
	_muzzle.forward = Vector2(0, -1)
	_targets = []


func _gun(spread: float = 0.0) -> GunController:
	var w: WeaponDef = (load("res://content/weapons/twin_mg.tres") as WeaponDef).duplicate()
	w.spread_deg = spread
	return GunController.new(w)


func _enemy(pos: Vector2, vel: Vector2 = Vector2.ZERO) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(1000.0, 0.0, Team.Faction.RED)
	var t: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, pos)
	t.velocity = vel
	_targets.append(t)
	_pool.register_target(t)
	return t


func test_fire_rate_is_exact_over_time() -> void:
	var gun: GunController = _gun()
	var fired: int = 0
	for i: int in 600:
		fired += gun.update(DT, true, _muzzle, _targets, _pool, _rng)
	# 10 s at 14 rps; the first round leaves on the first tick.
	assert_int(fired).is_between(140, 141)


func test_fire_rate_above_tick_rate() -> void:
	var gun: GunController = _gun()
	gun.weapon.fire_rate = 150.0
	var fired: int = 0
	for i: int in 60:
		fired += gun.update(DT, true, _muzzle, _targets, _pool, _rng)
	assert_int(fired).is_between(150, 151)


func test_released_trigger_does_not_bank_rounds() -> void:
	var gun: GunController = _gun()
	for i: int in 120:
		gun.update(DT, false, _muzzle, _targets, _pool, _rng)
	assert_int(gun.update(DT, true, _muzzle, _targets, _pool, _rng)).is_equal(1)


func test_ammo_limits_and_refill() -> void:
	var gun: GunController = _gun()
	gun.weapon.ammo = 5
	gun.refill()
	var fired: int = 0
	for i: int in 120:
		fired += gun.update(DT, true, _muzzle, _targets, _pool, _rng)
	assert_int(fired).is_equal(5)
	assert_int(gun.ammo_left).is_equal(0)
	gun.refill()
	assert_int(gun.ammo_left).is_equal(5)


func test_auto_fire_only_with_valid_target_in_cone() -> void:
	var gun: GunController = _gun()
	gun.auto_fire_enabled = true
	# No targets: never fires.
	for i: int in 30:
		assert_int(gun.update(DT, false, _muzzle, _targets, _pool, _rng)).is_equal(0)
	# Enemy well outside the 6 degree cone (45 degrees off the nose).
	_enemy(Vector2(300, -300))
	for i: int in 30:
		assert_int(gun.update(DT, false, _muzzle, _targets, _pool, _rng)).is_equal(0)
	# Enemy in the cone but beyond range.
	_enemy(Vector2(0, -2000))
	assert_int(gun.update(DT, false, _muzzle, _targets, _pool, _rng)).is_equal(0)
	# Friendly in the cone: no auto-fire either.
	var friend_health: Health = auto_free(Health.new())
	friend_health.configure(100.0, 0.0, Team.Faction.BLUE)
	_targets.append(CombatTarget.new(friend_health, 6.0, AltitudeBand.Band.MID, Vector2(0, -200)))
	assert_int(gun.update(DT, false, _muzzle, _targets, _pool, _rng)).is_equal(0)
	# Valid enemy straight ahead in range: fires.
	_enemy(Vector2(10, -400))
	assert_int(gun.update(DT, false, _muzzle, _targets, _pool, _rng)).is_equal(1)
	assert_object(gun.assist_target).is_not_null()


func test_aim_assist_bends_muzzle_within_cone_and_hits_crossing_target() -> void:
	var gun: GunController = _gun()
	gun.aim_assist_enabled = true
	var target: CombatTarget = _enemy(Vector2(-15, -300), Vector2(60, 0))
	gun.update(DT, true, _muzzle, _targets, _pool, _rng)
	assert_object(gun.assist_target).is_same(target)
	var angle: float = AimSolver.angle_between_deg(_muzzle.forward, gun.aim_direction)
	assert_float(angle).is_greater(0.0)
	assert_float(angle).is_less_equal(gun.weapon.aim_assist_cone_deg)
	# Fly the round and the target: the assisted round must hit.
	for i: int in 60:
		target.update(target.ground_pos + target.velocity * DT, target.band, target.velocity)
		_pool.step(DT)
	assert_float(target.health.hp).is_less(1000.0)


func test_without_assist_muzzle_follows_nose() -> void:
	var gun: GunController = _gun()
	_enemy(Vector2(-15, -300), Vector2(60, 0))
	gun.update(DT, true, _muzzle, _targets, _pool, _rng)
	assert_object(gun.aim_direction).is_equal(Vector2(0, -1))
	assert_bool(gun.has_lead).is_true()


func test_lead_indicator_matches_analytic_intercept() -> void:
	var gun: GunController = _gun()
	_enemy(Vector2(0, -400), Vector2(100, 0))
	gun.update(DT, false, _muzzle, _targets, _pool, _rng)
	var t: float = 400.0 / sqrt(350000.0)
	assert_bool(gun.has_lead).is_true()
	assert_float(gun.lead_point.x).is_equal_approx(100.0 * t, 1e-3)
	assert_float(gun.lead_point.y).is_equal_approx(-400.0, 1e-3)
