# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const SCENE: String = "res://src/combat/aa_gun.tscn"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _aa: AaGun


func before_test() -> void:
	Rng.seed_mission(1234)
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 256
	add_child(_pool)
	_pool.set_physics_process(false)
	_aa = (load(SCENE) as PackedScene).instantiate()
	add_child(_aa)
	auto_free(_aa)
	_aa.set_physics_process(false)
	_aa.projectile_pool = _pool
	_pool.register_target(_aa.combat_target)


func _blue(pos: Vector2, band: AltitudeBand.Band, vel: Vector2 = Vector2.ZERO) -> CombatTarget:
	var unit: Node = auto_free(Node.new())
	var health: Health = Health.new()
	unit.add_child(health)
	add_child(unit)
	health.configure(1000.0, 0.0, Team.Faction.BLUE)
	var t: CombatTarget = CombatTarget.new(health, 6.0, band, pos)
	t.velocity = vel
	_pool.register_target(t)
	return t


## Steps target motion, the AA gun and the pool in tick order for `seconds`.
func _run(target: CombatTarget, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		target.update(target.ground_pos + target.velocity * DT, target.band, target.velocity)
		_aa._physics_process(DT)
		_pool.step(DT)


func test_definition_and_scene_contract() -> void:
	assert_array(Array(_aa.definition.validate())).is_empty()
	assert_float(_aa.health.max_hp).is_equal(80.0)
	assert_bool(_aa.combat_target.is_ground).is_true()
	assert_str(String(_aa.gun.weapon.id)).is_equal("flak_gun")
	assert_int(_aa.gun.weapon.target_band_mask).is_equal(WeaponDef.BAND_MASK_LOW | WeaponDef.BAND_MASK_MID)


func test_aa_cannot_hit_aircraft_in_high_band() -> void:
	# Directly overhead orbit-like pass inside weapon range for 10 s.
	var target: CombatTarget = _blue(Vector2(-200, -150), AltitudeBand.Band.HIGH, Vector2(40, 0))
	_run(target, 10.0)
	assert_float(target.health.hp).is_equal(1000.0)
	assert_int(_aa.gun.rounds_fired_total).is_equal(0)
	assert_object(_aa.current_target).is_null()


func test_high_band_is_immune_even_to_rounds_fired_through_it() -> void:
	# Force flak rounds along a line through a HIGH target: the band mask blocks every hit.
	var target: CombatTarget = _blue(Vector2(0, -200), AltitudeBand.Band.HIGH)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for i: int in 20:
		_pool.fire(
			_aa.gun.weapon,
			Vector2.ZERO,
			AltitudeBand.Band.HIGH,
			Vector2(0, -1),
			Vector2.ZERO,
			Team.Faction.RED,
			_aa,
			rng
		)
	for i: int in 120:
		_pool.step(DT)
	assert_float(target.health.hp).is_equal(1000.0)


func test_aa_hits_aircraft_in_low_and_mid() -> void:
	for band: AltitudeBand.Band in [AltitudeBand.Band.LOW, AltitudeBand.Band.MID]:
		var target: CombatTarget = _blue(Vector2(-250, -200), band, Vector2(60, 0))
		_aa.current_target = null
		_run(target, 6.0)
		assert_float(target.health.hp).is_less(1000.0)
		_pool.unregister_target(target)


func test_turret_traverse_is_rate_limited_and_respects_reaction_time() -> void:
	var target: CombatTarget = _blue(Vector2(0, 300), AltitudeBand.Band.MID)
	# Target is behind (180 degrees from the initial yaw 0).
	var start_yaw: float = _aa.yaw
	_aa._physics_process(DT)
	var turned: float = absf(wrapf(_aa.yaw - start_yaw, -180.0, 180.0))
	assert_float(turned).is_less_equal(_aa.definition.traverse_speed * DT + 1e-4)
	_run(target, 1.0)
	# 1 s at 60 deg/s cannot have reached the 180 degree solution, so nothing was fired.
	assert_int(_aa.gun.rounds_fired_total).is_equal(0)
	_run(target, 3.0)
	assert_int(_aa.gun.rounds_fired_total).is_greater(0)


func test_out_of_range_and_friendly_targets_are_ignored() -> void:
	var far: CombatTarget = _blue(Vector2(0, -900), AltitudeBand.Band.MID)
	_run(far, 3.0)
	assert_int(_aa.gun.rounds_fired_total).is_equal(0)
	_pool.unregister_target(far)
	var unit: Node = auto_free(Node.new())
	var friendly_health: Health = Health.new()
	unit.add_child(friendly_health)
	add_child(unit)
	friendly_health.configure(100.0, 0.0, Team.Faction.RED)
	var friendly: CombatTarget = CombatTarget.new(friendly_health, 6.0, AltitudeBand.Band.MID, Vector2(0, -200))
	_pool.register_target(friendly)
	_run(friendly, 3.0)
	assert_int(_aa.gun.rounds_fired_total).is_equal(0)


func test_destroyed_gun_shows_rubble_and_stops_firing() -> void:
	var killed: Array[int] = [0]
	_aa.destroyed.connect(func(_k: Node) -> void: killed[0] += 1)
	_aa.health.apply_damage(DamageInfo.new(500.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	assert_int(killed[0]).is_equal(1)
	assert_bool((_aa.get_node("Model") as Node3D).visible).is_false()
	assert_bool((_aa.get_node("Rubble") as Node3D).visible).is_true()
	assert_bool((_aa.get_node("Scorch") as Node3D).visible).is_true()
	var target: CombatTarget = _blue(Vector2(0, -200), AltitudeBand.Band.MID)
	_run(target, 3.0)
	assert_int(_aa.gun.rounds_fired_total).is_equal(0)


func test_ace_is_more_accurate_than_recruit() -> void:
	var hits: Array[float] = []
	for level: Difficulty.Level in [Difficulty.Level.RECRUIT, Difficulty.Level.ACE]:
		Rng.seed_mission(77)
		_aa.difficulty = level
		_aa.current_target = null
		_aa.gun.rounds_fired_total = 0
		var target: CombatTarget = _blue(Vector2(-300, -250), AltitudeBand.Band.MID, Vector2(70, 0))
		_run(target, 8.0)
		hits.append((1000.0 - target.health.hp) / _aa.gun.weapon.damage / maxf(float(_aa.gun.rounds_fired_total), 1.0))
		_pool.unregister_target(target)
	# Hit ratio: Ace strictly higher than Recruit with the same seed and geometry.
	assert_float(hits[1]).is_greater(hits[0])


## M8-42: the first five shots at an aircraft miss, even one that stands still or turns into them.
func test_first_five_shots_miss_and_warn() -> void:
	_aa.difficulty = Difficulty.Level.ACE
	var target: CombatTarget = _blue(Vector2(0, -250), AltitudeBand.Band.MID)
	var first_hit: Array[int] = [0]
	_pool.projectile_hit.connect(
		func(_t: CombatTarget, _applied: float, _w: WeaponDef, _at: Vector2) -> void:
			if first_hit[0] == 0:
				first_hit[0] = _aa.gun.rounds_fired_total
	)
	while _aa.gun.rounds_fired_total < 5:
		_run(target, DT)
	for slot: int in _pool._active:
		var away: Vector2 = _pool._vel[slot].normalized() * 250.0
		assert_float((_pool.position_of(slot) - target.ground_pos).length()).is_greater(target.radius + 2.5)
		assert_float(away.distance_to(target.ground_pos)).is_between(20.0, 40.0)
	assert_float(target.health.hp).is_equal(1000.0)
	_run(target, 5.0)
	assert_int(first_hit[0]).is_greater(5)
	# A target that comes back into range is ranged in again.
	target.update(Vector2(0, -900), target.band, Vector2.ZERO)
	_run(target, 1.5)
	var hp: float = target.health.hp
	target.update(Vector2(0, -250), target.band, Vector2.ZERO)
	var fired: int = _aa.gun.rounds_fired_total
	while _aa.gun.rounds_fired_total < fired + 5:
		_run(target, DT)
	assert_float(target.health.hp).is_equal(hp)


## M8-42: about 20 hits bring down the weakest aircraft, a tougher one takes more.
func test_flak_hits_needed_for_every_aircraft() -> void:
	var weapon: WeaponDef = _aa.gun.weapon
	var fewest: int = 1000
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		var def: AircraftDef = load("res://content/aircraft".path_join(file)) as AircraftDef
		if def == null:
			continue
		var health: Health = auto_free(Health.new())
		health.configure(float(def.max_hp), float(def.armor), Team.Faction.BLUE)
		var hits: int = 0
		while not health.is_dead():
			var info: DamageInfo = DamageInfo.new(weapon.damage, DamageInfo.Type.EXPLOSIVE, Team.Faction.RED)
			info.ignores_armor = weapon.ignores_armor
			health.apply_damage(info)
			hits += 1
		assert_int(hits).override_failure_message(file).is_equal(ceili(def.max_hp / weapon.damage))
		fewest = mini(fewest, hits)
	assert_int(fewest).is_equal(20)
