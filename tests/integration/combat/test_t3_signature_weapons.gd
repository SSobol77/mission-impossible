# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## T3 signature weapons (M4-08, docs/04-aircraft-units.md §1): Scout T3 decoy drone draws AA and
## SAM fire for its lifetime, Fighter T3 radar missiles lock (slower) and hit in any band, Bomber T3
## guided glide bombs are steered after release by the carrier's turn input.
extends GdUnitTestSuite

const SCENE: String = "res://src/flight/aircraft.tscn"
const AA_SCENE: String = "res://src/combat/aa_gun.tscn"
const SAM_SCENE: String = "res://src/combat/sam_site.tscn"
const SCOUT_T3: String = "res://content/aircraft/blue_scout_t3.tres"
const FIGHTER_T1: String = "res://content/aircraft/blue_fighter_t1.tres"
const FIGHTER_T3: String = "res://content/aircraft/blue_fighter_t3.tres"
const BOMBER_T3: String = "res://content/aircraft/blue_bomber_t3.tres"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _missiles: MissilePool
var _bombs: BombPool
var _healths: Array[Health] = []


func before_test() -> void:
	Rng.seed_mission(4242)
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 256
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = auto_free(MissilePool.new())
	_missiles.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_missiles)
	_missiles.set_physics_process(false)
	_bombs = auto_free(BombPool.new())
	add_child(_bombs)
	_bombs.set_physics_process(false)
	_bombs.projectile_pool = _pool


func after_test() -> void:
	for health: Health in _healths:
		health.free()
	_healths.clear()


## Input: turn `turn` throughout, secondary pressed on `press_tick` only (or held with `hold`).
class Scripted:
	extends InputSource
	var press_tick: int
	var turn: float
	var hold: bool

	func _init(p_press_tick: int, p_turn: float = 0.0, p_hold: bool = false) -> void:
		press_tick = p_press_tick
		turn = p_turn
		hold = p_hold

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.steer = Vector2(turn, 0.0)
		intent.fire_secondary = tick >= press_tick if hold else tick == press_tick
		return intent


