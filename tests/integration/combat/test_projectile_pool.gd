# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const TWIN_MG: String = "res://content/weapons/twin_mg.tres"
const DT: float = 1.0 / 60.0
## Fastest aircraft in docs/04 §1 (scout max speed), the worst case for tunnelling.
const MAX_AIRCRAFT_SPEED: float = 140.0

var _pool: ProjectilePool
var _weapon: WeaponDef
var _rng: RandomNumberGenerator
var _added_nodes: int = 0


func before_test() -> void:
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 64
	add_child(_pool)
	_pool.set_physics_process(false)
	var shared: WeaponDef = load(TWIN_MG)
	_weapon = shared.duplicate()
	_weapon.spread_deg = 0.0
	_rng = RandomNumberGenerator.new()
	_rng.seed = 7
	_added_nodes = 0


## A unit node with a Health child, wrapped in a CombatTarget registered with the pool.
func _target(pos: Vector2, team: Team.Faction = Team.Faction.RED, radius: float = 6.0) -> CombatTarget:
	var unit: Node = auto_free(Node.new())
	var health: Health = Health.new()
	unit.add_child(health)
	add_child(unit)
	health.configure(1000.0, 0.0, team)
	var target: CombatTarget = CombatTarget.new(health, radius, AltitudeBand.Band.MID, pos)
	_pool.register_target(target)
	return target


func _fire(origin: Vector2, dir: Vector2, inherited: Vector2 = Vector2.ZERO, shooter: Node = null) -> int:
	return _pool.fire(_weapon, origin, AltitudeBand.Band.MID, dir, inherited, Team.Faction.BLUE, shooter, _rng)


func _on_node_added(_node: Node) -> void:
	_added_nodes += 1


func test_firing_never_adds_nodes() -> void:
	_target(Vector2(0, -300))
	get_tree().node_added.connect(_on_node_added)
	for i: int in 600:
		if i % 4 == 0:
			_fire(Vector2.ZERO, Vector2(0, -1))
		_pool.step(DT)
	get_tree().node_added.disconnect(_on_node_added)
	assert_int(_added_nodes).is_equal(0)


func test_round_hits_and_damages_target() -> void:
	var target: CombatTarget = _target(Vector2(0, -200))
	var hits: Array[float] = []
	var record: Callable = func(_t: CombatTarget, applied: float, _w: WeaponDef, _at: Vector2) -> void:
		hits.append(applied)
	_pool.projectile_hit.connect(record)
	_fire(Vector2.ZERO, Vector2(0, -1))
	for i: int in 60:
		_pool.step(DT)
	assert_array(hits).is_equal([8.0])
	assert_float(target.health.hp).is_equal(992.0)
	assert_int(_pool.active_count()).is_equal(0)


func test_no_tunnelling_head_on_at_max_relative_speed() -> void:
	# Closing speed = muzzle 600 + shooter 140 + target 140 = 880 m/s, i.e. 14.7 m per tick at
	# 60 Hz and 29 m at 30 Hz, both far larger than the 13 m hit diameter.
	for dt: float in [DT, 1.0 / 30.0]:
		var target: CombatTarget = _target(Vector2(0, -400))
		_fire(Vector2.ZERO, Vector2(0, -1), Vector2(0, -MAX_AIRCRAFT_SPEED))
		var hp_before: float = target.health.hp
		for i: int in int(1.2 / dt):
			var next: Vector2 = target.ground_pos + Vector2(0, MAX_AIRCRAFT_SPEED * dt)
			target.update(next, AltitudeBand.Band.MID)
			_pool.step(dt)
		assert_float(target.health.hp).is_less(hp_before)
		_pool.unregister_target(target)


func test_no_tunnelling_for_crossing_target() -> void:
	# Target crosses the line of fire at max speed; checked over many seeded phase offsets.
	var hits: int = 0
	for phase: int in 40:
		var start_x: float = -35.0 - float(phase) * 0.37
		var target: CombatTarget = _target(Vector2(start_x, -150), Team.Faction.RED, 6.0)
		var hp_before: float = target.health.hp
		_fire(Vector2.ZERO, Vector2(0, -1))
		for i: int in 40:
			target.update(target.ground_pos + Vector2(MAX_AIRCRAFT_SPEED * DT, 0), AltitudeBand.Band.MID)
			_pool.step(DT)
		# Analytic closest approach of the round relative to the target centre:
		# rel(t) = A + V t with A = (-start_x, 150), V = (-140, -600); miss distance = |A x V| / |V|.
		var rel_start: Vector2 = Vector2(-start_x, 150.0)
		var rel_vel: Vector2 = Vector2(-MAX_AIRCRAFT_SPEED, -_weapon.projectile_speed)
		var miss: float = absf(rel_start.cross(rel_vel)) / rel_vel.length()
		var reach: float = 6.0 + _weapon.projectile_radius
		if miss < reach - 0.05:
			hits += 1
			assert_float(target.health.hp).is_less(hp_before)
		elif miss > reach + 0.05:
			assert_float(target.health.hp).is_equal(hp_before)
		_pool.unregister_target(target)
	# The sweep must include both hits and misses to be meaningful.
	assert_int(hits).is_between(5, 35)


