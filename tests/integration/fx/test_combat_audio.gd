# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const DT: float = 1.0 / 60.0
const SFX_DIRS: PackedStringArray = [
	"res://assets/audio/sfx/combat/", "res://assets/audio/sfx/engines/", "res://assets/audio/sfx/cockpit/"
]

var _pool: ProjectilePool


func before_test() -> void:
	Rng.seed_mission(9)
	AudioDirector.reset()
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
	var wavs: int = 0
	for dir: String in SFX_DIRS:
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".wav"):
				continue
			wavs += 1
			var stream: AudioStreamWAV = load(dir + file)
			assert_int(stream.mix_rate).override_failure_message(file).is_equal(48000)
			assert_bool(stream.stereo).override_failure_message(file).is_false()
			var expect_loop: bool = file.ends_with("_loop.wav")
			var is_loop: bool = stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			assert_bool(is_loop).override_failure_message(file).is_equal(expect_loop)
	assert_int(wavs).is_equal(82)


func test_engine_pitch_follows_speed_and_throttle() -> void:
	assert_float(AircraftAudio.engine_pitch(50.0, 60.0, 140.0, 0.0)).is_equal(0.8)
	assert_float(AircraftAudio.engine_pitch(200.0, 60.0, 140.0, 1.0)).is_equal(1.3)
	# Half speed, throttle hold (0.5): load 0.7 * 0.5 + 0.3 * 0.5 = 0.5 -> 1.05.
	assert_float(AircraftAudio.engine_pitch(100.0, 60.0, 140.0, 0.5)).is_equal_approx(1.05, 0.0001)
	# Same speed, full throttle is higher than slowing down.
	assert_float(AircraftAudio.engine_pitch(100.0, 60.0, 140.0, 1.0)).is_greater(
		AircraftAudio.engine_pitch(100.0, 60.0, 140.0, 0.0)
	)


func test_engine_spools_with_throttle_input() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var audio: AircraftAudio = aircraft.get_node(^"Audio")
	audio.set_process(false)
	var intents: Array[ControlIntent] = []
	for i: int in 60:
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(0.0, 1.0)
		intents.append(c)
	aircraft.input_source = ReplayInputSource.new(intents)
	var start_pitch: float = -1.0
	for i: int in 60:
		aircraft._physics_process(DT)
		audio.update(DT)
		if i == 0:
			start_pitch = audio.engine_pitch_scale()
	assert_float(aircraft.flight.throttle).is_equal(1.0)
	assert_float(audio.throttle_level).is_equal(1.0)
	assert_float(audio.engine_pitch_scale()).is_greater(start_pitch)
	var def: AircraftDef = aircraft.definition
	assert_float(audio.engine_pitch_scale()).is_equal_approx(
		AircraftAudio.engine_pitch(aircraft.flight.speed, def.min_speed, def.max_speed, 1.0), 0.0001
	)


func test_gun_is_loop_based_with_start_and_tail() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var audio: AircraftAudio = aircraft.get_node(^"Audio")
	audio.set_process(false)
	_trigger(aircraft, 1.0)
	var shots_before: int = AudioDirector.one_shots_played
	for i: int in 60:
		aircraft._physics_process(DT)
		audio.update(DT)
		AudioDirector.update(DT)
	assert_int(aircraft.primary_gun.rounds_fired_total).is_greater(5)
	# One burst: one start transient, the loop carries the rounds (no voice per round).
	assert_int(audio.gun_bursts).is_equal(1)
	assert_bool(audio.is_gun_firing()).is_true()
	assert_bool(audio.gun_loop().wanted).is_true()
	assert_int(AudioDirector.one_shots_played - shots_before).is_equal(1)
	for i: int in 20:
		aircraft._physics_process(DT)
		audio.update(DT)
	assert_bool(audio.is_gun_firing()).is_false()
	assert_bool(audio.gun_loop().wanted).is_false()
	assert_int(audio.gun_tails).is_equal(1)


func test_gun_loop_pitch_matches_fire_rate() -> void:
	assert_float(AircraftAudio.gun_loop_pitch(SfxBank.GUN_TWIN, 14.0)).is_equal(1.0)
	assert_float(AircraftAudio.gun_loop_pitch(SfxBank.GUN_LIGHT, 14.0)).is_equal_approx(14.0 / 18.0, 0.0001)
	assert_float(AircraftAudio.gun_loop_pitch(SfxBank.GUN_LIGHT, 6.0)).is_equal(0.7)
	assert_float(AircraftAudio.gun_loop_pitch(SfxBank.GUN_TURRET, 40.0)).is_equal(1.4)


func test_engine_stops_on_death_and_player_gets_wind_and_priority() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var audio: AircraftAudio = aircraft.get_node(^"Audio")
	audio.set_process(false)
	audio.update(DT)
	assert_int(audio.engine_loop().priority).is_equal(AudioDirector.Priority.WORLD)
	assert_bool(audio.wind_loop().wanted).is_false()
	aircraft.add_to_group(AircraftAudio.PLAYER_GROUP)
	audio.update(DT)
	assert_int(audio.engine_loop().priority).is_equal(AudioDirector.Priority.PLAYER)
	assert_bool(audio.wind_loop().wanted).is_true()
	assert_bool(audio.is_engine_playing()).is_true()
	aircraft.health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.NEUTRAL, null))
	assert_bool(audio.is_engine_playing()).is_false()
	assert_bool(audio.wind_loop().wanted).is_false()


func test_parked_aircraft_is_silent_and_hidden() -> void:
	var aircraft: Aircraft = _aircraft(Vector2.ZERO)
	var audio: AircraftAudio = aircraft.get_node(^"Audio")
	audio.set_process(false)
	audio.update(DT)
	assert_bool(audio.is_engine_playing()).is_true()
	var changes: Array[bool] = []
	aircraft.activation_changed.connect(func(is_active: bool) -> void: changes.append(is_active))
	aircraft.deactivate()
	audio.update(DT)
	assert_bool(audio.is_engine_playing()).is_false()
	assert_bool(aircraft.visible).is_false()
	assert_int(aircraft.process_mode).is_equal(Node.PROCESS_MODE_DISABLED)
	aircraft.activate(Vector2(100, 50), 90.0, AltitudeBand.Band.LOW)
	audio.update(DT)
	assert_bool(audio.is_engine_playing()).is_true()
	assert_bool(aircraft.visible).is_true()
	assert_int(aircraft.flight.band).is_equal(AltitudeBand.Band.LOW)
	assert_float(aircraft.flight.heading).is_equal(90.0)
	assert_array(changes).contains_exactly([false, true])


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
	assert_bool(threat.is_missile_warning_playing()).is_true()
	player.combat_target.change_threat(-1, -1)
	threat.update(DT)
	assert_int(threat.threat_cue).is_equal(ThreatAudio.ThreatCue.NONE)
	assert_bool(threat.is_missile_warning_playing()).is_false()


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
