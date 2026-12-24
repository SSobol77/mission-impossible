# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const STREAM: String = "res://assets/audio/sfx/combat/sfx_neu_hit_metal_01.wav"
const LOOP_STREAM: String = "res://assets/audio/sfx/engines/sfx_neu_eng_prop_m_loop.wav"

var _listener: Node3D
var _stream: AudioStream
var _loop_stream: AudioStream


func before_test() -> void:
	AudioDirector.reset()
	_listener = auto_free(Node3D.new())
	add_child(_listener)
	AudioDirector.listener = _listener
	_stream = load(STREAM)
	_loop_stream = load(LOOP_STREAM)


func after_test() -> void:
	AudioDirector.reset()
	AudioDirector.listener = null


func test_bus_layout_matches_mix_spec() -> void:
	for bus: StringName in AudioDirector.BUS_SENDS:
		var index: int = AudioServer.get_bus_index(bus)
		assert_int(index).override_failure_message(String(bus)).is_greater(0)
		assert_str(String(AudioServer.get_bus_send(index))).is_equal(String(AudioDirector.BUS_SENDS[bus]))
	var master: int = AudioServer.get_bus_index(AudioDirector.BUS_MASTER)
	var limiter: AudioEffectHardLimiter = AudioServer.get_bus_effect(master, 0) as AudioEffectHardLimiter
	assert_object(limiter).is_not_null()
	assert_float(limiter.ceiling_db).is_equal(-1.0)
	for bus: StringName in [AudioDirector.BUS_MUSIC, AudioDirector.BUS_SFX_WORLD]:
		var compressor: AudioEffectCompressor = AudioServer.get_bus_effect(AudioServer.get_bus_index(bus), 0)
		assert_str(String(compressor.sidechain)).is_equal("Voice")
	# Gain reduction for a voice ~18 dB over the threshold: Music -6 dB, SFX_World -3 dB.
	var music: AudioEffectCompressor = AudioServer.get_bus_effect(AudioServer.get_bus_index(&"Music"), 0)
	assert_float(18.0 * (1.0 - 1.0 / music.ratio)).is_equal_approx(6.0, 0.001)
	var world: AudioEffectCompressor = AudioServer.get_bus_effect(AudioServer.get_bus_index(&"SFX_World"), 0)
	assert_float(18.0 * (1.0 - 1.0 / world.ratio)).is_equal_approx(3.0, 0.001)


func test_committed_bus_layout_file_is_in_sync() -> void:
	var layout: AudioBusLayout = load("res://default_bus_layout.tres")
	assert_object(layout).is_not_null()
	assert_str(ProjectSettings.get_setting("audio/buses/default_bus_layout")).is_equal("res://default_bus_layout.tres")
	# The startup layout came from the file: every bus already existed before ensure_buses() ran.
	assert_int(AudioServer.bus_count).is_equal(AudioDirector.BUS_SENDS.size() + 1)


func test_settings_volume_drives_buses() -> void:
	AudioDirector.set_bus_linear(&"Music", 0.5)
	var music: int = AudioServer.get_bus_index(&"Music")
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(linear_to_db(0.5), 0.001)
	AudioDirector.set_bus_linear(&"Music", 0.0)
	assert_bool(AudioServer.is_bus_mute(music)).is_true()
	AudioDirector.apply_volume_settings()
	assert_bool(AudioServer.is_bus_mute(music)).is_false()


func test_never_more_than_24_voices() -> void:
	for i: int in 40:
		AudioDirector.play_3d(_stream, Vector3(i, 0, 0), AudioDirector.Priority.WORLD)
	assert_int(AudioDirector.active_voices()).is_equal(AudioDirector.MAX_VOICES)
	assert_int(AudioDirector.peak_voices).is_equal(AudioDirector.MAX_VOICES)
	assert_int(AudioDirector.dropped).is_equal(16)


func test_higher_priority_steals_lowest() -> void:
	for i: int in AudioDirector.MAX_VOICES:
		assert_bool(AudioDirector.play_3d(_stream, Vector3(0, 0, 10), AudioDirector.Priority.WORLD)).is_true()
	assert_bool(AudioDirector.play_3d(_stream, Vector3(0, 0, 300), AudioDirector.Priority.EXPLOSION)).is_true()
	assert_int(AudioDirector.stolen).is_equal(1)
	# Same priority and not much louder than the voices in use: dropped.
	assert_bool(AudioDirector.play_3d(_stream, Vector3(0, 0, 10), AudioDirector.Priority.WORLD)).is_false()
	assert_int(AudioDirector.dropped).is_equal(1)
	assert_int(AudioDirector.active_voices()).is_equal(AudioDirector.MAX_VOICES)


