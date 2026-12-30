# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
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
	_fx.follow_settings = false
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
	var size: int = _fx.pool.pool_size(FxCatalog.HIT_METAL)
	for i: int in size * 3:
		_fx.advance(0.02)
		_fx.play(FxCatalog.HIT_METAL, Vector3(i, 50, 0))
	assert_int(_count_nodes(_fx)).is_equal(before)
	assert_int(_fx.pool.plays(FxCatalog.HIT_METAL)).is_equal(size * 3)


func test_bullet_hit_plays_sparks_at_target_band_height() -> void:
	var target: Aircraft = _aircraft(Vector2(0, -100))
	_projectiles.projectile_hit.emit(target.combat_target, 8.0, null, Vector2(3, -98))
	assert_int(_fx.pool.plays(FxCatalog.HIT_METAL)).is_equal(1)
	var expected_y: float = _projectiles.band_heights.height_of(target.combat_target.band)
	assert_vector(_fx.pool.last_position(FxCatalog.HIT_METAL)).is_equal_approx(
		Vector3(3, expected_y, -98), Vector3.ONE * 0.001
	)
	assert_bool(_fx.pool.last_emitters(FxCatalog.HIT_METAL)[0].emitting).is_true()
	var effect: FxEffect = _fx.pool.effect(FxCatalog.HIT_METAL)
	assert_int(_fx.live_particles()).is_equal(effect.particle_count(_fx.pool.tier))


func test_destroyed_aircraft_explodes_at_its_position() -> void:
	var victim: Aircraft = _aircraft(Vector2(200, 0))
	_fx.watch_aircraft(victim)
	victim.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	assert_int(_fx.pool.plays(FxCatalog.EXP_AIR_M)).is_equal(1)
	assert_vector(_fx.pool.last_position(FxCatalog.EXP_AIR_M)).is_equal_approx(
		victim.flight.position, Vector3.ONE * 0.001
	)


func test_destroyed_aircraft_throws_its_wreck_chunks() -> void:
	var victim: Aircraft = _aircraft(Vector2(200, 0))
	_fx.watch_aircraft(victim)
	var wreck: PackedScene = victim.definition.wreck_scene
	assert_object(wreck).is_not_null()
	assert_int(_fx.wrecks.free_count(wreck)).is_equal(1)
	victim.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	assert_int(_fx.wrecks.active_count()).is_equal(1)
	var root: Node3D = _fx.wrecks.get_child(0) as Node3D
	assert_vector(root.global_position).is_equal_approx(victim.flight.position, Vector3.ONE * 0.001)
	for i: int in 200:
		_fx.advance(DT)
	assert_int(_fx.wrecks.active_count()).is_equal(0)
	assert_int(_fx.wrecks.free_count(wreck)).is_equal(1)


func test_damage_never_changes_the_paint() -> void:
	# M8-66: a damaged Red aircraft looked Blue, because the charred paint of a clan's model is dark blue-grey.
	var unit: Aircraft = _aircraft(Vector2.ZERO)
	var meshes: Array[MeshInstance3D] = AircraftVisual.mesh_instances(unit.visual.model)
	assert_int(meshes.size()).is_greater(1)
	var before: Array[Material] = []
	for mesh: MeshInstance3D in meshes:
		before.append(mesh.get_active_material(0))
	_wear_down(unit, 0.08)
	unit._process(DT)
	assert_bool(unit.health.is_dead()).is_false()
	for i: int in meshes.size():
		assert_object(meshes[i].material_override).is_null()
		assert_object(meshes[i].get_active_material(0)).is_same(before[i])


func test_flares_missile_launch_and_flak_play_effects() -> void:
	var unit: Aircraft = _aircraft(Vector2.ZERO)
	_fx.watch_aircraft(unit)
	unit.flares_released.emit(2, 0)
	unit.missile_launcher.launched.emit(null)
	_projectiles.flak_burst.emit(Vector3(10, 120, 10))
	assert_int(_fx.pool.plays(FxCatalog.FLARE)).is_equal(1)
	assert_int(_fx.pool.plays(FxCatalog.MSL_LAUNCH)).is_equal(1)
	assert_int(_fx.pool.plays(FxCatalog.FLAK_BURST)).is_equal(1)


