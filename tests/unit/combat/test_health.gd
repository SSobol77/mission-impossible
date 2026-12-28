# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var _deaths: int = 0
var _last_killer: Node = null
var _damage_events: Array[float] = []


func before_test() -> void:
	_deaths = 0
	_last_killer = null
	_damage_events.clear()


func _health(max_hp: float = 100.0, armor: float = 0.0, team: Team.Faction = Team.Faction.BLUE) -> Health:
	var health: Health = auto_free(Health.new())
	health.configure(max_hp, armor, team)
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)
	return health


func _on_died(killer: Node) -> void:
	_deaths += 1
	_last_killer = killer


func _on_damaged(applied: float, _info: DamageInfo) -> void:
	_damage_events.append(applied)


func _hit(amount: float, team: Team.Faction = Team.Faction.RED, source: Node = null) -> DamageInfo:
	return DamageInfo.new(amount, DamageInfo.Type.BULLET, team, source)


func test_starts_full_and_unconfigured_defaults_to_max_hp() -> void:
	var health: Health = auto_free(Health.new())
	assert_float(health.hp).is_equal(100.0)
	assert_float(health.ratio()).is_equal(1.0)
	assert_bool(health.is_dead()).is_false()


func test_armor_is_flat_reduction() -> void:
	var health: Health = _health(100.0, 4.0)
	assert_float(health.apply_damage(_hit(10.0))).is_equal(6.0)
	assert_float(health.hp).is_equal(94.0)


func test_armor_never_reduces_a_hit_below_min_damage() -> void:
	var health: Health = _health(100.0, 50.0)
	assert_float(health.apply_damage(_hit(3.0))).is_equal(Health.MIN_DAMAGE)
	assert_float(health.apply_damage(_hit(0.2))).is_equal(Health.MIN_DAMAGE)
	assert_float(health.hp).is_equal(98.0)


func test_hardened_targets_take_little_from_guns_and_everything_from_bombs() -> void:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 2.0, Team.Faction.RED, 0.3)
	assert_float(health.apply_damage(_hit(12.0, Team.Faction.BLUE))).is_equal_approx(3.0, 0.0001)
	var bomb: DamageInfo = DamageInfo.new(52.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null)
	assert_float(health.apply_damage(bomb)).is_equal_approx(50.0, 0.0001)


func test_gun_rounds_meet_the_roof_and_everything_else_the_full_armour() -> void:
	var tank: Health = _health()
	tank.configure(100.0, 10.0, Team.Faction.RED, 0.5, 2.0)
	assert_float(tank.apply_damage(DamageInfo.new(8.0, DamageInfo.Type.BULLET, Team.Faction.BLUE))).is_equal(3.0)
	assert_float(tank.apply_damage(DamageInfo.new(30.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))).is_equal(20.0)


func test_non_positive_or_nan_damage_is_ignored() -> void:
	var health: Health = _health()
	assert_float(health.apply_damage(_hit(0.0))).is_equal(0.0)
	assert_float(health.apply_damage(_hit(-5.0))).is_equal(0.0)
	assert_float(health.apply_damage(_hit(NAN))).is_equal(0.0)
	assert_float(health.apply_damage(null)).is_equal(0.0)
	assert_float(health.hp).is_equal(100.0)
	assert_array(_damage_events).is_empty()


func test_hp_never_negative_and_applied_is_clamped() -> void:
	var health: Health = _health(30.0)
	assert_float(health.apply_damage(_hit(500.0))).is_equal(30.0)
	assert_float(health.hp).is_equal(0.0)
	assert_bool(health.is_dead()).is_true()
	assert_float(health.apply_damage(_hit(500.0))).is_equal(0.0)
	assert_float(health.hp).is_equal(0.0)


func test_hp_stays_in_range_under_random_hits() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2026
	for trial: int in 200:
		var health: Health = _health(rng.randf_range(1.0, 500.0), rng.randf_range(0.0, 20.0))
		for i: int in 50:
			health.apply_damage(_hit(rng.randf_range(-10.0, 80.0)))
			assert_bool(health.hp >= 0.0 and health.hp <= health.max_hp).is_true()
	# Every trial ended dead or alive, but `died` fired at most once per Health.
	assert_int(_deaths).is_less_equal(200)