func test_same_priority_steals_only_much_quieter_voice() -> void:
	for i: int in AudioDirector.MAX_VOICES:
		AudioDirector.play_3d(_stream, Vector3(0, 0, 10), AudioDirector.Priority.WORLD, &"SFX_World", -20.0)
	# 9 dB margin: a close 0 dB sound replaces one of the -20 dB voices.
	assert_bool(AudioDirector.play_3d(_stream, Vector3(0, 0, 10), AudioDirector.Priority.WORLD)).is_true()
	assert_int(AudioDirector.stolen).is_equal(1)
	(
		assert_bool(
			AudioDirector.play_3d(_stream, Vector3(0, 0, 10), AudioDirector.Priority.WORLD, &"SFX_World", -15.0)
		)
		. is_false()
	)


func test_inaudible_one_shot_is_culled() -> void:
	# Inverse-square: 50 m unit size, -40 dB per decade; 1,000 m is about -52 dB.
	assert_float(AudioDirector.attenuation_db(500.0)).is_equal_approx(-40.0, 0.001)
	assert_float(AudioDirector.attenuation_db(5.0)).is_equal(0.0)
	assert_bool(AudioDirector.play_3d(_stream, Vector3(0, 0, 1000), AudioDirector.Priority.WORLD)).is_false()
	assert_int(AudioDirector.culled).is_equal(1)


func test_one_shot_frees_voice_after_its_length() -> void:
	AudioDirector.play_3d(_stream, Vector3.ZERO, AudioDirector.Priority.WORLD, &"SFX_World", 0.0, 2.0)
	assert_int(AudioDirector.active_voices()).is_equal(1)
	# Double pitch halves the duration.
	AudioDirector.update(_stream.get_length() * 0.5 + 0.001)
	assert_int(AudioDirector.active_voices()).is_equal(0)


func test_out_of_range_one_shot_is_skipped() -> void:
	assert_bool(AudioDirector.play_3d(_stream, Vector3(5000, 0, 0), AudioDirector.Priority.PLAYER)).is_false()
	assert_int(AudioDirector.active_voices()).is_equal(0)


func test_loops_are_virtualised_nearest_first() -> void:
	var loops: Array[AudioLoop] = []
	for i: int in 20:
		var loop: AudioLoop = AudioDirector.create_loop(_loop_stream, AudioDirector.Priority.WORLD)
		loop.position = Vector3(0, 0, 60.0 + 40.0 * i)
		loop.wanted = true
		loops.append(loop)
	AudioDirector.update(0.016)
	assert_int(AudioDirector.audible_loops()).is_equal(AudioDirector.MAX_LOOP_VOICES)
	for i: int in 20:
		assert_bool(loops[i].is_audible()).override_failure_message("loop %d" % i).is_equal(
			i < AudioDirector.MAX_LOOP_VOICES
		)
	# The farthest loop comes close: it takes a voice from the (now) farthest audible one.
	loops[19].position = Vector3(0, 0, 10)
	AudioDirector.update(0.016)
	assert_bool(loops[19].is_audible()).is_true()
	assert_bool(loops[13].is_audible()).is_false()
	assert_int(AudioDirector.active_voices()).is_equal(AudioDirector.MAX_LOOP_VOICES)
	# One-shots still find room next to the loops.
	for i: int in 30:
		AudioDirector.play_3d(_stream, Vector3.ZERO, AudioDirector.Priority.WORLD)
	assert_int(AudioDirector.active_voices()).is_equal(AudioDirector.MAX_VOICES)
	assert_int(AudioDirector.peak_voices).is_less_equal(AudioDirector.MAX_VOICES)


func test_player_loop_outranks_closer_world_loops() -> void:
	var loops: Array[AudioLoop] = []
	for i: int in AudioDirector.MAX_LOOP_VOICES:
		var loop: AudioLoop = AudioDirector.create_loop(_loop_stream, AudioDirector.Priority.WORLD)
		loop.position = Vector3(0, 0, 10)
		loop.wanted = true
		loops.append(loop)
	var player: AudioLoop = AudioDirector.create_loop(_loop_stream, AudioDirector.Priority.PLAYER)
	player.position = Vector3(0, 0, 900)
	player.wanted = true
	AudioDirector.update(0.016)
	assert_bool(player.is_audible()).is_true()
	assert_int(AudioDirector.audible_loops()).is_equal(AudioDirector.MAX_LOOP_VOICES)


func test_released_and_unwanted_loops_free_their_voice() -> void:
	var loop: AudioLoop = AudioDirector.create_loop(_loop_stream, AudioDirector.Priority.WORLD, &"SFX", false)
	loop.wanted = true
	AudioDirector.update(0.016)
	assert_bool(loop.is_audible()).is_true()
	loop.wanted = false
	AudioDirector.update(0.016)
	assert_bool(loop.is_audible()).is_false()
	loop.wanted = true
	AudioDirector.update(0.016)
	AudioDirector.release_loop(loop)
	assert_int(AudioDirector.active_voices()).is_equal(0)
	assert_int(AudioDirector.loop_count()).is_equal(0)


func test_report_line() -> void:
	AudioDirector.play_2d(_stream, AudioDirector.Priority.THREAT)
	assert_str(AudioDirector.report()).starts_with("audio voices 1/24")
