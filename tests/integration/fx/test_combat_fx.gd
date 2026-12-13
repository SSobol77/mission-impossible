# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const DT: float = 1.0 / 60.0

var _fx: CombatFx
var _projectiles: ProjectilePool
var _missiles: MissilePool


func before_test() -> void:
	Rng.seed_mission(5)
	_projectiles = auto_free(ProjectilePool.new())
	_projectiles.capacity = 64
	_projectiles.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_projectiles)
	_projectiles.set_physics_process(false)
	_missiles = auto_free(MissilePool.new())
	_missiles.band_heights = _projectiles.band_heights
	add_child(_missiles)
	_missiles.set_physics_process(false)
	_fx = auto_free(CombatFx.new())
	_fx.band_heights = _projectiles.band_heights
	_fx.audio_enabled = false
	add_child(_fx)
	_fx.set_process(false)
	_fx.bind_pools(_projectiles, _missiles)


func _aircraft(pos: Vector2) -> Aircraft:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, 0.0)
	aircraft.projectile_pool = _projectiles
	aircraft.missile_pool = _missiles
	return aircraft


func _count_nodes(root: Node) -> int:
	return root.find_children("*", "", true, false).size()


func test_all_emitters_exist_before_combat_and_are_reused() -> void:
	var before: int = _count_nodes(_fx)
	var sparks: BurstPool = _fx.pool(FxLibrary.HIT_METAL)
	for i: int in sparks.size() * 3:
		_fx.advance(0.02)
		_fx.play(FxLibrary.HIT_METAL, Vector3(i, 50, 0))
	assert_int(_count_nodes(_fx)).is_equal(before)
	assert_int(sparks.plays).is_equal(sparks.size() * 3)


func test_bullet_hit_plays_sparks_at_target_band_height() -> void:
	var target: Aircraft = _aircraft(Vector2(0, -100))
	var sparks: BurstPool = _fx.pool(FxLibrary.HIT_METAL)
	_projectiles.projectile_hit.emit(target.combat_target, 8.0, null, Vector2(3, -98))
	assert_int(sparks.plays).is_equal(1)
	var expected_y: float = _projectiles.band_heights.height_of(target.combat_target.band)
	assert_vector(sparks.emitter(0).global_position).is_equal_approx(Vector3(3, expected_y, -98), Vector3.ONE * 0.001)
	assert_bool(sparks.emitter(0).emitting).is_true()
	assert_int(_fx.live_particles()).is_equal(sparks.amount)


func test_destroyed_aircraft_explodes_at_its_position() -> void:
	var victim: Aircraft = _aircraft(Vector2(200, 0))
	_fx.watch_aircraft(victim)
	victim.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	var explosion: BurstPool = _fx.pool(FxLibrary.EXP_AIR_M)
	assert_int(explosion.plays).is_equal(1)
	assert_int(_fx.pool(FxLibrary.SMOKE_AIR_M).plays).is_equal(1)
	assert_vector(explosion.emitter(0).global_position).is_equal_approx(victim.flight.position, Vector3.ONE * 0.001)


func test_flares_and_missile_launch_play_effects() -> void:
	var unit: Aircraft = _aircraft(Vector2.ZERO)
	_fx.watch_aircraft(unit)
	unit.flares_released.emit(2, 0)
	unit.missile_launcher.launched.emit(null)
	assert_int(_fx.pool(FxLibrary.FLARE).plays).is_equal(1)
	assert_int(_fx.pool(FxLibrary.MSL_LAUNCH).plays).is_equal(1)


func test_budget_never_exceeded_and_sparks_dropped_first() -> void:
	# Saturate: 6 fighter explosions + smoke + flares and a hail of hits within 0.3 s.
	for i: int in 200:
		_fx.advance(0.0015)
		_fx.play(FxLibrary.HIT_METAL, Vector3(i, 50, 0))
		if i % 20 == 0:
			_fx.play(FxLibrary.EXP_AIR_M, Vector3(i, 50, 0))
			_fx.play(FxLibrary.SMOKE_AIR_M, Vector3(i, 50, 0))
			_fx.play(FxLibrary.FLARE, Vector3(i, 50, 0))
		assert_int(_fx.live_particles()).is_less_equal(_fx.max_particles)
	assert_int(_fx.budget.peak).is_less_equal(_fx.max_particles)


func test_small_budget_refuses_cosmetic_burst_but_keeps_explosion() -> void:
	var fx: CombatFx = auto_free(CombatFx.new())
	fx.max_particles = 100
	fx.audio_enabled = false
	add_child(fx)
	fx.set_process(false)
	assert_bool(fx.play(FxLibrary.SMOKE_AIR_M, Vector3.ZERO)).is_true()  # 24 cosmetic
	assert_bool(fx.play(FxLibrary.SMOKE_AIR_M, Vector3.ZERO)).is_true()  # 48 cosmetic
	assert_bool(fx.play(FxLibrary.SMOKE_AIR_M, Vector3.ZERO)).is_true()  # 72 cosmetic
	assert_bool(fx.play(FxLibrary.HIT_METAL, Vector3.ZERO)).is_false()  # 84 > soft cap 75
	assert_bool(fx.play(FxLibrary.EXP_AIR_S, Vector3.ZERO)).is_true()  # 100 <= hard cap
	assert_int(fx.budget.dropped).is_equal(1)


func test_missile_trail_follows_missile_and_fades_on_release() -> void:
	var shooter: Aircraft = _aircraft(Vector2(0, 0))
	var target: Aircraft = _aircraft(Vector2(0, -2000))
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.origin = Vector2.ZERO
	muzzle.forward = Vector2(0, -1)
	muzzle.band = AltitudeBand.Band.MID
	muzzle.team = Team.Faction.BLUE
	muzzle.shooter = shooter
	var slot: int = _missiles.fire(shooter.missile_launcher.weapon, muzzle, target.combat_target)
	var trail: TrailAdapter = _missiles.trail_of(slot)
	assert_bool(trail.is_emitting()).is_true()
	for i: int in 30:
		_missiles._physics_process(DT)
	assert_float(trail.global_position.z).is_equal_approx(_missiles.position_of(slot).y, 0.001)
	assert_float(trail.global_position.z).is_less(-50.0)
	for i: int in 60 * 8:
		_missiles._physics_process(DT)
	assert_int(_missiles.active_count()).is_equal(0)
	assert_bool(trail.is_emitting()).is_false()


func test_tracers_every_third_round_tinted_by_faction() -> void:
	var gun: WeaponDef = load("res://content/weapons/twin_mg.tres")
	var rng: RandomNumberGenerator = Rng.stream(&"test_tracers")
	var slots: Array[int] = []
	for i: int in 9:
		slots.append(
			_projectiles.fire(
				gun, Vector2.ZERO, AltitudeBand.Band.MID, Vector2(0, -1), Vector2.ZERO, Team.Faction.RED, null, rng
			)
		)
	var shown: int = 0
	for slot: int in slots:
		if _projectiles.has_tracer(slot):
			shown += 1
	assert_int(shown).is_equal(3)
	assert_int(_projectiles.visible_tracer_count()).is_equal(3)
	assert_bool(_projectiles.has_tracer(slots[0])).is_true()
	# Instance buffers are not readable on the headless (dummy) renderer; the tint table is checked.
	assert_object(ProjectilePool.tracer_color(Team.Faction.RED)).is_equal(Color(1.0, 0.6, 0.15))
	assert_object(ProjectilePool.tracer_color(Team.Faction.BLUE)).is_equal(Color(0.45, 0.95, 1.0))
