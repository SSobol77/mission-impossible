# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## SAM site and radar station (M4-05): radar-linked lock time, slower lock after the radar is
## destroyed, SAM lock warning, missile launch and radar reveal of hostile aircraft.
extends GdUnitTestSuite

const SAM_SCENE: String = "res://src/combat/sam_site.tscn"
const RADAR_SCENE: String = "res://src/combat/radar_station.tscn"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _missiles: MissilePool
var _healths: Array[Health] = []


func before_test() -> void:
	_pool = auto_free(ProjectilePool.new())
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = auto_free(MissilePool.new())
	add_child(_missiles)
	_missiles.set_physics_process(false)


func after_test() -> void:
	for health: Health in _healths:
		health.free()
	_healths.clear()


func _site(scene: String, at: Vector3) -> GroundSite:
	var site: GroundSite = (load(scene) as PackedScene).instantiate()
	site.position = at
	add_child(site)
	auto_free(site)
	site.set_physics_process(false)
	site.projectile_pool = _pool
	site.missile_pool = _missiles
	_pool.register_target(site.combat_target)
	return site


## A Blue aircraft stand-in: Health + MID-band CombatTarget in the pool.
func _aircraft(ground: Vector2) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(100.0, 0.0, Team.Faction.BLUE)
	_healths.append(health)
	var target: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.MID, ground)
	_pool.register_target(target)
	return target


## Seconds until the SAM locks (steps radar and SAM like the physics tick does).
func _time_to_lock(sam: SamSite, radar: RadarStation, limit_s: float = 20.0) -> float:
	var t: float = 0.0
	while t < limit_s:
		if radar != null and is_instance_valid(radar):
			radar._physics_process(DT)
		sam._physics_process(DT)
		t += DT
		if sam.is_locked:
			return t
	return INF


func test_destroying_radar_increases_sam_lock_time() -> void:
	var radar: RadarStation = _site(RADAR_SCENE, Vector3(300, 0, 0)) as RadarStation
	var sam: SamSite = _site(SAM_SCENE, Vector3.ZERO) as SamSite
	var target: CombatTarget = _aircraft(Vector2(0, -600))
	var with_radar: float = _time_to_lock(sam, radar)
	assert_bool(sam.has_radar()).is_true()
	assert_float(with_radar).is_equal_approx(sam.definition.lock_time_s, 2.0 * DT)
	# Radar destroyed by the player: the SAM loses its link; a new lock takes the slow time.
	radar.health.apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	target.update(Vector2(0, -5000), AltitudeBand.Band.MID)
	sam._physics_process(DT)
	assert_bool(sam.is_locked).is_false()
	target.update(Vector2(0, -600), AltitudeBand.Band.MID)
	var without_radar: float = _time_to_lock(sam, null)
	assert_bool(sam.has_radar()).is_false()
	assert_float(without_radar).is_equal_approx(sam.definition.lock_time_without_radar_s, 2.0 * DT)
	assert_float(without_radar).is_greater(with_radar)


func test_radar_link_range_and_team() -> void:
	var far: RadarStation = _site(RADAR_SCENE, Vector3(5000, 0, 0)) as RadarStation
	var sam: SamSite = _site(SAM_SCENE, Vector3.ZERO) as SamSite
	assert_bool(sam.has_radar()).is_false()
	far.position = Vector3(800, 0, 0)
	assert_bool(sam.has_radar()).is_true()
	assert_object(sam.linked_radar).is_same(far)
	far.deactivate()
	assert_bool(sam.has_radar()).is_false()


func test_sam_lock_warning_and_launch() -> void:
	var sam: SamSite = _site(SAM_SCENE, Vector3.ZERO) as SamSite
	var target: CombatTarget = _aircraft(Vector2(0, -500))
	var warning: LockWarning = auto_free(LockWarning.new())
	add_child(warning)
	warning.bind(target)
	var launches: Array[CombatTarget] = []
	sam.launched.connect(func(t: CombatTarget) -> void: launches.append(t))
	# Without a missile pool the site locks but cannot launch yet.
	sam.missile_pool = null
	assert_float(_time_to_lock(sam, null)).is_less(INF)
	assert_int(target.sam_locks).is_equal(1)
	assert_int(target.locks).is_equal(1)
	assert_str(warning.label_text()).is_equal("SAM LOCK")
	sam.missile_pool = _missiles
	sam._physics_process(DT)
	assert_array(launches).has_size(1)
	assert_int(_missiles.active_count()).is_equal(1)
	assert_int(target.incoming_missiles).is_equal(1)
	assert_str(warning.label_text()).is_equal("MISSILE")
	# Cadence: the next missile only after the weapon's fire interval.
	for _i: int in roundi(sam.weapon.fire_interval() / DT) - 5:
		sam._physics_process(DT)
	assert_array(launches).has_size(1)
	# Target leaves range: lock released.
	target.update(Vector2(0, -5000), AltitudeBand.Band.MID)
	sam._physics_process(DT)
	assert_int(target.sam_locks).is_equal(0)
	assert_int(target.locks).is_equal(0)


