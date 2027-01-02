# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Bomber kit (M4-02): ballistic bombs with impact preview, LOW/MID-only release with HUD feedback,
## area damage with linear falloff, and the automatic rear turret.
extends GdUnitTestSuite

const SCENE: String = "res://src/flight/aircraft.tscn"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const BOMB: String = "res://content/weapons/bomb_250.tres"
const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const SIGHT: String = "res://src/ui/hud/components/hud_bomb_sight.tscn"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _bombs: BombPool
var _healths: Array[Health] = []


func before_test() -> void:
	_pool = auto_free(ProjectilePool.new())
	add_child(_pool)
	_pool.set_physics_process(false)
	_bombs = auto_free(BombPool.new())
	add_child(_bombs)
	_bombs.set_physics_process(false)
	_bombs.projectile_pool = _pool


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	for health: Health in _healths:
		health.free()
	_healths.clear()


func _spawn(def_path: String = BOMBER) -> Aircraft:
	var aircraft: Aircraft = (load(SCENE) as PackedScene).instantiate()
	aircraft.definition = load(def_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.projectile_pool = _pool
	aircraft.bomb_pool = _bombs
	_pool.band_heights = aircraft.band_heights
	_pool.register_target(aircraft.combat_target)
	return aircraft


func _ground(pos: Vector2, team: Team.Faction = Team.Faction.RED, armor: float = 0.0) -> CombatTarget:
	var health: Health = Health.new()
	health.configure(1000.0, armor, team)
	_healths.append(health)
	var target: CombatTarget = CombatTarget.new(health, 3.0, AltitudeBand.Band.LOW, pos)
	target.is_ground = true
	_pool.register_target(target)
	return target


## Source that presses the secondary on `press_tick`, steering with `turn` throughout.
class PressSecondary:
	extends InputSource
	var press_tick: int
	var turn: float

	func _init(p_press_tick: int, p_turn: float) -> void:
		press_tick = p_press_tick
		turn = p_turn

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = ControlIntent.neutral()
		intent.steer = Vector2(turn, 0.0)
		intent.fire_secondary = tick == press_tick
		return intent


func _tick(aircraft: Aircraft) -> void:
	aircraft._physics_process(DT)
	_bombs.step(DT)
	_pool.step(DT)


func test_impact_preview_matches_the_actual_impact() -> void:
	for band: AltitudeBand.Band in [AltitudeBand.Band.LOW, AltitudeBand.Band.MID]:
		for turn: float in [0.0, 0.6]:
			var aircraft: Aircraft = _spawn()
			aircraft.place(Vector2(0, 2000), 30.0, band)
			aircraft.input_source = PressSecondary.new(30, turn)
			var impacts: Array[Vector2] = []
			_bombs.bomb_impact.connect(func(at: Vector2, _w: WeaponDef, _h: int) -> void: impacts.append(at))
			var preview: Vector2 = Vector2.INF
			for i: int in 600:
				if aircraft.tick == 30:
					# What the sight showed on the frame before the pilot pressed release.
					preview = aircraft.bomb_impact_preview()
				_tick(aircraft)
				if not impacts.is_empty():
					break
			assert_int(impacts.size()).is_equal(1)
			var error: float = impacts[0].distance_to(preview)
			(
				assert_float(error)
				. override_failure_message("band %d turn %s: preview off by %.2f m" % [band, turn, error])
				. is_less_equal(3.0)
			)
			assert_int(aircraft.bomb_bay.ammo_left).is_equal(13)
			for c: Dictionary in _bombs.bomb_impact.get_connections():
				var callable: Callable = c[&"callable"]
				_bombs.bomb_impact.disconnect(callable)


func test_bombs_cannot_be_released_in_high_band() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)
	var reasons: Array[StringName] = []
	aircraft.bomb_rejected.connect(func(reason: StringName) -> void: reasons.append(reason))
	aircraft.input_source = PressSecondary.new(0, 0.0)
	_tick(aircraft)
	assert_array(reasons).contains_exactly([BombBay.REASON_BAND])
	assert_int(_bombs.active_count()).is_equal(0)
	assert_int(aircraft.bomb_bay.ammo_left).is_equal(14)
	# HUD feedback: the sight shows the band caption and flashes on the refused release.
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.global_position = Vector3(0, 500, 400)
	camera.look_at(Vector3.ZERO)
	var sight: HudBombSight = auto_free((load(SIGHT) as PackedScene).instantiate())
	add_child(sight)
	sight.bind(aircraft, camera)
	sight.advance(DT)
	assert_bool(sight.release_allowed).is_false()
	assert_str(sight.caption_text()).is_not_empty()
	# Release the trigger for one tick, then press again.
	_tick(aircraft)
	aircraft.input_source = PressSecondary.new(aircraft.tick, 0.0)
	_tick(aircraft)
	assert_float(sight.flash_left).is_greater(0.0)