func test_band_rule_blocks_other_band() -> void:
	var target: CombatTarget = _target(Vector2(0, -100))
	target.reset(target.ground_pos, AltitudeBand.Band.HIGH)
	_fire(Vector2.ZERO, Vector2(0, -1))
	for i: int in 60:
		_pool.step(DT)
	assert_float(target.health.hp).is_equal(1000.0)


func test_rounds_pass_through_friendlies() -> void:
	var friend: CombatTarget = _target(Vector2(0, -100), Team.Faction.BLUE)
	var enemy: CombatTarget = _target(Vector2(0, -200), Team.Faction.RED)
	_fire(Vector2.ZERO, Vector2(0, -1))
	for i: int in 60:
		_pool.step(DT)
	assert_float(friend.health.hp).is_equal(1000.0)
	assert_float(enemy.health.hp).is_equal(992.0)


func test_shooter_never_hits_itself_even_with_friendly_fire() -> void:
	var shooter: CombatTarget = _target(Vector2.ZERO, Team.Faction.BLUE)
	var wingman: CombatTarget = _target(Vector2(0, -100), Team.Faction.BLUE)
	shooter.health.friendly_fire = true
	wingman.health.friendly_fire = true
	# Fired from the centre of the shooter's own hit circle.
	_fire(Vector2.ZERO, Vector2(0, -1), Vector2.ZERO, shooter.health.get_parent())
	for i: int in 60:
		_pool.step(DT)
	assert_float(shooter.health.hp).is_equal(1000.0)
	assert_float(wingman.health.hp).is_equal(992.0)


func test_dead_targets_are_ignored() -> void:
	var dead: CombatTarget = _target(Vector2(0, -100))
	dead.health.apply_damage(DamageInfo.new(5000.0))
	var behind: CombatTarget = _target(Vector2(0, -200))
	_fire(Vector2.ZERO, Vector2(0, -1))
	for i: int in 60:
		_pool.step(DT)
	assert_float(behind.health.hp).is_equal(992.0)


func test_rounds_expire_at_range() -> void:
	_fire(Vector2.ZERO, Vector2(0, -1))
	var ticks: int = 0
	while _pool.active_count() > 0 and ticks < 1000:
		_pool.step(DT)
		ticks += 1
	assert_float(ticks * DT).is_equal_approx(_weapon.lifetime(), DT + 1e-6)


func test_full_pool_drops_and_recovers() -> void:
	for i: int in 64:
		assert_int(_fire(Vector2.ZERO, Vector2(0, -1))).is_greater_equal(0)
	assert_int(_fire(Vector2.ZERO, Vector2(0, -1))).is_equal(-1)
	assert_int(_pool.dropped_count).is_equal(1)
	for i: int in 120:
		_pool.step(DT)
	assert_int(_pool.active_count()).is_equal(0)
	assert_int(_fire(Vector2.ZERO, Vector2(0, -1))).is_greater_equal(0)


func test_spread_is_deterministic_for_a_seed() -> void:
	_weapon.spread_deg = 4.0
	var hits_a: PackedVector2Array = _spread_pattern(99)
	var hits_b: PackedVector2Array = _spread_pattern(99)
	var hits_c: PackedVector2Array = _spread_pattern(100)
	assert_bool(hits_a == hits_b).is_true()
	assert_bool(hits_a == hits_c).is_false()


func _spread_pattern(seed_value: int) -> PackedVector2Array:
	_rng.seed = seed_value
	var out: PackedVector2Array = PackedVector2Array()
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	pool.capacity = 16
	add_child(pool)
	pool.set_physics_process(false)
	for i: int in 8:
		pool.fire(
			_weapon, Vector2.ZERO, AltitudeBand.Band.MID, Vector2(0, -1), Vector2.ZERO, Team.Faction.BLUE, null, _rng
		)
	pool.step(0.5)
	for i: int in 8:
		out.append(pool.position_of(i))
	return out
