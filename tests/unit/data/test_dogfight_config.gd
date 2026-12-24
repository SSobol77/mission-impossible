# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const CONFIG: String = "res://content/missions/test_flight/dogfight.tres"


func test_default_config_is_valid() -> void:
	var config: DogfightConfig = load(CONFIG)
	assert_array(Array(config.validate())).is_empty()
	assert_int(config.aa_positions.size()).is_equal(6)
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