func test_flak_round_bursts_at_end_of_range() -> void:
	var flak: WeaponDef = load("res://content/weapons/flak_gun.tres")
	var bursts: Array[Vector3] = []
	_projectiles.flak_burst.connect(func(at: Vector3) -> void: bursts.append(at))
	_projectiles.fire(
		flak, Vector2.ZERO, AltitudeBand.Band.MID, Vector2(1, 0), Vector2.ZERO, Team.Faction.RED, null, Rng.stream(&"t")
	)
	for i: int in roundi((flak.lifetime() + 0.1) / DT):
		_projectiles.step(DT)
	assert_int(bursts.size()).is_equal(1)
	assert_float(bursts[0].y).is_equal(_projectiles.band_heights.height_of(AltitudeBand.Band.MID))
	assert_float(bursts[0].x).is_equal_approx(flak.range_m, flak.projectile_speed * DT + 0.01)


## Small hits until at most `ratio` of the HP is left.
func _wear_down(unit: Aircraft, ratio: float) -> void:
	while unit.health.ratio() > ratio:
		unit.health.apply_damage(DamageInfo.new(5.0, DamageInfo.Type.BULLET, Team.Faction.NEUTRAL, null))


func test_damage_smoke_and_fire_grow_with_the_damage() -> void:
	var unit: Aircraft = _aircraft(Vector2.ZERO)
	_fx.watch_aircraft(unit)
	var damage: DamageFx = unit.get_node(^"DamageFx")
	# HP ratio -> haze, smoke, fire, ablaze.
	var stages: Dictionary[float, Array] = {
		1.0: [false, false, false, false],
		0.7: [true, false, false, false],
		0.45: [false, true, false, false],
		0.2: [false, true, true, false],
		0.05: [false, true, true, true],
	}
	for ratio: float in stages:
		_wear_down(unit, ratio)
		_fx.advance(DT)
		var seen: Array[bool] = [damage.is_hazing(), damage.is_smoking(), damage.is_burning(), damage.is_ablaze()]
		assert_array(seen).override_failure_message("at %s HP: %s" % [ratio, seen]).is_equal(stages[ratio])
	assert_int(_fx.budget.held).is_equal(damage.smoke.amount + damage.fire.amount + damage.blaze.amount)
	# Within one stage every hit adds particles.
	assert_float(DamageFx.share(0.49, DamageFx.SMOKE_RATIO, DamageFx.FIRE_RATIO)).is_equal_approx(0.52, 0.001)
	assert_float(DamageFx.share(0.3, DamageFx.SMOKE_RATIO, DamageFx.FIRE_RATIO)).is_equal_approx(0.9, 0.001)
	assert_float(damage.smoke.amount_ratio).is_equal(1.0)
	unit.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.BULLET, Team.Faction.NEUTRAL, null))
	_fx.advance(DT)
	assert_bool(damage.is_smoking()).is_false()
	assert_bool(damage.is_burning()).is_false()
	assert_int(_fx.budget.held).is_equal(0)


func test_budget_never_exceeded_and_sparks_dropped_first() -> void:
	# Saturate: fighter explosions, flares and a hail of hits within 0.3 s.
	for i: int in 200:
		_fx.advance(0.0015)
		_fx.play(FxCatalog.HIT_METAL, Vector3(i, 50, 0))
		if i % 20 == 0:
			_fx.play(FxCatalog.EXP_AIR_M, Vector3(i, 50, 0))
			_fx.play(FxCatalog.FLARE, Vector3(i, 50, 0))
		assert_int(_fx.live_particles()).is_less_equal(_fx.max_particles)
	assert_int(_fx.budget.peak).is_less_equal(_fx.max_particles)


