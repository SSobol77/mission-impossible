# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Aiming solution shown by the gunsight, and gun hits across heights (M8-10).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _gun: GunController
var _muzzle: MuzzleState
var _sight: GunSight


func before_test() -> void:
	_gun = GunController.new(load("res://content/weapons/twin_mg.tres") as WeaponDef)
	_gun.aim_assist_enabled = true
	_gun.follows_path = true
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


## Points the flight path at a place straight ahead, `degrees` off it.
func _fly_toward(metres: float, height: float, degrees: float = 0.0) -> void:
	_muzzle.elevation = atan2(height - _muzzle.height, metres) + deg_to_rad(degrees)


func test_target_in_another_band_asks_to_point_the_flight_path_at_it() -> void:
	for height: float in [300.0, 30.0]:
		_muzzle.elevation = 0.0
		var wrong_way: GunSight.Status = GunSight.Status.CLIMB if height > 120.0 else GunSight.Status.DIVE
		assert_int(_solve(_target(Vector2(0, -350), height))).is_equal(wrong_way)
		_fly_toward(350.0, height)
		assert_int(_solve(_target(Vector2(0, -350), height))).is_equal(GunSight.Status.READY)
		assert_float(_sight.lead_elevation).is_equal_approx(0.0, 1e-5)


func test_ground_target_is_ready_in_a_dive_from_any_height() -> void:
	for own_height: float in [60.0, 120.0, 300.0]:
		_muzzle.height = own_height
		_muzzle.elevation = 0.0
		_fly_toward(400.0, 0.0)
		var tank: CombatTarget = _tank(Vector2(0, -400))
		assert_int(_solve(tank)).is_equal(GunSight.Status.READY)
		assert_bool(_shoot(tank)).is_true()
		_fly_toward(400.0, 0.0, 15.0)
		tank = _tank(Vector2(0, -400))
		assert_int(_solve(tank)).is_equal(GunSight.Status.DIVE)
		assert_bool(_shoot(tank)).is_false()


func _tank(at: Vector2) -> CombatTarget:
	var tank: CombatTarget = _target(at, NAN)
	tank.is_ground = true
	tank.band = AltitudeBand.Band.LOW
	return tank


func test_an_aircraft_comes_before_ground_units() -> void:
	var tank: CombatTarget = _tank(Vector2(0, -300))
	var plane: CombatTarget = _target(Vector2(120, -300), 240.0)
	_sight.pick(_gun, _muzzle, [tank, plane] as Array[CombatTarget])
	assert_object(_sight.target).is_same(plane)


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


## The promise of the sight: READY means that the rounds hit, anything else that they do not.
func test_rounds_hit_exactly_when_the_sight_says_so() -> void:
	for height: float in [30.0, 120.0, 210.0, 300.0]:
		for metres: float in [60.0, 150.0, 300.0, 500.0]:
			for path: float in [0.0, 12.0, -20.0, 45.0]:
				_muzzle.elevation = deg_to_rad(path)
				_check_promise(height, metres)


func _check_promise(height: float, metres: float) -> void:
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
	gun.aim_assist_enabled = _gun.aim_assist_enabled
	gun.follows_path = true
	for i: int in 90:
		gun.update(DT, i < 30, _muzzle, pool.targets(), pool, rng)
		pool.step(DT)
	return target.health.hp < 100.0
