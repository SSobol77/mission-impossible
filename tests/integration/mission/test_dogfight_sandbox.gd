# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/dogfight_sandbox.tscn"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _director: DogfightDirector


func before_test() -> void:
	Rng.seed_mission(2026)


func after_test() -> void:
	SceneRouter.current_params = {}


func _load(params: Dictionary) -> void:
	SceneRouter.current_params = {DogfightDirector.PARAMS_KEY: params}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_director = _sandbox.get_node(^"DogfightDirector")


## Steps the whole fight manually in physics priority order: aircraft (0), AA (50), pools (100).
func _step(seconds: float) -> void:
	var aircraft: Array[Aircraft] = [_sandbox.aircraft]
	aircraft.append_array(_director.enemies)
	for node: Node in [_sandbox.projectile_pool, _sandbox.missile_pool, _director, _sandbox.combat_session]:
		node.set_physics_process(false)
	for unit: Aircraft in aircraft:
		unit.set_physics_process(false)
	for gun: AaGun in _director.aa_guns:
		gun.set_physics_process(false)
	for frame: int in roundi(seconds / DT):
		for unit: Aircraft in aircraft:
			unit._physics_process(DT)
		for gun: AaGun in _director.aa_guns:
			gun._physics_process(DT)
		_sandbox.projectile_pool._physics_process(DT)
		_sandbox.missile_pool._physics_process(DT)
		_director._physics_process(DT)
		_sandbox.combat_session._physics_process(DT)


func test_spawns_configured_enemies_and_aa() -> void:
	_load({"fighters": 2, "aa_guns": 3, "difficulty": Difficulty.Level.ACE})
	assert_int(_director.enemies.size()).is_equal(2)
	assert_int(_director.aa_guns.size()).is_equal(3)
	assert_int(_director.enemies_alive()).is_equal(2)
	for enemy: Aircraft in _director.enemies:
		assert_int(enemy.definition.team).is_equal(Team.Faction.RED)
		var ai: AiInputSource = enemy.input_source as AiInputSource
		assert_object(ai).is_not_null()
		assert_int(ai.profile.difficulty).is_equal(Difficulty.Level.ACE)
		# Red airframe from AircraftDef.model_scene replaces the scene's default (Blue) model.
		var model: Node3D = enemy.get_node(^"Model")
		assert_str(model.scene_file_path).ends_with("ac_red_fighter_t1.glb")
		assert_bool(model.find_children("*", "AnimationPlayer", true, false).is_empty()).is_false()
	for gun: AaGun in _director.aa_guns:
		assert_int(gun.difficulty).is_equal(Difficulty.Level.ACE)
	# Player + 2 fighters + 3 AA guns are hittable.
	assert_int(_sandbox.projectile_pool.target_count()).is_equal(6)


func test_player_may_fly_for_red() -> void:
	_load({"side": "red", "fighters": 2, "aa_guns": 1})
	assert_int(_sandbox.aircraft.definition.team).is_equal(Team.Faction.RED)
	for enemy: Aircraft in _director.enemies:
		assert_int(enemy.combat_target.team()).is_equal(Team.Faction.BLUE)
	var gun: AaGun = _director.aa_guns[0]
	assert_int(gun.combat_target.team()).is_equal(Team.Faction.BLUE)
	# Both clans have the same anti-aircraft tank; the paint tells whose it is (M8-65).
	var hull: MeshInstance3D = gun.get_node(^"Model").find_child("Hull", true, false) as MeshInstance3D
	assert_object(hull.get_active_material(0)).is_same(VehiclePaint.BLUE)
	assert_int((_sandbox.get_node(^"CombatHud") as CombatHud).contacts.player_team).is_equal(Team.Faction.RED)


func test_aa_guns_face_the_arena_centre() -> void:
	_load({"fighters": 1, "aa_guns": 6})
	for gun: AaGun in _director.aa_guns:
		var to_center: Vector2 = -Vector2(gun.global_position.x, gun.global_position.z)
		var heading: float = wrapf(rad_to_deg(atan2(to_center.x, -to_center.y)), 0.0, 360.0)
		assert_float(absf(wrapf(gun.yaw - heading, -180.0, 180.0))).is_less(0.01)


func test_destroyed_enemy_respawns_and_counts_as_player_kill() -> void:
	_load({"fighters": 1, "aa_guns": 0})
	var enemy: Aircraft = _director.enemies[0]
	var player: Aircraft = _sandbox.aircraft
	enemy.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.BULLET, Team.Faction.BLUE, player))
	assert_int(_sandbox.combat_session.player_kills).is_equal(1)
	assert_int(_director.enemies_alive()).is_equal(0)
	_step(_director.config.enemy_respawn_delay + 0.1)
	assert_int(_director.enemies_alive()).is_equal(1)
	assert_int(_director.enemy_respawns).is_equal(1)
	assert_float(enemy.health.hp).is_equal(enemy.health.max_hp)


func test_autopilot_fight_runs_and_deals_damage() -> void:
	_load({"fighters": 3, "aa_guns": 2, "difficulty": Difficulty.Level.PILOT, "autopilot": true})
	assert_object(_sandbox.aircraft.input_source as AiInputSource).is_not_null()
	# Both sides patrol the same circle from opposite ends: it takes the faster one about a minute to find the others.
	_step(120.0)
	var rounds: int = _sandbox.aircraft.primary_gun.rounds_fired_total
	var damaged: int = 0
	for enemy: Aircraft in _director.enemies:
		rounds += enemy.primary_gun.rounds_fired_total
		if enemy.health.hp < enemy.health.max_hp or enemy.is_destroyed() or _director.enemy_respawns > 0:
			damaged += 1
	assert_int(rounds).is_greater(100)
	assert_int(damaged + _sandbox.combat_session.player_kills).is_greater(0)


