# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const CONFIG: String = "res://content/missions/test_flight/dogfight.tres"


func test_default_config_is_valid() -> void:
	var config: DogfightConfig = load(CONFIG)
	assert_array(Array(config.validate())).is_empty()
	assert_int(config.map().aa_positions.size()).is_equal(6)
	assert_str(String(config.profile().id)).contains("pilot")


func test_params_override_and_clamp() -> void:
	var config: DogfightConfig = load(CONFIG)
	var custom: DogfightConfig = config.with_params({"fighters": 99, "aa_guns": -3, "difficulty": 2, "autopilot": true})
	assert_int(custom.enemy_fighters).is_equal(DogfightConfig.MAX_FIGHTERS)
	assert_int(custom.aa_guns).is_equal(0)
	assert_int(custom.difficulty).is_equal(Difficulty.Level.ACE)
	assert_bool(custom.player_autopilot).is_true()
	assert_str(String(custom.profile().id)).contains("ace")
	# The shared resource is untouched.
	assert_int(config.enemy_fighters).is_equal(3)


func test_side_param_swaps_aircraft_and_guns() -> void:
	var config: DogfightConfig = load(CONFIG)
	assert_int(config.with_params({}).player_team).is_equal(Team.Faction.BLUE)
	var red: DogfightConfig = config.with_params({"side": "red"})
	assert_int(red.player_aircraft().team).is_equal(Team.Faction.RED)
	assert_int(red.enemy_aircraft().team).is_equal(Team.Faction.BLUE)
	assert_int(red.enemy_aa_unit().team).is_equal(Team.Faction.BLUE)
	assert_array(Array(red.validate())).is_empty()


func test_bad_params_fall_back() -> void:
	var config: DogfightConfig = load(CONFIG)
	var custom: DogfightConfig = config.with_params({"fighters": "x", "difficulty": 7, "autopilot": "yes"})
	assert_int(custom.enemy_fighters).is_equal(3)
	assert_int(custom.difficulty).is_equal(Difficulty.Level.PILOT)
	assert_bool(custom.player_autopilot).is_false()
	var from_strings: DogfightConfig = config.with_params({"fighters": "5", "aa_guns": 4.0})
	assert_int(from_strings.enemy_fighters).is_equal(5)
	assert_int(from_strings.aa_guns).is_equal(4)


func test_enemy_spawns_are_centred_rows() -> void:
	var config: DogfightConfig = (load(CONFIG) as DogfightConfig).with_params({"fighters": 3})
	assert_vector(config.enemy_spawn_point(0)).is_equal(Vector2(-90, -900))
	assert_vector(config.enemy_spawn_point(1)).is_equal(Vector2(0, -900))
	assert_vector(config.enemy_spawn_point(2)).is_equal(Vector2(90, -900))


func test_every_map_offers_the_full_fight() -> void:
	var config: DogfightConfig = load(CONFIG)
	(
		assert_array(config.maps.map(func(m: SkirmishMapDef) -> String: return String(m.id)))
		. is_equal(["border_fields", "green_plateau", "death_valley"])
	)
	for map: SkirmishMapDef in config.maps:
		assert_array(Array(map.validate())).is_empty()
		assert_int(map.aa_positions.size()).is_equal(DogfightSetup.MAX_AA)


func test_map_param_picks_the_map_and_unknown_ids_keep_the_default() -> void:
	var config: DogfightConfig = load(CONFIG)
	assert_str(String(config.with_params({"map": "death_valley"}).map().id)).is_equal("death_valley")
	assert_str(String(config.with_params({"map": "nowhere"}).map().id)).is_equal("border_fields")
	assert_str(String(config.with_params({}).map().id)).is_equal("border_fields")