func _spawn(def_path: String, at: Vector2, heading: float, band: AltitudeBand.Band, source: InputSource) -> Aircraft:
	var aircraft: Aircraft = (load(SCENE) as PackedScene).instantiate()
	aircraft.definition = load(def_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.projectile_pool = _pool
	aircraft.missile_pool = _missiles
	aircraft.bomb_pool = _bombs
	_pool.band_heights = aircraft.band_heights
	_pool.register_target(aircraft.combat_target)
	aircraft.place(at, heading, band)
	aircraft.input_source = source
	return aircraft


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


func _red(pos: Vector2, band: AltitudeBand.Band, ground: bool = false) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(1000.0, 0.0, Team.Faction.RED)
	_healths.append(health)
	var target: CombatTarget = CombatTarget.new(health, 6.0, band, pos)
	target.is_ground = ground
	_pool.register_target(target)
	return target


func _decoys_tick(aircraft: Aircraft) -> void:
	for decoy: Decoy in aircraft.decoy_launcher.decoys:
		decoy._physics_process(DT)


func test_decoy_draws_aa_and_sam_fire_for_its_lifetime() -> void:
	# Scout T3 crosses 300 m north of a Red AA gun and SAM site, heading east.
	var scout: Aircraft = _spawn(SCOUT_T3, Vector2(-250, -300), 90.0, AltitudeBand.Band.MID, Scripted.new(120))
	var aa: AaGun = _site(AA_SCENE, Vector3.ZERO) as AaGun
	var sam: SamSite = _site(SAM_SCENE, Vector3(0, 0, 40)) as SamSite
	sam.missile_pool = null  # observe target choice only
	assert_object(scout.decoy_launcher).is_not_null()
	assert_int(scout.decoy_launcher.charges_left).is_equal(scout.definition.decoy.charges)
	var decoy_target: CombatTarget = null
	var lured_ticks: int = 0
	var decoy_ticks: int = 0
	for tick: int in 120 + roundi(scout.definition.decoy.lifetime_s / DT) + 30:
		scout._physics_process(DT)
		_decoys_tick(scout)
		aa._physics_process(DT)
		sam._physics_process(DT)
		_pool.step(DT)
		if tick < 119:
			# Before the launch both sites engage the scout itself.
			if tick > 30:
				assert_object(aa.current_target).is_same(scout.combat_target)
				assert_object(sam.current_target).is_same(scout.combat_target)
			continue
		var flying: Array[Decoy] = []
		for decoy: Decoy in scout.decoy_launcher.decoys:
			if decoy.flying:
				flying.append(decoy)
		if flying.is_empty():
			continue
		decoy_ticks += 1
		decoy_target = flying[0].combat_target
		if aa.current_target == decoy_target and sam.current_target == decoy_target:
			lured_ticks += 1
	assert_int(scout.decoy_launcher.charges_left).is_equal(scout.definition.decoy.charges - 1)
	# The decoy is the sites' target every tick it flies (it is in range of both throughout).
	assert_int(decoy_ticks).is_greater(0)
	assert_int(lured_ticks).is_equal(decoy_ticks)
	# It flies at most its lifetime (shot down earlier is allowed: it drew the fire).
	assert_float(decoy_ticks * DT).is_less_equal(scout.definition.decoy.lifetime_s + DT)
	var decoy: Decoy = scout.decoy_launcher.decoys[0]
	assert_bool(decoy.flying).is_false()
	assert_bool(decoy.health.hp < decoy.health.max_hp or decoy_ticks * DT >= scout.definition.decoy.lifetime_s - DT)
	assert_bool(_pool.targets().has(decoy.combat_target)).is_false()
	assert_bool(aa.current_target == decoy_target).is_false()


func test_decoy_charges_cooldown_and_rearm() -> void:
	var scout: Aircraft = _spawn(SCOUT_T3, Vector2.ZERO, 0.0, AltitudeBand.Band.MID, Scripted.new(0, 0.0, true))
	var launched: Array[int] = []
	scout.decoy_launcher.launched.connect(func(_d: Decoy, left: int) -> void: launched.append(left))
	# Secondary held: only rising edges launch.
	for i: int in 300:
		scout._physics_process(DT)
	assert_array(launched).is_equal([1])
	var press: Scripted = Scripted.new(0)
	scout.input_source = press
	for i: int in 300:
		press.press_tick = scout.tick if i % 30 == 0 else -1
		scout._physics_process(DT)
		_decoys_tick(scout)
	# Cooldown 1 s: second charge after the first press of the second batch; then empty.
	assert_array(launched).is_equal([1, 0])
	scout.rearm()
	assert_int(scout.decoy_launcher.charges_left).is_equal(2)
	assert_int(scout.decoy_launcher.flying_count()).is_equal(0)


func _lock_time(def_path: String, target_band: AltitudeBand.Band) -> float:
	var fighter: Aircraft = _spawn(def_path, Vector2(0, 0), 0.0, AltitudeBand.Band.LOW, Scripted.new(1000000))
	_red(Vector2(0, -900), target_band)
	for tick: int in 600:
		fighter._physics_process(DT)
		if fighter.missile_launcher.tracker.is_locked:
			return (tick + 1) * DT
	return INF


func test_radar_missile_locks_slower_but_reaches_any_band() -> void:
	# IR missile (T1): ±1 band, so a LOW fighter cannot lock a HIGH target.
	assert_float(_lock_time(FIGHTER_T1, AltitudeBand.Band.HIGH)).is_equal(INF)
	var ir_lock: float = _lock_time(FIGHTER_T1, AltitudeBand.Band.MID)
	var radar_lock: float = _lock_time(FIGHTER_T3, AltitudeBand.Band.HIGH)
	assert_float(radar_lock).is_less(INF)
	assert_float(radar_lock).is_greater(ir_lock)


func test_radar_missile_hits_a_high_target_from_low() -> void:
	var fighter: Aircraft = _spawn(FIGHTER_T3, Vector2(0, 0), 0.0, AltitudeBand.Band.LOW, Scripted.new(130))
	var target: CombatTarget = _red(Vector2(0, -900), AltitudeBand.Band.HIGH)
	var hits: Array[float] = []
	_missiles.missile_hit.connect(
		func(_t: CombatTarget, applied: float, _w: WeaponDef, _at: Vector2) -> void: hits.append(applied)
	)
	for tick: int in 60 * 10:
		fighter._physics_process(DT)
		_missiles.step(DT)
	assert_int(fighter.missile_launcher.ammo_left).is_equal(fighter.definition.secondary_ammo - 1)
	assert_array(hits).has_size(1)
	assert_float(target.health.hp).is_less(target.health.max_hp)


## Releases one glide bomb from HIGH at tick 1 while turning with `turn`; returns the impact point
## and the unsteered ballistic prediction at release.
func _glide(turn: float) -> Array[Vector2]:
	var bomber: Aircraft = _spawn(BOMBER_T3, Vector2(0, 0), 0.0, AltitudeBand.Band.HIGH, Scripted.new(1, turn))
	var impacts: Array[Vector2] = []
	var on_impact: Callable = func(at: Vector2, _w: WeaponDef, _h: int) -> void: impacts.append(at)
	_bombs.bomb_impact.connect(on_impact)
	var predicted: Vector2 = Vector2.INF
	for tick: int in 60 * 12:
		if bomber.tick == 1:
			predicted = bomber.bomb_impact_preview()
		bomber._physics_process(DT)
		_bombs.step(DT)
		if not impacts.is_empty():
			break
	_bombs.bomb_impact.disconnect(on_impact)
	bomber.free()
	return [impacts[0] if not impacts.is_empty() else Vector2.INF, predicted]


func test_glide_bomb_is_released_from_high_and_steered_by_turn_input() -> void:
	var weapon: WeaponDef = load("res://content/weapons/glide_bomb.tres")
	assert_bool(weapon.guided and weapon.can_release_from(AltitudeBand.Band.HIGH)).is_true()
	var straight: Array[Vector2] = _glide(0.0)
	# Without steering the glide bomb lands on the bomb-sight prediction (taken one tick before the
	# release, so within one tick of travel).
	assert_float(straight[0].distance_to(straight[1])).is_less(2.0)
	var right: Array[Vector2] = _glide(1.0)
	var left: Array[Vector2] = _glide(-1.0)
	# Heading 0 = -Z: right of the release direction is +X. Full input moves the impact > 100 m.
	assert_float(right[0].x - straight[0].x).is_greater(100.0)
	assert_float(left[0].x - straight[0].x).is_less(-100.0)
	# Along-track the impact barely moves (the carrier's own turn during the release tick).
	assert_float(absf(right[0].y - straight[0].y)).is_less(15.0)


func test_steered_glide_bomb_hits_an_offset_ground_target() -> void:
	var probe: Array[Vector2] = _glide(1.0)
	var target: CombatTarget = _red(probe[0], AltitudeBand.Band.LOW, true)
	var off_axis: CombatTarget = _red(probe[1], AltitudeBand.Band.LOW, true)
	_glide(1.0)
	assert_float(target.health.hp).is_less(target.health.max_hp)
	assert_float(off_axis.health.hp).is_equal(off_axis.health.max_hp)