func test_hud_shows_status_and_feed() -> void:
	_load({"fighters": 2, "aa_guns": 1, "difficulty": Difficulty.Level.RECRUIT})
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	assert_array(hud.status_lines()).contains_exactly(
		["Enemy aircraft: 2 / 2", "AA guns: 1 / 1", "Lives: 2   Kills: 0"]
	)
	assert_int(hud.contacts.units.size()).is_equal(3)
	assert_str(CombatHud.format_feed_line("blue_fighter_t1>red_fighter_t1", "blue_fighter_t1")).is_equal(
		"You ✕ red_fighter_t1"
	)
	assert_str(CombatHud.format_feed_line("environment>blue_fighter_t1", "blue_fighter_t1")).is_equal(
		"environment ✕ You"
	)


func test_markers_track_enemies_on_and_off_screen() -> void:
	_load({"fighters": 2, "aa_guns": 0})
	var hud: CombatHud = _sandbox.get_node(^"CombatHud")
	assert_int(hud.contacts.units.size()).is_equal(2)
	_sandbox.camera_rig.set_view(CameraRig.View.ABOVE, true)
	_sandbox.camera_rig.snap()
	var cam: Camera3D = _sandbox.camera_rig.camera
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var player_pos: Vector3 = _sandbox.aircraft.flight.position
	# 1 km away: clamped to the screen edge, never inside the inset rectangle.
	var far: Array = ThreatMarkers.place(cam, size, player_pos.y, player_pos + Vector3(0, 180, -1000))
	assert_bool(far[1]).is_false()
	var at: Vector2 = far[0]
	assert_bool(Rect2(Vector2.ZERO, size).has_point(at)).is_true()
	# Right next to the player in the HIGH band: on screen thanks to the ground-plane anchor.
	var near: Array = ThreatMarkers.place(cam, size, player_pos.y, player_pos + Vector3(5, 180, 0))
	assert_bool(near[1]).is_true()


func test_chosen_map_with_hills_keeps_every_aircraft_above_them() -> void:
	for id: String in ["green_plateau", "death_valley"]:
		_load({"map": id, "fighters": 4, "aa_guns": 6, "autopilot": true})
		assert_str(_sandbox.map.scene_file_path).contains(id)
		var hills: TerrainFloorDef = _sandbox.aircraft.flight.terrain
		assert_object(hills).is_not_null()
		assert_array(Array(hills.validate())).is_empty()
		for part: int in 10:
			_step(1.0)
			for unit: Aircraft in [_sandbox.aircraft] + _director.enemies:
				var here: Vector3 = unit.flight.position
				assert_object(unit.flight.terrain).is_same(hills)
				assert_float(here.y).is_greater_equal(hills.height_at(here.x, here.z) - 0.001)
		_sandbox.free()


## Border Fields has collisions like every map (M8-36), but no relief that stops rounds.
func test_default_map_has_no_relief() -> void:
	_load({"fighters": 1})
	assert_str(_sandbox.map.scene_file_path).is_equal("res://content/missions/test_flight/map.tscn")
	assert_object(_sandbox.projectile_pool.relief).is_null()
	assert_object(_sandbox.aircraft.flight.ground).is_not_null()


func test_hills_reach_every_weapon_and_a_gun_behind_a_hill_holds_fire() -> void:
	_load({"map": "green_plateau", "fighters": 1, "aa_guns": 6})
	var relief: TerrainFloorDef = _sandbox.projectile_pool.relief
	assert_object(relief).is_not_null()
	assert_object(_sandbox.missile_pool.relief).is_same(relief)
	assert_object(_sandbox.aircraft.relief()).is_same(relief)
	var hidden: int = 0
	var fired: int = 0
	for gun: AaGun in _director.aa_guns:
		assert_float(gun.combat_target.ground_height).is_equal(gun.global_position.y)
		var pilot: CombatTarget = _sandbox.aircraft.combat_target
		for step: int in 24:
			var at: Vector2 = gun.ground_origin() + Vector2.from_angle(step * TAU / 24.0) * 450.0
			var height: float = _sandbox.aircraft.flight.terrain.height_at(at.x, at.y)
			pilot.reset(at, AltitudeBand.Band.LOW, height)
			_director.enemies[0].combat_target.reset(Vector2(9000, 9000), AltitudeBand.Band.LOW, 30.0)
			gun.current_target = null
			var before: int = gun.gun.rounds_fired_total
			var struck: Array[Vector2] = []
			var count_strike: Callable = func(where: Vector2) -> void: struck.append(where)
			_sandbox.projectile_pool.ground_struck.connect(count_strike)
			for i: int in 240:
				gun._physics_process(DT)
				_sandbox.projectile_pool.step(DT)
			_sandbox.projectile_pool.ground_struck.disconnect(count_strike)
			var shots: int = gun.gun.rounds_fired_total - before
			fired += shots
			if not gun.sees(pilot):
				hidden += 1
				assert_int(shots).is_equal(0)
			else:
				# Aimed rounds clear the ground the line of sight clears; a few graze a slope.
				assert_int(struck.size()).is_less_equal(maxi(shots / 4, 1))
			_sandbox.aircraft.health.revive()
	assert_int(fired).is_greater(0)
	assert_int(hidden).is_greater(0)