func test_sam_ignores_friendlies_and_ground_and_stops_when_destroyed() -> void:
	var sam: SamSite = _site(SAM_SCENE, Vector3.ZERO) as SamSite
	var friendly: Health = Health.new()
	friendly.configure(100.0, 0.0, Team.Faction.RED)
	_healths.append(friendly)
	_pool.register_target(CombatTarget.new(friendly, 6.0, AltitudeBand.Band.MID, Vector2(0, -300)))
	assert_float(_time_to_lock(sam, null, 8.0)).is_equal(INF)
	var target: CombatTarget = _aircraft(Vector2(0, -300))
	sam._physics_process(DT)
	assert_object(sam.current_target).is_same(target)
	sam.health.apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	assert_object(sam.current_target).is_null()
	assert_int(target.sam_locks).is_equal(0)


func test_radar_reveals_hostile_aircraft_in_range() -> void:
	var radar: RadarStation = _site(RADAR_SCENE, Vector3.ZERO) as RadarStation
	var near: CombatTarget = _aircraft(Vector2(0, -1000))
	var far: CombatTarget = _aircraft(Vector2(0, -radar.definition.radar_range_m - 100.0))
	radar.scan()
	assert_bool(near.is_revealed_to(Team.Faction.RED)).is_true()
	assert_bool(far.is_revealed_to(Team.Faction.RED)).is_false()
	assert_bool(near.is_revealed_to(Team.Faction.BLUE)).is_false()
	near.update(Vector2(0, -5000), AltitudeBand.Band.MID)
	radar.scan()
	assert_bool(near.is_revealed_to(Team.Faction.RED)).is_false()
	near.update(Vector2(0, -500), AltitudeBand.Band.MID)
	radar.scan()
	assert_bool(near.is_revealed_to(Team.Faction.RED)).is_true()
	radar.health.apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	assert_bool(near.is_revealed_to(Team.Faction.RED)).is_false()
	assert_array(radar.tracked).is_empty()


func test_definitions_and_spawner_support() -> void:
	for path: String in ["res://content/units/red_sam_site.tres", "res://content/units/red_radar.tres"]:
		var def: GroundUnitDef = load(path)
		assert_array(def.validate()).is_empty()
		assert_bool(Spawner._supports(def)).is_true()
	assert_array((load("res://content/weapons/sam_missile.tres") as WeaponDef).validate()).is_empty()
	# Tanks and trucks spawn as convoy vehicles since M7-03.
	assert_bool(Spawner._supports(load("res://content/units/blue_light_tank.tres") as GroundUnitDef)).is_true()
	var sam: GroundUnitDef = (load("res://content/units/red_sam_site.tres") as GroundUnitDef).duplicate()
	sam.lock_time_without_radar_s = 1.0
	sam.weapon_id = &""
	var errors: String = ", ".join(sam.validate())
	assert_str(errors).contains("lock_time_without_radar_s")
	assert_str(errors).contains("SAM needs a weapon_id")
	var radar: GroundUnitDef = (load("res://content/units/red_radar.tres") as GroundUnitDef).duplicate()
	radar.radar_range_m = 0.0
	assert_str(", ".join(radar.validate())).contains("radar_range_m")


func test_bad_weather_shortens_radar_range() -> void:
	var radar: RadarStation = _site(RADAR_SCENE, Vector3.ZERO) as RadarStation
	var range_m: float = radar.definition.radar_range_m
	var mid: CombatTarget = _aircraft(Vector2(0, -0.8 * range_m))
	var storm: WeatherDef = load("res://content/weather/storm.tres")
	WeatherState.active = WeatherState.new(storm)
	radar.scan()
	# Storm radar factor 0.6: 80 % of the clear-air range is out of reach.
	assert_bool(mid.is_revealed_to(Team.Faction.RED)).is_false()
	WeatherState.active = null
	radar.scan()
	assert_bool(mid.is_revealed_to(Team.Faction.RED)).is_true()
