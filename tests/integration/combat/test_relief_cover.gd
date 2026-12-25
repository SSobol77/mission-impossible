# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hills as cover (M8-32): rounds, missiles, bombs and lines of sight over a TerrainFloorDef.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const MAPS: Array[String] = ["green_plateau", "death_valley"]

var _gun: WeaponDef = load("res://content/weapons/twin_mg.tres")
var _missile: WeaponDef = load("res://content/weapons/ir_missile.tres")
var _bomb: WeaponDef = load("res://content/weapons/bomb_250.tres")
var _glide_bomb: WeaponDef = load("res://content/weapons/glide_bomb.tres")
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func before_test() -> void:
	_rng.seed = 7


## A ridge of 150 m along X at z = -300, 200 m wide at its foot, on flat ground.
func _ridge() -> TerrainFloorDef:
	var relief: TerrainFloorDef = TerrainFloorDef.new()
	relief.origin = Vector2(-1500.0, -1500.0)
	relief.cell_size = 25.0
	relief.columns = 121
	for row: int in 121:
		var z: float = -1500.0 + row * 25.0
		for column: int in 121:
			relief.heights.append(maxf(150.0 - absf(z + 300.0) * 1.5, 0.0))
	return relief


func _pool(relief: TerrainFloorDef) -> ProjectilePool:
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	pool.relief = relief
	return pool


func _target(at: Vector2, height: float, ground: bool = false) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(1000.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 8.0, AltitudeBand.Band.LOW, at)
	target.is_ground = ground
	if ground:
		target.ground_height = height
	else:
		target.reset(at, AltitudeBand.Band.LOW, height)
	return target


func _muzzle(height: float, relief: TerrainFloorDef) -> MuzzleState:
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.band = AltitudeBand.Band.LOW
	muzzle.height = height
	muzzle.team = Team.Faction.BLUE
	muzzle.relief = relief
	return muzzle


func test_line_of_sight() -> void:
	var relief: TerrainFloorDef = _ridge()
	assert_bool(relief.hides(Vector3(0, 60, 0), Vector3(0, 60, -600))).is_true()
	assert_bool(relief.hides(Vector3(0, 160, 0), Vector3(0, 160, -600))).is_false()
	assert_bool(relief.hides(Vector3(0, 60, 0), Vector3(500, 60, 0))).is_false()
	# From the top of the ridge both sides are open.
	assert_bool(relief.hides(Vector3(0, 154, -300), Vector3(0, 60, -600))).is_false()


func test_rounds_stop_at_a_hill_and_pass_without_one() -> void:
	for relief: TerrainFloorDef in [_ridge(), null]:
		var pool: ProjectilePool = _pool(relief)
		var target: CombatTarget = _target(Vector2(0, -550), 60.0)
		pool.register_target(target)
		var struck: Array[Vector2] = []
		pool.ground_struck.connect(func(at: Vector2) -> void: struck.append(at))
		pool.fire_from(_gun, _muzzle(60.0, relief), Vector2(0, -1), 0.0, _rng)
		for i: int in 120:
			pool.step(DT)
		assert_int(pool.active_count()).is_equal(0)
		assert_bool(target.health.hp < 1000.0).is_equal(relief == null)
		if relief != null:
			assert_int(struck.size()).is_equal(1)
			# The slope reaches 60 m at z = -240.
			assert_float(struck[0].y).is_equal_approx(-240.0, 3.0)


func test_rounds_hit_a_gun_that_stands_on_a_hill() -> void:
	var relief: TerrainFloorDef = _ridge()
	var pool: ProjectilePool = _pool(relief)
	var target: CombatTarget = _target(Vector2(0, -300), 150.0, true)
	pool.register_target(target)
	var muzzle: MuzzleState = _muzzle(200.0, relief)
	var aim: Vector3 = AimSolver.aim_direction(muzzle, _gun, target)
	pool.fire_from(_gun, muzzle, AimSolver.flat_of(aim), AimSolver.elevation_of(aim), _rng)
	for i: int in 60:
		pool.step(DT)
	assert_float(target.health.hp).is_less(1000.0)


