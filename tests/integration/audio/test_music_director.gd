# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## MusicDirector (M7-06): stems play in lockstep through one AudioStreamSynchronized; intensity
## changes wait for the next bar line and ramp stem gains over the crossfade time without restarting
## the stream (no gap); track changes crossfade decks; stingers replace the track; the Music bus
## follows the settings slider.
extends GdUnitTestSuite

const LIBRARY: String = "res://content/audio/music_library.tres"
const ACT2: String = "res://content/audio/music/act2.tres"
const DT: float = 1.0 / 60.0

var _music: MusicDirector


func before_test() -> void:
	AudioDirector.ensure_buses()
	_music = MusicDirector.new()
	_music.auto_advance = false
	add_child(_music)
	auto_free(_music)


func _advance(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_music.advance(DT)


func test_mission_track_starts_at_explore_with_only_the_base_stem() -> void:
	_music.play_mission(load(ACT2) as MusicTrackDef)
	assert_str(String(_music.current_track_id())).is_equal("act2")
	assert_object(_music.current_player().stream).is_instanceof(AudioStreamSynchronized)
	assert_float(_music.stem_gain(0)).is_equal(1.0)
	assert_int(_music.audible_stems()).is_equal(1)
	assert_str(String(_music.current_player().bus)).is_equal("Music")


func test_intensity_change_waits_for_the_bar_line_then_crossfades_without_restart() -> void:
	var track: MusicTrackDef = load(ACT2) as MusicTrackDef
	_music.play_mission(track)
	var player: AudioStreamPlayer = _music.current_player()
	var stream: AudioStream = player.stream
	_advance(0.1)
	_music.set_intensity(0.9)
	# Still before the first bar line: nothing changes yet.
	_advance(track.bar_seconds() - 0.3)
	assert_int(_music.level).is_equal(MusicLibraryDef.Level.EXPLORE)
	assert_float(_music.stem_gain(3)).is_equal(0.0)
	# Crossing the bar line switches the level; gains ramp, never jump.
	var previous: float = _music.stem_gain(3)
	var max_step: float = 0.0
	var t: float = 0.0
	while t < 0.4 + _music.library.stem_crossfade_s + 0.1:
		_music.advance(DT)
		max_step = maxf(max_step, absf(_music.stem_gain(3) - previous))
		previous = _music.stem_gain(3)
		t += DT
	assert_int(_music.level).is_equal(MusicLibraryDef.Level.COMBAT)
	assert_float(_music.stem_gain(3)).is_equal(1.0)
	assert_int(_music.audible_stems()).is_equal(4)
	assert_float(max_step).is_less_equal(DT / _music.library.stem_crossfade_s + 0.0001)
	# Same player, same stream object: the stems were never restarted.
	assert_object(_music.current_player()).is_same(player)
	assert_object(_music.current_player().stream).is_same(stream)
	assert_int(_music.deck_count()).is_equal(1)


func test_level_drop_fades_stems_out_at_the_next_bar() -> void:
	var track: MusicTrackDef = load(ACT2) as MusicTrackDef
	_music.play_mission(track)
	_music.set_intensity(0.9)
	_advance(track.bar_seconds() + _music.library.stem_crossfade_s + 0.1)
	assert_int(_music.audible_stems()).is_equal(4)
	_music.set_intensity(0.5)
	_advance(track.bar_seconds() + _music.library.stem_crossfade_s + 0.1)
	assert_int(_music.level).is_equal(MusicLibraryDef.Level.ENGAGE)
	assert_int(_music.audible_stems()).is_equal(2)


func test_bar_clock_wraps_with_the_loop() -> void:
	var track: MusicTrackDef = load(ACT2) as MusicTrackDef
	_music.play_mission(track)
	_advance(track.loop_seconds() + track.bar_seconds() * 1.5)
	assert_int(_music.bars_played).is_equal(track.bars + 1)


func test_track_change_crossfades_and_same_track_is_kept() -> void:
	_music.play_menu()
	_advance(2.0)
	var menu_player: AudioStreamPlayer = _music.current_player()
	_music.play_menu()
	assert_object(_music.current_player()).is_same(menu_player)
	_music.play_briefing()
	assert_int(_music.deck_count()).is_equal(2)
	assert_str(String(_music.current_track_id())).is_equal("briefing")
	_advance(_music.library.track_fade_s + 0.1)
	assert_int(_music.deck_count()).is_equal(1)
	assert_float(_music.current_player().volume_db).is_equal_approx(0.0, 0.01)


func test_stinger_replaces_the_track() -> void:
	_music.play_mission(load(ACT2) as MusicTrackDef)
	_music.play_stinger(true)
	assert_bool(_music.is_stinger_playing()).is_true()
	assert_object(_music.current_track()).is_null()
	_advance(_music.library.track_fade_s + 0.1)
	assert_int(_music.deck_count()).is_equal(0)


func test_music_bus_follows_its_settings_slider() -> void:
	var index: int = AudioServer.get_bus_index(&"Music")
	assert_int(index).is_greater(0)
	var before: float = AudioServer.get_bus_volume_db(index)
	AudioDirector.set_bus_linear(&"Music", 0.5)
	assert_float(AudioServer.get_bus_volume_db(index)).is_equal_approx(linear_to_db(0.5), 0.01)
	AudioDirector.set_bus_linear(&"Music", db_to_linear(before))
	for key: StringName in [&"master", &"music", &"sfx", &"voice"]:
		assert_bool(AudioDirector.SETTING_BUSES.has(key)).override_failure_message(String(key)).is_true()
