# SPDX-License-Identifier: GPL-2.0-only
## Aiming solution shown by the gunsight, and gun hits across heights (M8-10).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _gun: GunController
var _muzzle: MuzzleState
var _sight: GunSight


func before_test() -> void:
	_gun = GunController.new(load("res://content/weapons/twin_mg.tres") as WeaponDef)
	_gun.aim_assist_enabled = true
	_muzzle = MuzzleState.new()
	_muzzle.team = Team.Faction.BLUE
	_muzzle.height = 120.0
	_sight = GunSight.new()


func _target(at: Vector2, height: float) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 8.0, AltitudeBand.Band.MID, at)
	target.reset(at, AltitudeBand.Band.MID, height)
	return target


func _solve(target: CombatTarget) -> GunSight.Status:
	_sight.pick(_gun, _muzzle, [target] as Array[CombatTarget])
	_sight.update(_gun, _muzzle)
	return _sight.status


func test_no_target() -> void:
	assert_int(_solve(_target(Vector2(0, 400), 120.0))).is_equal(GunSight.Status.NO_TARGET)


func test_status_follows_geometry() -> void:
	assert_int(_solve(_target(Vector2(0, -300), 120.0))).is_equal(GunSight.Status.READY)
	assert_int(_solve(_target(Vector2(120, -300), 120.0))).is_equal(GunSight.Status.OFF_AXIS)
	assert_float(_sight.lead_offset).is_greater(0.0)
	assert_int(_solve(_target(Vector2(-120, -300), 120.0))).is_equal(GunSight.Status.OFF_AXIS)
	assert_float(_sight.lead_offset).is_less(0.0)
	assert_int(_solve(_target(Vector2(0, -800), 120.0))).is_equal(GunSight.Status.FAR)
	assert_int(_solve(_target(Vector2(0, -100), 300.0))).is_equal(GunSight.Status.CLIMB)
	assert_float(_sight.height_difference).is_equal(180.0)
	assert_int(_solve(_target(Vector2(0, -60), 30.0))).is_equal(GunSight.Status.DIVE)


func test_target_in_another_band_is_reachable_from_a_distance() -> void:
	assert_int(_solve(_target(Vector2(0, -350), 300.0))).is_equal(GunSight.Status.READY)
	assert_int(_solve(_target(Vector2(0, -350), 30.0))).is_equal(GunSight.Status.READY)


func test_without_aim_assist_the_nose_must_point_at_the_target() -> void:
	_gun.aim_assist_enabled = false
	assert_int(_solve(_target(Vector2(20, -300), 120.0))).is_equal(GunSight.Status.OFF_AXIS)
	assert_int(_solve(_target(Vector2(2, -300), 120.0))).is_equal(GunSight.Status.READY)


func test_dead_target_clears_the_sight() -> void:
	var target: CombatTarget = _target(Vector2(0, -300), 120.0)
	_solve(target)
	target.health.apply_damage(DamageInfo.new(1000.0))
	_sight.update(_gun, _muzzle)
	assert_int(_sight.status).is_equal(GunSight.Status.NO_TARGET)


## The promise of the sight: READY means that the rounds hit, CLIMB and DIVE that they do not.
func test_rounds_hit_exactly_when_the_sight_says_so() -> void:
	for height: float in [30.0, 120.0, 210.0, 300.0]:
		for metres: float in [60.0, 150.0, 300.0, 500.0]:
			var target: CombatTarget = _target(Vector2(0, -metres), height)
			var status: GunSight.Status = _solve(target)
			var hurt: bool = _shoot(target)
			(
				assert_bool(hurt)
				. override_failure_message("height %s distance %s status %s hurt %s" % [height, metres, status, hurt])
				. is_equal(status == GunSight.Status.READY)
			)


func _shoot(target: CombatTarget) -> bool:
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	pool.register_target(target)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var gun: GunController = GunController.new(_gun.weapon)
	gun.aim_assist_enabled = true
	for i: int in 90:
		gun.update(DT, i < 30, _muzzle, pool.targets(), pool, rng)
		pool.step(DT)
	return target.health.hp < 100.0
