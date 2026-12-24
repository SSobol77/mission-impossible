# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Content validator (M3-05): shipped content is clean, and every rule of docs/05 §4 plus
## AircraftDef.validate() fails on its fixture in tests/fixtures/invalid_content/ with exactly that error.
extends GdUnitTestSuite

const FIXTURES: String = "res://tests/fixtures/invalid_content"
## fixture file -> expected message fragment (each fixture has exactly one defect).
const EXPECTED: Dictionary[String, String] = {
	"rule1_no_bonus/mission.tres": "exactly one bonus objective required (got 0) (rule 1)",
	"rule2_missing_marker/mission.tres": "marker 'aa_site_south' is referenced but missing in the map (rule 2)",
	"rule3_missing_group/mission.tres": "references missing spawn group 'red_wave_9' (rule 3)",
	"rule4_zero_seed/mission.tres": "mission_seed must not be 0 (rule 4)",
	"rule5_missing_translation/mission.tres":
	"'MISSION_FIXTURE_UNTRANSLATED' missing for locale(s) en, pl, ru, zh-Hans (rule 5)",
	"aircraft_invalid/aircraft.tres": "cruise_speed (999.0) must be within [min_speed, max_speed]",
}


func _validator() -> ContentValidator:
	var validator: ContentValidator = ContentValidator.new()
	assert_bool(validator.load_translations()).is_true()
	return validator


func test_shipped_content_is_valid() -> void:
	var validator: ContentValidator = _validator()
	validator.validate_dir("res://content")
	assert_array(Array(validator.errors)).is_empty()
	assert_int(validator.files_checked).is_greater_equal(10)
	assert_array(Array(validator.locales)).contains_exactly(["en", "pl", "ru", "zh-Hans"])


func test_each_rule_fails_on_its_fixture() -> void:
	for rel: String in EXPECTED:
		var validator: ContentValidator = _validator()
		var path: String = FIXTURES.path_join(rel)
		validator.validate_file(path)
		assert_int(validator.errors.size()).override_failure_message("%s: %s" % [rel, validator.errors]).is_equal(1)
		assert_str(validator.errors[0]).starts_with(path).contains(EXPECTED[rel])


func test_fixture_directory_reports_every_fixture() -> void:
	var validator: ContentValidator = _validator()
	validator.validate_dir(FIXTURES)
	assert_int(validator.files_checked).is_equal(EXPECTED.size())
	assert_int(validator.errors.size()).is_equal(EXPECTED.size())


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_translation_json_rules() -> void:
	var dir: String = create_temp_dir("i18n_json")
	_write(
		dir.path_join("en.json"), '{"locale": "en", "name": "English", "strings": {"A_KEY": "Hello", "B_KEY": "Only"}}'
	)
	_write(dir.path_join("pl.json"), '{"locale": "pl", "name": "Polski", "strings": {"A_KEY": "Cześć", "B_KEY": " "}}')
	var validator: ContentValidator = ContentValidator.new()
	assert_bool(validator.load_translations(dir)).is_true()
	assert_array(Array(validator.locales)).contains_exactly(["en", "pl"])
	assert_array(Array(validator.missing_locales("A_KEY"))).is_empty()
	assert_array(Array(validator.missing_locales("B_KEY"))).contains_exactly(["pl"])
	assert_array(Array(validator.missing_locales("C_KEY"))).contains_exactly(["en", "pl"])
	assert_array(Array(validator.errors)).is_empty()


func test_invalid_language_file_is_an_error() -> void:
	var dir: String = create_temp_dir("i18n_bad")
	_write(dir.path_join("en.json"), '{"locale": "en", "name": "English", "strings": {"A_KEY": "Hello"}}')
	# Declared tag does not match the file name.
	_write(dir.path_join("de.json"), '{"locale": "fr", "name": "Deutsch", "strings": {}}')
	var validator: ContentValidator = ContentValidator.new()
	assert_bool(validator.load_translations(dir)).is_true()
	assert_array(Array(validator.locales)).contains_exactly(["en"])
	assert_str(validator.errors[0]).contains("de.json: invalid language file")
	var empty: ContentValidator = ContentValidator.new()
	assert_bool(empty.load_translations(create_temp_dir("i18n_empty"))).is_false()


func test_keys_come_from_embedded_sub_resources_only() -> void:
	var mission: MissionDef = load("res://content/missions/_template/mission.tres")
	var keys: Array[StringName] = ContentValidator.collect_keys(mission)
	assert_array(keys).contains([&"MISSION_TEMPLATE_TITLE", &"OBJ_TEMPLATE_NO_LOSSES", &"MSG_TEMPLATE_WELL_DONE"])
	# The allowed aircraft is its own content file, validated on its own.
	assert_array(keys).not_contains([&"AIRCRAFT_BLUE_FIGHTER_T1"])


func test_unloadable_file_is_an_error() -> void:
	var validator: ContentValidator = ContentValidator.new()
	validator.validate_file("res://content/does_not_exist.tres")
	assert_str(validator.errors[0]).contains("does not exist")


func test_rejects_wrong_lane_marker_and_unreachable_capture() -> void:
	var mission: MissionDef = (load("res://content/missions/m03/mission.tres") as MissionDef).duplicate()
	mission.ground_lanes = [&"capture_ford"]
	var findings: String = "\n".join(_validator().validate_resource(mission))
	assert_str(findings).contains("must be a LanePath3D").contains("outside selected lanes")
	var lane: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2(10, 0)])
	var point: Dictionary = {"position": Vector2(5, 3), "radius": 2.9}
	assert_bool(ContentValidator._reachable(point, [lane])).is_false()
	point["radius"] = 3.0
	assert_bool(ContentValidator._reachable(point, [lane])).is_true()


func test_rejects_incompatible_tutorial_and_recon_aircraft() -> void:
	var mission: MissionDef = (load("res://content/missions/m00/mission.tres") as MissionDef).duplicate(true)
	var tutorial: TutorialDef = mission.primary_objective() as TutorialDef
	var step: TutorialStepDef = tutorial.steps[tutorial.steps.size() - 1]
	step.any_band = false
	step.band = AltitudeBand.Band.MID
	step.required = 2
	var findings: String = "\n".join(_validator().validate_resource(mission))
	assert_str(findings).contains("incompatible with aircraft").contains("requires more units")
	var recon: MissionDef = (load("res://content/missions/m01/mission.tres") as MissionDef).duplicate()
	recon.allowed_aircraft = mission.allowed_aircraft.duplicate()
	assert_str("\n".join(_validator().validate_resource(recon))).contains("lacks the required camera")
