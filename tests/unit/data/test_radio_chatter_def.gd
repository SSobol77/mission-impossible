# SPDX-License-Identifier: GPL-2.0-only
## Radio chatter catalogue (M7-07): it validates, covers every event, every voice line has a subtitle
## key with a translation in every locale, speaker names are localised, and voice files (when they are
## recorded) can only use line keys of the catalogue or of scripted mission messages.
extends GdUnitTestSuite

const CHATTER: String = "res://content/audio/radio_chatter.tres"
const STRINGS: String = "res://i18n/strings.csv"
const VOICE_ROOT: String = "res://assets/audio/voice/"


func _chatter() -> RadioChatterDef:
	return load(CHATTER) as RadioChatterDef


## key -> [en, pl, ...] from the translation source.
func _strings() -> Dictionary[String, PackedStringArray]:
	var out: Dictionary[String, PackedStringArray] = {}
	var file: FileAccess = FileAccess.open(STRINGS, FileAccess.READ)
	file.get_csv_line()
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() > 1:
			out[row[0]] = row.slice(1)
	return out


func test_catalogue_validates_and_covers_every_event() -> void:
	assert_array(Array(_chatter().validate())).is_empty()
	for event: int in RadioCueDef.Event.values():
		assert_object(_chatter().cue(event)).is_not_null()


func test_every_voice_line_has_a_subtitle_in_every_locale() -> void:
	var strings: Dictionary[String, PackedStringArray] = _strings()
	var keys: Array[StringName] = _chatter().line_keys()
	assert_int(keys.size()).is_greater_equal(29)
	for key: StringName in keys + HudRadioBox.SPEAKER_KEYS:
		assert_bool(strings.has(String(key))).override_failure_message(String(key)).is_true()
		for text: String in strings.get(String(key), PackedStringArray()):
			assert_str(text.strip_edges()).override_failure_message(String(key)).is_not_empty()


func test_voice_file_names_map_back_to_line_keys() -> void:
	var key: StringName = &"VO_WING_KILL_2"
	var path: String = RadioChatterDef.voice_path("pl", key)
	assert_str(path).is_equal("res://assets/audio/voice/pl/vo_pl_vo_wing_kill_2.ogg")
	assert_str(String(RadioChatterDef.key_of_voice_file("pl", path.get_file()))).is_equal(String(key))
	assert_str(String(RadioChatterDef.key_of_voice_file("pl", "vo_en_x.ogg"))).is_empty()


func test_recorded_voice_files_all_have_subtitle_keys() -> void:
	var strings: Dictionary[String, PackedStringArray] = _strings()
	for locale: String in DirAccess.get_directories_at(VOICE_ROOT):
		for file: String in DirAccess.get_files_at(VOICE_ROOT + locale):
			if not file.ends_with(".ogg"):
				continue
			var key: StringName = RadioChatterDef.key_of_voice_file(locale, file)
			assert_bool(key != &"" and strings.has(String(key))).override_failure_message(file).is_true()


func test_invalid_catalogue_is_reported() -> void:
	var bad: RadioChatterDef = RadioChatterDef.new()
	var cue: RadioCueDef = RadioCueDef.new()
	cue.line_keys = [&"lower_case", &"VO_X"]
	var twin: RadioCueDef = RadioCueDef.new()
	twin.line_keys = [&"VO_X"]
	bad.cues = [cue, twin]
	var errors: String = "\n".join(bad.validate())
	assert_str(errors).contains("two cues")
	assert_str(errors).contains("UPPER_CASE")
	assert_str(errors).contains("used twice")
	assert_str(errors).contains("no cue for MISSILE_INCOMING")
