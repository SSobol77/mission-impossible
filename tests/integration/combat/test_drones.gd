# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Drones (M4-11, docs/04-aircraft-units.md §5): Hornet contact damage and self-destruct (air and
## ground dive) and pursuit, Static jammer doubling the lock time inside its radius only, decoy drone
## luring guided missiles at its configured probability (seeded, 1,000 trials ±5 %), Watcher alert
## after continuous spotting sharpening its team's aim, recon drone radar reveal.
extends GdUnitTestSuite

const SCENE: String = "res://src/flight/aircraft.tscn"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const HORNET: String = "res://content/units/drones/red_hornet.tres"
const STATIC: String = "res://content/units/drones/red_static.tres"
const WATCHER: String = "res://content/units/drones/red_watcher.tres"
const RECON: String = "res://content/units/drones/blue_recon_quad.tres"
const DECOY: String = "res://content/abilities/decoy_scout.tres"
const IR: String = "res://content/weapons/ir_missile.tres"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _missiles: MissilePool
var _healths: Array[Health] = []


func before_test() -> void:
	Rng.seed_mission(1111)
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 64
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = auto_free(MissilePool.new())
	_missiles.band_heights = load("res://content/flight/altitude_bands.tres")
	_missiles.capacity = 128
	add_child(_missiles)
	_missiles.set_physics_process(false)


func after_test() -> void:
	for health: Health in _healths:
		health.free()
	_healths.clear()


