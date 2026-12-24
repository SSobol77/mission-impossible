# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Shipped music (M7-06): the library and every track validate (stem lengths match the bar grid, so
## bar-quantised changes line up with the loop), adaptive tracks have the four stems of
## docs/assets/13-audio.md §3, every mission has a track, and intensity maps to levels.
extends GdUnitTestSuite

const LIBRARY: String = "res://content/audio/music_library.tres"
const TRACK_DIR: String = "res://content/audio/music/"
const MISSION_DIR: String = "res://content/missions/"


func _library() -> MusicLibraryDef:
	return load(LIBRARY) as MusicLibraryDef


func test_library_validates() -> void:
	assert_array(Array(_library().validate())).is_empty()


func test_every_track_validates_and_adaptive_tracks_have_four_stems() -> void:
	var count: int = 0
	for file: String in DirAccess.get_files_at(TRACK_DIR):
		if not file.ends_with(".tres"):
			continue
		var track: MusicTrackDef = load(TRACK_DIR + file) as MusicTrackDef
		assert_object(track).is_not_null()
		assert_array(Array(track.validate())).override_failure_message(file).is_empty()
		if track.is_adaptive():
			assert_int(track.stems.size()).is_equal(MusicTrackDef.MAX_STEMS)
		count += 1
	assert_int(count).is_equal(9)


func test_stems_of_a_track_have_identical_length() -> void:
	for id: String in ["act1", "act2", "act3", "act4", "finale"]:
		var track: MusicTrackDef = load(TRACK_DIR + id + ".tres") as MusicTrackDef
		var first: float = track.stems[0].get_length()
		for stream: AudioStream in track.stems:
			assert_float(stream.get_length()).is_equal_approx(first, 0.001)


func test_every_campaign_mission_has_music_and_the_finale_its_own() -> void:
	for dir: String in DirAccess.get_directories_at(MISSION_DIR):
		if not dir.begins_with("m"):
			continue
		var mission: MissionDef = load(MISSION_DIR + dir + "/mission.tres") as MissionDef
		assert_object(mission.music).override_failure_message(dir).is_not_null()
	var finale: MissionDef = load(MISSION_DIR + "m20/mission.tres") as MissionDef
	assert_str(String(finale.music.id)).is_equal("finale")
	var act3: MissionDef = load(MISSION_DIR + "m13/mission.tres") as MissionDef
	assert_str(String(act3.music.id)).is_equal("act3")


func test_levels_and_stem_counts() -> void:
	var lib: MusicLibraryDef = _library()
	assert_int(lib.level_of(0.0)).is_equal(MusicLibraryDef.Level.EXPLORE)
	assert_int(lib.level_of(0.29)).is_equal(MusicLibraryDef.Level.EXPLORE)
	assert_int(lib.level_of(0.3)).is_equal(MusicLibraryDef.Level.ENGAGE)
	assert_int(lib.level_of(0.7)).is_equal(MusicLibraryDef.Level.COMBAT)
	assert_array(Array(lib.level_stems)).is_equal([1, 2, 4])


func test_invalid_library_is_reported() -> void:
	var lib: MusicLibraryDef = _library().duplicate() as MusicLibraryDef
	lib.engage_threshold = 0.8
	lib.level_stems = PackedInt32Array([2, 1, 4])
	lib.win = lib.menu
	var errors: String = "\n".join(lib.validate())
	assert_str(errors).contains("engage_threshold")
	assert_str(errors).contains("must not decrease")
	assert_str(errors).contains("win must be a one-shot")


func test_track_with_wrong_bar_grid_is_reported() -> void:
	var track: MusicTrackDef = (load(TRACK_DIR + "act1.tres") as MusicTrackDef).duplicate() as MusicTrackDef
	track.bpm = 110.0
	assert_str("\n".join(track.validate())).contains("bar grid")
