# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const DT: float = 1.0 / 60.0
const SPAWN: Vector2 = Vector2(100.0, -50.0)
const SPAWN_HEADING: float = 45.0

var _pool: ProjectilePool
var _session: CombatSession
var _player: Aircraft


func before_test() -> void:
	Rng.seed_mission(77)
	_pool = auto_free(ProjectilePool.new())
	_pool.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_pool)
	_pool.set_physics_process(false)
	_player = _spawn("", SPAWN, SPAWN_HEADING)
	_session = auto_free(CombatSession.new())
	add_child(_session)
	_session.set_physics_process(false)
	_session.start(_player, SPAWN, SPAWN_HEADING)


func _spawn(definition_path: String, pos: Vector2, heading: float) -> Aircraft:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	if definition_path != "":
		aircraft.definition = load(definition_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	_pool.register_target(aircraft.combat_target)
	return aircraft


## Lethal hit from the opposing team (or the environment when `killer` is null).
func _kill(victim: Aircraft, killer: Node) -> void:
	var team: Team.Faction = Team.Faction.NEUTRAL
	if killer != null:
		team = Team.Faction.BLUE if victim.health.team == Team.Faction.RED else Team.Faction.RED
	var info: DamageInfo = DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, team, killer)
	victim.health.apply_damage(info)


func _advance(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_player._physics_process(DT)
		_session._physics_process(DT)


func _deplete_loadout() -> void:
	_player.primary_gun.ammo_left = 0
	_player.missile_launcher.ammo_left = 0
	_player.flare_charges = 0


func test_death_hides_aircraft_and_stops_flight() -> void:
	_advance(0.5)
	var wreck_pos: Vector3 = _player.flight.position
	_kill(_player, null)
	assert_bool(_player.is_destroyed()).is_true()
	assert_bool((_player.get_node(^"Model") as Node3D).visible).is_false()
	assert_bool((_player.get_node(^"MuzzleFlash") as Node3D).visible).is_false()
	_advance(1.0)
	assert_vector(_player.flight.position).is_equal(wreck_pos)


func test_respawn_after_delay_restores_hp_loadout_and_position() -> void:
	var full_gun: int = _player.primary_gun.ammo_left
	var full_missiles: int = _player.missile_launcher.ammo_left
	var full_flares: int = _player.flare_charges
	_advance(1.0)
	_player.health.apply_damage(DamageInfo.new(30.0, DamageInfo.Type.BULLET, Team.Faction.RED, null))
	_deplete_loadout()
	var died: Array[int] = []
	var respawned: Array[int] = []
	var respawn_pose: Array[Vector3] = []
	_session.player_died.connect(func(lives: int) -> void: died.append(lives))
	_session.player_respawned.connect(
		func(lives: int) -> void:
			respawned.append(lives)
			respawn_pose.append(Vector3(_player.flight.position.x, _player.flight.heading, _player.flight.position.z))
	)
	_kill(_player, null)
	assert_array(died).contains_exactly([1])
	assert_int(_session.lives_left).is_equal(1)
	_advance(1.9)
	assert_bool(_player.is_destroyed()).is_true()
	assert_array(respawned).is_empty()
	_advance(0.2)
	assert_array(respawned).contains_exactly([1])
	assert_bool(_player.is_destroyed()).is_false()
	assert_float(_player.health.hp).is_equal(_player.health.max_hp)
	assert_int(_player.primary_gun.ammo_left).is_equal(full_gun)
	assert_int(_player.missile_launcher.ammo_left).is_equal(full_missiles)
	assert_int(_player.flare_charges).is_equal(full_flares)
	assert_int(full_missiles).is_greater(0)
	assert_bool((_player.get_node(^"Model") as Node3D).visible).is_true()
	# Pose at the moment of respawn: spawn marker and heading.
	assert_vector(respawn_pose[0]).is_equal_approx(Vector3(SPAWN.x, SPAWN_HEADING, SPAWN.y), Vector3.ONE * 0.001)


func test_game_over_when_no_lives_left() -> void:
	var game_over: Array[bool] = []
	_session.game_over.connect(func() -> void: game_over.append(true))
	for life: int in 2:
		_kill(_player, null)
		_advance(_session.respawn_delay + 0.1)
		assert_bool(_player.is_destroyed()).is_false()
	assert_int(_session.lives_left).is_equal(0)
	assert_array(game_over).is_empty()
	_kill(_player, null)
	assert_array(game_over).has_size(1)
	assert_bool(_session.is_game_over).is_true()
	assert_bool(_session.is_respawn_pending()).is_false()
	_advance(5.0)
	assert_bool(_player.is_destroyed()).is_true()


func test_player_kills_are_counted_and_fed() -> void:
	var red: Aircraft = _spawn(RED_FIGHTER, Vector2(400.0, 0.0), 180.0)
	var red2: Aircraft = _spawn(RED_FIGHTER, Vector2(-400.0, 0.0), 0.0)
	red2.name = "RedWingman"
	_session.register_unit(red, red.health)
	_session.register_unit(red2, red2.health)
	var kills: Array[String] = []
	_session.kill_recorded.connect(
		func(killer: StringName, victim: StringName, by_player: bool) -> void:
			kills.append("%s>%s:%s" % [killer, victim, by_player])
	)
	_kill(red, _player)
	_kill(red2, red)
	assert_int(_session.player_kills).is_equal(1)
	var player_id: StringName = CombatSession.unit_id(_player)
	var red_id: StringName = CombatSession.unit_id(red)
	assert_str(String(red_id)).is_equal("red_fighter_t1")
	assert_array(kills).contains_exactly(["%s>%s:true" % [player_id, red_id], "%s>%s:false" % [red_id, red_id]])
	assert_array(Array(_session.kill_feed)).has_size(2)


func test_kill_feed_keeps_last_five_entries() -> void:
	for i: int in 7:
		var red: Aircraft = _spawn(RED_FIGHTER, Vector2(300.0 + i * 50.0, 0.0), 0.0)
		_session.register_unit(red, red.health)
		_kill(red, _player)
	assert_int(_session.kill_feed.size()).is_equal(CombatSession.KILL_FEED_SIZE)
	assert_int(_session.player_kills).is_equal(7)


func test_dead_player_is_not_a_valid_target() -> void:
	_kill(_player, null)
	assert_bool(_player.combat_target.is_alive()).is_false()