func _spawn(def_path: String, at: Vector2, heading: float, band: AltitudeBand.Band) -> Aircraft:
	var aircraft: Aircraft = (load(SCENE) as PackedScene).instantiate()
	aircraft.definition = load(def_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.projectile_pool = _pool
	aircraft.missile_pool = _missiles
	_pool.band_heights = aircraft.band_heights
	_pool.register_target(aircraft.combat_target)
	aircraft.place(at, heading, band)
	aircraft.input_source = NullInputSource.new()
	return aircraft


## A bare target of `team` (optionally a drone, a ground unit) registered in the pool.
func _target(
	team: Team.Faction, pos: Vector2, band: AltitudeBand.Band, drone: DroneDef = null, ground: bool = false
) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(1000.0, 0.0, team)
	_healths.append(health)
	var target: CombatTarget = CombatTarget.new(health, 6.0, band, pos)
	target.drone = drone
	target.is_ground = ground
	_pool.register_target(target)
	return target


func _drone(path: String) -> DroneDef:
	return (load(path) as AircraftDef).drone


func test_drone_content_is_valid() -> void:
	for path: String in [HORNET, STATIC, WATCHER, RECON]:
		var def: AircraftDef = load(path)
		assert_array(Array(def.validate())).override_failure_message(path).is_empty()
		assert_object(def.drone).is_not_null()
		assert_bool(def.is_drone).is_true()
	assert_int(_drone(HORNET).kind).is_equal(DroneDef.Kind.HORNET)
	assert_float(_drone(HORNET).contact_damage).is_equal(25.0)
	assert_float(_drone(HORNET).ground_dive_damage).is_equal(60.0)
	assert_float(_drone(STATIC).jam_radius_m).is_equal(300.0)
	assert_float(_drone(STATIC).lock_time_factor).is_equal(2.0)
	assert_float(_drone(RECON).reveal_radius_m).is_equal(400.0)
	assert_float(_drone(WATCHER).alert_delay_s).is_equal(15.0)


func test_hornet_contact_damages_the_aircraft_and_destroys_itself() -> void:
	var fighter: Aircraft = _spawn(FIGHTER, Vector2(0, -4), 0.0, AltitudeBand.Band.MID)
	var hornet: Aircraft = _spawn(HORNET, Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var hits: Array[float] = []
	hornet.drone.detonated.connect(func(_t: CombatTarget, applied: float) -> void: hits.append(applied))
	var before: float = fighter.health.hp
	hornet._physics_process(DT)
	var armor: float = fighter.health.armor
	assert_array(hits).is_equal([25.0 - armor])
	assert_float(fighter.health.hp).is_equal_approx(before - (25.0 - armor), 0.001)
	assert_bool(hornet.is_destroyed()).is_true()
	# A destroyed hornet does nothing more.
	hornet._physics_process(DT)
	assert_float(fighter.health.hp).is_equal_approx(before - (25.0 - armor), 0.001)


func test_hornet_ignores_other_bands_and_friends() -> void:
	var hornet: Aircraft = _spawn(HORNET, Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var high: CombatTarget = _target(Team.Faction.BLUE, Vector2(0, -3), AltitudeBand.Band.HIGH)
	var friend: CombatTarget = _target(Team.Faction.RED, Vector2(2, -3), AltitudeBand.Band.MID)
	hornet._physics_process(DT)
	assert_float(high.health.hp).is_equal(1000.0)
	assert_float(friend.health.hp).is_equal(1000.0)
	assert_bool(hornet.is_destroyed()).is_false()


func test_hornet_dives_on_ground_units_only_from_low() -> void:
	var hornet: Aircraft = _spawn(HORNET, Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var tank: CombatTarget = _target(Team.Faction.BLUE, Vector2(0, -3), AltitudeBand.Band.LOW, null, true)
	hornet._physics_process(DT)
	assert_float(tank.health.hp).is_equal(1000.0)
	hornet.place(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	hornet._physics_process(DT)
	assert_float(tank.health.hp).is_equal(1000.0 - 60.0)
	assert_bool(hornet.is_destroyed()).is_true()


func test_hornet_pursues_and_reaches_a_slow_aircraft() -> void:
	var hornet: Aircraft = _spawn(HORNET, Vector2(0, 0), 90.0, AltitudeBand.Band.LOW)
	hornet.input_source = DroneInputSource.new(hornet, Vector2.ZERO)
	var victim: CombatTarget = _target(Team.Faction.BLUE, Vector2(-300, -400), AltitudeBand.Band.MID)
	victim.velocity = Vector2(20, 0)
	var start: float = hornet.combat_target.ground_pos.distance_to(victim.ground_pos)
	var t: float = 0.0
	while t < 20.0 and not hornet.is_destroyed():
		victim.update(victim.ground_pos + victim.velocity * DT, victim.band, victim.velocity)
		hornet._physics_process(DT)
		t += DT
	assert_bool(hornet.is_destroyed()).override_failure_message("hornet never reached its target").is_true()
	assert_float(victim.health.hp).is_equal(1000.0 - 25.0)
	assert_float(t).is_less(start / 60.0)


func test_jammer_doubles_lock_time_inside_its_radius_only() -> void:
	var weapon: WeaponDef = load(IR)
	var jammer: DroneDef = _drone(STATIC)
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.team = Team.Faction.BLUE
	muzzle.forward = Vector2(0, -1)
	_target(Team.Faction.RED, Vector2(10, -500), AltitudeBand.Band.MID)
	var jam: CombatTarget = _target(Team.Faction.RED, Vector2(0, 250), AltitudeBand.Band.MID, jammer)
	assert_float(_lock_seconds(weapon, muzzle)).is_equal_approx(weapon.lock_time * 2.0, DT * 1.5)
	# Outside the radius: normal lock time.
	jam.reset(Vector2(0, 350), AltitudeBand.Band.MID)
	assert_float(_lock_seconds(weapon, muzzle)).is_equal_approx(weapon.lock_time, DT * 1.5)
	# A dead jammer, or a friendly one, jams nothing.
	jam.reset(Vector2(0, 100), AltitudeBand.Band.MID)
	jam.health.apply_damage(DamageInfo.new(5000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE))
	assert_float(_lock_seconds(weapon, muzzle)).is_equal_approx(weapon.lock_time, DT * 1.5)
	_target(Team.Faction.BLUE, Vector2(0, 50), AltitudeBand.Band.MID, jammer)
	assert_float(_lock_seconds(weapon, muzzle)).is_equal_approx(weapon.lock_time, DT * 1.5)
	assert_bool(DroneEffects.is_jammed(Vector2.ZERO, Team.Faction.BLUE, _pool.targets())).is_false()


func _lock_seconds(weapon: WeaponDef, muzzle: MuzzleState) -> float:
	var tracker: LockOnTracker = LockOnTracker.new(weapon)
	var t: float = 0.0
	while not tracker.is_locked and t < 10.0:
		tracker.update(DT, muzzle, _pool.targets())
		t += DT
	tracker.reset()
	return t


func test_decoy_lures_missiles_at_the_configured_probability() -> void:
	var chance: float = (load(DECOY) as DecoyDef).missile_lure_chance
	assert_float(chance).is_equal(0.8)
	var weapon: WeaponDef = load(IR)
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.team = Team.Faction.RED
	muzzle.forward = Vector2(0, -1)
	var scout: CombatTarget = _target(Team.Faction.BLUE, Vector2(0, -900), AltitudeBand.Band.MID)
	var decoy: CombatTarget = _target(Team.Faction.BLUE, Vector2(30, -900), AltitudeBand.Band.MID)
	var rng: RandomNumberGenerator = Rng.stream(&"test_decoy_lure")
	var lured: int = 0
	for batch: int in 10:
		for i: int in 100:
			assert_int(_missiles.fire(weapon, muzzle, scout)).is_greater_equal(0)
		var n: int = _missiles.lure_missiles(scout, decoy, chance, rng)
		lured += n
		assert_int(decoy.incoming_missiles).is_equal(n)
		assert_int(scout.incoming_missiles).is_equal(100 - n)
		# Every missile now guides on exactly one of the two.
		for slot: int in _missiles.capacity:
			var t: CombatTarget = _missiles.target_of(slot)
			assert_bool(t == null or t == scout or t == decoy).is_true()
		# Burn all fuel: every missile expires (huge step), counts drop to zero.
		scout.health.revive()
		_missiles.step(1000.0)
		assert_int(_missiles.active_count()).is_equal(0)
	assert_int(lured).is_between(750, 850)


func test_decoy_drone_launch_lures_missiles_guiding_on_the_scout() -> void:
	var scout: Aircraft = _spawn("res://content/aircraft/blue_scout_t3.tres", Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.team = Team.Faction.RED
	muzzle.origin = Vector2(0, 1500)
	muzzle.forward = Vector2(0, -1)
	var weapon: WeaponDef = (load(IR) as WeaponDef).duplicate()
	for i: int in 20:
		_missiles.fire(weapon, muzzle, scout.combat_target)
	assert_int(scout.combat_target.incoming_missiles).is_equal(20)
	var press: ScriptedPress = ScriptedPress.new(1)
	scout.input_source = press
	scout._physics_process(DT)
	scout._physics_process(DT)
	assert_int(scout.decoy_launcher.flying_count()).is_equal(1)
	var decoy: Decoy = scout.decoy_launcher.decoys.filter(func(d: Decoy) -> bool: return d.flying)[0]
	var lured: int = decoy.combat_target.incoming_missiles
	assert_int(lured + scout.combat_target.incoming_missiles).is_equal(20)
	assert_int(lured).is_between(10, 20)


## Secondary pressed on one tick only.
class ScriptedPress:
	extends InputSource
	var press_tick: int

	func _init(p_tick: int) -> void:
		press_tick = p_tick

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.fire_secondary = tick == press_tick
		return intent


func test_watcher_alert_needs_continuous_spotting_and_sharpens_its_team() -> void:
	var watcher: Aircraft = _spawn(WATCHER, Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	var def: DroneDef = watcher.definition.drone
	var player: CombatTarget = _target(Team.Faction.BLUE, Vector2(0, -800), AltitudeBand.Band.LOW)
	var alerts: Array[Vector2] = []
	watcher.drone.alerted.connect(func(at: Vector2) -> void: alerts.append(at))
	# 10 s spotted, then lost: the timer restarts.
	_run(watcher, 10.0)
	assert_bool(watcher.combat_target.alert_active).is_false()
	player.reset(Vector2(0, -5000), AltitudeBand.Band.LOW)
	_run(watcher, 0.5)
	assert_float(watcher.drone.spotting_s).is_equal(0.0)
	player.reset(watcher.combat_target.ground_pos + Vector2(0, -800), AltitudeBand.Band.LOW)
	var aa_team: Team.Faction = Team.Faction.RED
	var site: Vector2 = watcher.combat_target.ground_pos + Vector2(500, 0)
	assert_float(DroneEffects.accuracy_factor(site, aa_team, _pool.targets())).is_equal(1.0)
	_run(watcher, def.alert_delay_s + 0.1)
	assert_bool(watcher.combat_target.alert_active).is_true()
	assert_int(alerts.size()).is_equal(1)
	assert_float(DroneEffects.accuracy_factor(site, aa_team, _pool.targets())).is_equal(1.0 + def.accuracy_bonus)
	# Out of its alert radius, or for the other team: no bonus.
	var far: Vector2 = watcher.combat_target.ground_pos + Vector2(def.alert_radius_m + 100.0, 0)
	assert_float(DroneEffects.accuracy_factor(far, aa_team, _pool.targets())).is_equal(1.0)
	assert_float(DroneEffects.accuracy_factor(site, Team.Faction.BLUE, _pool.targets())).is_equal(1.0)
	# Shooting the watcher down ends the alert's effect; a respawn clears it.
	watcher.health.apply_damage(DamageInfo.new(5000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE))
	assert_float(DroneEffects.accuracy_factor(site, aa_team, _pool.targets())).is_equal(1.0)
	watcher.respawn(Vector2.ZERO, 0.0)
	assert_bool(watcher.combat_target.alert_active).is_false()


func _run(aircraft: Aircraft, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		aircraft._physics_process(DT)


func test_recon_drone_reveals_ground_units_in_its_radius_to_its_team() -> void:
	var recon: Aircraft = _spawn(RECON, Vector2(2000, 0), 0.0, AltitudeBand.Band.LOW)
	var at: Vector2 = recon.combat_target.ground_pos
	assert_bool(DroneEffects.revealed_by_recon(at + Vector2(390, 0), Team.Faction.BLUE, _pool.targets())).is_true()
	assert_bool(DroneEffects.revealed_by_recon(at + Vector2(410, 0), Team.Faction.BLUE, _pool.targets())).is_false()
	assert_bool(DroneEffects.revealed_by_recon(at, Team.Faction.RED, _pool.targets())).is_false()
	recon.health.apply_damage(DamageInfo.new(5000.0, DamageInfo.Type.BULLET, Team.Faction.RED))
	assert_bool(DroneEffects.revealed_by_recon(at, Team.Faction.BLUE, _pool.targets())).is_false()
