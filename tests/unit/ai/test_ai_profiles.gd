# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func _profile(name: String) -> AiProfileDef:
	return load("res://content/ai/fighter_%s.tres" % name)


func test_presets_are_valid_and_ordered_by_skill() -> void:
	var recruit: AiProfileDef = _profile("recruit")
	var pilot: AiProfileDef = _profile("pilot")
	var ace: AiProfileDef = _profile("ace")
	for p: AiProfileDef in [recruit, pilot, ace]:
		assert_array(Array(p.validate())).is_empty()
	assert_int(recruit.difficulty).is_equal(Difficulty.Level.RECRUIT)
	assert_int(ace.difficulty).is_equal(Difficulty.Level.ACE)
	assert_float(recruit.reaction_time).is_greater(pilot.reaction_time)
	assert_float(pilot.reaction_time).is_greater(ace.reaction_time)
	assert_float(recruit.aim_error_deg).is_greater(pilot.aim_error_deg)
	assert_float(pilot.aim_error_deg).is_greater(ace.aim_error_deg)
	assert_bool(recruit.uses_missiles).is_false()


func test_red_fighter_is_mirrored_within_15_percent() -> void:
	var blue: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	var red: AircraftDef = load("res://content/aircraft/red_fighter_t1.tres")
	assert_array(Array(red.validate())).is_empty()
	assert_int(red.team).is_equal(Team.Faction.RED)
	var blue_values: PackedFloat32Array = [blue.max_speed, blue.max_turn_rate, float(blue.max_hp)]
	var red_values: PackedFloat32Array = [red.max_speed, red.max_turn_rate, float(red.max_hp)]
	for i: int in blue_values.size():
		assert_float(red_values[i] / blue_values[i]).is_between(0.85, 1.15)


func test_validate_rejects_bad_profile() -> void:
	var p: AiProfileDef = _profile("pilot").duplicate()
	p.aggression = 2.0
	p.turn_effort = 0.0
	var joined: String = " | ".join(p.validate())
	assert_str(joined).contains("aggression")
	assert_str(joined).contains("turn_effort")
