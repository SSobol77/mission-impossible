# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Enemy aircraft are slower and hit less hard than the ones people fly (M8-43).
extends GdUnitTestSuite

const TIERS: PackedStringArray = ["t1", "t2", "t3"]


func _tuning() -> AiTuningDef:
	return load(AiTuningDef.ENEMY)


func test_shipped_values_weaken_the_enemy() -> void:
	var tuning: AiTuningDef = _tuning()
	assert_array(Array(tuning.validate())).is_empty()
	assert_float(tuning.speed_factor).is_less(1.0)
	assert_float(tuning.turn_factor).is_less(1.0)
	assert_float(tuning.power_factor).is_less(1.0)
	assert_float(tuning.turret_factor).is_less(1.0)
	var condor: AircraftDef = load("res://content/aircraft/red_condor_t1.tres")
	assert_float(tuning.tuned(condor).turret_power_scale).is_equal_approx(tuning.turret_factor, 0.001)
	assert_float(condor.turret_power_scale).is_equal(1.0)
	assert_float(tuning.tuned(condor).max_turn_rate).is_equal_approx(condor.max_turn_rate * tuning.turn_factor, 0.001)


func test_original_definition_stays_as_people_fly_it() -> void:
	var base: AircraftDef = load("res://content/aircraft/red_fighter_t1.tres")
	var speed: float = base.max_speed
	var enemy: AircraftDef = AiTuningDef.enemy(base)
	assert_float(base.max_speed).is_equal(speed)
	assert_str(String(enemy.id)).is_equal(String(base.id))
	assert_array(Array(enemy.validate())).is_empty()


func test_every_enemy_is_slower_than_the_player_aircraft_of_its_class() -> void:
	for kind: String in ["scout", "fighter", "bomber"]:
		for tier: String in TIERS:
			var blue: AircraftDef = load("res://content/aircraft/blue_%s_%s.tres" % [kind, tier])
			var red: AircraftDef = load("res://content/aircraft/red_%s_%s.tres" % [kind, tier])
			var enemy: AircraftDef = AiTuningDef.enemy(red)
			assert_float(enemy.max_speed).is_less(blue.max_speed)
			assert_float(AiTuningDef.enemy(blue).max_speed).is_less(red.max_speed)
			assert_float(enemy.power_scale).is_less(blue.power_scale)


func test_validate_rejects_bad_factors() -> void:
	var bad: AiTuningDef = AiTuningDef.new()
	bad.speed_factor = 0.0
	bad.power_factor = 9.0
	bad.turret_factor = 0.0
	assert_int(bad.validate().size()).is_equal(3)
