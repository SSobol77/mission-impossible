# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const DT: float = 1.0 / 60.0
const SFX_DIR: String = "res://assets/audio/sfx/combat/"

var _pool: ProjectilePool


func before_test() -> void:
	Rng.seed_mission(9)
	_pool = auto_free(ProjectilePool.new())
	add_child(_pool)
	_pool.set_physics_process(false)


func _aircraft(pos: Vector2) -> Aircraft:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.set_process(false)
	aircraft.place(pos, 0.0)
	aircraft.projectile_pool = _pool
	_pool.register_target(aircraft.combat_target)
	return aircraft


func _trigger(aircraft: Aircraft, seconds: float) -> void:
	var intents: Array[ControlIntent] = []
	for i: int in roundi(seconds / DT):
		var c: ControlIntent = ControlIntent.new()
		c.fire_primary = true
		intents.append(c)
	aircraft.input_source = ReplayInputSource.new(intents)


func test_generated_sfx_are_48k_mono_and_loops_detected() -> void:
	var names: PackedStringArray = DirAccess.get_files_at(SFX_DIR)
	var wavs: int = 0
	for file: String in names:
		if not file.ends_with(".wav"):
			continue
		wavs += 1
		var stream: AudioStreamWAV = load(SFX_DIR + file)
		assert_int(stream.mix_rate).override_failure_message(file).is_equal(48000)
		assert_bool(stream.stereo).override_failure_message(file).is_false()
		var expect_loop: bool = file.ends_with("_loop.wav")
		var is_loop: bool = stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
		assert_bool(is_loop).override_failure_message(file).is_equal(expect_loop)
	assert_int(wavs).is_equal(10)


func test_engine_pitch_follows_speed_range() -> void:
	assert_float(AircraftAudio.engine_pitch(50.0, 60.0, 140.0)).is_equal(0.8)
	assert_float(AircraftAudio.engine_pitch(100.0, 60.0, 140.0)).is_equal_approx(1.05, 0.0001)
	assert_float(AircraftAudio.engine_pitch(200.0, 60.0, 140.0)).is_equal(1.3)


func test_gun_sound_per_round_and_engine_stops_on_death() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var audio: AircraftAudio = aircraft.get_node(^"Audio")
	audio.set_process(false)
	_trigger(aircraft, 1.0)
	for i: int in 60:
		aircraft._physics_process(DT)
		audio._process(DT)
	assert_int(aircraft.primary_gun.rounds_fired_total).is_greater(5)
	assert_int(audio.gun_shots_played).is_equal(aircraft.primary_gun.rounds_fired_total)
	var def: AircraftDef = aircraft.definition
	assert_float(audio.engine_pitch_scale()).is_equal_approx(
		AircraftAudio.engine_pitch(aircraft.flight.speed, def.min_speed, def.max_speed), 0.0001
	)
	aircraft.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	assert_bool(audio.is_engine_playing()).is_false()


func test_muzzle_flash_shows_one_frame_per_round() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var flash: MeshInstance3D = aircraft.get_node(^"MuzzleFlash")
	_trigger(aircraft, 1.0)
	var shown: int = 0
	for i: int in 60:
		aircraft._physics_process(DT)
		aircraft._process(DT)
		if flash.visible:
			shown += 1
	assert_int(shown).is_equal(aircraft.primary_gun.rounds_fired_total)
	aircraft._process(DT)
	assert_bool(flash.visible).is_false()


func test_threat_cues_have_priority_and_distinct_rhythm() -> void:
	var player: Aircraft = _aircraft(Vector2.ZERO)
	var threat: ThreatAudio = auto_free(ThreatAudio.new())
	add_child(threat)
	threat.set_process(false)
	threat.bind(player)
	threat.update(DT)
	assert_int(threat.threat_cue).is_equal(ThreatAudio.ThreatCue.NONE)
	player.combat_target.change_threat(1, 0)
	for i: int in 60:
		threat.update(DT)
	assert_int(threat.threat_cue).is_equal(ThreatAudio.ThreatCue.BEING_LOCKED)
	# 1 s at 0.45 s spacing: pulses at 0, 0.45, 0.90.
	assert_int(threat.warn_pulses).is_equal(3)
	player.combat_target.change_threat(0, 1)
	threat.update(DT)
	assert_int(threat.threat_cue).is_equal(ThreatAudio.ThreatCue.MISSILE)
	player.combat_target.change_threat(-1, -1)
	threat.update(DT)
	assert_int(threat.threat_cue).is_equal(ThreatAudio.ThreatCue.NONE)


func test_own_lock_beeps_faster_when_locked() -> void:
	var player: Aircraft = _aircraft(Vector2.ZERO)
	var threat: ThreatAudio = auto_free(ThreatAudio.new())
	add_child(threat)
	threat.set_process(false)
	threat.bind(player)
	var tracker: LockOnTracker = player.missile_launcher.tracker
	var dummy: Aircraft = _aircraft(Vector2(0, -300))
	tracker.candidate = dummy.combat_target
	tracker.progress = 0.1
	for i: int in 60:
		threat.update(DT)
	assert_int(threat.own_cue).is_equal(ThreatAudio.OwnCue.LOCKING)
	var locking_beeps: int = threat.own_beeps
	tracker.is_locked = true
	for i: int in 60:
		threat.update(DT)
	assert_int(threat.own_cue).is_equal(ThreatAudio.OwnCue.LOCKED)
	assert_int(locking_beeps).is_between(3, 4)
	assert_int(threat.own_beeps - locking_beeps).is_between(9, 11)
