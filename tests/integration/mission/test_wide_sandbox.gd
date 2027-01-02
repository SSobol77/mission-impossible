# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The generated land in the dogfight and in the test flight of the slim version (M8-98, docs/18-wide-land.md §7).
extends GdUnitTestSuite

const DOGFIGHT: String = "res://src/mission/dogfight_sandbox.tscn"
const TEST_FLIGHT: String = "res://src/mission/test_flight.tscn"
const CONFIG: String = "res://content/missions/test_flight/dogfight.tres"
const OLD_FIELDS: String = "res://content/missions/test_flight/map.tscn"
const DUEL: String = "res://content/multiplayer/duel.tres"


func before_test() -> void:
	Rng.seed_mission(2026)
	SlimBuild.forces_new_flight = true


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	SceneRouter.current_params = {}


func _load(scene: String, map: String = "") -> FlightSandbox:
	SceneRouter.current_params = {DogfightDirector.PARAMS_KEY: {"map": map, "fighters": 3, "aa_guns": 2}}
	var sandbox: FlightSandbox = (load(scene) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	return sandbox


func test_the_land_goes_on_around_every_map_of_the_dogfight() -> void:
	var biomes: Dictionary[String, String] = {
		"border_fields": "border_skies", "green_plateau": "green_plateau", "death_valley": "death_valley"
	}
	var config: DogfightConfig = load(CONFIG)
	assert_int(config.maps.size()).is_equal(biomes.size())
	for id: String in biomes:
		var sandbox: FlightSandbox = _load(DOGFIGHT, id)
		assert_object(sandbox.wide_land).override_failure_message(id).is_not_null()
		assert_str(str(sandbox.map.get_meta(&"biome"))).is_equal(biomes[id])
		assert_float(sandbox.aircraft.flight.bounds.size.x).is_equal(2.0 * WideLand.HALF_SIZE)
		var director: DogfightDirector = sandbox.get_node(^"DogfightDirector")
		for enemy: Aircraft in director.enemies:
			assert_object(enemy.flight.bounds).is_same(sandbox.aircraft.flight.bounds)
			assert_object(enemy.flight.terrain).is_same(sandbox.aircraft.flight.terrain)
		for gun: AaGun in director.aa_guns:
			var height: float = sandbox.wide_land.ground.height_at(gun.position.x, gun.position.z)
			assert_float(gun.position.y).is_equal_approx(height, 3.0)


func test_the_land_goes_on_in_the_test_flight() -> void:
	var sandbox: FlightSandbox = _load(TEST_FLIGHT)
	assert_object(sandbox.wide_land).is_not_null()
	assert_object(sandbox.map.find_child("Roads", true, false)).is_not_null()
	assert_float(sandbox.aircraft.flight.bounds.size.x).is_equal(2.0 * WideLand.HALF_SIZE)


func test_the_full_version_and_duels_keep_their_maps() -> void:
	for map: SkirmishMapDef in (load(DUEL) as DuelDef).maps:
		assert_str(map.map_path).is_not_equal(map.wide_map_path)
	SlimBuild.forces_new_flight = false
	for scene: String in [DOGFIGHT, TEST_FLIGHT]:
		var sandbox: FlightSandbox = _load(scene)
		assert_object(sandbox.wide_land).is_null()
		assert_str(sandbox.map.scene_file_path).is_equal(OLD_FIELDS)


func test_the_fight_follows_the_player_beyond_the_map_and_back() -> void:
	var sandbox: FlightSandbox = _load(DOGFIGHT, "green_plateau")
	var director: DogfightDirector = sandbox.get_node(^"DogfightDirector")
	director.set_physics_process(false)
	var map: SkirmishMapDef = director.config.map()
	var pilot: AiInputSource = director.enemies[0].input_source as AiInputSource
	var home: Vector2 = pilot.home
	var away: Vector2 = Vector2(9000.0, 4000.0)
	sandbox.aircraft.place(away, 90.0)
	director._follow_player()
	assert_vector(pilot.patrol_center).is_equal_approx(away, Vector2.ONE)
	assert_vector(pilot.home - home).is_equal_approx(away - map.arena_center, Vector2.ONE)
	for i: int in director.enemies.size():
		# Ahead of a player who flies east, nose to nose, beside each other.
		var place: Vector3 = director.return_place(i)
		assert_float(place.x).is_equal_approx(away.x + map.player_spawn.distance_to(map.enemy_spawn), 1.0)
		assert_float(absf(place.y - away.y)).is_less(200.0)
		assert_float(place.z).is_equal_approx(270.0, 0.1)
	sandbox.aircraft.place(map.player_spawn, 0.0)
	director._follow_player()
	assert_vector(pilot.patrol_center).is_equal(map.arena_center)
	assert_vector(pilot.home).is_equal_approx(home, Vector2.ONE)
	assert_float(director.return_place(0).z).is_equal(map.enemy_heading)


func test_a_destroyed_enemy_comes_back_where_the_player_is() -> void:
	var sandbox: FlightSandbox = _load(DOGFIGHT, "death_valley")
	var director: DogfightDirector = sandbox.get_node(^"DogfightDirector")
	director.set_physics_process(false)
	sandbox.aircraft.place(Vector2(-11000.0, 6000.0), 200.0)
	var enemy: Aircraft = director.enemies[0]
	enemy.health.apply_damage(DamageInfo.new(1.0e6))
	assert_bool(enemy.is_destroyed()).is_true()
	for tick: int in roundi((director.config.enemy_respawn_delay + 1.0) * 60.0):
		director._physics_process(1.0 / 60.0)
	assert_bool(enemy.is_destroyed()).is_false()
	assert_float(enemy.combat_target.ground_pos.distance_to(Vector2(-11000.0, 6000.0))).is_between(1500.0, 2500.0)
	assert_float(enemy.flight.position.y).is_greater(
		sandbox.wide_land.ground.height_at(enemy.flight.position.x, enemy.flight.position.z) + 10.0
	)


## Both sides meet at the height of the map (M8-101), and an enemy that comes back joins the player's height.
func test_the_dogfight_begins_high_up_and_stays_with_the_player() -> void:
	for id: String in ["border_fields", "death_valley"]:
		var sandbox: FlightSandbox = _load(DOGFIGHT, id)
		var director: DogfightDirector = sandbox.get_node(^"DogfightDirector")
		var height: float = director.config.map().start_height()
		assert_float(height).is_greater(2000.0)
		assert_float(sandbox.aircraft.flight.position.y).is_equal(height)
		assert_float(sandbox.combat_session.spawn_height).is_equal(height)
		for enemy: Aircraft in director.enemies:
			assert_float(enemy.flight.position.y).is_equal_approx(height, 0.1)
			assert_int(enemy.combat_target.band).is_equal(AltitudeBand.Band.HIGH)
		for gun: AaGun in director.aa_guns:
			assert_bool(gun.is_hostile_aircraft(sandbox.aircraft.combat_target, gun.gun.weapon)).is_false()
		sandbox.aircraft.lift_to(4200.0)
		director.enemies[0].health.apply_damage(DamageInfo.new(1.0e6))
		director._dead_time[0] = director.config.enemy_respawn_delay
		director._physics_process(1.0 / 60.0)
		assert_float(director.enemies[0].flight.position.y).is_equal_approx(4200.0, 0.1)