func test_bomb_released_from_low_and_mid_shows_an_armed_sight() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.global_position = Vector3(0, 300, 300)
	camera.look_at(Vector3(0, 0, -100))
	var sight: HudBombSight = auto_free((load(SIGHT) as PackedScene).instantiate())
	add_child(sight)
	sight.bind(aircraft, camera)
	sight.advance(DT)
	assert_bool(sight.release_allowed).is_true()
	assert_str(sight.caption_text()).is_empty()
	aircraft.input_source = PressSecondary.new(0, 0.0)
	_tick(aircraft)
	assert_int(_bombs.active_count()).is_equal(1)


func test_bomb_sight_goes_away_with_the_last_bomb() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.global_position = Vector3(0, 300, 300)
	camera.look_at(Vector3(0, 0, -100))
	var sight: HudBombSight = auto_free((load(SIGHT) as PackedScene).instantiate())
	add_child(sight)
	sight.bind(aircraft, camera)
	sight.advance(DT)
	assert_bool(sight.on_screen).is_true()
	aircraft.bomb_bay.ammo_left = 0
	sight.advance(DT)
	assert_bool(sight.on_screen).is_false()


func test_area_damage_falls_off_linearly_and_spares_friends() -> void:
	var weapon: WeaponDef = load(BOMB)
	var centre: CombatTarget = _ground(Vector2(0, 0))
	var half: CombatTarget = _ground(Vector2(12.5 + 3.0, 0))
	var outside: CombatTarget = _ground(Vector2(40, 0))
	var friend: CombatTarget = _ground(Vector2(0, 5), Team.Faction.BLUE)
	var armoured: CombatTarget = _ground(Vector2(-3, 0), Team.Faction.RED, 20.0)
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.team = Team.Faction.BLUE
	_bombs.drop(weapon, muzzle, 0.001)
	var hits: Array[int] = []
	_bombs.bomb_impact.connect(func(_at: Vector2, _w: WeaponDef, h: int) -> void: hits.append(h))
	_bombs.step(DT)
	assert_float(1000.0 - centre.health.hp).is_equal_approx(120.0, 0.01)
	assert_float(1000.0 - half.health.hp).is_equal_approx(60.0, 0.01)
	assert_float(outside.health.hp).is_equal(1000.0)
	assert_float(friend.health.hp).is_equal(1000.0)
	assert_float(1000.0 - armoured.health.hp).is_equal_approx(100.0, 0.01)
	assert_array(hits).contains_exactly([3])
	assert_float(BombPool.falloff_damage(120.0, 25.0, 25.0)).is_equal(0.0)


func test_fall_time_and_prediction_formula() -> void:
	assert_float(BombPool.fall_time(120.0, 30.0)).is_equal_approx(sqrt(8.0), 1e-4)
	var at: Vector2 = BombPool.predict_impact(Vector2(10, 0), Vector2(0, -60), 30.0, 30.0)
	assert_vector(at).is_equal_approx(Vector2(10, -60 * sqrt(2.0)), Vector2(1e-3, 1e-3))


func test_rear_turret_waits_until_the_player_can_see_the_bomber_on_the_radar() -> void:
	var bomber: Aircraft = _spawn()
	bomber.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	bomber.input_source = NullInputSource.new()
	var player: Aircraft = _spawn(RED_FIGHTER)
	player.place(Vector2(0, 300), 0.0, AltitudeBand.Band.MID)
	player.input_source = NullInputSource.new()
	player.combat_target.is_player = true
	player.combat_target.radar_range = 300.0
	for i: int in 30:
		_tick(bomber)
	assert_int(bomber.turrets[0].gun.rounds_fired_total).is_equal(0)
	player.place(Vector2(0, 200), 0.0, AltitudeBand.Band.MID)
	for i: int in 30:
		_tick(bomber)
	assert_int(bomber.turrets[0].gun.rounds_fired_total).is_greater(0)


