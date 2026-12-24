# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const IR: String = "res://content/weapons/ir_missile.tres"

var _pool: MissilePool
var _muzzle: MuzzleState
var _weapon: WeaponDef


func before_test() -> void:
	_pool = auto_free(MissilePool.new())
	_pool.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_pool)
	_pool.set_physics_process(false)
	_weapon = (load(IR) as WeaponDef).duplicate()
	_muzzle = MuzzleState.new()
	_muzzle.team = Team.Faction.BLUE
	_muzzle.forward = Vector2(0, -1)
	_muzzle.velocity = Vector2(0, -80)


func _enemy(pos: Vector2, vel: Vector2) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var t: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, pos)
	t.velocity = vel
	return t


## Moves the target in a straight line and steps the pool; returns seconds until the pool is empty.
func _fly(target: CombatTarget, seconds: float) -> float:
	var t: float = 0.0
	while t < seconds and _pool.active_count() > 0:
		target.update(target.ground_pos + target.velocity * DT, target.band, target.velocity)
		_pool.step(DT)
		t += DT
	return t


func test_missile_hits_non_manoeuvring_crossing_target() -> void:
	# Fixed geometry: target 600 m ahead, 80 m right, crossing left-to-right at 80 m/s (fighter cruise).
	var target: CombatTarget = _enemy(Vector2(80, -600), Vector2(80, 0))
	var hits: Array[float] = []
	_pool.missile_hit.connect(
		func(_t: CombatTarget, applied: float, _w: WeaponDef, _at: Vector2) -> void: hits.append(applied)
	)
	assert_int(_pool.fire(_weapon, _muzzle, target)).is_greater_equal(0)
	assert_int(target.incoming_missiles).is_equal(1)
	var elapsed: float = _fly(target, _weapon.fuel_time + 0.5)
	assert_array(hits).is_equal([60.0])
	assert_float(target.health.hp).is_equal(40.0)
	assert_float(elapsed).is_less(_weapon.fuel_time)
	assert_int(target.incoming_missiles).is_equal(0)


func test_missile_hits_receding_and_head_on_targets() -> void:
	for vel: Vector2 in [Vector2(0, -90), Vector2(0, 100), Vector2(-60, -60)]:
		var target: CombatTarget = _enemy(Vector2(-40, -500), vel)
		_pool.fire(_weapon, _muzzle, target)
		_fly(target, _weapon.fuel_time + 0.5)
		assert_float(target.health.hp).is_equal(40.0)


func test_missile_follows_target_into_adjacent_band() -> void:
	var target: CombatTarget = _enemy(Vector2(0, -500), Vector2(60, 0))
	target.band = AltitudeBand.Band.HIGH
	_pool.fire(_weapon, _muzzle, target)
	_fly(target, _weapon.fuel_time + 0.5)
	assert_float(target.health.hp).is_equal(40.0)


func test_missile_burns_out_against_target_it_cannot_reach() -> void:
	# Missile 240 m/s chasing a 140 m/s target from 1,000 m needs ~10 s of motor, but fuel is 5 s,
	# so the missile expires harmlessly.
	var expired: Array[Vector2] = []
	_pool.missile_expired.connect(func(at: Vector2) -> void: expired.append(at))
	var target: CombatTarget = _enemy(Vector2(0, -1000), Vector2(0, -140))
	_pool.fire(_weapon, _muzzle, target)
	_fly(target, _weapon.fuel_time + 0.5)
	assert_float(target.health.hp).is_equal(100.0)
	assert_int(expired.size()).is_equal(1)
	assert_int(target.incoming_missiles).is_equal(0)


func test_flares_with_zero_resistance_always_decoy() -> void:
	_weapon.decoy_resistance = 0.0
	var target: CombatTarget = _enemy(Vector2(80, -600), Vector2(80, 0))
	_pool.fire(_weapon, _muzzle, target)
	_pool.fire(_weapon, _muzzle, target)
	assert_int(target.incoming_missiles).is_equal(2)
	for i: int in 30:
		_pool.step(DT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	assert_int(_pool.deploy_flares(target, rng)).is_equal(2)
	assert_int(target.incoming_missiles).is_equal(0)
	_fly(target, _weapon.fuel_time + 0.5)
	assert_float(target.health.hp).is_equal(100.0)


func test_flares_with_full_resistance_never_decoy() -> void:
	_weapon.decoy_resistance = 1.0
	var target: CombatTarget = _enemy(Vector2(80, -600), Vector2(80, 0))
	_pool.fire(_weapon, _muzzle, target)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	assert_int(_pool.deploy_flares(target, rng)).is_equal(0)
	_fly(target, _weapon.fuel_time + 0.5)
	assert_float(target.health.hp).is_equal(40.0)


func test_flares_only_affect_missiles_on_that_target() -> void:
	_weapon.decoy_resistance = 0.0
	var a: CombatTarget = _enemy(Vector2(80, -600), Vector2(80, 0))
	var b: CombatTarget = _enemy(Vector2(-80, -600), Vector2(-80, 0))
	_pool.fire(_weapon, _muzzle, a)
	_pool.fire(_weapon, _muzzle, b)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	assert_int(_pool.deploy_flares(a, rng)).is_equal(1)
	assert_int(b.incoming_missiles).is_equal(1)


func test_launching_adds_no_nodes() -> void:
	var added: Array[int] = [0]
	var counter: Callable = func(_n: Node) -> void: added[0] += 1
	get_tree().node_added.connect(counter)
	for i: int in 20:
		_pool.fire(_weapon, _muzzle, _enemy(Vector2(0, -600), Vector2.ZERO))
		_pool.step(DT)
	get_tree().node_added.disconnect(counter)
	assert_int(added[0]).is_equal(0)