func test_seeker_does_not_lock_through_a_hill() -> void:
	var relief: TerrainFloorDef = _ridge()
	var targets: Array[CombatTarget] = [_target(Vector2(0, -600), 60.0)]
	for height: float in [60.0, 170.0]:
		var tracker: LockOnTracker = LockOnTracker.new(_missile)
		for i: int in 600:
			tracker.update(DT, _muzzle(height, relief), targets)
		# From above the crest line the far side is visible.
		assert_bool(tracker.is_locked).is_equal(not relief.hides(Vector3(0, height, 0), targets[0].aim_point()))
		tracker.reset()
	assert_bool(relief.hides(Vector3(0, 60, 0), targets[0].aim_point())).is_true()


func test_missile_flies_into_the_hill() -> void:
	for relief: TerrainFloorDef in [_ridge(), null]:
		var pool: MissilePool = auto_free(MissilePool.new())
		pool.relief = relief
		var target: CombatTarget = _target(Vector2(0, -700), 60.0)
		var struck: Array[Vector2] = []
		pool.ground_struck.connect(func(at: Vector2) -> void: struck.append(at))
		pool.fire(_missile, _muzzle(60.0, relief), target)
		for i: int in 600:
			pool.step(DT)
		assert_int(struck.size()).is_equal(1 if relief != null else 0)
		assert_bool(target.health.hp < 1000.0).is_equal(relief == null)
		assert_int(target.incoming_missiles).is_equal(0)


func test_bomb_lands_on_the_slope_where_the_sight_showed_it() -> void:
	for weapon: WeaponDef in [_bomb, _glide_bomb]:
		var relief: TerrainFloorDef = _ridge()
		var pool: BombPool = auto_free(BombPool.new())
		pool.projectile_pool = _pool(relief)
		var target: CombatTarget = _target(Vector2(0, -260), 90.0, true)
		pool.projectile_pool.register_target(target)
		var muzzle: MuzzleState = _muzzle(200.0, relief)
		muzzle.velocity = Vector2(0, -90)
		var bay: BombBay = BombBay.new(weapon, 1)
		var shown: Vector2 = bay.impact_preview(muzzle, 200.0)
		var flat: Vector2 = BombPool.predict_impact(muzzle.origin, muzzle.velocity, 200.0, weapon.fall_gravity)
		assert_float(shown.length()).is_less(flat.length() - 10.0)
		var landed: Array[Vector2] = []
		pool.bomb_impact.connect(func(at: Vector2, _w: WeaponDef, _hits: int) -> void: landed.append(at))
		pool.drop(weapon, muzzle, 200.0)
		for i: int in 600:
			pool.step(DT)
		assert_int(landed.size()).is_equal(1)
		assert_float(landed[0].distance_to(shown)).is_less(3.0)


func test_bomb_without_relief_uses_the_closed_formula() -> void:
	assert_float(BombPool.landing_time(Vector2.ZERO, Vector2(0, -90), 120.0, 30.0, null)).is_equal(
		BombPool.fall_time(120.0, 30.0)
	)


func test_maps_carry_their_relief_and_every_gun_stands_on_it() -> void:
	for key: String in MAPS:
		var relief: TerrainFloorDef = load("res://content/maps/%s/relief.tres" % key)
		assert_array(Array(relief.validate())).is_empty()
		var map: Node = auto_free((load("res://content/maps/%s/map.tscn" % key) as PackedScene).instantiate())
		assert_object(map.get_meta(&"relief")).is_same(relief)
		var skirmish: SkirmishMapDef = load("res://content/maps/%s/skirmish.tres" % key)
		for site: Vector3 in skirmish.aa_positions:
			assert_float(relief.height_at(site.x, site.z)).is_equal_approx(site.y, 2.5)