func test_rear_turret_engages_only_inside_its_arc() -> void:
	var bomber: Aircraft = _spawn()
	bomber.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	bomber.input_source = NullInputSource.new()
	var red: Aircraft = _spawn(RED_FIGHTER)
	# Ahead of the bomber (heading 0 = -Z): outside the rear arc.
	red.place(Vector2(0, -300), 0.0, AltitudeBand.Band.MID)
	red.input_source = NullInputSource.new()
	for i: int in 30:
		_tick(bomber)
	assert_int(bomber.turrets[0].gun.rounds_fired_total).is_equal(0)
	# 50° off the tail, 300 m behind: inside the 160° arc.
	red.place(Vector2(300 * sin(deg_to_rad(50.0)), 300 * cos(deg_to_rad(50.0))), 0.0, AltitudeBand.Band.MID)
	for i: int in 30:
		_tick(bomber)
	assert_object(bomber.turrets[0].target).is_same(red.combat_target)
	assert_int(bomber.turrets[0].gun.rounds_fired_total).is_greater(2)
	# 100° off the tail: outside again.
	red.place(Vector2(300 * sin(deg_to_rad(100.0)), 300 * cos(deg_to_rad(100.0))), 0.0, AltitudeBand.Band.MID)
	var fired: int = bomber.turrets[0].gun.rounds_fired_total
	bomber.turrets[0].update(DT, _muzzle_of(bomber), _pool.targets(), null, Rng.stream(&"weapons"))
	assert_object(bomber.turrets[0].target).is_null()
	assert_int(bomber.turrets[0].gun.rounds_fired_total).is_equal(fired)


## The Condor is a flying citadel (M8-54): its dorsal turret reaches every side, the tail turret helps behind.
func test_condor_shoots_in_every_direction() -> void:
	for degrees: float in [0.0, 90.0, 180.0, 270.0]:
		var condor: Aircraft = _spawn("res://content/aircraft/blue_condor_t1.tres")
		condor.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
		condor.input_source = NullInputSource.new()
		var red: Aircraft = _spawn(RED_FIGHTER)
		red.place(Vector2.from_angle(deg_to_rad(degrees - 90.0)) * 300.0, 0.0, AltitudeBand.Band.MID)
		red.input_source = NullInputSource.new()
		for i: int in 30:
			_tick(condor)
		var label: String = "%d degrees" % degrees
		assert_int(condor.turrets[0].gun.rounds_fired_total).override_failure_message(label).is_greater(2)
		var tail: int = condor.turrets[1].gun.rounds_fired_total
		assert_bool(tail > 0).override_failure_message(label).is_equal(degrees == 180.0)
		_pool.unregister_target(red.combat_target)
		_pool.unregister_target(condor.combat_target)


func _muzzle_of(aircraft: Aircraft) -> MuzzleState:
	var m: MuzzleState = MuzzleState.new()
	m.origin = aircraft.combat_target.ground_pos
	m.forward = Vector2(aircraft.flight.forward().x, aircraft.flight.forward().z)
	m.band = aircraft.flight.effective_band()
	m.team = aircraft.definition.team
	m.shooter = aircraft
	return m


func test_bomb_weapon_validation() -> void:
	var weapon: WeaponDef = load(BOMB)
	assert_bool(weapon.validate().is_empty()).is_true()
	assert_bool(weapon.can_release_from(AltitudeBand.Band.HIGH)).is_false()
	assert_bool(weapon.can_release_from(AltitudeBand.Band.LOW)).is_true()
	var bad: WeaponDef = weapon.duplicate()
	bad.blast_radius_m = 0.0
	bad.release_band_mask = 0
	assert_int(bad.validate().size()).is_equal(2)


