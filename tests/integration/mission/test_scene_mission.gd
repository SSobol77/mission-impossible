# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The template mission on the real test map: MissionDirector + SceneMissionWorld + Spawner with
## real units (M3-04 integration). Units are killed by scripted damage; flight is not simulated.
extends GdUnitTestSuite

const MAP: String = "res://content/missions/test_flight/map.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const AIRCRAFT_SCENE: String = "res://src/flight/aircraft.tscn"
const DT: float = 1.0 / 60.0

var _root: Node3D
var _player: Aircraft
var _session: CombatSession
var _spawner: Spawner
var _director: MissionDirector
var _world: SceneMissionWorld
var _mission: MissionDef


func before_test() -> void:
	Rng.seed_mission(5)
	_root = auto_free(Node3D.new())
	add_child(_root)
	_root.add_child((load(MAP) as PackedScene).instantiate())
	var pool: ProjectilePool = ProjectilePool.new()
	pool.capacity = 64
	_root.add_child(pool)
	pool.set_physics_process(false)
	_player = (load(AIRCRAFT_SCENE) as PackedScene).instantiate()
	_root.add_child(_player)
	_player.set_physics_process(false)
	_player.projectile_pool = pool
	pool.register_target(_player.combat_target)
	_session = CombatSession.new()
	_session.reserve_lives = 1
	_root.add_child(_session)
	_session.set_physics_process(false)
	_spawner = Spawner.new()
	_spawner.unit_parent = _root
	_spawner.projectile_pool = pool
	_spawner.combat_session = _session
	_root.add_child(_spawner)
	_spawner.set_physics_process(false)
	_spawner.setup_markers(_root)
	_mission = load(TEMPLATE)
	_spawner.prewarm_mission(_mission)
	var spawn: Vector2 = _world_marker(&"spawn_blue_player")
	_player.place(spawn, 0.0)
	_session.start(_player, spawn, 0.0)
	_world = SceneMissionWorld.new(_spawner, _player, _session)
	_director = auto_free(MissionDirector.new())
	_root.add_child(_director)
	_director.set_physics_process(false)


func _world_marker(id: StringName) -> Vector2:
	var node: Node3D = _spawner.marker(id) as Node3D
	return Vector2(node.global_position.x, node.global_position.z)


## Spawner before director, as in the scene (physics priority -10 vs 0).
func _run_until(until_s: float) -> void:
	while _director.time_s + DT * 0.5 < until_s and _director.phase == MissionDirector.Phase.RUNNING:
		_spawner.advance(DT)
		_director.tick(DT)


func _kill_group(group_id: StringName) -> void:
	for node: Node3D in _spawner.active_units():
		if _spawner.group_of(node) != group_id:
			continue
		var health: Health = node.get(&"health")
		if not health.is_dead():
			health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE, _player))


func _move_player(to: Vector2) -> void:
	_player.place(to, 0.0)


func test_prewarm_covers_every_group_of_the_template() -> void:
	# 5 red fighters (waves of 2 and 3) and 2 AA guns.
	assert_int(_spawner.instances_created).is_equal(7)
	_director.start(_mission, _world)
	assert_int(_spawner.group_spawned(&"red_wave_1")).is_equal(1)
	assert_int(_spawner.group_spawned(&"red_aa")).is_equal(2)
	_run_until(1.6)
	assert_int(_spawner.group_spawned(&"red_wave_1")).is_equal(2)
	_run_until(80.0)
	_kill_group(&"red_wave_1")
	_run_until(100.0)
	assert_int(_spawner.group_spawned(&"red_wave_2")).is_equal(3)
	assert_int(_spawner.pool_misses).is_equal(0)


func test_template_mission_completes_with_real_units() -> void:
	_director.start(_mission, _world)
	_run_until(5.0)
	assert_int(_world.team_alive(Team.Faction.RED, &"")).is_equal(4)
	assert_int(_world.team_alive(Team.Faction.BLUE, &"")).is_equal(1)
	_kill_group(&"red_wave_1")
	_run_until(6.0)
	assert_int(_session.player_kills).is_equal(2)
	assert_int(_director.objective_state(&"reach_waypoint")).is_equal(ObjectiveDef.State.ACTIVE)
	_move_player(_world_marker(&"area_waypoint") + Vector2(20, 20))
	assert_bool(_world.any_in_area(&"area_waypoint", AreaEnterConditionDef.Who.PLAYER)).is_true()
	assert_bool(_world.any_in_area(&"area_waypoint", AreaEnterConditionDef.Who.RED)).is_false()
	_run_until(7.0)
	assert_int(_director.objective_state(&"reach_waypoint")).is_equal(ObjectiveDef.State.COMPLETED)
	_run_until(181.0)
	assert_int(_director.objective_state(&"no_losses")).is_equal(ObjectiveDef.State.COMPLETED)
	_kill_group(&"red_aa")
	_run_until(182.0)
	var result: MissionResult = _director.result
	assert_object(result).is_not_null()
	assert_bool(result.succeeded()).is_true()
	assert_int(result.stars).is_equal(3)
	assert_int(result.kills).is_equal(4)


func test_player_loss_is_counted_and_out_of_lives_fails() -> void:
	_director.start(_mission, _world)
	_run_until(2.0)
	_player.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.BULLET, Team.Faction.RED, null))
	assert_int(_world.player_losses()).is_equal(1)
	assert_bool(_world.player_out_of_lives()).is_false()
	_run_until(3.0)
	assert_int(_director.objective_state(&"no_losses")).is_equal(ObjectiveDef.State.FAILED)
	_player.respawn(_world_marker(&"spawn_blue_player"), 0.0)
	_player.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.BULLET, Team.Faction.RED, null))
	assert_int(_world.player_losses()).is_equal(2)
	assert_bool(_world.player_out_of_lives()).is_true()
	_run_until(4.0)
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.OUT_OF_LIVES)