func test_died_emitted_exactly_once_with_simultaneous_hits() -> void:
	var health: Health = _health(50.0)
	# Same tick: three lethal hits arrive one after another.
	for i: int in 3:
		health.apply_damage(_hit(60.0))
	assert_int(_deaths).is_equal(1)
	assert_array(_damage_events).is_equal([50.0])


func test_reentrant_hit_from_damaged_handler_does_not_kill_twice() -> void:
	var health: Health = _health(20.0)
	var reenter: Callable = func(_applied: float, _info: DamageInfo) -> void: health.apply_damage(_hit(100.0))
	health.damaged.connect(reenter)
	health.apply_damage(_hit(25.0))
	assert_int(_deaths).is_equal(1)
	assert_float(health.hp).is_equal(0.0)


func test_friendly_fire_ignored_when_disabled() -> void:
	var health: Health = _health(100.0, 0.0, Team.Faction.BLUE)
	assert_float(health.apply_damage(_hit(40.0, Team.Faction.BLUE))).is_equal(0.0)
	assert_float(health.hp).is_equal(100.0)
	assert_array(_damage_events).is_empty()


func test_friendly_fire_applies_when_enabled() -> void:
	var health: Health = _health(100.0, 0.0, Team.Faction.BLUE)
	health.friendly_fire = true
	assert_float(health.apply_damage(_hit(40.0, Team.Faction.BLUE))).is_equal(40.0)


func test_neutral_sources_always_apply() -> void:
	var health: Health = _health(100.0, 0.0, Team.Faction.BLUE)
	assert_float(health.apply_damage(_hit(10.0, Team.Faction.NEUTRAL))).is_equal(10.0)
	var neutral_unit: Health = _health(100.0, 0.0, Team.Faction.NEUTRAL)
	assert_float(neutral_unit.apply_damage(_hit(10.0, Team.Faction.NEUTRAL))).is_equal(10.0)


func test_killer_is_reported_and_freed_shooter_becomes_null() -> void:
	var shooter: Node = Node.new()
	var health: Health = _health(10.0)
	health.apply_damage(_hit(50.0, Team.Faction.RED, shooter))
	assert_object(_last_killer).is_same(shooter)
	var info: DamageInfo = _hit(5.0, Team.Faction.RED, shooter)
	shooter.free()
	assert_object(info.source_node()).is_null()


func test_heal_is_clamped_and_ignored_when_dead() -> void:
	var health: Health = _health(100.0)
	health.apply_damage(_hit(30.0))
	assert_float(health.heal(50.0)).is_equal(30.0)
	assert_float(health.hp).is_equal(100.0)
	health.apply_damage(_hit(1000.0))
	assert_float(health.heal(50.0)).is_equal(0.0)
	assert_float(health.hp).is_equal(0.0)


func test_revive_starts_new_life_and_allows_one_more_death() -> void:
	var health: Health = _health(10.0)
	health.apply_damage(_hit(50.0))
	health.revive()
	assert_bool(health.is_dead()).is_false()
	assert_float(health.hp).is_equal(10.0)
	health.apply_damage(_hit(50.0))
	assert_int(_deaths).is_equal(2)


func test_replica_takes_hp_only_from_the_host() -> void:
	var health: Health = _health(100.0)
	health.sync_hp(5.0, null, Team.Faction.BLUE)
	assert_float(health.hp).is_equal(100.0)
	health.is_replica = true
	assert_float(health.apply_damage(_hit(50.0))).is_equal(0.0)
	assert_float(health.hp).is_equal(100.0)
	health.sync_hp(40.0, null, Team.Faction.BLUE)
	assert_float(health.hp).is_equal(40.0)
	health.sync_hp(0.0, null, Team.Faction.BLUE)
	health.sync_hp(0.0, null, Team.Faction.BLUE)
	assert_bool(health.is_dead()).is_true()
	assert_int(_deaths).is_equal(1)


func test_damage_type_names() -> void:
	assert_str(DamageInfo.type_name(DamageInfo.Type.BULLET)).is_equal("bullet")
	assert_str(DamageInfo.type_name(DamageInfo.Type.EXPLOSIVE)).is_equal("explosive")
	assert_str(DamageInfo.type_name(DamageInfo.Type.MISSILE)).is_equal("missile")