func test_small_budget_refuses_cosmetic_burst_but_keeps_explosion() -> void:
	var fx: CombatFx = auto_free(CombatFx.new())
	fx.max_particles = 100
	fx.audio_enabled = false
	fx.follow_settings = false
	add_child(fx)
	fx.set_process(false)
	var flak: int = fx.pool.effect(FxCatalog.FLAK_BURST).particle_count(fx.pool.tier)  # 11, cosmetic
	var plays: int = 0
	while fx.play(FxCatalog.FLAK_BURST, Vector3.ZERO):
		plays += 1
	assert_int(plays * flak).is_less_equal(75)
	assert_int((plays + 1) * flak).is_greater(75)
	assert_bool(fx.play(FxCatalog.EXP_AIR_S, Vector3.ZERO)).is_true()  # essential: hard cap 100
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


func test_missile_trails_are_capped_and_hidden_after_fading() -> void:
	var shooter: Aircraft = _aircraft(Vector2(0, 0))
	var target: Aircraft = _aircraft(Vector2(0, -2000))
	_missiles.max_trails = 2
	var slots: Array[int] = []
	for i: int in 3:
		var muzzle: MuzzleState = MuzzleState.new()
		muzzle.origin = Vector2(i * 20.0, 0.0)
		muzzle.forward = Vector2(0, -1)
		muzzle.band = AltitudeBand.Band.MID
		muzzle.team = Team.Faction.BLUE
		muzzle.shooter = shooter
		slots.append(_missiles.fire(shooter.missile_launcher.weapon, muzzle, target.combat_target))
	assert_int(_missiles.trails_drawn()).is_equal(2)
	assert_bool(_missiles.trail_of(slots[0]).is_emitting()).is_true()
	assert_bool(_missiles.trail_of(slots[2]).is_emitting()).is_false()
	# A trail that never started is hidden: it costs no draw call.
	assert_bool(_missiles.trail_of(slots[2]).visible).is_false()
	for i: int in 60 * 8:
		_missiles._physics_process(DT)
	assert_int(_missiles.active_count()).is_equal(0)
	for i: int in ceili(MissilePool.TRAIL_SECONDS / DT) + 2:
		_missiles._physics_process(DT)
	assert_int(_missiles.trails_drawn()).is_equal(0)
	for slot: int in slots:
		assert_bool(_missiles.trail_of(slot).visible).is_false()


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


func test_the_plume_grows_with_the_damage_and_burns_below_a_quarter() -> void:
	var unit: Aircraft = _aircraft(Vector2(0, 60))
	_fx.watch_aircraft(unit)
	var damage: DamageFx = unit.get_node(^"DamageFx")
	damage.update_state()
	assert_bool(damage.plume.visible).is_false()
	var hit: float = unit.health.max_hp * 0.4
	unit.health.apply_damage(DamageInfo.new(hit, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	damage.update_state()
	assert_bool(damage.plume.visible).is_true()
	var last: Vector3 = Vector3(-1.0, -1.0, -1.0)
	for ratio: float in [0.74, 0.5, 0.26, 0.24, 0.1, 0.01]:
		var now: Vector3 = Vector3(
			DamagePlume.density_at(ratio), DamagePlume.length_at(ratio), DamagePlume.flames_at(ratio)
		)
		assert_bool(now.x >= last.x and now.y >= last.y and now.z >= last.z).is_true()
		assert_bool(now.z > 0.0).is_equal(ratio < DamageFx.FIRE_RATIO)
		last = now


## Slim version (M8-88): an engine that catches throws flames and smoke out of its exhausts, a running one does not.
func test_a_starting_engine_puffs() -> void:
	SlimBuild.forces_new_flight = true
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	aircraft.flight.airframe = SegmentDynamics.new(aircraft.definition)
	SlimBuild.forces_new_flight = false
	var plant: PowerPlant = aircraft.flight.airframe.power_plant()
	aircraft.visual.show_engine(plant)
	assert_int(EngineStartFx.new(aircraft).exhausts(plant).size()).is_equal(1)
	var start: EngineStartFx = EngineStartFx.new(aircraft)
	start.advance(_fx.pool, DT)
	assert_int(_fx.live_particles()).is_equal(0)
	plant.toggle()
	start.advance(_fx.pool, DT)
	assert_int(_fx.live_particles()).is_equal(0)
	plant.settle(1.0, aircraft.definition.cruise_speed, 1.225)
	start.advance(_fx.pool, DT)
	assert_int(_fx.live_particles()).is_greater(0)
