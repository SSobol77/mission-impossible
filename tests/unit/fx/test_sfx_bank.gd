# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

## Variation counts from docs/assets/13-audio.md §2 (gun families: 3 starts + loop + 2 tails).
const EXPECTED: Dictionary[StringName, int] = {
	&"SFX-ENG-PROP-S": 1,
	&"SFX-ENG-PROP-M": 1,
	&"SFX-ENG-PROP-L": 1,
	&"SFX-ENG-JET-S": 1,
	&"SFX-ENG-JET-M": 1,
	&"SFX-ENG-JET-L": 1,
	&"SFX-ENG-DRONE-QUAD": 1,
	&"SFX-ENG-DRONE-PROP": 1,
	&"SFX-WIND-SPEED": 1,
	&"SFX-GUN-LIGHT-START": 3,
	&"SFX-GUN-LIGHT-LOOP": 1,
	&"SFX-GUN-LIGHT-TAIL": 2,
	&"SFX-GUN-TWIN-START": 3,
	&"SFX-GUN-TWIN-LOOP": 1,
	&"SFX-GUN-TWIN-TAIL": 2,
	&"SFX-GUN-TURRET-START": 3,
	&"SFX-GUN-TURRET-LOOP": 1,
	&"SFX-GUN-TURRET-TAIL": 2,
	&"SFX-AA-FLAK-SHOT": 4,
	&"SFX-AA-FLAK-BURST": 4,
	&"SFX-MSL-LAUNCH": 3,
	&"SFX-MSL-FLY": 2,
	&"SFX-FLARE": 3,
	&"SFX-BOMB-DROP": 2,
	&"SFX-HIT-METAL": 6,
	&"SFX-HIT-PLAYER": 6,
	&"SFX-EXP-AIR-S": 4,
	&"SFX-EXP-AIR-M": 4,
	&"SFX-EXP-AIR-L": 3,
	&"SFX-EXP-GND-S": 4,
	&"SFX-EXP-GND-M": 4,
	&"SFX-EXP-GND-L": 3,
	&"SFX-LOCK-TONE": 1,
	&"SFX-LOCK-WARN": 1,
	&"SFX-MSL-WARN": 1,
	&"SFX-PULL-UP": 1,
	&"SFX-RADIO-SQUELCH-ON": 1,
	&"SFX-RADIO-SQUELCH-OFF": 1,
}


func before_test() -> void:
	Rng.seed_mission(3)
	AudioDirector.reset()


func test_catalogue_matches_spec_and_files_exist() -> void:
	var total: int = 0
	for id: StringName in EXPECTED:
		assert_bool(SfxBank.has(id)).override_failure_message(String(id)).is_true()
		assert_int(SfxBank.variation_count(id)).override_failure_message(String(id)).is_equal(EXPECTED[id])
		for path: String in SfxBank.sound(id).paths:
			assert_bool(ResourceLoader.exists(path)).override_failure_message(path).is_true()
		total += EXPECTED[id]
	assert_int(SfxBank.ids().size()).is_equal(EXPECTED.size())
	assert_int(total).is_equal(85)


func test_loops_and_one_shots_are_imported_accordingly() -> void:
	for id: StringName in SfxBank.ids():
		var expect_loop: bool = (
			String(id).ends_with("-LOOP")
			or String(id).begins_with("SFX-ENG")
			or id in [SfxBank.WIND_SPEED, SfxBank.MSL_WARN]
		)
		var stream: AudioStreamWAV = SfxBank.pick(id)
		assert_bool(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD).override_failure_message(String(id)).is_equal(
			expect_loop
		)


func test_pick_never_repeats_immediately_and_covers_variations() -> void:
	var seen: Dictionary[AudioStream, bool] = {}
	var previous: AudioStream = null
	for i: int in 60:
		var stream: AudioStream = SfxBank.pick(SfxBank.HIT_METAL)
		assert_object(stream).is_not_same(previous)
		previous = stream
		seen[stream] = true
	assert_int(seen.size()).is_equal(6)


func test_priorities_put_player_and_threats_above_world() -> void:
	assert_int(SfxBank.sound(SfxBank.HIT_PLAYER).priority).is_equal(AudioDirector.Priority.PLAYER)
	assert_int(SfxBank.sound(SfxBank.MSL_WARN).priority).is_equal(AudioDirector.Priority.THREAT)
	assert_int(SfxBank.sound(SfxBank.EXP_AIR_M).priority).is_equal(AudioDirector.Priority.EXPLOSION)
	assert_int(SfxBank.sound(SfxBank.HIT_METAL).priority).is_equal(AudioDirector.Priority.WORLD)
	assert_int(SfxBank.sound(SfxBank.WIND_SPEED).priority).is_equal(AudioDirector.Priority.AMBIENCE)
	# Warnings bypass the Voice ducking of SFX_World.
	assert_str(String(SfxBank.sound(SfxBank.LOCK_WARN).bus)).is_equal("SFX")


func test_engine_and_gun_mapping() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	assert_str(String(SfxBank.engine_id(def))).is_equal("SFX-ENG-PROP-M")
	var bomber: AircraftDef = def.duplicate()
	bomber.role = AircraftDef.Role.BOMBER
	bomber.tier = 3
	assert_str(String(SfxBank.engine_id(bomber))).is_equal("SFX-ENG-JET-L")
	assert_str(String(SfxBank.gun_family(&"light_mg"))).is_equal("SFX-GUN-LIGHT")
	assert_str(String(SfxBank.gun_family(&"twin_mg"))).is_equal("SFX-GUN-TWIN")
	assert_str(String(SfxBank.gun_family(&"flak_gun"))).is_equal("SFX-GUN-TURRET")
