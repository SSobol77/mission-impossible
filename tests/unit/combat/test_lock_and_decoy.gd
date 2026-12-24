# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const IR: String = "res://content/weapons/ir_missile.tres"

var _muzzle: MuzzleState
var _targets: Array[CombatTarget] = []


func before_test() -> void:
	_muzzle = MuzzleState.new()
	_muzzle.team = Team.Faction.BLUE
	_muzzle.forward = Vector2(0, -1)
	_targets = []


func _ir() -> WeaponDef:
	return (load(IR) as WeaponDef).duplicate()


func _enemy(pos: Vector2) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var t: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, pos)
	_targets.append(t)
	return t


func _ticks(tracker: LockOnTracker, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		tracker.update(DT, _muzzle, _targets)


func test_ir_missile_content_is_valid() -> void:
	var w: WeaponDef = load(IR)
	assert_array(Array(w.validate())).is_empty()
	assert_int(w.kind).is_equal(WeaponDef.Kind.MISSILE)
	assert_float(w.damage).is_equal(60.0)
	assert_float(w.lock_time).is_equal(1.2)
	assert_int(w.band_reach).is_equal(1)


func test_lock_acquired_after_lock_time_and_sets_target_lock_count() -> void:
	var tracker: LockOnTracker = LockOnTracker.new(_ir())
	var target: CombatTarget = _enemy(Vector2(20, -500))
	_ticks(tracker, 1.0)
	assert_bool(tracker.is_locked).is_false()
	assert_float(tracker.progress_ratio()).is_between(0.8, 0.85)
	assert_int(target.locks).is_equal(0)
	_ticks(tracker, 0.25)
	assert_bool(tracker.is_locked).is_true()
	assert_int(target.locks).is_equal(1)


func test_leaving_cone_resets_progress_and_releases_lock() -> void:
	var tracker: LockOnTracker = LockOnTracker.new(_ir())
	var target: CombatTarget = _enemy(Vector2(20, -500))
	_ticks(tracker, 1.5)
	assert_int(target.locks).is_equal(1)
	var lost: Array[CombatTarget] = []
	tracker.lock_lost.connect(func(t: CombatTarget) -> void: lost.append(t))
	_muzzle.forward = Vector2(1, 0)
	tracker.update(DT, _muzzle, _targets)
	assert_bool(tracker.is_locked).is_false()
	assert_float(tracker.progress).is_equal(0.0)
	assert_int(target.locks).is_equal(0)
	assert_int(lost.size()).is_equal(1)


func test_target_outside_band_reach_cannot_be_locked() -> void:
	var tracker: LockOnTracker = LockOnTracker.new(_ir())
	_muzzle.band = AltitudeBand.Band.LOW
	var target: CombatTarget = _enemy(Vector2(0, -400))
	target.band = AltitudeBand.Band.HIGH
	_ticks(tracker, 2.0)
	assert_bool(tracker.is_locked).is_false()
	target.band = AltitudeBand.Band.MID
	_ticks(tracker, 2.0)
	assert_bool(tracker.is_locked).is_true()


func test_flare_decoy_rate_matches_configuration_over_1000_seeded_trials() -> void:
	for resistance: float in [0.0, 0.3, 0.5, 0.85]:
		var w: WeaponDef = _ir()
		w.decoy_resistance = resistance
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 424242
		var decoyed: int = 0
		for i: int in 1000:
			if MissilePool.roll_decoy(w, rng):
				decoyed += 1
		var rate: float = decoyed / 1000.0
		assert_float(rate).is_between(1.0 - resistance - 0.05, 1.0 - resistance + 0.05)


func test_launcher_fires_only_on_press_while_locked_and_counts_ammo() -> void:
	var launcher: MissileLauncher = MissileLauncher.new(_ir(), 2)
	var pool: MissilePool = auto_free(MissilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	_enemy(Vector2(10, -600))
	# Pressed before lock: nothing.
	assert_int(launcher.update(DT, true, _muzzle, _targets, pool)).is_equal(-1)
	for i: int in 80:
		launcher.update(DT, false, _muzzle, _targets, pool)
	assert_bool(launcher.tracker.is_locked).is_true()
	assert_int(launcher.update(DT, true, _muzzle, _targets, pool)).is_greater_equal(0)
	assert_int(launcher.ammo_left).is_equal(1)
	# Cooldown (1 s) blocks an immediate second press.
	assert_int(launcher.update(DT, true, _muzzle, _targets, pool)).is_equal(-1)
	for i: int in 61:
		launcher.update(DT, false, _muzzle, _targets, pool)
	assert_int(launcher.update(DT, true, _muzzle, _targets, pool)).is_greater_equal(0)
	assert_int(launcher.ammo_left).is_equal(0)
	for i: int in 120:
		launcher.update(DT, false, _muzzle, _targets, pool)
	assert_int(launcher.update(DT, true, _muzzle, _targets, pool)).is_equal(-1)
	assert_int(pool.active_count()).is_equal(2)
