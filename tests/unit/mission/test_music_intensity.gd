# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## MusicIntensity (M7-06): the docs/assets/13-audio.md §3 rules and the release hysteresis.
extends GdUnitTestSuite

const LIBRARY: String = "res://content/audio/music_library.tres"


func _lib() -> MusicLibraryDef:
	return load(LIBRARY) as MusicLibraryDef


func _inputs(enemy_m: float = INF) -> MusicIntensity.Inputs:
	var inputs: MusicIntensity.Inputs = MusicIntensity.Inputs.new()
	inputs.nearest_enemy_m = enemy_m
	return inputs


func test_no_enemy_near_is_explore() -> void:
	assert_int(MusicIntensity.raw_level(_lib(), _inputs())).is_equal(MusicLibraryDef.Level.EXPLORE)
	assert_int(MusicIntensity.raw_level(_lib(), _inputs(801.0))).is_equal(MusicLibraryDef.Level.EXPLORE)


func test_enemy_within_800_m_or_mission_clock_running_out_is_engage() -> void:
	assert_int(MusicIntensity.raw_level(_lib(), _inputs(799.0))).is_equal(MusicLibraryDef.Level.ENGAGE)
	var urgent: MusicIntensity.Inputs = _inputs()
	urgent.time_left_s = 30.0
	assert_int(MusicIntensity.raw_level(_lib(), urgent)).is_equal(MusicLibraryDef.Level.ENGAGE)


func test_locks_missiles_damage_and_close_enemies_are_combat() -> void:
	var lib: MusicLibraryDef = _lib()
	var locked: MusicIntensity.Inputs = _inputs()
	locked.locks = 1
	var sam: MusicIntensity.Inputs = _inputs()
	sam.sam_locks = 1
	var missile: MusicIntensity.Inputs = _inputs()
	missile.incoming_missiles = 2
	var hit: MusicIntensity.Inputs = _inputs()
	hit.since_damage_s = 1.0
	for inputs: MusicIntensity.Inputs in [locked, sam, missile, hit, _inputs(200.0)]:
		assert_int(MusicIntensity.raw_level(lib, inputs)).is_equal(MusicLibraryDef.Level.COMBAT)


func test_dead_player_is_explore() -> void:
	var dead: MusicIntensity.Inputs = _inputs(100.0)
	dead.player_alive = false
	assert_int(MusicIntensity.raw_level(_lib(), dead)).is_equal(MusicLibraryDef.Level.EXPLORE)


func test_rises_at_once_and_drops_only_after_the_release_hold() -> void:
	var lib: MusicLibraryDef = _lib()
	var rules: MusicIntensity = MusicIntensity.new(lib)
	assert_float(rules.update(0.25, _inputs(200.0))).is_equal(lib.combat_intensity)
	var t: float = 0.0
	while t < lib.release_hold_s - 0.5:
		assert_float(rules.update(0.25, _inputs())).is_equal(lib.combat_intensity)
		t += 0.25
	t = 0.0
	var dropped: float = lib.combat_intensity
	while t < 1.0:
		dropped = rules.update(0.25, _inputs())
		t += 0.25
	assert_float(dropped).is_equal(lib.explore_intensity)


func test_damage_keeps_combat_for_the_hold_time() -> void:
	var lib: MusicLibraryDef = _lib()
	var rules: MusicIntensity = MusicIntensity.new(lib)
	rules.notify_damage()
	assert_float(rules.update(0.25, _inputs())).is_equal(lib.combat_intensity)
	assert_int(rules.level).is_equal(MusicLibraryDef.Level.COMBAT)
	var elapsed: float = 0.25
	while elapsed < lib.under_fire_hold_s + lib.release_hold_s + 0.5:
		rules.update(0.25, _inputs())
		elapsed += 0.25
	assert_int(rules.level).is_equal(MusicLibraryDef.Level.EXPLORE)