func test_every_press_of_the_bomb_button_is_answered() -> void:
	var aircraft: Aircraft = _spawn()
	aircraft.projectile_pool = _bombs.projectile_pool
	aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.MID)
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.global_position = Vector3(0, 500, 400)
	camera.look_at(Vector3.ZERO)
	var sight: HudBombSight = auto_free((load(SIGHT) as PackedScene).instantiate())
	add_child(sight)
	sight.bind(aircraft, camera, _bombs)
	sight.advance(DT)
	assert_bool(sight.on_target).is_false()
	var gun: CombatTarget = _ground(aircraft.bomb_impact_preview())
	sight.advance(DT)
	assert_bool(sight.on_target).is_true()
	aircraft.bomb_released.emit(7)
	assert_str(sight.message_text()).is_equal(tr("HUD_BOMB_AWAY"))
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.team = Team.Faction.BLUE
	muzzle.shooter = aircraft
	muzzle.origin = gun.ground_pos
	_bombs.drop(aircraft.bomb_bay.weapon, muzzle, 0.001)
	_bombs.step(DT)
	assert_str(sight.message_text()).is_equal(tr("HUD_BOMB_HIT"))
	muzzle.origin = gun.ground_pos + Vector2(500.0, 0.0)
	_bombs.drop(aircraft.bomb_bay.weapon, muzzle, 0.001)
	_bombs.step(DT)
	assert_str(sight.message_text()).is_equal(tr("HUD_BOMB_MISS"))
	aircraft.bomb_bay.ammo_left = 0
	aircraft.input_source = PressSecondary.new(aircraft.tick, 0.0)
	_tick(aircraft)
	assert_str(sight.message_text()).is_equal(tr("HUD_BOMBS_EMPTY"))
	sight.advance(HudBombSight.MESSAGE_S + DT)
	assert_str(sight.message_text()).is_empty()
	assert_bool(sight.on_target).is_false()


## M8-110: the sight of the slim version, and its camera that keeps the whole blast in the picture.
func test_the_camera_shows_the_whole_blast_while_bombs_are_armed() -> void:
	SlimBuild.forces_new_flight = true
	var sandbox: FlightSandbox = (load("res://src/mission/mission_sandbox.tscn") as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	await await_idle_frame()
	var aircraft: Aircraft = sandbox.aircraft
	aircraft.swap_definition(load("res://content/aircraft/blue_condor_t1.tres") as AircraftDef)
	aircraft.set_physics_process(false)
	var hud: MissionHud = sandbox.get_node(^"MissionHud")
	var sight: HudBombSight = hud.bomb_sight
	var rig: CameraRig = sandbox.camera_rig
	var weapon: Array[int] = [DeviceInputSource.Weapon.GUNS]
	sight.armed = func() -> int: return weapon[0]
	assert_object(sight._reticle).is_not_null()
	var tall: float = rig.camera.get_viewport().get_visible_rect().size.y
	for height: float in [70.0, 130.0, 200.0]:
		aircraft.flight.position = Vector3(0.0, height, 0.0)
		aircraft.flight.speed = 53.0
		aircraft.global_position = aircraft.flight.position
		aircraft.reset_physics_interpolation()
		rig.set_view(CameraRig.View.BEHIND, true)
		weapon[0] = DeviceInputSource.Weapon.GUNS
		rig.snap()
		_watch(rig, sight)
		assert_float(rig._bomb_tilt).is_equal_approx(0.0, 0.01)
		weapon[0] = DeviceInputSource.Weapon.SECOND
		_watch(rig, sight)
		assert_bool(rig.bomb_point.is_finite()).is_true()
		var lowest: float = rig.camera.unproject_position(rig.bomb_point).y
		var label: String = "%.0f m: %.2f of the height" % [height, lowest / tall]
		assert_float(lowest).override_failure_message(label).is_less(tall)
		assert_bool(sight.on_screen).is_true()
	# Without bombs the picture goes back.
	aircraft.bomb_bay.ammo_left = 0
	_watch(rig, sight)
	assert_float(rig._bomb_tilt).is_equal_approx(0.0, 0.01)


func _watch(rig: CameraRig, sight: HudBombSight) -> void:
	for i: int in 240:
		rig._process(DT)
		sight.advance(DT)


func test_full_version_keeps_the_ring_of_the_bomb_sight() -> void:
	var sight: HudBombSight = auto_free((load(SIGHT) as PackedScene).instantiate())
	add_child(sight)
	assert_object(sight._reticle).is_null()
